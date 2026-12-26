# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::Render do
  describe RbBioLab::Render::Png do
    it "writes a valid PNG signature and chunks" do
      png = described_class.solid(2, 2, [255, 0, 0, 255])
      expect(png[0, 8].bytes).to eq([137, 80, 78, 71, 13, 10, 26, 10])
      expect(png).to include("IHDR")
      expect(png).to include("IDAT")
      expect(png[-8..]).to include("IEND")
    end

    it "encodes the dimensions in the header" do
      png = described_class.solid(7, 3, [0, 0, 0, 255])
      width, height, depth, colour_type = png[16, 10].unpack("NNCC")
      expect([width, height, depth, colour_type]).to eq([7, 3, 8, 6])
    end

    it "round-trips the pixels through zlib" do
      pixels = ([1, 2, 3, 4] * 4).pack("C16")
      png = described_class.encode(pixels, width: 2, height: 2)
      raw = Zlib::Inflate.inflate(png[(png.index("IDAT") + 4)...-12])
      expect(raw.bytes.each_slice(9).map(&:first)).to eq([0, 0])
      expect(raw.delete_prefix("\x00").bytes.first(4)).to eq([1, 2, 3, 4])
    end

    it "rejects a buffer that does not match the dimensions" do
      expect { described_class.encode("abc", width: 10, height: 10) }
        .to raise_error(ArgumentError, /expected 400 bytes/)
    end
  end

  describe RbBioLab::Render::Vulkan do
    subject(:renderer) { described_class.new(prefer_gpu: false) }

    let(:scene) do
      scene = described_class::Scene.new(width: 64, height: 40)
      scene.track(:guides, lanes: [[0, 50, [60, 160, 230, 255]], [50, 100, [230, 90, 60, 255]]])
      scene
    end

    it "reports the CPU fallback when the GPU is not used" do
      expect(renderer.device[:backend]).to eq(:cpu)
    end

    it "grows the view to contain every lane" do
      expect(scene.view).to eq(0...100)
      expect(scene.lane_count).to eq(2)
    end

    it "renders a frame of the scene's size" do
      expect(renderer.frame(scene).bytesize).to eq(64 * 40 * 4)
    end

    it "draws the lanes it was given" do
      pixels = renderer.frame(scene)
      first_lane_pixel = pixels[((RbBioLab::Render::Vulkan::TRACK_GAP + 2) * 64 * 4), 4]
      expect(first_lane_pixel.unpack("C4")).to eq([60, 160, 230, 255])
    end

    it "encodes a frame as PNG for a visual capture" do
      png = renderer.frame_png(scene)
      expect(png[0, 8].bytes.first).to eq(137)
    end

    it "renders the same bytes twice, which the visual tests rely on" do
      expect(renderer.frame(scene)).to eq(renderer.frame(scene))
    end
  end
end
