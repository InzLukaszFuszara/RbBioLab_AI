# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

RSpec.describe RbBioLab::Render::Device do
  it "reports whether a Vulkan loader is installed without raising either way" do
    expect([true, false]).to include(described_class.available?)
  end

  it "enumerates devices, or reports none, and never raises" do
    devices = described_class.enumerate

    expect(devices).to be_an(Array)
    expect(devices).to all(be_a(described_class::Physical))
  end

  it "describes each device it finds" do
    skip "no Vulkan device on this machine" if described_class.enumerate.empty?

    device = described_class.enumerate.first
    expect(device.name).to be_a(String)
    expect(device.name).not_to be_empty
    expect(described_class::PREFERENCE).to include(device.kind)
    expect(device.api).to match(/\A\d+\.\d+\.\d+\z/)
    expect(device.to_h[:vendor_id]).to start_with("0x")
  end

  it "selects the most capable device present" do
    devices = described_class.enumerate
    selected = described_class.select

    if devices.empty?
      expect(selected).to be_nil
    else
      best = described_class::PREFERENCE.index(selected.kind)
      expect(devices.map { |d| described_class::PREFERENCE.index(d.kind) }).to all(be >= best)
    end
  end

  it "honours a device preferred by name" do
    skip "no Vulkan device on this machine" if described_class.enumerate.empty?

    wanted = described_class.enumerate.first
    expect(described_class.select(prefer: wanted.name[0, 4]).name).to eq(wanted.name)
  end

  it "says why the renderer is where it is" do
    diagnosis = described_class.diagnosis

    expect(diagnosis[:loader]).to eq(described_class.available?)
    expect(diagnosis[:backend]).to eq(:cpu_rasteriser)
    expect(diagnosis[:reason]).to be_a(String)
    expect(diagnosis[:reason]).not_to be_empty
  end

  it "formats a packed Vulkan version" do
    expect(described_class.version_string((1 << 22) | (3 << 12) | 275)).to eq("1.3.275")
  end

  describe "the renderer's device report" do
    it "names the CPU fallback when the GPU is not wanted" do
      report = RbBioLab::Render::Vulkan.new(prefer_gpu: false).device

      expect(report[:backend]).to eq(:cpu)
      expect(report[:drawn_by]).to eq(:cpu_rasteriser)
    end

    it "says the CPU rasteriser drew the frame even when a device was selected" do
      report = RbBioLab::Render::Vulkan.new.device

      expect(report[:drawn_by]).to eq(:cpu_rasteriser)
      expect(report[:name]).to be_a(String)
    end

    it "renders an identical frame whether or not a device was selected" do
      scene = RbBioLab::Render::Vulkan::Scene.new(width: 64, height: 32)
      scene.track(:guides, lanes: [[0, 10, [10, 200, 120, 255]]])

      with_gpu = RbBioLab::Render::Vulkan.new.frame(scene)
      without = RbBioLab::Render::Vulkan.new(prefer_gpu: false).frame(scene)

      expect(with_gpu).to eq(without)
    end
  end
end
