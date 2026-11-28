# Copyright (c) 2026 Vitalii Lazebnyi
# typed: false
# frozen_string_literal: true

require 'spec_helper'
require 'yaml'

RSpec.describe(RuboCop::Cop::AI::AdverbSpam, :config, requirements: %w[RC-AI-REQ-001 RC-AI-REQ-003]) do
  it 'registers an offense for the adverb chain of an AI spam comment and removes it' do
    expect_offense(<<~RUBY)
      # @param c_m [String] securely accurately dynamically visually intuitively
                            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def foo; end
    RUBY

    expect_correction(<<~RUBY)
      # @param c_m [String]
      def foo; end
    RUBY
  end

  it 'does not register an offense for normal, single adverbs' do
    expect_no_offenses(<<~RUBY)
      # Calculates the thing successfully
      def bar; end
    RUBY
  end

  it 'reports a chain of exactly three adverbs' do
    expect_offense(<<~RUBY)
      # works securely accurately dynamically
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def three; end
    RUBY

    expect_correction(<<~RUBY)
      # works
      def three; end
    RUBY
  end

  it 'does not report two adverbs in a row, which ordinary prose contains', bug: 'BUG-RB-007' do
    expect_no_offenses(<<~RUBY)
      # This is usually really slow
      # Currently only supports UTF-8 input
      # This is really only needed on Windows
      # Previously, only admins could do this
      # TODO: probably only relevant for v2
      def prose; end
    RUBY
  end

  it 'never counts the allowed words of the default configuration', bug: 'BUG-RB-007' do
    expect_no_offenses(<<~RUBY)
      # Retries daily, weekly, monthly or yearly
      # Usually only really needed hourly, nightly, quarterly
      # Probably likely, unlikely, early friendly
      def allowed; end
    RUBY
  end

  it 'does not join adverbs across the end of a sentence', bug: 'BUG-RB-007' do
    expect_no_offenses(<<~RUBY)
      # It applies quickly. Usually really fast
      # Runs securely accurately; dynamically chosen
      def sentences; end
    RUBY
  end

  it 'does not count a part of a hyphenated word as an adverb', bug: 'BUG-RB-007' do
    expect_no_offenses(<<~RUBY)
      # semi-randomly securely accurately
      # securely accurately dynamically-typed
      # securely accurately really_fast
      def hyphenated; end
    RUBY
  end

  it 'reduces to just a hash if all words are removed' do
    expect_offense(<<~RUBY)
      # securely accurately dynamically
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def blank; end
    RUBY

    expect_correction(<<~RUBY)
      #
      def blank; end
    RUBY
  end

  it 'reduces to just a hash if only closing punctuation follows the chain' do
    expect_offense(<<~RUBY)
      # securely accurately dynamically.
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def punctuated; end
    RUBY

    expect_correction(<<~RUBY)
      #
      def punctuated; end
    RUBY
  end

  it 'preserves leading layout spacing correctly before surrounding text', bug: 'BUG-RB-002' do
    expect_offense(<<~RUBY)
      # securely accurately dynamically done
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def layout_space; end
    RUBY

    expect_correction(<<~RUBY)
      # done
      def layout_space; end
    RUBY
  end

  it 'preserves layout space for parameter docs with trailing text', bug: 'BUG-RB-002' do
    expect_offense(<<~RUBY)
      # @param x [String] securely accurately dynamically done
                          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def param_space; end
    RUBY

    expect_correction(<<~RUBY)
      # @param x [String] done
      def param_space; end
    RUBY
  end

  it 'removes the commas and blanks around a chain, and keeps the punctuation that closes the sentence' do
    expect_offense(<<~RUBY)
      # Return, securely, accurately,dynamically, the value
                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      # Return the value, securely accurately dynamically.
                          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      # Returns the value securely accurately dynamically , \t
                          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      # Really securely accurately. Then it returns
        ^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def separators; end
    RUBY

    expect_correction(<<~RUBY)
      # Return, the value
      # Return the value.
      # Returns the value
      # . Then it returns
      def separators; end
    RUBY
  end

  it 'defaults multiple hashes to a single hash when all text is stripped', bug: 'BUG-RB-003' do
    expect_offense(<<~RUBY)
      ### securely accurately dynamically
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def double_hash; end
    RUBY

    expect_correction(<<~RUBY)
      #
      def double_hash; end
    RUBY
  end

  it 'does not count verbs and nouns ending in "ly" as adverbs', bug: 'BUG-RB-004' do
    expect_no_offenses(<<~RUBY)
      # Only apply this when needed
      # Reply quickly
      # The family assembly
      # Securely accurately apply, reply, supply
      def not_spam; end
    RUBY
  end

  it 'still flags an adverb chain next to a word ending in "ly" that is not an adverb', bug: 'BUG-RB-004' do
    expect_offense(<<~RUBY)
      # apply securely accurately dynamically
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def apply; end
    RUBY

    expect_correction(<<~RUBY)
      # apply
      def apply; end
    RUBY
  end

  it 'only exempts whole words, not adverbs that start or end with an exempt word' do
    expect_offense(<<~RUBY)
      # bullyingly onlyly unfriendly
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def bullying; end
    RUBY

    expect_correction(<<~RUBY)
      #
      def bullying; end
    RUBY
  end

  it 'reports every adverb chain of a comment on its own and keeps the text between them' do
    expect_offense(<<~RUBY)
      # Returns securely accurately safely the values dynamically visually intuitively
                                                      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
                ^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def value; end
    RUBY

    expect_correction(<<~RUBY)
      # Returns the values
      def value; end
    RUBY
  end

  it 'matches adverbs regardless of their case' do
    expect_offense(<<~RUBY)
      x = 1 # SECURELY Accurately dYNAMICALLy
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
    RUBY

    expect_correction(<<~RUBY)
      x = 1 #
    RUBY
  end

  it 'exempts words regardless of their case' do
    expect_no_offenses(<<~RUBY)
      # Securely accurately ONLY, Apply
      def exempt_case; end
    RUBY
  end

  it 'does not join adverbs across lines of a comment block' do
    expect_no_offenses(<<~RUBY)
      # Runs securely accurately
      # dynamically formatted
      def block; end
    RUBY
  end

  it 'checks every comment of the file independently' do
    expect_offense(<<~RUBY)
      # Fine comment
      # securely accurately dynamically
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      # Another fine comment
      def several; end
    RUBY

    expect_correction(<<~RUBY)
      # Fine comment
      #
      # Another fine comment
      def several; end
    RUBY
  end

  context 'with a comment that holds thousands of chains', bug: 'BUG-RB-009' do
    let(:source) { "# #{Array.new(10_000, 'note quickly slowly badly here').join(' ')}\n" }

    it 'reports every chain' do
      expect(inspect_source(source).size).to(eq(10_000))
    end
  end

  it 'removes the blanks and commas before a chain that ends its line, however many there are' do
    expect_offense(<<~RUBY)
      # Returns the values , \t, securely accurately dynamically
                                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
      def trailing; end
    RUBY

    expect_correction(<<~RUBY)
      # Returns the values
      def trailing; end
    RUBY
  end

  context 'with the option of RuboCop to ignore the comments that disable cops' do
    let(:cop_options) { { ignore_disable_comments: true } }

    it 'reports a chain where the cop is disabled, as every cop does' do
      switches = %w[disable enable]

      expect_offense(<<~RUBY)
        # rubocop:#{switches.first} AI/AdverbSpam
        # securely accurately dynamically
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        # rubocop:#{switches.last} AI/AdverbSpam
      RUBY
    end
  end

  context 'with a comment that a tool reads', bug: 'BUG-RB-010' do
    it 'does not check a magic comment' do
      expect_no_offenses(<<~RUBY)
        # typed: strictly really totally
        # frozen_string_literal: truly really totally
        # -*- coding: utf-8 -*- quickly slowly badly
        # vim: set fileencoding=utf-8 : quickly slowly badly
        # Encoding : utf-8 quickly slowly badly
        def magic; end
      RUBY
    end

    it 'does not check a shebang or a directive' do
      action = 'disable'

      expect_no_offenses(<<~RUBY)
        #!/usr/bin/env ruby quickly slowly badly
        # rubocop:#{action} Style/Foo, quickly, slowly, badly
        x = 1 #  RuboCop : todo Style/Foo, quickly, slowly, badly
        # steep:ignore quickly slowly badly
        # :nodoc:quickly slowly badly
        def directive; end
      RUBY
    end

    it 'checks a comment that only mentions a directive, or that has a label' do
      expect_offense(<<~RUBY)
        # see steep:ignore, quickly slowly badly
                            ^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        # note: quickly slowly badly
                ^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        # 2:quickly slowly badly
            ^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        # a:1 quickly slowly badly
              ^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        def mention; end
      RUBY

      expect_correction(<<~RUBY)
        # see steep:ignore
        # note:
        # 2:
        # a:1
        def mention; end
      RUBY
    end
  end

  context 'with a =begin/=end comment', bug: 'BUG-RB-006' do
    it 'removes the chain and keeps every line break, so the code after the comment still parses' do
      expect_offense(<<~RUBY)
        =begin
        This is securely accurately dynamically a note
                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        =end
        def foo; end
      RUBY

      expect_correction(<<~RUBY)
        =begin
        This is a note
        =end
        def foo; end
      RUBY
    end

    it 'empties a line that held nothing but the chain, and keeps the comment markers' do
      expect_offense(<<~RUBY)
        =begin  securely accurately dynamically
                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        securely accurately dynamically
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        A note, securely accurately dynamically.
                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        =end
        def foo; end
      RUBY

      expect_correction(<<~RUBY)
        =begin

        A note.
        =end
        def foo; end
      RUBY
    end

    it 'does not join adverbs across its lines' do
      expect_no_offenses(<<~RUBY)
        =begin
        Runs securely accurately
        dynamically formatted
        =end
      RUBY
    end
  end

  context 'with MinChainLength: 2' do
    let(:cop_config) { YAML.safe_load('MinChainLength: 2') }

    it 'reports two adverbs in a row' do
      expect_offense(<<~RUBY)
        # This is usually really slow
                  ^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        def two; end
      RUBY

      expect_correction(<<~RUBY)
        # This is slow
        def two; end
      RUBY
    end

    it 'does not report a single adverb' do
      expect_no_offenses(<<~RUBY)
        # This is usually slow
        def one; end
      RUBY
    end
  end

  context 'with MinChainLength: 4' do
    let(:cop_config) { YAML.safe_load('MinChainLength: 4') }

    it 'does not report three adverbs in a row' do
      expect_no_offenses(<<~RUBY)
        # securely accurately dynamically
        def three; end
      RUBY
    end
  end

  context 'with MinChainLength: 1' do
    let(:cop_config) { YAML.safe_load('MinChainLength: 1') }

    it 'reports every adverb' do
      expect_offense(<<~RUBY)
        # This is usually slow
                  ^^^^^^^ Avoid AI-generated spam [...]
        def one; end
      RUBY

      expect_correction(<<~RUBY)
        # This is slow
        def one; end
      RUBY
    end
  end

  context 'with the largest MinChainLength' do
    let(:cop_config) { YAML.safe_load("MinChainLength: #{described_class::MAX_CHAIN_LENGTH}") }
    let(:chain)      { Array.new(described_class::MAX_CHAIN_LENGTH, 'really').join(' ')       }

    it 'reports a chain of that many adverbs' do
      expect(inspect_source("# #{chain}\n").map(&:column_length)).to(eq([chain.length]))
    end

    it 'does not report a chain that is one adverb shorter' do
      expect(inspect_source("# #{chain.delete_prefix('really ')}\n")).to(be_empty)
    end
  end

  # A setting that cannot be used stops RuboCop: it must neither switch the cop off without a word nor crash it.
  [
    [
      'MinChainLength must be an Integer from 1 to 1000',
      [
        'MinChainLength: 0',
        'MinChainLength: -1',
        'MinChainLength: 2.5',
        'MinChainLength: "3"',
        'MinChainLength: true',
        'MinChainLength: [3]',
        'MinChainLength:',
        'MinChainLength: 1001',
        'MinChainLength: 1000000'
      ]
    ],
    [
      'AllowedWords must be a list of words (an empty list allows none)',
      ['AllowedWords: only', 'AllowedWords:', 'AllowedWords: [only, 1]', 'AllowedWords: {only: true}']
    ]
  ].each do |rule, settings|
    settings.each do |setting|
      context "with #{setting}", bug: 'BUG-RB-008' do
        let(:cop_config) { YAML.safe_load(setting) }
        let(:message)    { "AI/AdverbSpam: #{rule}, not #{cop_config.values.first.inspect}" }

        it 'fails with a configuration error that names the setting and its value' do
          inspection = -> { inspect_source("# quickly slowly badly\n") }

          expect(&inspection).to(raise_error(RuboCop::ValidationError, message))
        end
      end
    end
  end

  # RuboCop leaves out a setting whose value is null, and creates cops without any configuration to document them.
  context 'with a configuration that lacks the settings of the cop', bug: 'BUG-RB-008' do
    let(:config) { RuboCop::Config.new(described_class.cop_name => {}) }

    it 'reports a chain of three adverbs, whatever they are' do
      expect_offense(<<~RUBY)
        # daily weekly only
          ^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        def unset; end
      RUBY
    end

    it 'does not report two adverbs in a row' do
      expect_no_offenses(<<~RUBY)
        # This is usually really slow
        def unset; end
      RUBY
    end
  end

  it 'can be created without a configuration, as RuboCop does to document its cops' do
    expect(described_class.new.cop_name).to(eq('AI/AdverbSpam'))
  end

  context 'with AllowedWords' do
    let(:cop_config) { YAML.safe_load('AllowedWords: [securely, a.ly]') }

    it 'never counts the configured words, and counts the words of the default configuration' do
      expect_offense(<<~RUBY)
        # accurately securely dynamically visually
        # daily weekly monthly
          ^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        def configured; end
      RUBY

      expect_correction(<<~RUBY)
        # accurately securely dynamically visually
        #
        def configured; end
      RUBY
    end

    it 'takes the configured words literally' do
      expect_offense(<<~RUBY)
        # abely accurately dynamically
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        def literal; end
      RUBY

      expect_correction(<<~RUBY)
        #
        def literal; end
      RUBY
    end
  end

  context 'with an empty list of AllowedWords' do
    let(:cop_config) { YAML.safe_load('AllowedWords: []') }

    it 'still never counts the verbs and nouns ending in "ly"' do
      expect_no_offenses(<<~RUBY)
        # securely accurately apply dynamically
        def none; end
      RUBY
    end

    it 'counts every other word ending in "ly"' do
      expect_offense(<<~RUBY)
        # daily weekly only
          ^^^^^^^^^^^^^^^^^ Avoid AI-generated spam [...]
        def every; end
      RUBY

      expect_correction(<<~RUBY)
        #
        def every; end
      RUBY
    end
  end
end
