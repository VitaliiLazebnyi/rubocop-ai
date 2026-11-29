# Copyright (c) 2026 Vitalii Lazebnyi
# typed: false
# frozen_string_literal: true

require 'open3'
require 'rbconfig'
require 'tmpdir'

# A setting of the cop that cannot be used, as a user gets it: a real `rubocop` process that loads the gem and a
# configuration file with that setting. RuboCop exits with 2 for an error, and with 1 for offenses.
RSpec.describe(RuboCop::AI, bug: 'BUG-RB-008') do
  let(:rubocop) do
    executable = Gem.bin_path('rubocop', 'rubocop')
    [RbConfig.ruby, '-w', executable, '--cache', 'false', '--disable-pending-cops', '--only', 'AI']
  end
  # The standard error and the exit status of RuboCop for a file with an adverb chain.
  let(:verdict) do
    Dir.mktmpdir do |directory|
      File.write("#{directory}/sample.rb", "# Returns the value securely accurately dynamically\n")
      File.write("#{directory}/.rubocop.yml", "plugins: rubocop-ai\nAI/AdverbSpam:\n  #{setting}\n")
      _, stderr, status = Open3.capture3(*rubocop, chdir: directory)
      [stderr, status.exitstatus]
    end
  end

  [
    ['MinChainLength: -1', 'MinChainLength must be an Integer from 1 to 1000, not -1'],
    ['AllowedWords: [1, 2]', 'AllowedWords must be a list of words (an empty list allows none), not [1, 2]']
  ].each do |invalid, rule|
    context "with #{invalid}" do
      let(:setting) { invalid }

      it 'stops with a configuration error instead of reporting nothing or crashing on every file' do
        expect(verdict).to(eq(["Error: AI/AdverbSpam: #{rule}\n", 2]))
      end
    end
  end

  context 'with valid settings' do
    let(:setting) { "MinChainLength: 2\n  AllowedWords: []" }

    it 'inspects the file and reports the chain' do
      expect(verdict).to(eq(['', 1]))
    end
  end
end
