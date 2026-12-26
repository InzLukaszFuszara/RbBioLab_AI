# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands that report on the installation rather than on a design:
    # +cache+ and +capabilities+.
    module Environment
      private

      # +cache+: what the local reference-data cache holds.
      def command_cache(options)
        cache = Data::Cache.new(offline: options[:offline])
        entries = cache.entries

        if options[:json]
          @out.puts JSON.pretty_generate(root: cache.root, bytes: cache.size, entries: entries)
        else
          @out.puts("cache:   #{cache.root}")
          @out.puts("entries: #{entries.length} (#{cache.size} bytes)")
          @out.puts("offline: #{cache.offline}")
          cache.attributions.each { |line| @out.puts("  #{line}") }
          @out.puts("  (empty — reference data is fetched on first use)") if entries.empty?
        end
      end

      # +capabilities+: what this installation can do.
      def command_capabilities(options)
        caps = RbBioLab.capabilities
        if options[:json]
          @out.puts JSON.pretty_generate(caps)
        else
          @out.puts("rbbiolab #{caps[:version]}")
          @out.puts("native:  #{caps[:native][:native] ? caps[:native][:library] : "ruby fallback"}")
          @out.puts("render:  #{caps[:render][:backend]} — #{caps[:render][:name]}")
          @out.puts("vulkan:  #{caps[:vulkan][:reason]}")
          @out.puts("gui:     #{caps[:gui] ? "gtk4 available" : "gtk4 not installed"}")
        end
      end
    end
  end
end
