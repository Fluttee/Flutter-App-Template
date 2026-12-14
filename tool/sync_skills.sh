#!/usr/bin/env bash
# Copies the skills listed in .claude/skills/SKILLS.txt from the committed
# HEAD of the skills repo (never its unfinished edits), replacing the old
# copy. Other skills in .claude/skills stay.
#
# The skills repo is github.com/sown-oss/indie-app-skills, kept locally in a
# folder named 1AppFlow:
#   git clone https://github.com/sown-oss/indie-app-skills.git ../1AppFlow
#
#   tool/sync_skills.sh                      # 1AppFlow next to this repo
#   APPFLOW_DIR=/path/to/1AppFlow tool/sync_skills.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
src="${APPFLOW_DIR:-$root/../1AppFlow}"
git -C "$src" rev-parse --git-dir >/dev/null 2>&1 ||
  { echo "No 1AppFlow repo at $src (set APPFLOW_DIR)" >&2; exit 1; }

while read -r name; do
  [[ -z "$name" || "$name" == \#* ]] && continue
  git -C "$src" cat-file -e "HEAD:skills/$name/SKILL.md" 2>/dev/null ||
    { echo "Not committed in 1AppFlow: $name" >&2; exit 1; }
  rm -rf "$root/.claude/skills/$name"
  git -C "$src" archive HEAD "skills/$name" |
    tar -x -C "$root/.claude" 
done < "$root/.claude/skills/SKILLS.txt"
# The skills are MIT: their license travels with the copies.
git -C "$src" show HEAD:LICENSE >"$root/.claude/skills/LICENSE"
echo "Synced from $src at $(git -C "$src" rev-parse --short HEAD)"
