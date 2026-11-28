# Copyright (c) 2026 Vitalii Lazebnyi
# typed: false
# frozen_string_literal: true

require 'open3'
require 'prism'
require 'rbconfig'
require 'tmpdir'

# The corrections of the gem as a user gets them: a real `rubocop` process that loads the gem with its shipped
# configuration (and no other configuration file), and rewrites a file on disk.
RSpec.describe(RuboCop::AI) do
  let(:rubocop) do
    [
      RbConfig.ruby,
      '-w',
      Gem.bin_path('rubocop', 'rubocop'),
      '--cache',
      'false',
      '--force-default-config',
      '--disable-pending-cops',
      '--require',
      'rubocop-ai',
      '--only',
      'AI'
    ]
  end
  let(:sample) { "# Returns the value securely accurately dynamically\n" }
  # The standard error and the exit status of RuboCop, then the inspected file as RuboCop left it.
  let(:run) do
    Dir.mktmpdir do |directory|
      path = File.join(directory, 'sample.rb')
      File.write(path, sample)
      _, stderr, status = Open3.capture3(*rubocop, option, path)
      [stderr, status.exitstatus, File.read(path)]
    end
  end

  context 'with safe autocorrection (rubocop -a)', bug: 'BUG-RB-007' do
    let(:option) { '-a' }

    it 'reports the offense and leaves the file as it is: deleting words is not a safe correction' do
      expect(run).to(eq(['', 1, sample]))
    end
  end

  context 'with unsafe autocorrection (rubocop -A)' do
    let(:option) { '-A' }

    it 'removes the adverb chain' do
      expect(run).to(eq(['', 0, "# Returns the value\n"]))
    end

    context 'when the chain is in a =begin/=end comment', bug: 'BUG-RB-006' do
      let(:sample) { "=begin\nThis is securely accurately dynamically a note\n=end\ndef foo; end\n" }

      it 'keeps the line break after =end' do
        expect(run).to(eq(['', 0, "=begin\nThis is a note\n=end\ndef foo; end\n"]))
      end

      it 'leaves a file that Ruby still parses' do
        expect(Prism.parse(run.last).success?).to(be(true))
      end
    end
  end
end
