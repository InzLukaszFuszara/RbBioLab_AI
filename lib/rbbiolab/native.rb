# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "fiddle"
require "fiddle/import"
require_relative "errors"
require_relative "sequence"
require_relative "design/nuclease"

module RbBioLab
  # Bridge to the Rust compute kernels, with a pure-Ruby fallback for every one
  # of them.
  #
  # The native library is a +cdylib+ with a flat C ABI, loaded through +Fiddle+,
  # so installing RbBioLab AI never requires a C-extension build: without the
  # library everything still runs, more slowly, on the Ruby implementations.
  #
  #   RbBioLab::Native.available?   # => true
  #   RbBioLab::Native.pam_scan("ACGTGGTT", "NGG")
  #
  # Each kernel takes <tt>native: false</tt> to force the Ruby path; the unit
  # tests run both paths over the same cases and require identical results.
  module Native
    extend Fiddle::Importer

    # Library file name per platform.
    LIBRARY_NAMES = {
      /linux/ => "librbbiolab_native.so",
      /darwin/ => "librbbiolab_native.dylib",
      /mingw|mswin/ => "rbbiolab_native.dll"
    }.freeze

    # Initial number of hits a scan buffer holds before it is grown.
    INITIAL_CAPACITY = 4096

    class << self
      # :call-seq:
      #   Native.available? -> true or false
      #
      # True when the native library loaded. The first call attempts the load;
      # the result is remembered for the life of the process.
      def available?
        load_library unless defined?(@loaded)
        @loaded
      end

      # [String, nil] path the library was loaded from, or +nil+.
      def library_path
        available?
        @library_path
      end

      # :call-seq:
      #   Native.version -> string
      #
      # Version reported by the native library, or <tt>"ruby-fallback"</tt>.
      def version
        return "ruby-fallback" unless available?

        @version ||= @functions[:version].call.to_s
      end

      # :call-seq:
      #   Native.revcomp(text, native: true) -> string
      #
      # Reverse complement of +text+ over the IUPAC DNA alphabet.
      def revcomp(text, native: true)
        return ruby_revcomp(text) unless native && available?

        buffer = Fiddle::Pointer.malloc(text.bytesize)
        written = @functions[:revcomp].call(text, text.bytesize, buffer)
        raise NativeUnavailableError, "native revcomp failed" if written.negative?

        buffer.to_str(written)
      end

      # :call-seq:
      #   Native.pam_scan(text, pam, native: true) -> array of integer
      #
      # 0-based offsets in +text+ where the IUPAC +pam+ grammar matches,
      # ascending.
      def pam_scan(text, pam, native: true)
        return ruby_pam_scan(text, pam) unless native && available?

        with_growing_buffer(4) do |buffer, capacity|
          @functions[:pam_scan].call(text, text.bytesize, pam, pam.bytesize, buffer, capacity)
        end.unpack("L*")
      end

      # :call-seq:
      #   Native.offtarget_scan(reference, spacer, max_mismatches, native: true) -> array
      #
      # Mismatch-tolerant search of +spacer+ in both strands of +reference+.
      # Returns an array of <tt>[position, strand, mismatches]</tt>, where
      # +position+ is the 0-based plus-strand start of the match and +strand+ is
      # +:plus+ or +:minus+. The native kernel splits the reference across
      # cores; the Ruby fallback is single-threaded.
      def offtarget_scan(reference, spacer, max_mismatches, native: true)
        return ruby_offtarget_scan(reference, spacer, max_mismatches) unless native && available?

        packed = with_growing_buffer(8) do |buffer, capacity|
          @functions[:offtarget_scan].call(reference, reference.bytesize, spacer,
                                           spacer.bytesize, max_mismatches, buffer, capacity)
        end
        packed.unpack("L*").each_slice(2).map do |position, meta|
          [position, meta.nobits?(0xFF) ? :plus : :minus, meta >> 8]
        end
      end

      # :call-seq:
      #   Native.capabilities -> hash
      #
      # What the bridge offers, for RbBioLab.capabilities and the CLI.
      def capabilities
        {
          native: available?,
          library: library_path,
          version: version,
          threads: available? ? @functions[:threads].call : 1
        }
      end

      # --- pure-Ruby implementations -------------------------------------

      # Pure-Ruby reverse complement; the reference semantics for .revcomp.
      def ruby_revcomp(text)
        text.to_s.upcase.reverse.chars.map { |c| Sequence::DNA_COMPLEMENT.fetch(c, "N") }.join
      end

      # Pure-Ruby PAM scan; the reference semantics for .pam_scan.
      def ruby_pam_scan(text, pam)
        grammar = pam.to_s.upcase.each_char.map do |code|
          Design::Nuclease::IUPAC.fetch(code) { raise SequenceError, "bad PAM code #{code}" }
        end
        width = grammar.length
        body = text.to_s.upcase
        positions = []
        (0..(body.length - width)).each do |i|
          positions << i if grammar.each_with_index.all? { |allowed, j| allowed.include?(body[i + j]) }
        end
        positions
      end

      # Pure-Ruby off-target scan; the reference semantics for .offtarget_scan.
      def ruby_offtarget_scan(reference, spacer, max_mismatches)
        plus = reference.to_s.upcase
        query = spacer.to_s.upcase
        reverse = ruby_revcomp(query)
        width = query.length
        hits = []

        (0..(plus.length - width)).each do |i|
          window = plus[i, width]
          forward = count_mismatches(window, query, max_mismatches)
          hits << [i, :plus, forward] if forward
          backward = count_mismatches(window, reverse, max_mismatches)
          hits << [i, :minus, backward] if backward
        end
        hits
      end

      # Mismatches between two equal-length windows, or +nil+ when the count
      # exceeds +limit+. Counting stops at the limit.
      def count_mismatches(window, query, limit)
        mismatches = 0
        query.length.times do |i|
          next if window[i] == query[i]

          mismatches += 1
          return nil if mismatches > limit
        end
        mismatches
      end

      private

      # Loads the library, remembering success or failure. Never raises: a
      # missing or incompatible library leaves the Ruby fallbacks in place.
      def load_library
        @loaded = false
        @library_path = nil
        path = candidate_paths.find { |p| File.file?(p) }
        return if path.nil?

        handle = Fiddle.dlopen(path)
        @functions = bind_functions(handle)
        @library_path = path
        @loaded = true
      rescue Fiddle::DLError, NameError => e
        warn "RbBioLab: native library not loaded (#{e.class}: #{e.message}); using Ruby fallbacks" if $DEBUG
        @loaded = false
      end

      # Binds every exported symbol to a Fiddle::Function.
      def bind_functions(handle)
        types = Fiddle::TYPE_VOIDP
        {
          revcomp: Fiddle::Function.new(handle["rbbio_revcomp"],
                                        [types, Fiddle::TYPE_SIZE_T, types], Fiddle::TYPE_LONG),
          pam_scan: Fiddle::Function.new(handle["rbbio_pam_scan"],
                                         [types, Fiddle::TYPE_SIZE_T, types, Fiddle::TYPE_SIZE_T,
                                          types, Fiddle::TYPE_SIZE_T], Fiddle::TYPE_LONG),
          offtarget_scan: Fiddle::Function.new(handle["rbbio_offtarget_scan"],
                                               [types, Fiddle::TYPE_SIZE_T, types, Fiddle::TYPE_SIZE_T,
                                                Fiddle::TYPE_INT, types, Fiddle::TYPE_SIZE_T],
                                               Fiddle::TYPE_LONG),
          threads: Fiddle::Function.new(handle["rbbio_threads"], [], Fiddle::TYPE_INT),
          version: Fiddle::Function.new(handle["rbbio_version"], [], Fiddle::TYPE_VOIDP)
        }
      end

      # Library paths tried, in order: an explicit override, the build output of
      # +rake native+, then the loader's own search path.
      def candidate_paths
        name = LIBRARY_NAMES.find { |pattern, _| RUBY_PLATFORM.match?(pattern) }&.last
        return [] if name.nil?

        root = File.expand_path("../..", __dir__)
        [
          ENV.fetch("RBBIOLAB_NATIVE_LIB", nil),
          File.join(root, "native", "rbbiolab_native", "target", "release", name),
          File.join(root, "native", "rbbiolab_native", "target", "debug", name),
          File.join(root, "lib", name),
          name
        ].compact
      end

      # Calls a scan kernel with a buffer that grows until the result fits.
      # +record_bytes+ is the size of one hit in the output buffer.
      def with_growing_buffer(record_bytes)
        capacity = INITIAL_CAPACITY
        3.times do
          buffer = Fiddle::Pointer.malloc(capacity * record_bytes)
          count = yield(buffer, capacity)
          raise NativeUnavailableError, "native scan failed with #{count}" if count.negative?
          return buffer.to_str(count * record_bytes) if count <= capacity

          capacity = count * 2
        end
        raise NativeUnavailableError, "native scan buffer did not converge"
      end
    end
  end
end
