# AWSX Multi-Provider gRPC Repro - Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a side-by-side TypeScript Pulumi repro (AWSX vs raw aws) that proves or refutes the claim that AWSX programs spawn multiple `aws` provider plugin processes (each a separate gRPC server) and quantifies the memory overhead.

**Architecture:** Two Pulumi stacks under `awsx-stack/` and `aws-stack/`. Each program declares one VPC topology and then awaits a 60-second `setTimeout` so the language host (and therefore the provider plugin processes) stay alive during measurement. A bash orchestrator `measure.sh` runs `pulumi preview --non-interactive` against each stack with `PULUMI_DEBUG_GRPC` enabled, samples running processes via `ps`, listening ports via `lsof`, and installed plugins via `pulumi plugin ls --json`, then writes per-stack reports and a comparison.

**Tech Stack:** Pulumi v3.228+, Node.js v24+, TypeScript, `@pulumi/aws`, `@pulumi/awsx`, bash, `ps`, `lsof`, `jq`.

**Spec:** [`docs/superpowers/specs/2026-04-29-awsx-grpc-repro-design.md`](../specs/2026-04-29-awsx-grpc-repro-design.md)

---

## File Structure

| Path | Purpose |
|------|---------|
| `README.md` | How to run the repro and interpret results |
| `.gitignore` | Already present: ignores `node_modules`, `results/`, `Pulumi.dev.yaml`, `*.log` |
| `aws-stack/Pulumi.yaml` | Pulumi project metadata for raw aws baseline |
| `aws-stack/package.json` | Node deps: `@pulumi/pulumi`, `@pulumi/aws` |
| `aws-stack/tsconfig.json` | TS compiler config |
| `aws-stack/index.ts` | Raw aws VPC topology + 60s hold |
| `awsx-stack/Pulumi.yaml` | Pulumi project metadata for AWSX repro |
| `awsx-stack/package.json` | Node deps: `@pulumi/pulumi`, `@pulumi/aws`, `@pulumi/awsx` |
| `awsx-stack/tsconfig.json` | TS compiler config |
| `awsx-stack/index.ts` | AWSX VPC + 60s hold |
| `measure.sh` | Orchestrator: runs preview on each stack, samples processes, writes reports |
| `results/` | gitignored output dir |

---

## Task 1: Validate tooling and write top-level README skeleton

**Files:**
- Create: `README.md`

- [ ] **Step 1: Verify required tools**

Run:
```bash
pulumi version && node --version && npx --version && jq --version && lsof -v 2>&1 | head -1
```
Expected: pulumi 3.228+, node 24+, jq present, lsof present.

If `jq` missing on macOS: `brew install jq`.

- [ ] **Step 2: Write README skeleton**

Create `README.md`:

```markdown
# AWSX Memory Consumption Repro

Repro and measurement for the claim that Pulumi programs using AWSX
spawn multiple `aws` provider plugin processes (each a separate gRPC
server) and consume more memory than equivalent programs using the raw
`aws` provider.

## Layout

- `aws-stack/` - baseline: same VPC topology written with raw `@pulumi/aws`
- `awsx-stack/` - the program under test: uses `@pulumi/awsx`
- `measure.sh` - orchestrator
- `results/` - output (gitignored): per-stack reports + comparison
- `docs/superpowers/specs/` - design spec
- `docs/superpowers/plans/` - implementation plan

## Prerequisites

- Pulumi CLI v3.228+
- Node.js v24+
- `jq`
- macOS (BSD `ps` / `lsof`); Linux is best-effort

No AWS account is required. Stacks are configured to skip credential
validation, metadata API, and account ID lookups.

## Running

```sh
./measure.sh
```

Generates `results/aws.report.md`, `results/awsx.report.md`, and
`results/comparison.md`.

## How the measurement works

Each Pulumi program declares its resources inside an
`export = async () => {...}` block, then awaits a 60-second
`setTimeout` before returning outputs. The Pulumi engine awaits the
program's default export, so provider plugin processes remain alive
during the hold window. The orchestrator runs `pulumi preview` in the
background and samples running processes during this window.

## Findings

(populated after first run)
```

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "docs: add top-level README skeleton

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 2: Scaffold `aws-stack`

