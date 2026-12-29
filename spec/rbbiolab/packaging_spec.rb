# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "yaml"

# v1.0.1's AppImage ran `exec ruby` and died on every host without one:
# "AppRun: exec: ruby: not found". The packaging scripts cannot be run from a
# spec — packaging/smoke.sh does that — but the promise they now make can be
# read back out of them, which is what keeps the bug from returning.
RSpec.describe "what the packages carry" do
  def read(relative)
    File.read(File.expand_path("../../#{relative}", __dir__), encoding: "UTF-8")
  end

  let(:appimage) { read("packaging/appimage/build.sh") }

  it "never asks the host for an interpreter" do
    # The launcher is written through a heredoc, so its variables are escaped.
    expect(appimage).to include('exec "\\$runtime/bin/ruby"')
    expect(appimage).not_to match(/^exec ruby/)
    expect(appimage).not_to include('exec ruby "')
  end

  it "stages the interpreter, its standard library and the gems" do
    expect(appimage).to include('cp "$ruby_prefix/bin/ruby"')
    expect(appimage).to include('cp -r "$ruby_prefix/lib/ruby"')
    expect(appimage).to include("gem install gtk4")
  end

  it "stages the executable where it can find its own library" do
    # bin/rbbiolab resolves the library with require_relative("../lib/...").
    expect(read("bin/rbbiolab")).to include('require_relative "../lib/rbbiolab/cli"')
    expect(appimage).to include('"$appdir/usr/lib/rbbiolab/bin/"')
  end

  it "leaves the graphics stack to the host" do
    %w[libGL libEGL libvulkan libX11 libwayland libc].each do |library|
      expect(appimage).to include(library)
    end
    expect(appimage).to include("host_libraries")
  end

  it "has a test that runs the staged tree with no interpreter on PATH" do
    smoke = read("packaging/smoke.sh")
    expect(smoke).to include("the test environment still has a Ruby on PATH")
    expect(smoke).to include("env -i PATH=")
  end

  it "names the bundled standard library, because the interpreter may not find it" do
    # A Ruby built without --enable-load-relative looks under its build-time
    # prefix, which exists only on the build machine.
    expect(appimage).to include("$runtime/lib/ruby/$ruby_api")
    expect(appimage).to include("ruby_arch")
  end

  # 1.3.0's AppImage ran `rbbiolab capabilities` here and passed, then failed
  # on a user's desktop at `rbbiolab gui`: the launcher's own require named a
  # path that does not exist, and the message blamed the GTK4 gems. The smoke
  # test now starts the launcher too.
  # Where the runner has a display, the GUI opens a window and runs its main
  # loop until someone closes it. 1.3.1's release job sat on that step until
  # it was cancelled, so the check is bounded: a launcher still running when
  # the clock runs out has got past loading its own files, which is what is
  # being checked.
  it "starts the GUI launcher, so a file of the application's own cannot be missing" do
    smoke = read("packaging/smoke.sh")
    expect(smoke).to include("run_image_bounded 60 gui")
    expect(smoke).to include("a file of RbBioLab's own is missing")
    expect(smoke).to include("timeout -s KILL")
  end

  it "hides the build machine's interpreter while it tests the image" do
    smoke = read("packaging/smoke.sh")
    expect(smoke).to include("unshare -m")
    expect(smoke).to include("Hiding the build machine's interpreter")
    expect(smoke).to include("this run does not prove the image carries its own standard library")
  end
  # The Windows package was withdrawn in 1.2.1 (Łukasz, 2026-12-29): the
  # AppImage is the only package built. RbBioLab AI still runs on Windows from
  # a source checkout — nothing refuses the platform — but nothing is built,
  # signed or promised for it, and a half-kept package promise is worse than
  # none.
  describe "the packages that are built" do
    it "builds the AppImage and nothing else" do
      workflow = YAML.load_file(File.expand_path("../../.github/workflows/release.yml", __dir__))
      expect(workflow["jobs"].keys).to eq(%w[linux publish])
    end

    it "keeps no Windows packaging script to go stale" do
      expect(Dir.exist?(File.expand_path("../../packaging/windows", __dir__))).to be(false)
    end

    it "says in the release notes that the release is Linux only" do
      notes = read(".github/workflows/release.yml")
      expect(notes).to include("**Linux only.**")
      expect(notes).to include("runs on Windows from a source checkout")
    end
  end
end
