# Bug definitions and anomalies

This document logs active or notable defects mapped explicitly to their requirement violations. Do NOT bloat
standard specifications or changelogs with this content. Remediation requires writing a failing deterministic test
beforehand; the regression spec of each defect carries its identifier as `bug:` metadata.

## Active defects

None.

## Resolved defects

- **BUG-CI-007**: The `Outdated dependencies` check compared the repository with the newest upstream releases of the
  moment on every pull request, so a release published upstream failed changes that had nothing to do with it, a
  week before Dependabot (cooldown: 7 days) would propose the update. Moving the check to a scheduled workflow
  instead left pull requests without a check that the ruleset of `main` requires.
  - **Violation**: A required check gives the same verdict for the same commit; dependencies are current.
  - **Resolution**: The check runs on pull requests again and honors the Dependabot cooldown
    (`script/outdated.rb` reads it from `.github/dependabot.yml`): a newer release counts once it has been public
    for that long. The weekly run has no cooldown (`UPSTREAM_STRICT`). The paths were exercised by hand against
    the live indexes (an old pin fails, the same pin with a longer cooldown is reported as `COOLDOWN` and passes,
    the strict run fails for it).

- **BUG-CI-006**: The `OpenSSF Scorecard of dependencies` check changed its verdict without a commit. The Scorecard
  API answered "not found" or a score for the same repository (`janlelis/unicode-display_width`: 5.7 to a CI run,
  "not found" to every other request of that day), and an allowance reviewed without a score failed as stale the
  moment the API returned a passing score.
  - **Violation**: A required check gives the same verdict for the same commit.
  - **Resolution**: `script/scorecard.rb` tells "no result" from "a score below the threshold": an allowance stands
    while there is no result, "no result" without an allowance is asked again before it fails, failed requests are
    repeated, and an allowance that is not needed now is reported and fails only the weekly strict run. The
    allowlist records the score of a dependency for which the API does not always answer. The paths were
    exercised by hand against the live API (unlisted unscored gem: `NOT SCORED`; allowance reviewed without a
    score for a gem that scores low: `BELOW 3.0`; needless allowance: reported, `STALE ALLOWANCE` in the strict
    run).

- **BUG-RB-010**: `AI/AdverbSpam` checked comments that tools read, and its correction rewrote them
  (a RuboCop directive that named `Style/Foo, quickly, slowly, badly` lost its last three names).
  - **Violation**: RC-AI-REQ-003 (the correction changes nothing but prose).
  - **Resolution**: Magic comments, RuboCop directives, other `tool:word` directives and a shebang are not
    checked. Regression specs: `spec/rubocop/cop/ai/adverb_spam_spec.rb` (`bug: 'BUG-RB-010'`).

- **BUG-RB-009**: A comment with about 3,000 adverb chains (a large `=begin` block of generated text) ended the
  whole RuboCop run with `SystemStackError`: the chains of a comment were collected recursively, one call per
  chain. The pattern that trimmed the separators after a chain (`/[ \t,]+\z/`) could also be tried from every
  position of a long run of blanks (CodeQL `rb/polynomial-redos`).
  - **Violation**: RC-AI-REQ-005 (no inefficient execution path), and a cop must not abort the run.
  - **Resolution**: The chains are collected in one scan, the chain pattern itself captures the adverbs without
    the separators that follow them, and the separators before a chain are trimmed by a pattern anchored at the
    start of the reversed text. Regression spec: `spec/rubocop/cop/ai/adverb_spam_spec.rb` (`bug: 'BUG-RB-009'`).

