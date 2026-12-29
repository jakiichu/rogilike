#!/usr/bin/env bash
# Run both real ENet peers on localhost and compare their end-of-round snapshots.
set -eu
cd "$(dirname "$0")"
port="${1:-24681}"
tmp=$(mktemp -d)
host=""
guest=""
cleanup() {
    if [[ -n "$host" ]]; then kill "$host" 2>/dev/null || true; fi
    if [[ -n "$guest" ]]; then kill "$guest" 2>/dev/null || true; fi
    rm -rf "$tmp"
}
trap cleanup EXIT
args=(--headless --script res://test_lan.gd --)
timeout 120 ./play.sh "${args[@]}" host "$port" >"$tmp/host" 2>&1 &
host=$!
until grep -q '^LAN ready' "$tmp/host"; do
    if ! kill -0 "$host" 2>/dev/null; then cat "$tmp/host"; exit 1; fi
    sleep 0.1
done
timeout 120 ./play.sh "${args[@]}" join 127.0.0.1 "$port" >"$tmp/guest" 2>&1 &
guest=$!
failed=0
for role in host guest; do
    wait "${!role}" || failed=1
    printf -v "$role" %s ""
    cat "$tmp/$role"
    grep -q '^PASS LAN' "$tmp/$role" || failed=1
    if grep -q 'ERROR:' "$tmp/$role"; then failed=1; fi
    grep '^RESULT ' "$tmp/$role" >"$tmp/$role.results" || failed=1
done
diff -u "$tmp/host.results" "$tmp/guest.results"
exit "$failed"
