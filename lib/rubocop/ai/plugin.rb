# Copyright (c) 2026 Vitalii Lazebnyi
# typed: strong
# frozen_string_literal: true

require 'lint_roller'
require 'sorbet-runtime'

require_relative '../ai'
require_relative 'version'

module RuboCop
  module AI
    # The plugin that RuboCop 1.72 or newer loads for `plugins: rubocop-ai` (the lint_roller plugin API). The gemspec
    # names this class (+default_lint_roller_plugin+), and RuboCop adds the cops of +config/default.yml+ to its
    # default configuration through {#rules}. Every linter that loads lint_roller plugins runs RuboCop cops, so the
    # plugin supports them all (+supported?+ is inherited).
    class Plugin < LintRoller::Plugin
      extend T::Sig

      # The name, version, homepage and description that RuboCop shows for the plugin.
      ABOUT = LintRoller::About.new(
        name: 'rubocop-ai',
        version: VERSION,
        homepage: 'https://github.com/VitaliiLazebnyi/rubocop-ai',
        description: 'RuboCop extensions for broken AI-generated comments detection.'
      ).freeze
      # The path of +config/default.yml+, which holds the cops and their settings.
      RULES = LintRoller::Rules.new(
        type: :path,
        config_format: :rubocop,
        value: File.join(AI.project_root, 'config', 'default.yml')
      ).freeze
      private_constant :ABOUT, :RULES

      # @return [LintRoller::About] the name, version, homepage and description that RuboCop shows for the plugin
      sig { returns(LintRoller::About) }
      def about
        ABOUT
      end

      # @param _context [LintRoller::Context] the linter that loads the plugin (the rules do not depend on it)
      # @return [LintRoller::Rules] the path of +config/default.yml+, which holds the cops and their settings
      sig { params(_context: LintRoller::Context).returns(LintRoller::Rules) }
      def rules(_context)
        RULES
      end
    end
  end
end