- **BUG-RB-008**: A `MinChainLength` that is not a positive Integer (`-1`, `2.5`, `"abc"`, `true`) made the chain
  pattern unmatchable, so the cop reported nothing and RuboCop exited 0; `null` and `1000000` raised `KeyError` and
  `RegexpError` for every file, as did an `AllowedWords` that is not a list of words (`TypeError`).
  - **Violation**: RC-AI-REQ-001 (the cop flags adverb chains; a typo in its settings must not switch it off).
  - **Resolution**: The settings are validated when the cop is created: `MinChainLength` must be an Integer from 1
    to 1000 and `AllowedWords` a list of words, and anything else stops RuboCop with an error that names the
    setting and its value. A setting that the configuration lacks (RuboCop leaves out `null`) counts as three
    adverbs and as no allowed word. Regression specs: `spec/rubocop/cop/ai/adverb_spam_spec.rb` and
    `spec/rubocop/ai_invalid_configuration_spec.rb` (`bug: 'BUG-RB-008'`).

- **BUG-CI-005**: The release workflow created the GitHub release before it pushed the gem. A failed push left a
  public release without a gem on RubyGems, and the job could not be run again (`gh release create` fails on an
  existing release).
  - **Violation**: CI/CD release workflow standard (a release announces a gem that exists; a failed job can be run
    again).
  - **Resolution**: The gem is pushed first, and a version RubyGems already has is not pushed again: the job goes
    on with the file that RubyGems serves, so the GitHub release never carries a rebuilt gem. A new release is
    created with the gem attached, and an existing one only gets the gem attached again. Regression specs, which
    run the scripts of both steps: `spec/rubocop/ai_spec.rb` (`bug: 'BUG-CI-005'`).

- **BUG-CI-004**: `script/warnings.sh` failed, without a message, once `script/upstream_warnings.txt` had no entry
  left (the state the file aims for): `grep` finds no line and exits 1 under `set -e`, so every check and every
  warning gate would fail.
  - **Violation**: The "no warnings" gate fails only on warnings.
  - **Resolution**: An empty list exempts nothing, and is not an error. Regression spec:
    `spec/rubocop/ai_warnings_script_spec.rb` (`bug: 'BUG-CI-004'`).

- **BUG-RB-007**: `AI/AdverbSpam` reported any two words ending in "ly" in a row, which ordinary prose contains
  (`# Currently only supports UTF-8 input`, `# Previously, only admins could do this`), joined adverbs across the end
  of a sentence, cut hyphenated words (`# user-friendly, mostly` became `# user-`), and deleted all of it with plain
  `rubocop -a`, because the correction was not marked unsafe. BUG-RB-004 fixed the same defect for 23 words only.
  - **Violation**: RC-AI-REQ-001 (flag repetitive adverb chains, not prose) and RC-AI-REQ-003 (preserve the
    surrounding meaning when correcting).
  - **Resolution**: A chain needs three adverbs by default (`MinChainLength`), separated only by blanks and commas;
    the words of `AllowedWords` ("only", "daily", "likely", ...) and parts of hyphenated words never count; the
    correction is unsafe (`SafeAutoCorrect: false`, `rubocop -A` only). Regression specs:
    `spec/rubocop/cop/ai/adverb_spam_spec.rb` and `spec/rubocop/ai_autocorrection_spec.rb` (`bug: 'BUG-RB-007'`).

- **BUG-RB-006**: Autocorrecting a `=begin`/`=end` comment replaced the whole comment with its text stripped of the
  final line break, so `=end` was joined to the next line (`=enddef foo; end`), the embedded document ran to the end
  of the file, and Ruby no longer parsed it.
  - **Violation**: RC-AI-REQ-003 (the correction changes nothing but the chain).
  - **Resolution**: The offense and its correction cover the adverb chain only, never the whole comment. Regression
    specs: `spec/rubocop/cop/ai/adverb_spam_spec.rb` and `spec/rubocop/ai_autocorrection_spec.rb`, which runs
    `rubocop -A` on a file and parses the result (`bug: 'BUG-RB-006'`).

- **BUG-RB-005**: The gem metadata (`changelog_uri`) linked `CHANGELOG.md`, which did not exist (the link was a 404 on
  `rubygems.org`), and the gem did not ship it.
  - **Violation**: Gem metadata standards (every metadata URI resolves).
  - **Resolution**: `CHANGELOG.md` is added and listed in `spec.files`. Regression spec: `spec/rubocop/ai_spec.rb`
    ("links a changelog that exists in the repository", "ships the changelog it links").

