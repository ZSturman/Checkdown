#!/bin/bash
# Starts a disposable, play-money-only copy of OpenPoker (AGPL-3.0) for integration testing.
# Developer tool only. The Checkdown apps never need it during normal use.
#   Tools/openpoker-sandbox.sh install   fetch the pinned version and its packages
#   Tools/openpoker-sandbox.sh run       start it (Ctrl-C stops it and deletes its data)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
EXT="$ROOT/External"
COMMIT="a79b04e5775e526e38635a84e296664370a598bd"
mkdir -p "$EXT/home" "$EXT/tmp"
confined() {
  cd "$EXT/OpenPoker/app"
  env -i PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin" HOME="$EXT/home" TMPDIR="$EXT/tmp" \
    npm_config_cache="$EXT/home/.npm" CI=1 ELECTRON_SKIP_BINARY_DOWNLOAD=1 PUPPETEER_SKIP_DOWNLOAD=1 \
    /usr/bin/sandbox-exec -D HOME_DIR="/Users/$(id -un)" -D EXTERNAL_DIR="$EXT" -f "$ROOT/Tools/openpoker.sb" "$@"
}
case "${1:-run}" in
  install)
    [ -d "$EXT/OpenPoker/.git" ] || git clone -q --filter=blob:none https://github.com/OpenPoker4all/OpenPoker.git "$EXT/OpenPoker"
    git -C "$EXT/OpenPoker" fetch -q --depth 1 origin "$COMMIT"
    git -C "$EXT/OpenPoker" checkout -q "$COMMIT"
    confined npx --yes pnpm@10.32.1 install --frozen-lockfile --ignore-scripts ;;
  run) confined node tools/contributor-sandbox.mjs ;;
  *) echo "usage: $0 install|run" >&2; exit 2 ;;
esac
