#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
RESULTS="$ROOT/results"
mkdir -p "$RESULTS"

export PULUMI_CONFIG_PASSPHRASE=""
export AWS_ACCESS_KEY_ID="fake"
export AWS_SECRET_ACCESS_KEY="fake"

measure_stack() {
    local stack_dir="$1"
    local label="$2"
    local sample_dir="$RESULTS/$label"
    rm -rf "$sample_dir"
    mkdir -p "$sample_dir"

    echo ">>> measuring $label ($stack_dir)"
    pushd "$stack_dir" >/dev/null

    pulumi stack select dev 2>/dev/null || pulumi stack init dev

    PULUMI_DEBUG_GRPC="$sample_dir/grpc.log" \
        pulumi preview --non-interactive \
        > "$sample_dir/preview.log" 2>&1 &
    local preview_pid=$!

    echo "    preview pid: $preview_pid"
    echo "    waiting 30s for plugins to boot..."
    sleep 30

    ps -A -o pid,ppid,rss,vsz,command \
        | grep -E 'pulumi-(resource|language)-' \
        | grep -v grep \
        > "$sample_dir/processes.txt" || true

    echo "    captured processes:"
    cat "$sample_dir/processes.txt"

    wait "$preview_pid" || true

    popd >/dev/null
}

measure_stack "$ROOT/aws-stack"  "aws"
measure_stack "$ROOT/awsx-stack" "awsx"

echo
echo "process samples written to $RESULTS/{aws,awsx}/processes.txt"