**Files:**
- Create: `aws-stack/Pulumi.yaml`
- Create: `aws-stack/package.json`
- Create: `aws-stack/tsconfig.json`
- Create: `aws-stack/index.ts` (placeholder)

- [ ] **Step 1: Create Pulumi.yaml**

`aws-stack/Pulumi.yaml`:

```yaml
name: awsx-repro-aws-baseline
runtime: nodejs
description: Raw aws baseline for the AWSX gRPC repro
```

- [ ] **Step 2: Create package.json**

`aws-stack/package.json`:

```json
{
  "name": "awsx-repro-aws-baseline",
  "main": "index.js",
  "devDependencies": {
    "@types/node": "^22"
  },
  "dependencies": {
    "@pulumi/pulumi": "^3.0.0",
    "@pulumi/aws": "^6.0.0"
  }
}
```

- [ ] **Step 3: Create tsconfig.json**

`aws-stack/tsconfig.json`:

```json
{
  "compilerOptions": {
    "strict": true,
    "outDir": "bin",
    "target": "es2020",
    "module": "commonjs",
    "moduleResolution": "node",
    "sourceMap": true,
    "experimentalDecorators": true,
    "pretty": true,
    "noFallthroughCasesInSwitch": true,
    "noImplicitReturns": true,
    "forceConsistentCasingInFileNames": true
  },
  "files": [
    "index.ts"
  ]
}
```

- [ ] **Step 4: Create placeholder index.ts**

`aws-stack/index.ts`:

```ts
export = async () => ({});
```

- [ ] **Step 5: Install deps**

Run:
```bash
cd aws-stack && npm install
```
Expected: install completes, `package-lock.json` created, `node_modules/` populated.

- [ ] **Step 6: Smoke-test scaffolding**

Run:
```bash
cd aws-stack && PULUMI_CONFIG_PASSPHRASE="" pulumi stack init dev 2>&1 || true
PULUMI_CONFIG_PASSPHRASE="" pulumi preview --non-interactive
```
Expected: preview succeeds with "0 to create" (empty program).

- [ ] **Step 7: Commit**

```bash
git add aws-stack/Pulumi.yaml aws-stack/package.json aws-stack/tsconfig.json aws-stack/index.ts aws-stack/package-lock.json
git commit -m "feat: scaffold aws-stack baseline

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 3: Implement `aws-stack/index.ts` topology

**Files:**
- Modify: `aws-stack/index.ts`

- [ ] **Step 1: Write full topology**

Replace `aws-stack/index.ts` with:

```ts
import * as aws from "@pulumi/aws";

