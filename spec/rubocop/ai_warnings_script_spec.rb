# Copyright (c) 2026 Vitalii Lazebnyi
# typed: false
# frozen_string_literal: true

require 'open3'
require 'tempfile'

# script/warnings.sh decides whether a check passes (script/check) and whether a CI run does (the warning gates).
RSpec.describe(RuboCop::AI) do
  let(:script)   { File.join(described_class.project_root, 'script', 'warnings.sh')                                 }
  let(:log)      { "a clean line\nlib/foo.rb:3: warning: unused variable\n/gems/known-1.0/a.rb:1: warning: known\n" }
  let(:comments) { "# Only comments.\n\n"                                                                           }
  let(:entry)    { "/gems/known-1\\.0/a\\.rb:1: warning: known$\n"                                                  }

  # The output and the exit status of the script for a log, with a list of exempt warnings.
  let(:warnings) do
    lambda do |list, log|
      Tempfile.create('upstream_warnings') do |file|
        file.write(list)
        file.flush
        output, status = Open3.capture2e({ 'UPSTREAM_WARNINGS' => file.path }, script, stdin_data: log)
        [output, status.exitstatus]
      end
    end
  end

  it 'fails on a log with warnings, and prints every warning the list does not exempt with its line number' do
    expect(warnings.call(comments + entry, log)).to(eq(["2:lib/foo.rb:3: warning: unused variable\n", 1]))
  end

  it 'exempts nothing when the list has no entry left', bug: 'BUG-CI-004' do
    printed = "2:lib/foo.rb:3: warning: unused variable\n3:/gems/known-1.0/a.rb:1: warning: known\n"

    expect(warnings.call(comments, log)).to(eq([printed, 1]))
  end

  it 'passes on a log without a warning when the list has no entry left', bug: 'BUG-CI-004' do
    expect(warnings.call(comments, log.lines.first)).to(eq(['', 0]))
  end
end
