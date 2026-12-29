# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

# Every file this project loads of its own must be where the loading file says
# it is.
#
# A require_relative that names nothing raises only when the line that holds it
# runs. `rbbiolab gui` was the one command no test ran — the window is built
# through Gui::MainWindow everywhere else — so a wrong path in the launcher
# shipped in 1.3.0 and reached a user as "GTK4 bindings are not installed".
# Reading the paths is cheap, and it covers the lines no suite reaches.
RSpec.describe "the project's own requires" do
  root = File.expand_path("../..", __dir__)
  files = Dir[File.join(root, "{lib,bin,spec,features}/**/*.rb")] +
          Dir[File.join(root, "bin/*")].reject { |path| File.extname(path) == ".rb" }

  it "names a file that exists, for every require_relative" do
    missing = files.flat_map do |file|
      next [] unless File.file?(file)

      File.readlines(file, encoding: "UTF-8").filter_map do |line|
        target = line[/^\s*require_relative\s+["']([^"']+)["']/, 1]
        next if target.nil?

        path = File.expand_path(target, File.dirname(file))
        "#{file.delete_prefix("#{root}/")}: #{target}" unless File.exist?("#{path}.rb")
      end
    end
    expect(missing).to be_empty
  end

  it "names a file of this project, for every require of an rbbiolab path" do
    lib = File.join(root, "lib")
    missing = files.flat_map do |file|
      next [] unless File.file?(file)

      File.readlines(file, encoding: "UTF-8").filter_map do |line|
        target = line[/^\s*require\s+["'](rbbiolab[^"']*)["']/, 1]
        next if target.nil?

        "#{file.delete_prefix("#{root}/")}: #{target}" unless File.exist?(File.join(lib,
                                                                                    "#{target}.rb"))
      end
    end
    expect(missing).to be_empty
  end
end