- **BUG-RB-004**: `AI/AdverbSpam` counted every word ending in "ly" as an adverb, so ordinary comments such as
  `# Only apply this when needed`, `# Reply quickly` or `# The family assembly` were reported, and autocorrection
  deleted the words (`# Only apply this when needed` became `# this when needed`).
  - **Violation**: RC-AI-REQ-001 (flag repetitive *adverb* chains) and RC-AI-REQ-003 (preserve the surrounding
    meaning when correcting).
  - **Resolution**: Common verbs and nouns that end in "ly" (`NON_ADVERBS`: apply, reply, supply, family, ...) never
    count towards a chain; only whole words are exempted. Regression specs: `spec/rubocop/cop/ai/adverb_spam_spec.rb`
    (`bug: 'BUG-RB-004'`).

- **BUG-RB-003**: When a comment contains only comment hashes and the spam adverb chain (e.g. `## securely
  accurately`), it auto-corrected to multiple hashes (e.g. `##`) instead of a single `#`.
  - **Violation**: RC-AI-REQ-003 (the comment defaults to a single `#` when all text is stripped).
  - **Resolution**: A correction that leaves only hashes and blanks becomes `#` (`bug: 'BUG-RB-003'`).

- **BUG-RB-002**: `SPAM_PATTERN` greedily consumed the spaces before and after the adverb chain, squashing layout
  spaces (`# securely accurately done` corrected to `#done`).
  - **Violation**: Standard spacing and comment alignment requirements under `Layout/LeadingCommentSpace`.
  - **Resolution**: The pattern does not match the space before the first adverb (`bug: 'BUG-RB-002'`).

- **BUG-RB-001**: The release workflow rewrote `lib/rubocop/ai/version.rb` from the tag with `sed`, so a published gem
  could carry a version that the committed code did not.
  - **Violation**: Code signature requirement and CI/CD release workflow standard for version tagging.
  - **Resolution**: `version.rb` is the single source of truth: the release job refuses a tag that is not `vX.Y.Z` or
    that differs from `RuboCop::AI::VERSION` (`spec/rubocop/ai_spec.rb`, `bug: 'BUG-RB-001'`).

- **BUG-CI-003**: Sorbet reported `Call to method X on T.untyped` for RuboCop dependencies under `--typed strong`.
  - **Violation**: The strictest type checking requirement (RC-AI-REQ-004).
  - **Resolution**: Tapioca generates the RBIs of every gem (`rake typecheck`), and `sorbet/rbi/shims/rubocop.rbi`
    types the RuboCop, `rubocop-ast` and `parser` methods that `lib/` calls, so every file of `lib/` is
    `# typed: strong` without any `T.cast`, `T.unsafe` or `T.untyped`.

- **BUG-CI-002**: The Sorbet CI step failed with `Argument '--dir .' starts with a - but has incorrect syntax.`
  - **Violation**: The requirement to statically type check the repository with Sorbet (`srb tc`).
  - **Resolution**: `sorbet/config` gives every option and its value on separate lines.

- **BUG-CI-001**: CI failed on older Rubies because a committed `Gemfile.lock` pinned newer Bundler and gems.
  - **Violation**: The requirement to test across the full Ruby matrix.
  - **Resolution**: The gem requires Ruby 3.3 or newer, and every Ruby of the test matrix installs the committed
    `Gemfile.lock` (CI installs it frozen, and `script/scorecard.rb` reads it). The lock is kept current: the
    `Outdated dependencies` check fails when a gem is behind a release that is older than the Dependabot cooldown
    (`script/outdated_holds.yml` lists the documented holds). The oldest supported RuboCop has its own gemfile
    (`gemfiles/oldest.gemfile`), whose lock is not committed.
