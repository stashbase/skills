#!/bin/bash
# Build profile.md: SKILL.md workflow (frontmatter removed) with references/syntax.md inlined.
# Run from anywhere: scripts/build-profile-md.sh
set -euo pipefail
cd "$(dirname "$0")/.."
SK=skills/stashbase-profiles
{
  echo "# Write a Stashbase agent profile"
  echo
  echo "These instructions are for a coding agent (Claude Code, Codex) asked to write a Stashbase agent profile from a plain-English request. Follow them in order. Tell the user what you are doing at each step, and never handle real key values. Setup of the CLI itself: https://stashbase.dev/setup.md"
  # SKILL.md body: drop frontmatter and the first H1
  awk 'BEGIN{fm=0} /^---$/ && fm<2 {fm++; next} fm>=2' "$SK/SKILL.md" | sed '1,/^# Write a Stashbase agent profile$/d' \
    | sed 's#The reference file (references/syntax.md)#The reference section at the end of this document#; s#references/syntax\.md#the reference section at the end of this document#g' \
    | awk '/^## References$/{exit} {print}'
  echo
  echo "---"
  echo
  echo "# Reference: skeleton, pitfalls and worked examples"
  echo
  sed '1d' "$SK/references/syntax.md" | sed 's/(see SKILL.md step 3)/(see step 3 of the workflow above)/'
  echo
  echo "---"
  echo
  echo "Ready-made profiles: https://github.com/stashbase/agent-profiles. Docs: https://docs.stashbase.dev/agents"
} > profile.md
echo "wrote profile.md ($(wc -c < profile.md) bytes)"
