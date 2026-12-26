#!/usr/bin/env bash
# Run a compatibility suite on Linux against an isolated local workerd instance.
set -euo pipefail
port="${WORKER_PORT:-8787}"
export WORKER_PORT="$port" WRANGLER_SEND_METRICS=false WRANGLER_HIDE_BANNER=true
export LSCARDS_WORKER="ws://127.0.0.1:$port"
tmp="$(mktemp -d)"
(
  cd worker
  exec setsid ./node_modules/.bin/wrangler dev --local --ip 127.0.0.1 \
    --port "$port" --persist-to "$tmp/state" --infer-origin-from-routes=false \
    --show-interactive-dev-session=false
) > "$tmp/wrangler.log" 2>&1 &
pid=$!
cleanup_worker() {
  kill -TERM -- "-$pid" 2>/dev/null || true
  wait "$pid" || true
  rm -r -- "$tmp"
}
trap cleanup_worker EXIT
if ! curl --silent --fail --retry 45 --retry-delay 1 --retry-connrefused \
  --retry-all-errors --max-time 8 "http://127.0.0.1:$port/health" -o "$tmp/health"; then
  echo 'Local Worker failed to start. Check Node, npm ci and the test port.' >&2
  exit 1
fi
kill -0 "$pid"
grep -Fq '"service":"LSCards"' "$tmp/health"
"$@"
