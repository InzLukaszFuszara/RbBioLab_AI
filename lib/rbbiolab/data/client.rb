# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require "net/http"
require "uri"
require_relative "cache"
require_relative "source"

module RbBioLab
  module Data
    # Base class of the REST clients, and the only place in the project that
    # touches the network (KNOWLEDGE.md §7).
    #
    # A client is cache-first: every response goes through Cache, so a second
    # run of the same analysis needs no network at all, and an offline run works
    # as long as the entries are present.
    #
    # The transport is injectable, which is how the unit tests exercise the
    # clients without a network: pass a callable that takes a URI and returns
    # <tt>[status, body]</tt>.
    #
    #   client = RbBioLab::Data::Ensembl.new(transport: ->(uri) { [200, fixture] })
    #   client.gene("ENSG00000244734")
    #
    class Client
      # Largest response the clients accept, to keep a runaway download from
      # filling the cache: 64 MiB.
      MAX_RESPONSE = 64 * 1024 * 1024

      # Seconds to wait for a connection.
      OPEN_TIMEOUT = 10

      # Seconds to wait for the body of a response.
      READ_TIMEOUT = 60

      # [Source] the source this client speaks to.
      attr_reader :source
      # [Cache] the cache it reads and fills.
      attr_reader :cache

      # :call-seq:
      #   Client.new(source, cache: Cache.new, transport: nil) -> client
      #
      # +transport+ replaces the HTTP call; it is given a URI and must return
      # <tt>[status, body]</tt>.
      def initialize(source, cache: nil, transport: nil)
        @source = Source[source]
        @cache = cache || Cache.new
        @transport = transport
        @last_request_at = nil
      end

      # The User-Agent sent with every request. It names the software and its
      # version and carries no personal information.
      def user_agent = "RbBioLab-AI/#{RbBioLab::VERSION} (+https://github.com/InzLukaszFuszara/RbBioLab_AI)"

      # :call-seq:
      #   get(path, params = {}, ttl: nil) -> string
      #
      # Cache-first GET. +path+ is relative to the source's base URL.
      def get(path, params = {}, ttl: nil)
        uri = build_uri(path, params)
        @cache.fetch(@source.name, uri.to_s, ttl: ttl) { perform(uri) }
      end

      # :call-seq:
      #   get_json(path, params = {}, ttl: nil) -> object
      #
      # As #get, parsed as JSON with symbol keys. Raises FormatError when the
      # body is not JSON, naming the source, because a service that answers with
      # an HTML error page is a common and otherwise confusing failure.
      def get_json(path, params = {}, ttl: nil)
        body = get(path, params, ttl: ttl)
        JSON.parse(body, symbolize_names: true)
      rescue JSON::ParserError => e
        raise FormatError, "#{@source.title} did not return JSON: #{e.message}"
      end

      # The full URI of a request, exposed so tests and the UI can show it.
      def build_uri(path, params = {})
        uri = URI.join("#{@source.base_url}/", path.to_s.delete_prefix("/"))
        uri.query = URI.encode_www_form(params) unless params.empty?
        uri
      end

      private

      # Performs one request, honouring the source's minimum interval.
      def perform(uri)
        throttle
        status, body = @transport ? @transport.call(uri) : http_get(uri)
        raise Error, "#{@source.title} answered #{status} for #{uri}" unless status.to_i == 200
        raise Error, "#{@source.title} returned #{body.bytesize} bytes, over the limit" if
          body.bytesize > MAX_RESPONSE

        body
      end

      # Sleeps just long enough to respect the source's rate limit.
      def throttle
        return if @last_request_at.nil?

        wait = @source.min_interval - (Time.now - @last_request_at)
        sleep(wait) if wait.positive?
      ensure
        @last_request_at = Time.now
      end

      # The real HTTP call.
      def http_get(uri)
        response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                                       open_timeout: OPEN_TIMEOUT,
                                                       read_timeout: READ_TIMEOUT) do |http|
          http.get(uri.request_uri, "User-Agent" => user_agent, "Accept" => "application/json")
        end
        [response.code, response.body.to_s]
      rescue SocketError, Errno::ECONNREFUSED, Net::OpenTimeout, Net::ReadTimeout => e
        raise Error, "#{@source.title} is unreachable (#{e.class}); run offline or fill the cache"
      end
    end

    # Ensembl REST: genes, transcripts, regulatory features and sequence.
    class Ensembl < Client
      # :call-seq:
      #   Ensembl.new(cache: nil, transport: nil) -> client
      #
      # A cache-first Ensembl REST client. +transport+ replaces the HTTP call in
      # tests.
      def initialize(cache: nil, transport: nil)
        super(:ensembl, cache: cache, transport: transport)
      end

      # :call-seq:
      #   gene(id, expand: true) -> hash
      #
      # The gene record for an Ensembl stable id, with its transcripts when
      # +expand+ is true.
      def gene(stable_id, expand: true)
        get_json("lookup/id/#{stable_id}", { "content-type" => "application/json", expand: expand ? 1 : 0 })
      end

      # :call-seq:
      #   gene_by_symbol(symbol, species: "homo_sapiens") -> hash
      #
      # The gene record for a symbol such as "HBB".
      def gene_by_symbol(symbol, species: "homo_sapiens")
        get_json("lookup/symbol/#{species}/#{symbol}", { "content-type" => "application/json", expand: 1 })
      end

      # :call-seq:
      #   sequence_region(region, species: "homo_sapiens") -> Sequence
      #
      # The sequence of a region such as <tt>"11:5225464..5229395:-1"</tt>,
      # returned as an RbBioLab::Sequence whose #offset is the region's start.
      def sequence_region(region, species: "homo_sapiens")
        body = get_json("sequence/region/#{species}/#{region}", { "content-type" => "application/json" })
        start = region[/:(\d+)\.\./, 1].to_i
        Sequence.new(body[:seq], id: body[:id] || region, offset: [start - 1, 0].max)
      end

      # :call-seq:
      #   sequence_id(stable_id, type: "genomic", expand_5prime: 0, expand_3prime: 0) -> Sequence
      #
      # The sequence of a feature, with optional flanks. A promoter is asked for
      # by expanding the 5' end of the gene, which is the only way to get the
      # bases upstream of a transcription start site without first working out
      # the coordinates by hand:
      #
      #   ensembl.sequence_id("Os11g0508600", expand_5prime: 1500)
      #
      # Ensembl applies a flank in the orientation of the feature, so the answer
      # for a gene on the reverse strand begins upstream of its own start and not
      # upstream of the chromosome's.
      def sequence_id(stable_id, type: "genomic", expand_5prime: 0, expand_3prime: 0)
        params = { "content-type" => "application/json", type: type }
        params[:expand_5prime] = Integer(expand_5prime) if Integer(expand_5prime).positive?
        params[:expand_3prime] = Integer(expand_3prime) if Integer(expand_3prime).positive?
        body = get_json("sequence/id/#{stable_id}", params)
        Sequence.new(body[:seq], id: body[:id] || stable_id)
      end

      # :call-seq:
      #   assembly_info(species) -> hash
      #
      # The assembly of a species: its name, accession and the length of every
      # top-level region. Used to register a reference genome from the provider
      # rather than from a figure typed in by hand.
      def assembly_info(species)
        get_json("info/assembly/#{species}", { "content-type" => "application/json" })
      end
    end

    # NCBI E-utilities: RefSeq records, ClinVar and gene summaries.
    class NCBI < Client
      # :call-seq:
      #   NCBI.new(cache: nil, transport: nil, api_key: nil) -> client
      #
      # +api_key+ is the user's own NCBI key; it raises the rate limit and is
      # never written into the cache metadata.
      def initialize(cache: nil, transport: nil, api_key: nil)
        super(:ncbi, cache: cache, transport: transport)
        @api_key = api_key || ENV.fetch("NCBI_API_KEY", nil)
      end

      # :call-seq:
      #   esearch(database, term, retmax: 20) -> hash
      #
      # Searches a database and returns the parsed E-utilities answer.
      def esearch(database, term, retmax: 20)
        get_json("esearch.fcgi", with_key(db: database, term: term, retmax: retmax, retmode: "json"))
      end

      # :call-seq:
      #   esummary(database, ids) -> hash
      #
      # Document summaries for a list of ids.
      def esummary(database, ids)
        get_json("esummary.fcgi", with_key(db: database, id: Array(ids).join(","), retmode: "json"))
      end

      # :call-seq:
      #   efetch(database, ids, rettype:, retmode: "text", **params) -> string
      #
      # Raw records, e.g. FASTA or GenBank text. Extra parameters are passed on
      # to E-utilities, which is how a region of a chromosome is asked for
      # rather than the whole of it:
      #
      #   ncbi.efetch("nuccore", "NC_090803.1", rettype: "fasta",
      #               seq_start: 40_539_500, seq_stop: 40_542_400, strand: 2)
      #
      def efetch(database, ids, rettype:, retmode: "text", **params)
        get("efetch.fcgi", with_key({ db: database, id: Array(ids).join(","),
                                      rettype: rettype, retmode: retmode }.merge(params)))
      end

      private

      # Adds the API key to the parameters when the user has one.
      def with_key(params)
        @api_key ? params.merge(api_key: @api_key) : params
      end
    end

    # UniProt: protein entries, domains and isoform mapping.
    class UniProt < Client
      # :call-seq:
      #   UniProt.new(cache: nil, transport: nil) -> client
      #
      # A cache-first UniProt client. +transport+ replaces the HTTP call in
      # tests.
      def initialize(cache: nil, transport: nil)
        super(:uniprot, cache: cache, transport: transport)
      end

      # :call-seq:
      #   entry(accession) -> hash
      #
      # The UniProtKB entry for an accession such as "P68871".
      def entry(accession) = get_json("uniprotkb/#{accession}.json")

      # :call-seq:
      #   search(query, size: 10) -> hash
      #
      # A UniProtKB search, e.g. <tt>search("gene:HBB AND organism_id:9606")</tt>.
      def search(query, size: 10)
        get_json("uniprotkb/search", { query: query, size: size, format: "json" })
      end
    end

    # The RCSB Protein Data Bank: experimental coordinates.
    #
    #   RbBioLab::Data::Rcsb.new.structure("4OO8")
    #
    # Coordinates come back as mmCIF, which is what RCSB serves for every entry
    # including the large ones a PDB file cannot hold.
    class Rcsb < Client
      # :call-seq:
      #   Rcsb.new(cache: nil, transport: nil) -> client
      #
      # A cache-first RCSB client. +transport+ replaces the HTTP call in tests.
      def initialize(cache: nil, transport: nil)
        super(:rcsb, cache: cache, transport: transport)
      end

      # :call-seq:
      #   structure(id) -> string
      #
      # The mmCIF text of a PDB entry, by its four-character id.
      def structure(id)
        get("download/#{id.to_s.upcase}.cif")
      end
    end

    # The AlphaFold database: predicted coordinates with per-residue confidence.
    #
    #   RbBioLab::Data::AlphaFold.new.structure("P01308")
    #
    # A predicted model's B-factor column holds pLDDT, not a temperature factor,
    # and RbBioLab AI reports it as confidence wherever it shows it.
    class AlphaFold < Client
      # The model version the database serves.
      MODEL_VERSION = 4

      # :call-seq:
      #   AlphaFold.new(cache: nil, transport: nil) -> client
      #
      # A cache-first AlphaFold client. +transport+ replaces the HTTP call in
      # tests.
      def initialize(cache: nil, transport: nil)
        super(:alphafold, cache: cache, transport: transport)
      end

      # :call-seq:
      #   structure(accession, version: MODEL_VERSION) -> string
      #
      # The mmCIF text of the predicted model for a UniProt accession.
      def structure(accession, version: MODEL_VERSION)
        get("files/AF-#{accession.to_s.upcase}-F1-model_v#{version}.cif")
      end
    end
  end
end
