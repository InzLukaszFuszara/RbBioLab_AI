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

      # +gui+: start the GTK4 application.
      def command_gui(_options)
        require_relative "../gui/application"
        Gui::Application.new.run
      rescue LoadError => e
        raise Error, gui_load_failure(e)
      end

      # Why the window did not start. Three faults look alike from here and
      # have three different answers: a gem that is not installed, a gem whose
      # compiled part cannot load, and a file of RbBioLab's own that is not
      # where it should be. Telling someone to install a gem they already have
      # sends them the wrong way — which is what 1.2.0's packaged Windows build
      # and 1.3.0's AppImage both did.
      def gui_load_failure(error)
        message = error.message
        if message.match?(%r{rbbiolab/(lib/)?rbbiolab/|rbbiolab/gui/})
          "a file of RbBioLab's own is missing from this installation: #{message}. " \
            "This is a packaging fault, not a missing gem; please report it with " \
            "this line."
        elsif message.match?(/\.so|\.dll|\.bundle/)
          "the GTK4 bindings are installed but could not be loaded: #{message}. " \
            "In a packaged build this means a library is missing from the package " \
            "or does not match the one the bindings were built against; please " \
            "report it with this line. Running from a source checkout, reinstall " \
            "the gem group 'gui'."
        else
          "GTK4 bindings are not installed (#{message}); install the gem group 'gui'"
        end
      end
    end
  end
end
