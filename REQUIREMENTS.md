# Requirements specification

This document strictly captures the active architectural and feature requirements for the `rubocop-ai` project.

## Core directives

- **RC-AI-REQ-001**: The extension must provide the `AI/AdverbSpam` cop which flags repetitive adverb comments (e.g.
  `securely accurately dynamically`): a chain of `MinChainLength` (default 3) or more adverbs in a row. It must not
  flag ordinary prose: two adverbs in a row, words that end in "ly" but are not adverbs, the configured
  `AllowedWords`, adverbs of different sentences, and parts of hyphenated words do not make a chain. It must not
  check comments that tools read (magic comments, directives, a shebang), and a setting it cannot use must stop
  RuboCop with an error instead of switching the cop off.
- **RC-AI-REQ-002**: The extension must operate as a standalone RuboCop plugin: `plugins: rubocop-ai` on RuboCop
  1.72 or newer, and `require: rubocop-ai` on older releases.
- **RC-AI-REQ-003**: The extension should offer auto-correction functionality for the `AI/AdverbSpam` rule, stripping
  out matched adverb chains while attempting to preserve surrounding contexts/meaning where safely achievable. If all
  text is stripped from a comment, the comment should default to a single `#`. The correction must change nothing
  but the chain (a corrected file parses exactly as before, whatever the kind of comment), and, since it deletes
  words, it must be marked unsafe (`SafeAutoCorrect: false`), so that only `rubocop -A` applies it.
- **RC-AI-REQ-004**: The project must exhibit absolute type-safety (Sorbet), 100% test coverage, and fully
  comprehensive documentation (YARD).
- **RC-AI-REQ-005**: All execution pathways should be profiled for performance, rejecting inefficient repetitive regex
  compilations.
