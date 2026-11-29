# Changelog

All notable changes to this project are documented in this file. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project adheres to
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed

- `AI/AdverbSpam` autocorrection no longer breaks a file with a `=begin`/`=end` comment. The whole comment was
  rewritten without its last line break, so `=end` was joined to the next line of code (`=enddef foo`) and Ruby
  no longer parsed the file. Only the adverb chain is removed now, and every line break is kept.
- `AI/AdverbSpam` no longer reports ordinary prose. Two words ending in "ly" in a row (`# Currently only supports
  UTF-8`, `# This is usually really slow`) were reported, and autocorrection deleted them. See "Changed" for the
  new rules.
- `AI/AdverbSpam` no longer counts common verbs and nouns that end in "ly" (such as "apply",
  "reply", "supply" or "family") as adverbs. A comment like `# Only apply this when needed` was
  reported, and autocorrection deleted "Only apply" from it.
- The gem metadata links a changelog that exists (this file), and the file ships with the gem.

### Added

- The extension is a RuboCop plugin: list it under `plugins:` in `.rubocop.yml` on RuboCop 1.72 or newer.
  `require: rubocop-ai` still loads it; RuboCop 1.72 or newer then prints a notice that asks for `plugins:`.
  The gem depends on `lint_roller` for this, as RuboCop 1.72 or newer does itself.
- `AI/AdverbSpam` has two settings: `MinChainLength` (default `3`) and `AllowedWords` (words ending in "ly" that
  never count; the default lists "only", "early", "daily", "weekly", "monthly", "likely" and similar ones). A
  setting that cannot be used (`MinChainLength` must be an Integer from 1 to 1000, `AllowedWords` a list of words)
  stops RuboCop with a configuration error that names it; a setting that is left empty counts as three adverbs
  and as no allowed word.

### Changed

- **`AI/AdverbSpam` autocorrection is unsafe** (`SafeAutoCorrect: false`): it deletes words from comments, so it
  runs with `rubocop -A` only. `rubocop -a` reports the offense and leaves the comment alone.
- **`AI/AdverbSpam` reports a chain of three or more adverbs by default**, not two. Set `MinChainLength: 2` for the
  previous threshold.
- An adverb chain no longer continues across the end of a sentence or clause (`.`, `;`, `:`, `!`, `?`): only blanks
  and commas may separate its adverbs. A part of a hyphenated word ("user-friendly", "semi-randomly") is not an
  adverb.
- `AI/AdverbSpam` reports the adverb chain, not the whole comment, and one offense per chain; the correction removes
  only the chain (with the blanks and commas around it) and keeps closing punctuation.
- `AI/AdverbSpam` does not check comments that a tool reads: magic comments (`# typed:`, `# frozen_string_literal:`,
  `# encoding:`, ...), RuboCop directives, other `tool:word` directives and a shebang.
- Ruby 3.3 or newer is required (Ruby 2.7 to 3.2 have reached their end of life upstream, and the
  development toolchain no longer installs on them).
- RuboCop 1.56 or newer is required: it is the oldest release the suite passes against without a warning
  on Ruby 3.3 (older releases load `base64` from the standard library, which Ruby 3.4 no longer ships as a
  default gem). CI tests it on every change.
- The default configuration is merged into RuboCop's through its public API (`ConfigLoader.load_yaml_configuration`,
  `Config#merge` and `ConfigLoader.default_configuration=`) instead of a private method call and an
  instance-variable write.
- Releases are published only from a tag that matches `RuboCop::AI::VERSION`, and the gem is pushed to RubyGems
  before the GitHub release is created. The GitHub release is created with the gem attached, and always carries
  the file that RubyGems serves.
- The development toolchain and the CI actions are updated to their newest releases (runtime requirements are
  unchanged).

### Removed

- `RuboCop::Cop::AI::AdverbSpam::SPAM_PATTERN` and `RuboCop::Cop::AI::AdverbSpam.correct`: the pattern depends on
  the settings of the cop now, and the correction removes ranges instead of rewriting the comment.

## [0.2.1] - 2026-05-21

No change to the code of the gem (only its version number).

## [0.2.0] - 2026-05-21

### Fixed

- `AI/AdverbSpam` autocorrection keeps the blank before the text that follows the chain (`# securely accurately
  done` became `#done`).
- `AI/AdverbSpam` autocorrection leaves a single `#` when the comment held nothing but the chain (`## securely
  accurately` became `##`).

## [0.1.0] - 2026-04-17

### Added

- The `AI/AdverbSpam` cop, which reports comments with two or more words ending in "ly" in a row and removes them
  when autocorrecting.

[Unreleased]: https://github.com/VitaliiLazebnyi/rubocop-ai/compare/v0.2.1...HEAD
[0.2.1]: https://github.com/VitaliiLazebnyi/rubocop-ai/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/VitaliiLazebnyi/rubocop-ai/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/VitaliiLazebnyi/rubocop-ai/releases/tag/v0.1.0
