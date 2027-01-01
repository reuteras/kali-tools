#!/bin/bash
# Open a pull request with new versions of the pinned tools, or update the open
# one. Run by .github/workflows/check-versions.yml, needs GH_TOKEN and gh.

set -euo pipefail

BRANCH="automation/pinned-versions"

cd "$(dirname "$(readlink -f "$0")")/.."

# A failed lookup must not stop the updates for the other tools
status=0
report=$(./bin/check-versions.sh --update) || status=$?
echo "$report"

if git diff --quiet; then
    exit "$status"
fi

# "Update bbot to 3.1.1, capa to 10.0.0"
title="Update $(sed -n 's/^UPDATED *\([^ ]*\) from .* to \(.*\)$/\1 to \2/p' <<< "$report" |
    paste -sd, | sed 's/,/, /g')"
body="New releases of tools pinned in \`bin/\`, at least 7 days old:

$(sed -n 's/^UPDATED */- /p' <<< "$report")

The SHA256 values are the digests GitHub shows for the release files, and commits are those of the release tags. Read the release notes before merging. To skip these versions, close the pull request."

# The same updates are already proposed, or were closed without merging
known=$(gh pr list --head "$BRANCH" --state all --limit 100 --json title --jq '.[].title')
if grep -Fxq "$title" <<< "$known"; then
    echo "There is already a pull request: $title"
    exit "$status"
fi

git switch -C "$BRANCH"
git -c user.name="github-actions[bot]" \
    -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
    commit --all --message "$title"
gh auth setup-git
git push --force origin "$BRANCH"

number=$(gh pr list --head "$BRANCH" --state open --json number --jq '.[0].number // empty')
if [[ -n "$number" ]]; then
    gh pr edit "$number" --title "$title" --body "$body"
else
    gh pr create --base main --head "$BRANCH" --title "$title" --body "$body"
fi

# Pull requests created with GITHUB_TOKEN don't start workflows, so start the
# required check.
gh workflow run linter.yml --ref "$BRANCH"

exit "$status"
