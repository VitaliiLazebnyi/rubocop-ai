# Copyright (c) 2026 Vitalii Lazebnyi
# typed: false
# frozen_string_literal: true

RSpec.describe(RuboCop::AI::Plugin) do
  subject(:plugin) { described_class.new }

  let(:rubocop)       { LintRoller::Context.new(engine: :rubocop)                                          }
  let(:specification) { Gem::Specification.load(File.join(RuboCop::AI.project_root, 'rubocop-ai.gemspec')) }

  describe '#about' do
    let(:about) do
      {
        name: 'rubocop-ai',
        version: RuboCop::AI::VERSION,
        homepage: 'https://github.com/VitaliiLazebnyi/rubocop-ai',
        description: 'RuboCop extensions for broken AI-generated comments detection.'
      }
    end

    let(:from_gemspec) { [specification.name, specification.homepage, specification.summary] }

    it 'names the gem, its version, its homepage and what it is for' do
      expect(plugin.about.to_h).to(eq(about))
    end

    it 'describes the gem as its gemspec does' do
      expect(about.values_at(:name, :homepage, :description)).to(eq(from_gemspec))
    end
  end

  describe '#supported?' do
    it 'supports RuboCop' do
      expect(plugin.supported?(rubocop)).to(be(true))
    end
  end

  describe '#rules' do
    let(:rules) do
      {
        type: :path,
        config_format: :rubocop,
        value: File.join(RuboCop::AI.project_root, 'config', 'default.yml'),
        error: nil
      }
    end

    it 'gives RuboCop the path of the configuration that ships with the gem' do
      expect(plugin.rules(rubocop).to_h).to(eq(rules))
    end
  end

  describe 'the gemspec' do
    it 'names the plugin as the one RuboCop loads for `plugins: rubocop-ai`' do
      expect(specification.metadata['default_lint_roller_plugin']).to(eq(described_class.name))
    end
  end
end
