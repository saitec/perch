#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
#  Puts build/site on the gh-pages branch, one commit on top of the last.
#  GitHub shows that branch at https://saitec.github.io/perch/
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -f build/site/index.html ]] || { echo "Run node Site/build.mjs first."; exit 1; }
export GIT_INDEX_FILE; GIT_INDEX_FILE=$(mktemp -u)
git --work-tree=build/site add -Af .
tree=$(git write-tree)
rm -f "$GIT_INDEX_FILE"
words="The site from $(git rev-parse --short HEAD)"
if git fetch -q origin gh-pages 2>/dev/null; then
  last=$(git rev-parse FETCH_HEAD)
  [[ "$(git rev-parse "$last^{tree}")" != "$tree" ]] || { echo "Nothing new."; exit 0; }
  commit=$(git commit-tree "$tree" -p "$last" -m "$words")
else
  commit=$(git commit-tree "$tree" -m "$words")
fi
git push -q origin "$commit:refs/heads/gh-pages"
echo "Put up $commit"
