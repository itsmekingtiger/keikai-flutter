#!/bin/bash
# Builds the tree "working directory + .wip" and commits it on top of wip/review-state (parents: the old
# branch head and main). Prints the commit; pushes only with --push, after the scan is clean.
set -euo pipefail
REPO=/home/user/keikai-flutter; WORK=/home/user/keikai
O=/tmp/claude-0/-home-user/f20da2ea-0faa-5ffb-843b-e952279df433/scratchpad
N=/tmp/claude-0/-home-user-keikai-flutter/f20da2ea-0faa-5ffb-843b-e952279df433/scratchpad
PUSH=0; GROUPS_=()
for a in "$@"; do if [ "$a" = "--push" ]; then PUSH=1; else GROUPS_+=("$a"); fi; done
STAGE=$N/wipstage; rm -rf "$STAGE"; mkdir -p "$STAGE/.wip/tools" "$STAGE/.wip/wf" "$STAGE/.wip/fixes"
cp "$N/RUNBOOK.md" "$O/promote.py" "$STAGE/.wip/"
cp "$N/jsum.py" "$N/waitstage.py" "$N/dump_stage_results.py" "$N/gbands.py" "$N/crop2.py" "$N/wipsave.sh" "$STAGE/.wip/tools/"
cp /opt/sdk/flutter/bin/flutter "$STAGE/.wip/tools/flutter-wrapper.sh"
for f in "$O"/wf/*.json "$O"/wf/*.py "$O"/wf/*template*.js; do [ -f "$f" ] && cp "$f" "$STAGE/.wip/wf/"; done
cp "$N"/wf/keikai-f*.js "$STAGE/.wip/wf/"
for g in "${GROUPS_[@]}"; do
  [ -d "$O/fixes/$g" ] && [ -n "$(ls -A "$O/fixes/$g")" ] && cp -r "$O/fixes/$g" "$STAGE/.wip/fixes/"
done
if [ -d "$N/tf/pending-132" ]; then mkdir -p "$STAGE/.wip/pending"; cp -r "$N/tf/pending-132" "$STAGE/.wip/pending/text-frame-132"; fi
if [ -d "$O/partial" ]; then cp -r "$O/partial" "$STAGE/.wip/partial"; fi
find "$STAGE" -name '*.png' -delete; find "$STAGE" -name '__pycache__' -prune -exec rm -rf {} +
cd "$REPO"
export GIT_INDEX_FILE=$N/wip.index; rm -f "$GIT_INDEX_FILE"
git read-tree HEAD
git --work-tree="$WORK" add -A .
git --work-tree="$STAGE" add .wip
echo "== files that differ from main outside .wip"; git diff --cached --name-only HEAD | grep -v '^\.wip/' || true
echo "== .wip: $(git diff --cached --name-only HEAD | grep -c '^\.wip/') files, $(du -sh "$STAGE/.wip" | cut -f1)"
echo "== scan"
BAD=0
if git diff --cached HEAD | grep -oIE '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[a-z]{2,}' | grep -vE '^noreply@anthropic\.com$|\.example$' | sort -u | head -5 | grep . ; then BAD=1; fi
if git diff --cached HEAD | grep -IiE '^\+.*(fable|opus|sonnet|haiku)' | grep -vE "BANNED = |grep -IiE|grep -vE" | cut -c1-160 | head -8 | grep . ; then BAD=1; fi
if git diff --cached HEAD | grep -oIiE 'claude-[0-9a-z-]+' | grep -vE '^(claude-0|Claude-Session)$' | sort -u | head -5 | grep . ; then BAD=1; fi
if git diff --cached --name-only HEAD | grep -E '\.(png|webp|ttf|otf)$|artifact-files|canvas/|tokens\.json|bundle\.css' | head -5 | grep . ; then BAD=1; fi
[ $BAD = 0 ] && echo "scan clean" || { echo "SCAN FOUND SOMETHING, not committing"; exit 4; }
TREE=$(git write-tree)
PARENT=$(git rev-parse origin/wip/review-state)
MSG="WIP: review state on $(date -u +%Y-%m-%d\ %H:%M) UTC

The tree is main plus the fixes that are still under review and are not
verified, and .wip/ with the runbook, the tools and the snapshots of the
fix groups that are not on main yet.

Co-Authored-By: Claude <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01XRqxUN3g1FvNnHhytHNh2H"
C=$(git commit-tree "$TREE" -p "$PARENT" -p "$(git rev-parse HEAD)" -m "$MSG")
echo "commit $C (tree $TREE)"
if [ $PUSH = 1 ]; then
  for i in 1 2 3 4; do git push -q origin "$C:refs/heads/wip/review-state" && break || sleep $((i*3)); done
  git fetch -q origin wip/review-state; echo "origin/wip/review-state = $(git rev-parse --short origin/wip/review-state)"
fi
