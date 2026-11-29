# `rubocop-ai`

`rubocop-ai` is a standalone RuboCop extension that identifies and remediates AI-generated spam and stereotyped
code patterns within Ruby codebases.

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'rubocop-ai'
```

And then execute `bundle install`. Ruby 3.3 or newer and RuboCop 1.56 or newer are required.

## Usage

You need to tell RuboCop to load the extension. Configure your `.rubocop.yml`:

```yaml
plugins:
  - rubocop-ai
```

Now you can run `rubocop` and it will automatically apply the loaded cops, including `AI/AdverbSpam`.

RuboCop older than 1.72 has no `plugins:` setting; load the extension with `require:` there:

```yaml
require:
  - rubocop-ai
```

### AI/AdverbSpam

Reports a chain of three or more adverbs (words ending in "ly") in a row in a comment, which malfunctioning AI
documentation generators tend to produce:

```ruby
# bad
# @param name [String] securely accurately dynamically visually intuitively

# good
# @param name [String] the name of the record
```

Only the chain is reported. Ordinary prose is left alone:

- Two adverbs in a row are normal English (`# This is usually really slow`), so a chain needs three
  (`MinChainLength`).
- Only blanks and commas may separate the adverbs of a chain: it ends at the end of a sentence or clause and at the
  end of the line.
- Common verbs and nouns that end in "ly" ("apply", "reply", "supply", "family", ...) are not adverbs, and neither
  are the words of `AllowedWords` ("only", "early", "daily", "weekly", "monthly", "likely", ...): they never count
  towards a chain, so `# Only apply this when needed` and `# Runs daily, weekly, monthly` are fine.
- A part of a hyphenated word ("user-friendly") is not an adverb.
- Comments that a tool reads are not checked: magic comments (`# typed: true`, `# frozen_string_literal: true`,
  `# encoding: utf-8`), RuboCop directives (`# rubocop:...`), other directives written as `tool:word`, and
  a shebang.

Autocorrection removes the chain, with the blanks and commas around it; a comment that held nothing but the chain
becomes a single `#`. It deletes words, which can change what a comment says, so the correction is marked unsafe:
`rubocop -a` only reports the offense, and `rubocop -A` (`--autocorrect-all`) applies it. Review the result.

### Configuration

The cop is enabled by default. Its settings and their defaults:

```yaml
AI/AdverbSpam:
  Enabled: true
  # The number of adverbs in a row that make a chain.
  MinChainLength: 3
  # Words ending in "ly" that never count towards a chain. Setting it replaces the default list.
  AllowedWords:
    - daily
    - early
    - friendly
    - hourly
    - likely
    - monthly
    - nightly
    - only
    - quarterly
    - unlikely
    - weekly
    - yearly
  # The correction deletes words: it runs with `rubocop -A` only.
  SafeAutoCorrect: false
```

`MinChainLength` must be an Integer from 1 to 1000, and `AllowedWords` a list of words (`[]` allows none). Any other
value stops RuboCop with an error that names the setting (`Error: AI/AdverbSpam: MinChainLength must be an Integer
from 1 to 1000, not -1`), instead of switching the cop off without a word. A setting that is left empty
(`MinChainLength:`) counts as not set: a chain is three adverbs, and no word is allowed.

If you use `rubocop-md`, the prose of Markdown files is checked as comments too; exclude them (`Exclude: ["**/*.md"]`)
if that is not what you want.

## Development

The repository develops on the Ruby in `.ruby-version` and enforces a "zero warnings, zero suppressions" standard:
100% line and branch coverage, every mutant killed, `typed: strong` Sorbet signatures, 100% YARD documentation, and
no inline suppression of any tool. [CONTRIBUTING.md](CONTRIBUTING.md) lists every gate and how to run it; the short
version is:

```bash
bundle install
bundle exec rake          # specs, RuboCop, suppression scan, Sorbet, YARD, Reek, Flay, bundler-audit
bundle exec rake mutant   # mutation testing (run it on Ruby 3.3.14, see CONTRIBUTING.md)
```
