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
