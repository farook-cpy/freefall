#!/usr/bin/env bash
# Build and configure Freefall from source for Linux Mint (X11) on older
# x86_64 hardware such as a MacBook Pro 2007 (Core 2 Duo, 2-4 GB RAM).
#
# Creates:
#   - .venv/                       Python brain (without heavy local-stt by default)
#   - clients/target/release/freefall-linux
#   - .venv/bin/freefall-mint      Launcher with owner-token handshake and
#                                  Core 2 Duo-friendly defaults (FREEFALL_MAX_WIDTH=960)
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PY="$ROOT/.venv/bin/python"
LAUNCHER="$ROOT/.venv/bin/freefall-mint"

if [ "$(uname -s)" != "Linux" ]; then
  echo "setup-linux-mint.sh is for Linux only." >&2
  exit 2
fi

if ! command -v cargo >/dev/null 2>&1; then
  echo "error: cargo not found. Install Rust via https://rustup.rs/ first." >&2
  exit 1
fi

echo "1/4 Checking Python 3.11+ / venv..."
if [ ! -x "$PY" ]; then
  if command -v uv >/dev/null 2>&1; then
    uv venv --quiet --python ">=3.11" "$ROOT/.venv"
  else
    if ! python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)'; then
      echo "error: Python 3.11+ is required (Linux Mint 21 ships 3.10; install uv or python3.12)." >&2
      echo "  curl -LsSf https://astral.sh/uv/install.sh | sh" >&2
      exit 1
    fi
    python3 -m venv "$ROOT/.venv"
  fi
fi

echo "2/4 Installing Python brain..."
if command -v uv >/dev/null 2>&1; then
  uv pip install --quiet --python "$PY" -e "$ROOT"
else
  "$PY" -m pip install --quiet --disable-pip-version-check -e "$ROOT"
fi

echo "3/4 Building freefall-linux (release)..."
FEATURES=""
if [ "${XDG_SESSION_TYPE:-x11}" = "wayland" ] && command -v clang >/dev/null 2>&1 && pkg-config --exists libpipewire-0.3 2>/dev/null; then
  FEATURES="--features pipewire"
  echo "    Wayland + libpipewire-0.3 detected: enabling pipewire feature"
else
  echo "    Building X11-only client (no libpipewire-0.3 runtime dependency)"
fi
# shellcheck disable=SC2086
cargo build --locked --release --manifest-path "$ROOT/clients/Cargo.toml" -p freefall-linux $FEATURES

echo "4/4 Writing launcher: $LAUNCHER"
cat >"$LAUNCHER" <<EOF
#!/usr/bin/env bash
set -euo pipefail
ROOT="$ROOT"
PY="\$ROOT/.venv/bin/python"
CLIENT="\$ROOT/clients/target/release/freefall-linux"

# Tuned defaults for MacBook Pro 2007 (Core 2 Duo, 2-4 GB RAM, X11):
export FREEFALL_MAX_WIDTH="\${FREEFALL_MAX_WIDTH:-960}"
export FREEFALL_STT_THREADS="\${FREEFALL_STT_THREADS:-2}"

case "\${1:-}" in
  brain) shift; exec "\$PY" -m freefall.cli serve --host 127.0.0.1 "\$@" ;;
  client) shift; exec "\$CLIENT" "\$@" ;;
esac

DEMO=0
CLIENT_ARGS=()
for arg in "\$@"; do
  if [ "\$arg" = "--demo" ]; then
    DEMO=1
  else
    CLIENT_ARGS+=("\$arg")
  fi
done

listening() {
  "\$PY" -c 'import socket, sys; s = socket.socket(); s.settimeout(0.3); sys.exit(s.connect_ex(("127.0.0.1", 8765)))'
}

unset FREEFALL_OWNER_TOKEN FREEFALL_OWNER_BRAIN
if listening; then
  exec "\$CLIENT" "\${CLIENT_ARGS[@]}"
fi

BRAIN=
CLIENT_PID=
cleanup() {
  trap '' INT TERM
  for pid in "\$CLIENT_PID" "\$BRAIN"; do
    [ -n "\$pid" ] && kill "\$pid" 2>/dev/null || true
  done
  for pid in "\$CLIENT_PID" "\$BRAIN"; do
    [ -n "\$pid" ] && wait "\$pid" 2>/dev/null || true
  done
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

FREEFALL_OWNER_TOKEN=\$("\$PY" -c 'import secrets; print(secrets.token_hex(32))')
FREEFALL_OWNER_BRAIN=ws://127.0.0.1:8765/v1/session
export FREEFALL_OWNER_TOKEN FREEFALL_OWNER_BRAIN

BRAIN_ARGS=(serve --host 127.0.0.1 --only-named-hosted)
if [ "\$DEMO" -eq 1 ]; then
  BRAIN_ARGS+=(--provider fake:demo --decider local)
fi
( exec "\$PY" -m freefall.cli "\${BRAIN_ARGS[@]}" ) &
BRAIN=\$!
i=0
until listening; do
  i=\$((i + 1))
  if [ "\$i" -gt 100 ] || ! kill -0 "\$BRAIN" 2>/dev/null; then
    echo "error: the brain did not start" >&2
    exit 1
  fi
  sleep 0.1
done

{
  "\$CLIENT" "\${CLIENT_ARGS[@]}" <&3 3<&- &
  CLIENT_PID=\$!
} 3<&0
status=0
wait "\$CLIENT_PID" || status=\$?
CLIENT_PID=
exit "\$status"
EOF
chmod +x "$LAUNCHER"

if [ -d "$HOME/.local/bin" ]; then
  ln -sf "$LAUNCHER" "$HOME/.local/bin/freefall-mint"
  echo "Linked $HOME/.local/bin/freefall-mint"
fi

echo ""
echo "Done! Try the offline dry-run demo:"
echo "  $LAUNCHER --demo --fake --text \"show me a dry run\""
echo "Or run on your real X11 desktop:"
echo "  $LAUNCHER --text \"describe what is on screen\""
