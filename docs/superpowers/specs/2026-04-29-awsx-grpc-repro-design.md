# AWSX Multi-Provider gRPC Repro - Design

**Date:** 2026-04-29
**Status:** Approved (pending user spec review)

## Problem Statement

A Pulumi user reports that programs using the AWSX provider transitively depend on multiple versions of the `aws` provider. The Pulumi engine launches each provider plugin as a separate OS process exposing a gRPC server, so multiple `aws` provider versions in the dependency graph result in multiple concurrently-running provider plugin processes, each consuming memory.

This repro must:

1. Reproduce the dependency situation in a minimal program.
2. Verify whether multiple `aws` provider plugin processes are spawned (each with its own gRPC server on a distinct loopback TCP port).
3. Measure the memory overhead and compare against a baseline that uses only the raw `aws` provider.

## Goals

- Provide a self-contained repro that any engineer can run with Node.js + Pulumi installed (no real AWS account, no spend).
- Produce a comparison report (`results/comparison.md`) with concrete numbers: process count, total RSS, distinct `aws` plugin versions, distinct gRPC ports.
- Capture three independent lines of evidence for the "multiple gRPC servers" claim: `pulumi plugin ls`, OS process listing, and `PULUMI_DEBUG_GRPC` log analysis.

## Non-Goals

- Fixing or working around the issue.
- Running real AWS API calls or creating real cloud resources.
- Coverage across multiple Pulumi language SDKs (TypeScript only).
- CI integration.
- Long-term tracking / regression suite.

## Approach

Two side-by-side TypeScript Pulumi programs share the same shape (one VPC with NAT). The AWSX program uses `awsx.ec2.Vpc`; the baseline uses `aws.ec2.Vpc` with manually declared subnets and NAT to keep the resource graph comparable. A shell orchestrator runs `pulumi preview` on each, holds the language host alive long enough to sample the running processes, captures evidence, and writes a markdown report.

Holding the language host alive: each program uses Pulumi's `export = async () => {...}` entry pattern. Inside the async function, after declaring resources, the program awaits a 60-second `setTimeout` before returning its outputs. The Pulumi engine awaits the program's default export, so provider plugin processes stay running during this window. This is preferred over top-level await to avoid tsconfig/ESM coupling.

Avoiding AWS calls: stack config sets `aws:skipCredentialsValidation`, `aws:skipMetadataApiCheck`, and `aws:skipRequestingAccountId` to true, plus a fake `aws:region`. `pulumi preview` does not make real AWS API calls under these flags for resources that are net-new (no refresh needed for unmanaged state).

## Repository Layout

```
awsx-memory-consumptopm/
├── README.md
├── .gitignore
├── measure.sh
├── awsx-stack/
│   ├── Pulumi.yaml
│   ├── package.json
│   ├── tsconfig.json
│   └── index.ts
├── aws-stack/
│   ├── Pulumi.yaml
│   ├── package.json
│   ├── tsconfig.json
│   └── index.ts
├── docs/superpowers/specs/
│   └── 2026-04-29-awsx-grpc-repro-design.md   # this file
└── results/                                    # gitignored output
    ├── awsx.report.md
    ├── aws.report.md
    └── comparison.md
```

## Component Design

### `awsx-stack/index.ts`

```ts
import * as awsx from "@pulumi/awsx";

export = async () => {
    const vpc = new awsx.ec2.Vpc("repro-vpc", {
        numberOfAvailabilityZones: 2,
        natGateways: { strategy: "Single" },
    });
    await new Promise<void>(resolve => setTimeout(resolve, 60_000));
    return { vpcId: vpc.vpcId };
};
```

### `aws-stack/index.ts`

Mirrors the AWSX-produced topology with raw `aws` resources: one VPC, public + private subnets across 2 AZs, IGW, single NAT gateway, route tables. Same 60-second hold at the end.

```ts
import * as aws from "@pulumi/aws";

export = async () => {
    const vpc = new aws.ec2.Vpc("repro-vpc", { cidrBlock: "10.0.0.0/16" });
    // subnets, IGW, NAT, route tables declared here in implementation
    await new Promise<void>(resolve => setTimeout(resolve, 60_000));
    return { vpcId: vpc.id };
};
```

### `measure.sh`

Bash orchestrator. For each stack directory it:

