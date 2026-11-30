#!/usr/bin/env bash
# Create (or update) the Remotion project that HAMi explainer videos are built in.
#
#   init_project.sh [project-dir] [--update-kit]
#
# project-dir defaults to $HAMI_VIDEO_PROJECT, then to ../hami-videos next to the
# website repo. The project lives outside the website repo on purpose: renders,
# audio and node_modules must not end up in the site or its CI checks.
#
# Safe to re-run: existing files are kept. --update-kit overwrites only the
# shared code (src/remotion/hami/*.ts, *.tsx, Root.tsx, index.ts) with the skill's version.
set -euo pipefail

SKILL_DIR="$(cd "$(dirname "$0")/.." && pwd)"
REPO_ROOT="$(cd "$SKILL_DIR/../../.." && pwd)"
PROJECT=""
UPDATE_KIT=0
for arg in "$@"; do
  case "$arg" in
    --update-kit) UPDATE_KIT=1 ;;
    *) PROJECT="$arg" ;;
  esac
done
PROJECT="${PROJECT:-${HAMI_VIDEO_PROJECT:-$REPO_ROOT/../hami-videos}}"

for bin in node npm ffmpeg ffprobe python3; do
  command -v "$bin" >/dev/null || { echo "Missing required tool: $bin" >&2; exit 1; }
done
[ -f "$REPO_ROOT/BRAND.md" ] || { echo "BRAND.md not found in $REPO_ROOT: is the skill inside the website repo?" >&2; exit 1; }

mkdir -p "$PROJECT/src/remotion/hami/assets" "$PROJECT/src/remotion/compositions" "$PROJECT/videos" "$PROJECT/out"
PROJECT="$(cd "$PROJECT" && pwd)"
T="$SKILL_DIR/template"

keep() { [ -e "$2" ] || cp "$1" "$2"; }
keep "$T/package.json" "$PROJECT/package.json"
keep "$T/tsconfig.json" "$PROJECT/tsconfig.json"
keep "$T/remotion.config.ts" "$PROJECT/remotion.config.ts"
keep "$T/gitignore" "$PROJECT/.gitignore"
keep "$T/env.example" "$PROJECT/.env.example"
keep "$T/src/remotion/registry.ts" "$PROJECT/src/remotion/registry.ts" # yours: the list of videos
for f in index.ts Root.tsx; do
  dest="$PROJECT/src/remotion/$f"
  if [ "$UPDATE_KIT" = 1 ]; then cp "$T/src/remotion/$f" "$dest"; else keep "$T/src/remotion/$f" "$dest"; fi
done
for f in "$T"/src/remotion/hami/*.ts "$T"/src/remotion/hami/*.tsx; do
  dest="$PROJECT/src/remotion/hami/$(basename "$f")"
  if [ "$UPDATE_KIT" = 1 ]; then cp "$f" "$dest"; else keep "$f" "$dest"; fi
done

# Official artwork comes straight from the website repo, so it is never redrawn.
A="$PROJECT/src/remotion/hami/assets"
STATIC="$REPO_ROOT/static"
cp "$STATIC/img/hami-horizontal-color-black.svg" "$STATIC/img/hami-graph-color.svg" "$A/"
CHAR="$STATIC/resources/hami-character-assets/illustrations"
for name in glasses balloon icon/service icon/curiosity icon/broadcast; do
  out="$A/hami-$(basename "$name").png"
  if command -v sips >/dev/null; then
    sips -Z 1200 "$CHAR/$name.png" --out "$out" >/dev/null # proportional downscale only
  else
    cp "$CHAR/$name.png" "$out"
  fi
done

cd "$PROJECT"
[ -d node_modules ] || npm install --no-audit --no-fund --loglevel=error
[ -d .venv ] || python3 -m venv .venv
.venv/bin/pip install -q -r "$SKILL_DIR/scripts/requirements.txt"

echo "Project ready: $PROJECT"
if [ -f .env ] && grep -q '^AZURE_SPEECH_KEY=..*' .env; then
  echo "Azure Speech key: found in .env"
else
  echo "Azure Speech key: MISSING. Put AZURE_SPEECH_KEY and AZURE_SPEECH_REGION in $PROJECT/.env (see .env.example)."
fi
