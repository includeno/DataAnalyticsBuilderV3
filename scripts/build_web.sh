#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
FRONTEND_DIR="${REPO_ROOT}/apps/frontend"

echo "Installing frontend dependencies..."
npm --prefix "${FRONTEND_DIR}" install

echo "Building web application..."
npm --prefix "${FRONTEND_DIR}" run build:web

echo "Web build successful. Artifacts are in apps/frontend/dist."
