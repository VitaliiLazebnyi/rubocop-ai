# Copyright (c) 2026 Vitalii Lazebnyi
# typed: false
# frozen_string_literal: true

require 'open3'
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

  # The scripts of the publishing steps run for real (spec/fixtures/run_release_step.sh), with `curl`, `gem` and `gh`
  # replaced by a command that records how it was called and fails when it is told to.
  describe 'the publishing steps of the release workflow', bug: 'BUG-CI-005' do
    let(:scripts) do
      workflow = YAML.safe_load_file("#{described_class.project_root}/.github/workflows/release.yml")
      runs = workflow.dig('jobs', 'build_and_release', 'steps').filter_map { |step| step['run'] }
      { publish: runs.grep(/gem push/).first, release: runs.grep(/gh release create/).first }
    end
    # What a step leaves behind when the calls that +failing+ matches fail: the commands it called, the gem it
    # worked with ("built" by the job, or "published", which is what the recorded `curl` downloads), and its status.
    let(:run_step) do
      lambda do |name, failing|
        runner = "#{described_class.project_root}/spec/fixtures/run_release_step.sh"
        Open3.capture2(runner, failing, scripts.fetch(name)).first
      end
    end
    let(:download) do
      'curl --fail --silent --location --output published.gem https://rubygems.org/downloads/rubocop-ai-1.2.3.gem'
    end

    it 'pushes the gem to RubyGems before it creates the GitHub release' do
      expect(scripts.values.join("\n").scan(/gem push|gh release create/)).to(eq(['gem push', 'gh release create']))
    end

    it 'pushes the gem that was built when RubyGems does not have the version' do
      left = "#{download}\ngem push rubocop-ai-1.2.3.gem\ngem: built\nstatus: 0\n"

      expect(run_step.call(:publish, 'curl')).to(eq(left))
    end

    it 'fails when RubyGems refuses the gem' do
      expect(run_step.call(:publish, 'curl|gem push')).to(end_with("gem: built\nstatus: 1\n"))
    end

    it 'pushes nothing when RubyGems has the version, and goes on with the gem that RubyGems serves' do
      expect(run_step.call(:publish, 'nothing')).to(eq("#{download}\ngem: published\nstatus: 0\n"))
    end

    it 'creates the GitHub release with the gem attached when there is none' do
      create = 'gh release create v1.2.3 rubocop-ai-1.2.3.gem --generate-notes --title v1.2.3'

      expect(run_step.call(:release, 'gh release view')).to(end_with("#{create}\ngem: built\nstatus: 0\n"))
    end

    it 'attaches the gem to a GitHub release that an earlier attempt created, and creates no second one' do
      upload = "gh release upload v1.2.3 rubocop-ai-1.2.3.gem --clobber\n"

      expect(run_step.call(:release, 'nothing').lines[1]).to(eq(upload))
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
