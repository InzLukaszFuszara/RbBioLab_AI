# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "digest"
require "fileutils"
require "json"
require "time"
require_relative "source"

module RbBioLab
  module Data
    # The on-disk cache that makes RbBioLab AI work offline.
    #
    # Most of the work — designing guides, scanning a locus, writing up a
    # project — must not need the network. Everything fetched from an external
    # source therefore lands here first, and every later read is served from
    # disk unless the entry has expired and the application is online.
    #
    #   cache = RbBioLab::Data::Cache.new
    #   cache.fetch(:ensembl, "lookup/ENSG00000244734") { client.get(...) }
    #
    # Entries are stored under
    # <tt><root>/<source>/<sha256 of the key>.{data,meta.json}</tt>, so a key
    # may be any string, including a URL with a query. The metadata file records
    # the source, the key, when it was written, how large it is and the source's
    # attribution, which lets +rbbiolab capabilities+ and the reports list what
    # the local data came from.
    class Cache
      # Default time-to-live of an entry, in seconds: 30 days.
      DEFAULT_TTL = 30 * 24 * 60 * 60

      # [String] the cache root directory.
      attr_reader :root
      # [Boolean] whether fetching from the network is allowed at all.
      attr_reader :offline

      # :call-seq:
      #   Cache.new(root: default_root, ttl: DEFAULT_TTL, offline: false) -> cache
      #
      # +root+ defaults to <tt>$RBBIOLAB_CACHE</tt>, else
      # <tt>$XDG_CACHE_HOME/rbbiolab</tt>, else <tt>~/.cache/rbbiolab</tt>.
      # +offline+ true, or <tt>RBBIOLAB_OFFLINE=1</tt>, refuses every miss
      # instead of going to the network.
      def initialize(root: nil, ttl: DEFAULT_TTL, offline: nil)
        @root = root || self.class.default_root
        @ttl = Integer(ttl)
        @offline = offline.nil? ? ENV["RBBIOLAB_OFFLINE"] == "1" : offline
        FileUtils.mkdir_p(@root)
      end

      # The cache root the application uses when none is given.
      def self.default_root
        ENV["RBBIOLAB_CACHE"] ||
          File.join(ENV["XDG_CACHE_HOME"] || File.join(Dir.home, ".cache"), "rbbiolab")
      end

      # :call-seq:
      #   fetch(source, key, ttl: nil) { ... } -> string
      #
      # The cached bytes for +key+ under +source+. On a miss, or when the entry
      # is older than the time-to-live, the block is called and its result is
      # stored and returned. Raises Error on a miss while offline, naming the
      # entry that is missing, so the user can see what a network-free run needs.
      def fetch(source, key, ttl: nil)
        Source[source] # raises for an unknown source, before anything is written
        cached = read(source, key, ttl: ttl)
        return cached if cached

        raise Error, "offline: #{source}/#{key} is not in the cache at #{@root}" if @offline
        raise Error, "cache miss for #{source}/#{key} and no fetcher was given" unless block_given?

        write(source, key, yield)
      end

      # :call-seq:
      #   read(source, key, ttl: nil) -> string or nil
      #
      # The cached bytes, or +nil+ when the entry is missing or stale. Never
      # goes to the network.
      def read(source, key, ttl: nil)
        data_path = path_for(source, key)
        return nil unless File.file?(data_path)

        age = Time.now - File.mtime(data_path)
        return nil if age > (ttl || @ttl)

        File.binread(data_path)
      end

      # :call-seq:
      #   write(source, key, bytes) -> bytes
      #
      # Stores +bytes+ and its metadata, and returns the bytes. The write is
      # atomic: a partial download never replaces a good entry.
      def write(source, key, bytes)
        entry = Source[source]
        data_path = path_for(source, key)
        FileUtils.mkdir_p(File.dirname(data_path))

        temporary = "#{data_path}.#{Process.pid}.tmp"
        File.binwrite(temporary, bytes)
        File.rename(temporary, data_path)
        File.write("#{data_path}.meta.json", "#{JSON.pretty_generate(
          source: entry.name, key: key, written_at: Time.now.utc.iso8601,
          bytes: bytes.bytesize, licence: entry.licence, attribution: entry.attribution,
          restricted: entry.restricted?
        )}\n")
        bytes
      end

      # True when the entry is present and fresh.
      def include?(source, key, ttl: nil) = !read(source, key, ttl: ttl).nil?

      # :call-seq:
      #   delete(source, key) -> true or false
      #
      # Removes an entry; returns whether anything was removed.
      def delete(source, key) # rubocop:disable Naming/PredicateMethod
        data_path = path_for(source, key)
        return false unless File.file?(data_path)

        File.delete(data_path)
        meta = "#{data_path}.meta.json"
        File.delete(meta) if File.file?(meta)
        true
      end

      # :call-seq:
      #   entries -> array of hash
      #
      # The metadata of everything in the cache, for the UI and for the
      # attribution block of a report.
      def entries
        Dir.glob(File.join(@root, "*", "*.meta.json")).map do |path|
          JSON.parse(File.read(path), symbolize_names: true)
        end
      end

      # :call-seq:
      #   attributions -> array of string
      #
      # One attribution line per source the cache holds data from.
      def attributions
        entries.map { |entry| entry[:attribution] }.uniq
      end

      # Total size of the cached data in bytes.
      def size = entries.sum { |entry| entry[:bytes].to_i }

      # Path of the data file for an entry.
      def path_for(source, key)
        File.join(@root, source.to_s, "#{Digest::SHA256.hexdigest(key.to_s)}.data")
      end
    end
  end
end
