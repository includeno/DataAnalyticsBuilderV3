#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
FRONTEND_DIR="${REPO_ROOT}/apps/frontend"

echo "Installing frontend dependencies..."
npm --prefix "${FRONTEND_DIR}" install

if ! command -v cargo >/dev/null 2>&1; then
    echo "Error: Rust Cargo is not installed."
    echo "Install Rust via https://rustup.rs/ before building the desktop app."
    exit 1
fi

echo "Building Tauri desktop application..."
npm --prefix "${FRONTEND_DIR}" run build:tauri

echo "Tauri build successful. Bundles are in apps/frontend/src-tauri/target/release/bundle."