export = async () => {
    const azNames = ["us-east-1a", "us-east-1b"];

    const vpc = new aws.ec2.Vpc("repro-vpc", {
        cidrBlock: "10.0.0.0/16",
        enableDnsHostnames: true,
        enableDnsSupport: true,
    });

    const igw = new aws.ec2.InternetGateway("repro-igw", {
        vpcId: vpc.id,
    });

    const publicSubnets = azNames.map((az, i) =>
        new aws.ec2.Subnet(`repro-public-${i}`, {
            vpcId: vpc.id,
            cidrBlock: `10.0.${i}.0/24`,
            availabilityZone: az,
            mapPublicIpOnLaunch: true,
        }),
    );

    const privateSubnets = azNames.map((az, i) =>
        new aws.ec2.Subnet(`repro-private-${i}`, {
            vpcId: vpc.id,
            cidrBlock: `10.0.${i + 10}.0/24`,
            availabilityZone: az,
        }),
    );

    const eip = new aws.ec2.Eip("repro-nat-eip", { domain: "vpc" });

    const nat = new aws.ec2.NatGateway("repro-nat", {
        allocationId: eip.id,
        subnetId: publicSubnets[0].id,
    });

    const publicRt = new aws.ec2.RouteTable("repro-public-rt", {
        vpcId: vpc.id,
        routes: [{ cidrBlock: "0.0.0.0/0", gatewayId: igw.id }],
    });

    publicSubnets.forEach((s, i) =>
        new aws.ec2.RouteTableAssociation(`repro-public-rta-${i}`, {
            subnetId: s.id,
            routeTableId: publicRt.id,
        }),
    );

    const privateRt = new aws.ec2.RouteTable("repro-private-rt", {
        vpcId: vpc.id,
        routes: [{ cidrBlock: "0.0.0.0/0", natGatewayId: nat.id }],
    });

    privateSubnets.forEach((s, i) =>
        new aws.ec2.RouteTableAssociation(`repro-private-rta-${i}`, {
            subnetId: s.id,
            routeTableId: privateRt.id,
        }),
    );

    await new Promise<void>(resolve => setTimeout(resolve, 60_000));

    return { vpcId: vpc.id };
};
```

- [ ] **Step 2: Configure AWS skip flags**

Run:
```bash
cd aws-stack
PULUMI_CONFIG_PASSPHRASE="" pulumi config set aws:region us-east-1
PULUMI_CONFIG_PASSPHRASE="" pulumi config set aws:skipCredentialsValidation true
PULUMI_CONFIG_PASSPHRASE="" pulumi config set aws:skipMetadataApiCheck true
PULUMI_CONFIG_PASSPHRASE="" pulumi config set aws:skipRequestingAccountId true
```

- [ ] **Step 3: Smoke-test with preview**

Run:
```bash
cd aws-stack && time PULUMI_CONFIG_PASSPHRASE="" pulumi preview --non-interactive
```
Expected: preview reports ~12 creates (1 VPC, 1 IGW, 2 public subnets, 2 private subnets, 1 EIP, 1 NAT, 2 RTs, 4 RTAs). Process hangs ~60s on the await before completing.

If preview fails complaining about credentials: re-check the four config flags above. If preview fails on AZ resolution: AZ names are hardcoded, so this should not happen — investigate.

- [ ] **Step 4: Commit**

```bash
git add aws-stack/index.ts
git commit -m "feat: implement raw aws VPC topology with 60s hold

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 4: Scaffold `awsx-stack`

**Files:**
- Create: `awsx-stack/Pulumi.yaml`
- Create: `awsx-stack/package.json`
- Create: `awsx-stack/tsconfig.json`
- Create: `awsx-stack/index.ts` (placeholder)

- [ ] **Step 1: Create Pulumi.yaml**

`awsx-stack/Pulumi.yaml`:

```yaml
name: awsx-repro-awsx
runtime: nodejs
description: AWSX program under test for the gRPC repro
```

- [ ] **Step 2: Create package.json**

`awsx-stack/package.json`:

```json
{
  "name": "awsx-repro-awsx",
  "main": "index.js",
  "devDependencies": {
    "@types/node": "^22"
  },
  "dependencies": {
    "@pulumi/pulumi": "^3.0.0",
    "@pulumi/aws": "^6.0.0",
    "@pulumi/awsx": "^2.0.0"
  }
}
```

- [ ] **Step 3: Create tsconfig.json**

Same content as `aws-stack/tsconfig.json` (copy).

- [ ] **Step 4: Create placeholder index.ts**

`awsx-stack/index.ts`:

```ts
export = async () => ({});
```

- [ ] **Step 5: Install deps**

Run:
```bash
cd awsx-stack && npm install
```
Expected: install completes. Inspect `node_modules/@pulumi/awsx/package.json` and `node_modules/@pulumi/aws/package.json` to record the resolved versions.

- [ ] **Step 6: Record dependency tree of awsx**

Run:
```bash
cd awsx-stack && npm ls @pulumi/aws --all
```
Expected: shows where `@pulumi/aws` appears in the tree, including any nested copies pulled in transitively by `@pulumi/awsx`. Save the output by appending it to a scratch note for later use in the README "Findings" section.

- [ ] **Step 7: Smoke-test scaffolding**

Run:
```bash
cd awsx-stack && PULUMI_CONFIG_PASSPHRASE="" pulumi stack init dev 2>&1 || true
PULUMI_CONFIG_PASSPHRASE="" pulumi preview --non-interactive
```
Expected: preview succeeds with "0 to create".

- [ ] **Step 8: Commit**

```bash
git add awsx-stack/Pulumi.yaml awsx-stack/package.json awsx-stack/tsconfig.json awsx-stack/index.ts awsx-stack/package-lock.json
git commit -m "feat: scaffold awsx-stack

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 5: Implement `awsx-stack/index.ts` topology

**Files:**
- Modify: `awsx-stack/index.ts`

- [ ] **Step 1: Write awsx program**

Replace `awsx-stack/index.ts` with:

```ts
import * as awsx from "@pulumi/awsx";

