#!/bin/sh
# Optional local install of dockprofiles (macOS only).
#   curl -fsSL https://raw.githubusercontent.com/steveonjava/dockprofiles/main/install.sh | sh
#   curl -fsSL .../install.sh | sh -s -- --prefix /usr/local/bin
# You do not need this to use dockprofiles: it runs straight from curl.
set -eu

[ "$(uname -s)" = Darwin ] || { echo "dockprofiles is macOS only" >&2; exit 1; }

URL=${DP_RAW_URL:-https://raw.githubusercontent.com/steveonjava/dockprofiles/main/dockprofiles}
PREFIX=$HOME/.local/bin
while [ $# -gt 0 ]; do
  case $1 in
    --prefix) [ $# -ge 2 ] || { echo "--prefix needs a value" >&2; exit 2; }; PREFIX=$2; shift ;;
    --prefix=*) PREFIX=${1#*=} ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

main() {
  mkdir -p "$PREFIX"
  tmp=$(mktemp "${TMPDIR:-/tmp}/dockprofiles.XXXXXX")
  trap 'rm -f "$tmp"' EXIT
  curl -fsSL "$URL" -o "$tmp"
  sh -n "$tmp"                      # refuse to install a truncated or broken download
  chmod +x "$tmp"
  mv "$tmp" "$PREFIX/dockprofiles"
  echo "Installed $PREFIX/dockprofiles"
  case ":$PATH:" in
    *":$PREFIX:"*) ;;
    *) echo "Add to your shell profile:  export PATH=\"$PREFIX:\$PATH\"" ;;
  esac
  echo "Next: dockprofiles init"
}
main </dev/null
