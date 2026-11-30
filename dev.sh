#!/usr/bin/env bash
# Licensed under the GNU Affero General Public License v3.0 — see LICENSE.

# Run Muxshed locally from source with live reload for both backend (Rust) and frontend (Vite HMR).
# API on :8081 by default (override with MUXSHED_LISTEN_ADDR), frontend dev server on :5173 with proxy to API.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

if [ -f "$HOME/.cargo/env" ]; then
    # shellcheck disable=SC1091
    . "$HOME/.cargo/env"
fi

export MUXSHED_LISTEN_ADDR="${MUXSHED_LISTEN_ADDR:-0.0.0.0:8081}"
API_PORT="${MUXSHED_LISTEN_ADDR##*:}"
export MUXSHED_API_TARGET="${MUXSHED_API_TARGET:-http://127.0.0.1:${API_PORT}}"
export MUXSHED_WEB_DIR="${MUXSHED_WEB_DIR:-$SCRIPT_DIR/web/build}"
export MUXSHED_LOG_LEVEL="${MUXSHED_LOG_LEVEL:-info}"
export RUST_LOG="${RUST_LOG:-info}"

API_PID=""
WEB_PID=""
WATCH_PID=""

stop_api() {
    if [ -n "${API_PID:-}" ] && kill -0 "$API_PID" 2>/dev/null; then
        kill "$API_PID" 2>/dev/null || true
        wait "$API_PID" 2>/dev/null || true
    fi
    API_PID=""
}

start_api() {
    "$SCRIPT_DIR/target/debug/muxshed-api" &
    API_PID=$!
}

cleanup() {
    echo "Stopping..."
    stop_api
    if [ -n "${WEB_PID:-}" ] && kill -0 "$WEB_PID" 2>/dev/null; then
        kill "$WEB_PID" 2>/dev/null || true
        wait "$WEB_PID" 2>/dev/null || true
    fi
    if [ -n "${WATCH_PID:-}" ] && kill -0 "$WATCH_PID" 2>/dev/null; then
        kill "$WATCH_PID" 2>/dev/null || true
        wait "$WATCH_PID" 2>/dev/null || true
    fi
    pkill -P $$ 2>/dev/null || true
}
trap cleanup EXIT INT TERM

echo "Building API..."
cargo build -p muxshed-api

echo "Starting API on ${MUXSHED_LISTEN_ADDR}..."
start_api

if [ ! -d "$SCRIPT_DIR/web/node_modules" ]; then
    echo "Installing frontend dependencies..."
    npm --prefix "$SCRIPT_DIR/web" install --silent
fi

echo "Starting frontend dev server on 0.0.0.0:5173 (proxying /api -> ${MUXSHED_API_TARGET})..."
npm --prefix "$SCRIPT_DIR/web" run dev -- --host 0.0.0.0 &
WEB_PID=$!

echo ""
echo "============================================"
echo "  Muxshed dev running (auto-reload active)"
echo "  Frontend: http://0.0.0.0:5173 (Vite HMR)"
echo "  API:      http://${MUXSHED_LISTEN_ADDR} (auto-rebuild on Rust/SQL changes)"
echo "  Press Ctrl+C to stop"
echo "============================================"
echo ""

if command -v inotifywait >/dev/null 2>&1; then
    exec 3< <(
        inotifywait -m -r -q \
            -e close_write,create,delete,moved_to,moved_from \
            --format '%w%f' \
            --include '\.(rs|toml|sql)$' \
            "$SCRIPT_DIR/crates" "$SCRIPT_DIR/migrations" "$SCRIPT_DIR/Cargo.toml"
    )
    WATCH_PID=$!

    while IFS= read -r changed_file <&3; do
        # Debounce rapid editor saves (0.4s)
        while IFS= read -r -t 0.4 extra_file <&3; do
            changed_file="$extra_file"
        done
        echo "[watch] Change detected: ${changed_file} — rebuilding muxshed-api..."
        if cargo build -p muxshed-api; then
            echo "[watch] Build succeeded — restarting muxshed-api..."
            stop_api
            start_api
        else
            echo "[watch] Build failed — keeping previous muxshed-api running."
        fi
    done
else
    echo "[watch] Warning: inotifywait not found; backend auto-reload disabled."
    wait
fi
