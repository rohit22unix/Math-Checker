<!-- BEGIN:nextjs-agent-rules -->

# This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

## Cursor Cloud specific instructions

This app checks math worksheets by sending an uploaded image to a **local Ollama
vision model** (`qwen3-vl:4b-instruct`) and grading the result server-side. The
Cloud Agent environment is defined in `.cursor/`:

- `.cursor/install.sh` (`install`): `npm ci`, install Ollama + `zstd`, and pull
  the vision model once. Idempotent — safe to re-run.
- `.cursor/start.sh` (`start`): launches `ollama serve` on `127.0.0.1:11434`,
  keeps the model resident (`OLLAMA_KEEP_ALIVE=-1`), and pre-warms it.
- `next-dev` terminal: `npm run dev` (Next.js on port 3000).

Config overrides: `OLLAMA_URL` (default `http://127.0.0.1:11434`) and
`OLLAMA_MODEL` (default `qwen3-vl:4b-instruct`).

### Testing note (CPU-only inference)

Cloud VMs have no GPU, so each vision call takes roughly 60s. A full worksheet
check makes 2–3 sequential calls (~2–3 min). The browser UI aborts a check after
190s and then retries section-by-section, so on CPU the **browser flow can time
out** even though the backend works. Validate end to end through the API, which
exercises the same server path:

```bash
curl -s -X POST http://localhost:3000/api/check-worksheet \
  -F "worksheet=@Kumon-math.jpeg;type=image/jpeg" | python3 -m json.tool
```

A healthy response has `"gradingVersion": "server-side-v2"` and an `analysis`
report beginning with `Graded by Math-Checker (server-side)`.
