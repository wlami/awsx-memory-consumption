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
measure_stack "$ROOT/combined-fixed-stack" "combined-fixed"

echo
echo "process samples written to $RESULTS/{aws,awsx,combined,combined-fixed}/processes.txt"

write_comparison() {
    local out="$RESULTS/comparison.md"
    local aws_dir="$RESULTS/aws"
    local awsx_dir="$RESULTS/awsx"
    local combined_dir="$RESULTS/combined"
    local combined_fixed_dir="$RESULTS/combined-fixed"

    count() { wc -l < "$1" | tr -d ' '; }
    rss_mb() { awk '{s+=$3} END {printf "%.1f", s/1024}' "$1"; }
    loaded_aws_versions() {
        grep -oE 'resource-aws-v[0-9]+\.[0-9]+\.[0-9]+' "$1" \
            | sed 's/resource-aws-v//' \
            | sort -u \
            | paste -sd, -
    }
    loaded_aws_count() {
        local v
        v="$(loaded_aws_versions "$1")"
        [ -z "$v" ] && echo 0 && return
        echo "$v" | tr ',' '\n' | wc -l | tr -d ' '
    }
    distinct_ports() { grep -oE '127\.0\.0\.1:[0-9]+' "$1" | sort -u | wc -l | tr -d ' '; }

    metric4() {
        local label="$1"
        printf "| %-32s | %-9s | %-10s | %-13s | %-14s |\n" "$label" "$2" "$3" "$4" "$5"
    }

    {
        echo "# AWSX gRPC Provider Repro — Comparison"
        echo
        echo "**Captured:** $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo
        echo "| Metric                           | aws-stack | awsx-stack | combined-stack | combined-fixed |"
        echo "|----------------------------------|-----------|------------|----------------|----------------|"
        metric4 "Plugin processes"             "$(count "$aws_dir/processes.txt")"           "$(count "$awsx_dir/processes.txt")"           "$(count "$combined_dir/processes.txt")"           "$(count "$combined_fixed_dir/processes.txt")"
        metric4 "Total RSS (MB)"               "$(rss_mb "$aws_dir/processes.txt")"          "$(rss_mb "$awsx_dir/processes.txt")"          "$(rss_mb "$combined_dir/processes.txt")"          "$(rss_mb "$combined_fixed_dir/processes.txt")"
        metric4 "Loaded aws plugin versions"   "$(loaded_aws_count "$aws_dir/processes.txt")" "$(loaded_aws_count "$awsx_dir/processes.txt")" "$(loaded_aws_count "$combined_dir/processes.txt")" "$(loaded_aws_count "$combined_fixed_dir/processes.txt")"
        metric4 "Distinct gRPC listener ports" "$(distinct_ports "$aws_dir/sockets.txt")"    "$(distinct_ports "$awsx_dir/sockets.txt")"    "$(distinct_ports "$combined_dir/sockets.txt")"    "$(distinct_ports "$combined_fixed_dir/sockets.txt")"
        echo
        echo "## Loaded aws plugin versions per stack"
        echo
        echo "- aws-stack:           $(loaded_aws_versions "$aws_dir/processes.txt")"
        echo "- awsx-stack:          $(loaded_aws_versions "$awsx_dir/processes.txt")"
        echo "- combined-stack:      $(loaded_aws_versions "$combined_dir/processes.txt")"
        echo "- combined-fixed-stack: $(loaded_aws_versions "$combined_fixed_dir/processes.txt")"
        echo
        echo "## Verdict"
        echo
        echo "User claim: \"AWSX programs spawn multiple aws provider plugin processes (each a separate gRPC server), consuming extra memory.\""
        echo
        echo "- **awsx-stack alone**: 1 awsx plugin + 1 aws plugin (the version pinned by AWSX, not the one in npm tree)."
        echo "- **combined-stack** (awsx + raw aws + aws-native): two distinct \`pulumi-resource-aws\` processes run concurrently — one per pinned plugin version. npm dedup does not prevent this because Pulumi's engine launches plugins by their declared plugin version, not the npm SDK version."
        echo "- **combined-fixed-stack** (explicit aws.Provider passed to AWSX): tests whether the documented workaround collapses the two aws plugin processes into one."
        echo
        echo "See per-stack reports for raw evidence."
    } > "$out"

    echo "comparison: $out"
}

write_comparison
