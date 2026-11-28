# Copyright (c) 2026 Vitalii Lazebnyi
# typed: false
# frozen_string_literal: true

require 'yaml'

RSpec.describe(RuboCop::AI) do
  describe '.project_root' do
    it 'is the absolute directory that holds the gemspec and the configuration of the gem' do
      root = described_class.project_root

      contents = %w[rubocop-ai.gemspec config/default.yml].map { |file| File.file?(File.join(root, file)) }

      expect([root, *contents]).to(eq([File.expand_path('../..', __dir__), true, true]))
    end
  end

  describe 'VERSION' do
    it 'is a semantic version' do
      expect(described_class::VERSION).to(match(/\A\d+\.\d+\.\d+\z/))
    end
  end

  describe 'the release workflow', bug: 'BUG-RB-001' do
    let(:workflow) do
      YAML.safe_load_file(File.join(described_class.project_root, '.github', 'workflows', 'release.yml'))
    end
    let(:validate_step) do
      steps = workflow.dig('jobs', 'build_and_release', 'steps')
      steps.find { |step| step['name'] == 'Validate tag against version.rb' }
    end

    it 'refuses to publish a tag that differs from the committed version' do
      expect(validate_step['run']).to(include('RuboCop::AI::VERSION', '[[ "${VERSION}" == "${FILE_VERSION}" ]] ||'))
    end
  end

  describe 'the publishing steps of the release workflow', bug: 'BUG-CI-005' do
    let(:steps) do
      workflow = YAML.safe_load_file(File.join(described_class.project_root, '.github', 'workflows', 'release.yml'))
      workflow.dig('jobs', 'build_and_release', 'steps').map { |step| step.fetch('run', '') }
    end

    it 'pushes the gem to RubyGems before it creates the GitHub release' do
      expect(steps.join("\n").scan(/gem push|gh release create/)).to(eq(['gem push', 'gh release create']))
    end

    it 'can be run again: a published version is not pushed twice, and an existing release is kept' do
      guarded = steps.grep(/gem push|gh release create/).map { |run| run[/^.*\|\| (gem push|gh release create)/, 1] }

      expect(guarded).to(eq(['gem push', 'gh release create']))
    end
  end

  describe 'the gemspec', bug: 'BUG-RB-005' do
    let(:specification) { Gem::Specification.load(File.join(described_class.project_root, 'rubocop-ai.gemspec')) }

    let(:changelog) do
      specification.metadata.fetch('changelog_uri').delete_prefix("#{specification.homepage}/blob/main/")
    end

    it 'links a changelog that exists in the repository' do
      expect(File.file?(File.join(described_class.project_root, changelog))).to(be(true))
    end

    it 'ships the changelog it links' do
      expect(specification.files).to(include(changelog))
    end

    it 'ships the configuration that RuboCop loads' do
      expect(specification.files).to(include('config/default.yml', 'lib/rubocop-ai.rb'))
    end
  end
end
