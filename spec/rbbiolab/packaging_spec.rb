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
    expect(smoke).to include('env -i PATH="$work/bin"')
  end
end