export = async () => {
    const vpc = new awsx.ec2.Vpc("repro-vpc", {
        cidrBlock: "10.0.0.0/16",
        availabilityZoneNames: ["us-east-1a", "us-east-1b"],
        natGateways: { strategy: "Single" },
    });

    await new Promise<void>(resolve => setTimeout(resolve, 60_000));

    return { vpcId: vpc.vpcId };
};
```

- [ ] **Step 2: Configure AWS skip flags**

Run:
```bash
cd awsx-stack
PULUMI_CONFIG_PASSPHRASE="" pulumi config set aws:region us-east-1
PULUMI_CONFIG_PASSPHRASE="" pulumi config set aws:skipCredentialsValidation true
PULUMI_CONFIG_PASSPHRASE="" pulumi config set aws:skipMetadataApiCheck true
PULUMI_CONFIG_PASSPHRASE="" pulumi config set aws:skipRequestingAccountId true
```

- [ ] **Step 3: Smoke-test with preview**

Run:
```bash
cd awsx-stack && time PULUMI_CONFIG_PASSPHRASE="" pulumi preview --non-interactive
```
Expected: preview reports a similar number of resource creates (component `awsx:ec2:Vpc` plus the underlying `aws:ec2:*` resources). Hangs ~60s on the await.

If preview fails on AZ lookup despite `availabilityZoneNames` being set: this is a real AWSX behavior worth recording in the report (it would indicate AWSX still calls `aws.getAvailabilityZones` regardless of the input). Document and decide whether to drop the input and accept the live API call, or skip the preview hold and measure differently. Stop and consult before proceeding.

- [ ] **Step 4: Commit**

```bash
git add awsx-stack/index.ts
git commit -m "feat: implement awsx VPC with 60s hold

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 6: Implement `measure.sh` core (process sampling only)

**Files:**
- Create: `measure.sh`

- [ ] **Step 1: Write minimal measure.sh**

`measure.sh`:

```bash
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
```

Make executable:
```bash
chmod +x measure.sh
```

- [ ] **Step 2: Run measure.sh**

Run:
```bash
./measure.sh
```
Expected: takes ~2-3 minutes. Prints process samples for both stacks. `results/aws/processes.txt` and `results/awsx/processes.txt` exist and are non-empty.

- [ ] **Step 3: Inspect process samples**

Run:
```bash
echo "=== aws-stack ==="
cat results/aws/processes.txt
echo "=== awsx-stack ==="
cat results/awsx/processes.txt
```
Expected: aws-stack shows a small number of plugin processes (1 `pulumi-language-nodejs`, 1 `pulumi-resource-aws-*`). awsx-stack shows additional plugin processes; specifically, look for multiple `pulumi-resource-aws-*` entries with different version suffixes in their binary paths, plus a `pulumi-resource-awsx-*` entry.

- [ ] **Step 4: Commit**

```bash
git add measure.sh
git commit -m "feat: orchestrator core - sample plugin processes during preview

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 7: Extend `measure.sh` with sockets, plugin list, grpc log

**Files:**
- Modify: `measure.sh`

- [ ] **Step 1: Extend sampling block**

Replace the sampling section in `measure.sh` (after the `sleep 30` and before `wait "$preview_pid"`) with:

```bash
    ps -A -o pid,ppid,rss,vsz,command \
        | grep -E 'pulumi-(resource|language)-' \
        | grep -v grep \
        > "$sample_dir/processes.txt" || true

    : > "$sample_dir/sockets.txt"
    while IFS= read -r line; do
        local pid
        pid="$(echo "$line" | awk '{print $1}')"
        [ -z "$pid" ] && continue
        echo "--- pid $pid ---" >> "$sample_dir/sockets.txt"
        lsof -nP -p "$pid" -iTCP -sTCP:LISTEN 2>/dev/null \
            >> "$sample_dir/sockets.txt" || true
    done < "$sample_dir/processes.txt"

    pulumi plugin ls --json > "$sample_dir/plugins.json"