1. `cd` into the stack dir; `npm install`.
2. `export PULUMI_CONFIG_PASSPHRASE=""`.
3. `pulumi stack init dev` (idempotent: ignore "already exists").
4. `pulumi config set aws:region us-east-1`.
5. `pulumi config set aws:skipCredentialsValidation true`.
6. `pulumi config set aws:skipMetadataApiCheck true`.
7. `pulumi config set aws:skipRequestingAccountId true`.
8. Start preview in background: `PULUMI_DEBUG_GRPC=$PWD/grpc.log pulumi preview --non-interactive > preview.log 2>&1 &`. Capture PID.
9. `sleep 30` — let plugins boot and idle.
10. Snapshot:
    - `ps -A -o pid,ppid,rss,vsz,command | grep -E 'pulumi-(resource|language)-' | grep -v grep` → `processes.txt`
    - For each plugin PID: `lsof -nP -p $pid -iTCP -sTCP:LISTEN` → `sockets.txt`
    - `pulumi plugin ls --json` → `plugins.json`
11. Wait for the preview process to exit (the 60s hold elapses).
12. Parse `grpc.log` to extract distinct gRPC server endpoints/ports per provider.
13. Generate `results/<stack>.report.md`.
14. `pulumi stack rm dev -y -f`.

After both stacks complete, compare and write `results/comparison.md`.

### Report Schema

Each per-stack report contains:

- **Stack name**, **timestamp**, **OS / Pulumi / Node versions**.
- **Installed plugins** table (from `pulumi plugin ls`): name, kind, version.
- **Running plugin processes during preview**: PID, RSS (MB), command (binary path reveals plugin + version).
- **gRPC listeners**: PID → loopback port.
- **PULUMI_DEBUG_GRPC analysis**: distinct provider endpoints observed.
- **Totals**: process count, total RSS (MB), distinct `aws` plugin versions, distinct gRPC ports.

`comparison.md` is a side-by-side delta:

| Metric                    | aws-stack | awsx-stack | Delta |
|---------------------------|-----------|------------|-------|
| Provider processes        | N         | M          | +X    |
| Total RSS (MB)            | A         | B          | +Δ    |
| Distinct aws versions     | 1         | K          | +K-1  |
| Distinct gRPC ports       | P1        | P2         | +Δ    |

Plus a quoted excerpt of `pulumi plugin ls` for each stack as primary evidence.

## Evidence Strategy ("Multiple gRPC Servers" Claim)

Three independent signals; the claim is verified if all three agree:

1. **`pulumi plugin ls`**: shows multiple `aws` plugin versions installed for the AWSX stack but only one for the baseline.
2. **OS process listing**: during preview, `ps` shows multiple concurrently-running `pulumi-resource-aws-*` plugin binaries for AWSX. Each has its own PID and RSS.
3. **`PULUMI_DEBUG_GRPC` log**: each plugin process registers its gRPC server on a distinct `127.0.0.1:<port>` endpoint. The log records every gRPC call with its target endpoint, giving a definitive count of distinct provider gRPC servers contacted by the engine during preview.

If `pulumi plugin ls` shows only a single `aws` version even on the AWSX stack, the user's claim is wrong as stated and the report says so explicitly. The metric still captures whatever overhead AWSX does add (its own plugin process, its dependency on a single aws version, etc.).

## Risks and Mitigations

- **Plugin processes exit before measurement**: mitigated by the 60-second top-level Promise hold.
- **`aws:skipCredentialsValidation` insufficient to prevent network calls**: if preview fails, fall back to setting `AWS_ACCESS_KEY_ID=fake AWS_SECRET_ACCESS_KEY=fake` env vars and document.
- **AWSX may not actually pull multiple aws versions in current releases**: outcome documented honestly; report still captures whatever overhead exists.
- **macOS-specific tools (`lsof`, `ps` flags)**: repro is developed on Darwin per environment; portability to Linux is best-effort only and noted in the README.

## Versions Pinned for the Repro

- `@pulumi/awsx`: latest at run time (logged in report).
- `@pulumi/aws`: latest at run time (logged in report).
- `@pulumi/pulumi`: latest at run time.
- Node: as available in user environment (currently v24.12.0).
- Pulumi CLI: as available (currently v3.228.0).

Exact versions are recorded in each report.

## Cleanup

`measure.sh` runs `pulumi stack rm dev -y -f` per stack at end. No real cloud state is created, so no AWS-side cleanup is needed.
