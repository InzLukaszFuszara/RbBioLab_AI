# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "fiddle"
require_relative "../errors"

module RbBioLab
  module Render
    # Vulkan device discovery and selection.
    #
    # This talks to the installed Vulkan loader directly through +Fiddle+ —
    # +vkCreateInstance+, +vkEnumeratePhysicalDevices+,
    # +vkGetPhysicalDeviceProperties+, +vkDestroyInstance+ — so the application
    # reports the devices the machine really has, with no Vulkan binding gem and
    # no build step. It asks for Vulkan 1.0, which every loader since 2016
    # answers, and it never creates a logical device or a queue: enumeration is
    # read-only and safe to run on a user's machine at start-up.
    #
    #   RbBioLab::Render::Device.available?   # => true
    #   RbBioLab::Render::Device.enumerate.map(&:name)
    #   # => ["llvmpipe (LLVM 20.1.2, 256 bits)"]
    #   RbBioLab::Render::Device.select.kind  # => :cpu
    #
    # When there is no loader, no driver, or no device, every call reports that
    # plainly and the renderer stays on the deterministic CPU rasteriser in
    # Render::Vulkan. A missing GPU is a normal state here, not an error: the
    # visual tests run headless and have to produce identical frames either way.
    module Device
      # Names the loader is looked for under, in order.
      LIBRARY_NAMES = ["libvulkan.so.1", "libvulkan.so", "vulkan-1.dll", "libvulkan.1.dylib"].freeze

      # +VkPhysicalDeviceType+ values, in the order a renderer prefers them.
      KINDS = { 1 => :integrated_gpu, 2 => :discrete_gpu, 3 => :virtual_gpu, 4 => :cpu,
                0 => :other }.freeze

      # Preference order used by .select: a discrete GPU first, software last.
      PREFERENCE = %i[discrete_gpu integrated_gpu virtual_gpu cpu other].freeze

      # Length of +VkPhysicalDeviceProperties.deviceName+, in bytes.
      NAME_BYTES = 256

      # Bytes read from +VkPhysicalDeviceProperties+; the struct is longer, and
      # the fields past the name are limits this version does not use.
      PROPERTIES_BYTES = 1024

      # One physical device as the loader reports it.
      Physical = Struct.new(:index, :name, :kind, :api_version, :driver_version, :vendor_id,
                            :device_id, keyword_init: true) do
        # True when the device is a real graphics processor rather than a
        # software implementation such as lavapipe.
        def hardware? = %i[discrete_gpu integrated_gpu virtual_gpu].include?(kind)

        # The Vulkan API version as "major.minor.patch".
        def api = Device.version_string(api_version)

        # Hash form for RbBioLab.capabilities, the CLI and the reports.
        def to_h
          {
            index: index, name: name, kind: kind, api: api, driver_version: driver_version,
            vendor_id: format("0x%04x", vendor_id), device_id: format("0x%04x", device_id),
            hardware: hardware?
          }
        end
      end

      module_function

      # :call-seq:
      #   Device.library -> Fiddle::Handle or nil
      #
      # The Vulkan loader, or +nil+ when none is installed. The handle is opened
      # once and kept.
      def library
        return @library if defined?(@library)

        @library = LIBRARY_NAMES.each do |name|
          handle = begin
            Fiddle.dlopen(name)
          rescue Fiddle::DLError
            nil
          end
          break handle if handle
        end
        @library = nil unless @library.is_a?(Fiddle::Handle)
        @library
      end

      # True when a Vulkan loader is installed. It does not promise a device.
      def available? = !library.nil?

      # :call-seq:
      #   Device.enumerate -> array of Physical
      #
      # Every physical device the loader can see, in the loader's own order.
      # Returns an empty array when there is no loader, no driver or no device;
      # see .diagnosis for which of those it was.
      def enumerate
        instance = create_instance
        return [] if instance.nil?

        begin
          handles(instance).each_with_index.map { |handle, index| describe(handle, index) }
        ensure
          function("vkDestroyInstance", [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP],
                   Fiddle::TYPE_VOID).call(instance, nil)
        end
      end

      # :call-seq:
      #   Device.select(prefer: nil) -> Physical or nil
      #
      # The device the renderer should use: the first device of the most
      # preferred kind present, or the device whose name contains +prefer+ when
      # one is given. Returns +nil+ when there is nothing to select, which is
      # the renderer's signal to stay on the CPU rasteriser.
      def select(prefer: nil)
        devices = enumerate
        return nil if devices.empty?

        if prefer
          wanted = devices.find { |device| device.name.downcase.include?(prefer.to_s.downcase) }
          return wanted if wanted
        end
        devices.min_by { |device| [PREFERENCE.index(device.kind) || PREFERENCE.length, device.index] }
      end

      # :call-seq:
      #   Device.diagnosis -> hash
      #
      # Why the renderer is where it is: whether a loader was found, how many
      # devices it reported, which one was selected and which backend draws the
      # frames. This is what RbBioLab.capabilities and the CLI report, so a user
      # on a machine with no GPU is told so instead of wondering.
      def diagnosis
        unless available?
          return { loader: false, devices: 0, selected: nil, backend: :cpu_rasteriser,
                   reason: "no Vulkan loader is installed; frames are drawn by the CPU rasteriser" }
        end

        devices = enumerate
        chosen = devices.min_by { |d| [PREFERENCE.index(d.kind) || PREFERENCE.length, d.index] }
        { loader: true, devices: devices.length, selected: chosen&.to_h, backend: :cpu_rasteriser,
          reason: diagnosis_reason(devices, chosen) }
      end

      # The sentence .diagnosis reports.
      def diagnosis_reason(devices, chosen)
        if devices.empty?
          "a Vulkan loader is installed but reports no device (no driver, or no supported hardware); " \
            "frames are drawn by the CPU rasteriser"
        elsif chosen.hardware?
          "#{chosen.name} (#{chosen.kind.to_s.tr("_", " ")}) was selected; the instanced GPU pipeline " \
            "lands in a later version, so this version still draws frames with the CPU rasteriser"
        else
          "only the software implementation #{chosen.name} is available, which is no faster than the " \
            "CPU rasteriser this version draws with"
        end
      end

      # A loader entry point as a Fiddle::Function.
      def function(name, args, ret)
        handle = library or raise NativeUnavailableError, "no Vulkan loader is installed"

        Fiddle::Function.new(handle[name], args, ret)
      rescue Fiddle::DLError => e
        raise NativeUnavailableError, "the Vulkan loader has no #{name}: #{e.message}"
      end

      # Creates the read-only instance used for enumeration, or +nil+ when the
      # loader refuses (VK_ERROR_INCOMPATIBLE_DRIVER on a machine with no driver).
      def create_instance
        return nil unless available?

        name = Fiddle::Pointer["RbBioLab AI\0"]
        app = [0, 0, name.to_i, 1, 0, 0, 1 << 22].pack("l<x4Q<Q<L<x4Q<L<L<")
        info = [1, 0, 0, Fiddle::Pointer[app].to_i, 0, 0, 0, 0].pack("l<x4Q<L<x4Q<L<x4Q<L<x4Q<")
        out = Fiddle::Pointer.malloc(8, Fiddle::RUBY_FREE)
        result = function("vkCreateInstance", [Fiddle::TYPE_VOIDP] * 3, Fiddle::TYPE_INT)
                 .call(Fiddle::Pointer[info], nil, out)
        return nil unless result.zero?

        Fiddle::Pointer.new(out[0, 8].unpack1("Q<"))
      end

      # The physical-device handles of an instance.
      def handles(instance)
        enumerate_fn = function("vkEnumeratePhysicalDevices", [Fiddle::TYPE_VOIDP] * 3,
                                Fiddle::TYPE_INT)
        count = Fiddle::Pointer.malloc(4, Fiddle::RUBY_FREE)
        return [] unless enumerate_fn.call(instance, count, nil).zero?

        total = count[0, 4].unpack1("L<")
        return [] if total.zero?

        buffer = Fiddle::Pointer.malloc(8 * total, Fiddle::RUBY_FREE)
        return [] unless enumerate_fn.call(instance, count, buffer).zero?

        Array.new(total) { |i| Fiddle::Pointer.new(buffer[i * 8, 8].unpack1("Q<")) }
      end

      # Reads one device's properties into a Physical.
      def describe(handle, index)
        buffer = Fiddle::Pointer.malloc(PROPERTIES_BYTES, Fiddle::RUBY_FREE)
        function("vkGetPhysicalDeviceProperties", [Fiddle::TYPE_VOIDP] * 2, Fiddle::TYPE_VOID)
          .call(handle, buffer)
        api, driver, vendor, device, type = buffer[0, 20].unpack("L<L<L<L<l<")
        Physical.new(index: index, name: buffer[20, NAME_BYTES].unpack1("Z#{NAME_BYTES}"),
                     kind: KINDS.fetch(type, :other), api_version: api, driver_version: driver,
                     vendor_id: vendor, device_id: device)
      end

      # A packed Vulkan version as "major.minor.patch".
      def version_string(packed)
        format("%d.%d.%d", packed >> 22, (packed >> 12) & 0x3ff, packed & 0xfff)
      end

      private_class_method :function, :create_instance, :handles, :describe, :diagnosis_reason
    end
  end
end