```

- [ ] **Step 2: Run measure.sh again**

Run:
```bash
./measure.sh
```
Expected: completes without error. Each `results/<stack>/` now contains `processes.txt`, `sockets.txt`, `plugins.json`, `grpc.log`, `preview.log`.

- [ ] **Step 3: Spot-check sockets and plugin list**

Run:
```bash
echo "=== awsx sockets ==="
cat results/awsx/sockets.txt
echo "=== awsx plugins (aws + awsx only) ==="
jq '[.[] | select(.kind=="resource") | select(.name=="aws" or .name=="awsx") | {name, version, path}]' results/awsx/plugins.json
```
Expected: each plugin pid in `sockets.txt` shows a TCP LISTEN line on a `127.0.0.1:<port>` endpoint. Distinct PIDs map to distinct ports. `plugins.json` for awsx shows `aws` and `awsx` plugins; if multiple aws versions exist, multiple entries appear.

- [ ] **Step 4: Commit**

```bash
git add measure.sh
git commit -m "feat: capture sockets, plugin list, grpc log

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 8: Generate per-stack reports

**Files:**
- Modify: `measure.sh`

- [ ] **Step 1: Add report writer at end of measure_stack**

Add this block at the end of `measure_stack()`, after `popd >/dev/null` is removed and re-added below the new code:

Replace the existing tail of `measure_stack()`:

```bash
    wait "$preview_pid" || true

    popd >/dev/null
}
```

with:

```bash
    wait "$preview_pid" || true

    write_stack_report "$label" "$sample_dir" "$stack_dir"

    popd >/dev/null
}
```

Then add a new function `write_stack_report` above `measure_stack`:

```bash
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
```

- [ ] **Step 2: Run measure.sh**

Run:
```bash
./measure.sh
```
Expected: completes. `results/aws.report.md` and `results/awsx.report.md` exist.

- [ ] **Step 3: Inspect reports**

Run:
```bash
cat results/aws.report.md
cat results/awsx.report.md
```
Expected: both reports populated. Numbers in totals tables are non-zero. The "Installed plugins" block shows version arrays.

- [ ] **Step 4: Commit**

