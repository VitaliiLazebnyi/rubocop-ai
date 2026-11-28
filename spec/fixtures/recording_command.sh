#!/bin/sh
# Stands in for `curl`, `gem` and `gh` when a spec runs a step of the release workflow (run_release_step.sh):
# installed under the name of the command, it records how it was called in calls.txt, fails when the call starts
# with a match of FAILING, and, as `curl`, writes "published" to the file that `--output` names.
name=$(basename "$0")
echo "${name} $*" >> calls.txt
if echo "${name} $*" | grep -Eq "^(${FAILING:?})"; then
  exit 1
fi
while [ "${name}" = curl ] && [ $# -gt 1 ]; do
  if [ "$1" = --output ]; then
    printf published > "$2"
  fi
  shift
done
