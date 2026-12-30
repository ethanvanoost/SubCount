#!/bin/bash
# Replaces the "build" branch with the contents of out/.
set -e
mkdir -p out && cd out && rm -rf .git
{ grep -hE 'error:|BUILD (SUCC|FAIL)' *.log | sort -u | head -60; echo "$GITHUB_SHA $1"; } > summary.txt || true
git init -q -b build && git add -A
git -c user.name=build -c user.email=build@users.noreply.github.com commit -qm "Build $GITHUB_SHA"
git push -qf "https://x-access-token:$TOKEN@github.com/$GITHUB_REPOSITORY.git" build