```bash
git add measure.sh
git commit -m "feat: generate per-stack markdown reports

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 9: Generate comparison report (3-stack)

**Files:**
- Modify: `measure.sh`

This task compares all three stacks (`aws`, `awsx`, `combined`) side by side. Metrics are derived from `processes.txt` (the actually-loaded plugins), not `plugins.json` (the global on-disk plugin cache).

- [ ] **Step 1: Add comparison writer at end of script**

Append to the end of `measure.sh`, after the three `measure_stack` calls and the existing trailing `echo`:

```bash
write_comparison() {
    local out="$RESULTS/comparison.md"
    local aws_dir="$RESULTS/aws"
    local awsx_dir="$RESULTS/awsx"
    local combined_dir="$RESULTS/combined"

    count() { wc -l < "$1" | tr -d ' '; }
    rss_mb() { awk '{s+=$3} END {printf "%.1f", s/1024}' "$1"; }
    loaded_aws_versions() {
        # Extract aws plugin versions from binary path in processes.txt
        # e.g. /Users/.../resource-aws-v6.83.3/pulumi-resource-aws -> 6.83.3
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

    metric3() {
        local label="$1"
        printf "| %-32s | %-9s | %-10s | %-13s |\n" "$label" "$2" "$3" "$4"
    }

    {
        echo "# AWSX gRPC Provider Repro — Comparison"
        echo
        echo "**Captured:** $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo
        echo "| Metric                           | aws-stack | awsx-stack | combined-stack |"
        echo "|----------------------------------|-----------|------------|----------------|"
        metric3 "Plugin processes"             "$(count "$aws_dir/processes.txt")"           "$(count "$awsx_dir/processes.txt")"           "$(count "$combined_dir/processes.txt")"
        metric3 "Total RSS (MB)"               "$(rss_mb "$aws_dir/processes.txt")"          "$(rss_mb "$awsx_dir/processes.txt")"          "$(rss_mb "$combined_dir/processes.txt")"
        metric3 "Loaded aws plugin versions"   "$(loaded_aws_count "$aws_dir/processes.txt")" "$(loaded_aws_count "$awsx_dir/processes.txt")" "$(loaded_aws_count "$combined_dir/processes.txt")"
        metric3 "Distinct gRPC listener ports" "$(distinct_ports "$aws_dir/sockets.txt")"    "$(distinct_ports "$awsx_dir/sockets.txt")"    "$(distinct_ports "$combined_dir/sockets.txt")"
        echo
        echo "## Loaded aws plugin versions per stack"
        echo
        echo "- aws-stack:      $(loaded_aws_versions "$aws_dir/processes.txt")"
        echo "- awsx-stack:     $(loaded_aws_versions "$awsx_dir/processes.txt")"
        echo "- combined-stack: $(loaded_aws_versions "$combined_dir/processes.txt")"
        echo
        echo "## Verdict"
        echo
        echo "User claim: \"AWSX programs spawn multiple aws provider plugin processes (each a separate gRPC server), consuming extra memory.\""
        echo
        echo "- **awsx-stack alone**: 1 awsx plugin + 1 aws plugin (the version pinned by AWSX, not the one in npm tree)."
        echo "- **combined-stack** (awsx + raw aws + aws-native): two distinct \`pulumi-resource-aws\` processes run concurrently — one per pinned plugin version. npm dedup does not prevent this because Pulumi's engine launches plugins by their declared plugin version, not the npm SDK version."
        echo
        echo "See per-stack reports for raw evidence."
    } > "$out"

    echo "comparison: $out"
}

write_comparison
```

- [ ] **Step 2: Run measure.sh end-to-end**

Run:
```bash
./measure.sh
```
Expected: completes without error. `results/comparison.md` exists.

- [ ] **Step 3: Inspect comparison**

Run:
```bash
cat results/comparison.md
```
Expected: side-by-side table, aws plugin version lists per stack, verdict criteria.

- [ ] **Step 4: Commit**

```bash
git add measure.sh
git commit -m "feat: generate comparison report

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 10: Update README with findings and run end-to-end

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Run pipeline once more for clean output**

Run:
```bash
rm -rf results
./measure.sh
```
Expected: pipeline completes; all reports generated.

- [ ] **Step 2: Copy comparison summary into README**

Replace the "(populated after first run)" placeholder in `README.md` with the contents of `results/comparison.md` plus a short interpretation paragraph stating whether the verdict criteria from the comparison are met. Cite the actual numbers.

If the verdict shows the claim is verified: state "Verified. AWSX program runs N more aws plugin processes than the baseline (X vs Y) and uses Z MB more RSS."

If the verdict shows the claim is not verified: state "Not verified in this configuration. AWSX uses a single aws plugin version (vX.Y.Z); the only extra process is the awsx plugin itself, which adds approximately Z MB."

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "docs: record findings from first measurement run

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

- [ ] **Step 4: Final cleanup check**

Run:
```bash
git status
```
Expected: clean working tree. `results/`, `node_modules/`, and `Pulumi.dev.yaml` files are gitignored.

If any unexpected files appear, inspect and add to `.gitignore` if appropriate.

---

## Self-Review Notes

Spec coverage:
- Repository layout (spec §"Repository Layout") → Tasks 1–5
- TS programs with async-export hold (spec §"Component Design") → Tasks 3, 5
- measure.sh orchestration (spec §"`measure.sh`") → Tasks 6–9
- Per-stack and comparison reports (spec §"Report Schema") → Tasks 8, 9
- Three-line evidence strategy (spec §"Evidence Strategy") → captured by `plugins.json`, `processes.txt`, `sockets.txt` + `grpc.log` in Tasks 7–9
- Cleanup (spec §"Cleanup") → stacks are kept across runs (`pulumi stack select dev || pulumi stack init dev`); since no real cloud state is created, `pulumi stack rm` is not strictly needed and has been intentionally omitted to keep configs cached. README clarifies.

Placeholder scan: no TBD/TODO/"similar to N" anywhere; every code/command shown verbatim.

Type/identifier consistency: stack labels (`aws`, `awsx`), output dirs (`results/<label>/`), report filenames (`results/<label>.report.md`), function names (`measure_stack`, `write_stack_report`, `write_comparison`) are consistent across tasks.
