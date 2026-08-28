#!/usr/bin/env bash
# Idempotent repository bootstrap for Math-Checker.
# Prepares JavaScript dependencies and the local Ollama vision stack the
# worksheet checker depends on. Safe to re-run: every step is a no-op when the
# work is already done, so it converges whether it runs on a bare base image or
# on top of a warm snapshot/build.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

OLLAMA_MODEL="${OLLAMA_MODEL:-qwen3-vl:4b-instruct}"
OLLAMA_HOST_ADDR="${OLLAMA_HOST:-127.0.0.1:11434}"
OLLAMA_URL="http://${OLLAMA_HOST_ADDR}"

echo "==> Installing JavaScript dependencies (npm ci)"
npm ci

echo "==> Ensuring Ollama runtime is installed"
if ! command -v ollama >/dev/null 2>&1; then
  # The Ollama installer unpacks a .tar.zst, so zstd must be present first.
  if ! command -v zstd >/dev/null 2>&1; then
    sudo apt-get update -qq
    sudo apt-get install -y -qq zstd
  fi
  curl -fsSL https://ollama.com/install.sh | sh
fi

MODEL_MANIFEST="${HOME}/.ollama/models/manifests/registry.ollama.ai/library/${OLLAMA_MODEL/://}"
if [ -f "$MODEL_MANIFEST" ]; then
  echo "==> Vision model ${OLLAMA_MODEL} already present"
else
  echo "==> Pulling vision model ${OLLAMA_MODEL} (~3.3 GB, one time)"
  started_here=0
  if ! curl -sf "${OLLAMA_URL}/api/version" >/dev/null 2>&1; then
    env OLLAMA_HOST="$OLLAMA_HOST_ADDR" ollama serve >/tmp/ollama-install-serve.log 2>&1 &
    started_here=$!
    for _ in $(seq 1 60); do
      curl -sf "${OLLAMA_URL}/api/version" >/dev/null 2>&1 && break
      sleep 1
    done
  fi

  env OLLAMA_HOST="$OLLAMA_HOST_ADDR" ollama pull "$OLLAMA_MODEL"

  if [ "$started_here" != "0" ]; then
    kill "$started_here" 2>/dev/null || true
    wait "$started_here" 2>/dev/null || true
  fi
fi

echo "==> Install complete"
