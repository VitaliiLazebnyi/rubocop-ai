# Security policy

## Supported versions

Security fixes are applied to the latest released version of `rubocop-ai`.

## Reporting a vulnerability

Please report suspected vulnerabilities privately rather than opening a public issue.

- Preferred: GitHub's **Report a vulnerability** flow under the repository's **Security** tab (private
  vulnerability reporting).
- Alternatively, email <vitalii.lazebnyi.github@gmail.com> with the details.

Include a description of the issue, the affected version and a minimal reproduction if possible. You can expect an
acknowledgement within a few business days. Once a fix is prepared, a patched release is published to RubyGems and
the advisory is disclosed.

## Scope

`rubocop-ai` is a RuboCop extension: it reads the comments of the files RuboCop inspects and, with autocorrection,
rewrites them. It runs no code of the inspected project and opens no network connection.

## Supply-chain safeguards

Releases are built by the tag-triggered workflow, from the `release` environment, only after every quality gate
passes; they are signed with the certificate in `certs/` and published to RubyGems through OIDC trusted publishing.
CI runs bundler-audit, dependency review, gitleaks, CodeQL, zizmor and the OpenSSF Scorecard; every job runs behind
a network egress allow list (`step-security/harden-runner`). Every GitHub Action is pinned to a full commit SHA and
every downloaded tool to its SHA-256; the release jobs run the RubyGems that ships with the pinned Ruby and the
Bundler that `Gemfile.lock` names. Dependabot proposes updates after a one-week cooldown; the check for outdated
dependencies honors the same cooldown on pushes and pull requests (a weekly run reports newer releases at once),
so no update has to be adopted before its cooldown has passed, and nothing stays behind for longer.
