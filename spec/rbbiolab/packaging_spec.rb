# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

# v1.0.1's AppImage ran `exec ruby` and died on every host without one:
# "AppRun: exec: ruby: not found". The packaging scripts cannot be run from a
# spec — packaging/smoke.sh does that — but the promise they now make can be
# read back out of them, which is what keeps the bug from returning.
RSpec.describe "what the packages carry" do
  def read(relative)
    File.read(File.expand_path("../../#{relative}", __dir__), encoding: "UTF-8")
  end

  let(:appimage) { read("packaging/appimage/build.sh") }
  let(:windows) { read("packaging/windows/build.ps1") }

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
    expect(windows).to include('"$stage\\bin\\rbbiolab"')
  end

  it "leaves the graphics stack to the host" do
    %w[libGL libEGL libvulkan libX11 libwayland libc].each do |library|
      expect(appimage).to include(library)
    end
    expect(appimage).to include("host_libraries")
  end

  it "pins the interpreter the Windows package carries" do
    expect(windows).to match(/RubyDigest = "[0-9a-f]{64}"/)
    expect(windows).to include("does not match the pinned digest")
  end

  it "builds a Windows installer rather than expecting one to be unpacked" do
    expect(windows).to include("installer.iss")
    installer = read("packaging/windows/installer.iss")
    expect(installer).to include("PrivilegesRequired=lowest")
    expect(installer).to include("RESEARCH USE ONLY")
  end

  it "calls every external program it needs by a path, not by a command object" do
    # `& $command.FullName` is $null for what Get-Command returns, and
    # PowerShell then reports only "an object that was not valid" — the failure
    # that stopped release run #5.
    code = windows.lines.reject { |line| line.strip.start_with?("#") }.join
    expect(code).not_to match(/&\s+\$\w+\.FullName/)
    expect(windows.scan(/Get-Command \S+/).length).to be >= 2
    expect(windows).to include("-CommandType Application")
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
    expect(windows).to include('%HERE%ruby\\lib\\ruby\\$apiVersion')
  end

  it "hides the build machine's interpreter while it tests the image" do
    smoke = read("packaging/smoke.sh")
    expect(smoke).to include("unshare -m")
    expect(smoke).to include("Hiding the build machine's interpreter")
    expect(smoke).to include("this run does not prove the image carries its own standard library")
  end
  # 1.2.0's Windows package started its interpreter, found cairo.so, and died
  # with "the specified procedure could not be found": the GTK libraries came
  # from MSYS2 and what they load came from RubyInstaller, because ldd had
  # resolved the shared names to the build machine's own Ruby. Either set
  # works; the mixture does not.
  describe "the Windows library closure" do
    it "stages a dependency MSYS2 holds, wherever ldd resolved it" do
      expect(windows).to include("if (-not (Test-Path (Join-Path \"$ucrt\\bin\" $name))) { continue }")
      expect(windows).not_to match(%r{notmatch '/ucrt64/bin/'})
    end

    it "checks every staged library against the one the gems were built against" do
      expect(windows).to include("Checking the staged library closure")
      expect(windows).to match(/is not the library the gems were built against/)
      expect(windows).to match(/throw "the staged libraries are a mixture/)
    end
  end
end
