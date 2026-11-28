#!/usr/bin/env bash
# Runs the script of a step of the release workflow the way the job does (bash -eo pipefail), in an empty directory
# that holds the gem that the job built, with `curl`, `gem` and `gh` replaced by recording_command.sh. Prints what
# the step leaves behind: the commands it called, the gem it worked with, and its exit status.
# Usage: run_release_step.sh <pattern of the calls that fail> <script of the step>
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT
cd "${work}"

for tool in curl gem gh; do
  cp "${here}/recording_command.sh" "${tool}"
  chmod +x "${tool}"
done
printf built > rubocop-ai-1.2.3.gem

status=0
FAILING=${1} GITHUB_REF_NAME=v1.2.3 VERSION=1.2.3 PATH="${work}:${PATH}" bash -eo pipefail -c "${2}" || status=$?
cat calls.txt
gem=$(cat rubocop-ai-1.2.3.gem)
printf 'gem: %s\nstatus: %s\n' "${gem}" "${status}"
