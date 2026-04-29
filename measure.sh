#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
RESULTS="$ROOT/results"
mkdir -p "$RESULTS"

export PULUMI_CONFIG_PASSPHRASE=""
export AWS_ACCESS_KEY_ID="fake"
export AWS_SECRET_ACCESS_KEY="fake"

write_stack_report() {
    local label="$1"
    local sample_dir="$2"
    local stack_dir="$3"
    local report="$sample_dir/../$label.report.md"

    local proc_count
    proc_count="$(wc -l < "$sample_dir/processes.txt" | tr -d ' ')"

    local total_rss_kb
    total_rss_kb="$(awk '{sum+=$3} END {print sum+0}' "$sample_dir/processes.txt")"
    local total_rss_mb
    total_rss_mb="$(awk -v k="$total_rss_kb" 'BEGIN {printf "%.1f", k/1024}')"

    local distinct_aws_versions
    distinct_aws_versions="$(jq -r '[.[] | select(.kind=="resource" and .name=="aws") | .version] | unique | length' "$sample_dir/plugins.json")"

    local distinct_ports
    distinct_ports="$(grep -oE '127\.0\.0\.1:[0-9]+' "$sample_dir/sockets.txt" | sort -u | wc -l | tr -d ' ')"

    {
        echo "# Stack: $label"
        echo
        echo "**Captured:** $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo "**Pulumi:** $(pulumi version)"
        echo "**Node:** $(node --version)"
        echo "**OS:** $(uname -srm)"
        echo
        echo "## Totals"
        echo
        echo "| Metric | Value |"
        echo "|--------|-------|"
        echo "| Plugin processes during preview | $proc_count |"
        echo "| Total RSS (MB)                  | $total_rss_mb |"
        echo "| Distinct \`aws\` plugin versions | $distinct_aws_versions |"
        echo "| Distinct loopback gRPC ports    | $distinct_ports |"
        echo
        echo "## Installed plugins (aws + awsx)"
        echo
        echo '```json'
        jq '[.[] | select(.kind=="resource") | select(.name=="aws" or .name=="awsx") | {name, version, path}]' "$sample_dir/plugins.json"
        echo '```'
        echo
        echo "## Plugin processes"
        echo
        echo '```'
        cat "$sample_dir/processes.txt"
        echo '```'
        echo
        echo "## gRPC listeners"
        echo
        echo '```'
        cat "$sample_dir/sockets.txt"
        echo '```'
    } > "$report"

    echo "    report: $report"
}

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
        | grep -E 'pulumi-(resource-|language-(nodejs|python|go|dotnet))' \
        | grep -v grep \
        > "$sample_dir/processes.txt" || true

    : > "$sample_dir/sockets.txt"
    while IFS= read -r line; do
        local pid
        pid="$(echo "$line" | awk '{print $1}')"
        [ -z "$pid" ] && continue
        echo "--- pid $pid ---" >> "$sample_dir/sockets.txt"
        lsof -a -nP -p "$pid" -iTCP -sTCP:LISTEN 2>/dev/null \
            >> "$sample_dir/sockets.txt" || true
    done < "$sample_dir/processes.txt"

    pulumi plugin ls --json > "$sample_dir/plugins.json"

    wait "$preview_pid" || true

    write_stack_report "$label" "$sample_dir" "$stack_dir"

    popd >/dev/null
}

measure_stack "$ROOT/aws-stack"  "aws"
measure_stack "$ROOT/awsx-stack" "awsx"
measure_stack "$ROOT/combined-stack" "combined"

echo
echo "process samples written to $RESULTS/{aws,awsx,combined}/processes.txt"
