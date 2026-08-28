#!/usr/bin/env bash
# Per-boot startup for Math-Checker.
# Brings up the local Ollama server that the worksheet checker calls. It is
# idempotent: if a server is already answering it returns immediately, and it
# never starts a duplicate. The Next.js dev server itself runs from the
# "next-dev" terminal, not here.
#
# CPU-only inference is slow, so the model is kept resident (OLLAMA_KEEP_ALIVE)
# and pre-warmed in the background. That keeps worksheet requests well under the
# app's client-side timeout instead of paying a cold model-load penalty on the
# first check.
set -euo pipefail

OLLAMA_HOST_ADDR="${OLLAMA_HOST:-127.0.0.1:11434}"
OLLAMA_URL="http://${OLLAMA_HOST_ADDR}"
OLLAMA_MODEL="${OLLAMA_MODEL:-qwen3-vl:4b-instruct}"

warm_model() {
  # Load the model into memory and pin it there so later requests skip the
  # cold-start cost. Runs detached; failures here are non-fatal.
  curl -sf "${OLLAMA_URL}/api/generate" \
    -d "{\"model\":\"${OLLAMA_MODEL}\",\"prompt\":\"ready\",\"stream\":false,\"keep_alive\":-1,\"options\":{\"num_predict\":1}}" \
    >/dev/null 2>&1 || true
}

if curl -sf "${OLLAMA_URL}/api/version" >/dev/null 2>&1; then
  echo "==> Ollama already running at ${OLLAMA_URL}"
  nohup bash -c "$(declare -f warm_model); OLLAMA_URL='${OLLAMA_URL}' OLLAMA_MODEL='${OLLAMA_MODEL}' warm_model" >/tmp/ollama-warm.log 2>&1 &
  disown || true
  exit 0
fi

echo "==> Starting Ollama server at ${OLLAMA_URL}"
# Single-user CPU tuning: keep the model resident (KEEP_ALIVE=-1), serve one
# request at a time so a single worksheet check gets the whole CPU
# (NUM_PARALLEL=1), and enable flash attention to trim latency/memory.
nohup env \
  OLLAMA_HOST="$OLLAMA_HOST_ADDR" \
  OLLAMA_KEEP_ALIVE=-1 \
  OLLAMA_NUM_PARALLEL=1 \
  OLLAMA_FLASH_ATTENTION=1 \
  ollama serve >/tmp/ollama-serve.log 2>&1 &
disown || true

for _ in $(seq 1 60); do
  if curl -sf "${OLLAMA_URL}/api/version" >/dev/null 2>&1; then
    echo "==> Ollama is ready"
    # Pre-warm the model in the background so the first worksheet check is fast.
    nohup bash -c "$(declare -f warm_model); OLLAMA_URL='${OLLAMA_URL}' OLLAMA_MODEL='${OLLAMA_MODEL}' warm_model" >/tmp/ollama-warm.log 2>&1 &
    disown || true
    exit 0
  fi
  sleep 1
done

echo "==> Ollama did not become ready in time; see /tmp/ollama-serve.log" >&2
exit 1
