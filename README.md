# AWSX Memory Consumption Repro

Repro and measurement for the claim that Pulumi programs using AWSX
spawn multiple `aws` provider plugin processes (each a separate gRPC
server) and consume more memory than equivalent programs using the raw
`aws` provider.

## Layout

- `aws-stack/` - baseline: VPC topology written with raw `@pulumi/aws`
- `awsx-stack/` - uses `@pulumi/awsx` (`awsx.ec2.Vpc`)
- `combined-stack/` - mixes `@pulumi/awsx` + `@pulumi/aws` (raw `aws.s3.Bucket`) + `@pulumi/aws-native` (`awsNative.s3.Bucket`)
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

Generates `results/aws.report.md`, `results/awsx.report.md`,
`results/combined.report.md`, and `results/comparison.md`.

## How the measurement works

Each Pulumi program declares its resources inside an
`export = async () => {...}` block, then awaits a 60-second
`setTimeout` before returning outputs. The Pulumi engine awaits the
program's default export, so provider plugin processes remain alive
during the hold window. The orchestrator runs `pulumi preview` in the
background and samples running processes during this window.

## Findings

Run on macOS arm64 (Darwin 25.2.0), Pulumi v3.228.0, Node v24.12.0,
`@pulumi/awsx@2.22.0`, `@pulumi/aws@6.83.3`, `@pulumi/aws-native@1.62.0`.
RSS values are sampled during steady-state preview hold; they vary
~10-30% between runs depending on system pressure.

| Metric                       | aws-stack | awsx-stack | combined-stack |
|------------------------------|-----------|------------|----------------|
| Plugin processes             | 2         | 3          | 5              |
| Total RSS (MB)               | 161-245   | 175-176    | 339-505        |
| Loaded aws plugin versions   | 1 (6.83.3)| 1 (6.66.3) | 2 (6.66.3, 6.83.3) |
| Distinct gRPC listener ports | 3         | 4          | 6              |

### Verified: AWSX adds a separate plugin process

`awsx-stack` runs one extra plugin process (`pulumi-resource-awsx`) on
top of the baseline `pulumi-resource-aws` process. Each plugin is a
separate OS process with its own gRPC server on a distinct loopback
TCP port. Confirmed via `ps`, `lsof -a -p <pid> -iTCP -sTCP:LISTEN`,
and `PULUMI_DEBUG_GRPC` log.

### Verified: AWSX loads a different aws plugin version than npm resolves

`@pulumi/awsx@2.22.0` declares a transitive dependency on
`@pulumi/aws@6.83.3` (the same as the direct dep), and npm dedupes the
SDK to a single copy. But the *plugin* binary that AWSX is built
against is `pulumi-resource-aws@6.66.3`. The Pulumi engine launches
the plugin version each provider declares, not the npm SDK version.
So `awsx-stack` runs `aws-v6.66.3` while `aws-stack` runs `aws-v6.83.3`
- different plugin versions for the "same" SDK dependency.

### Verified: Multiple aws plugin versions run concurrently when both AWSX and raw aws are used

This is the user's original claim. `combined-stack` imports
`@pulumi/awsx` (which pins aws-v6.66.3 internally) and
`@pulumi/aws` (which uses aws-v6.83.3 directly), and creates resources
through both. The engine launches two `pulumi-resource-aws` processes
concurrently - one for each pinned plugin version - in addition to
the `pulumi-resource-awsx` and `pulumi-resource-aws-native` processes.

```
pulumi-language-nodejs                 ~19 MB
pulumi-resource-awsx-v2.22.0           ~26-66 MB
pulumi-resource-aws-native-v1.62.0     ~25 MB
pulumi-resource-aws-v6.66.3            ~134-252 MB   <-- pinned by awsx
pulumi-resource-aws-v6.83.3            ~146 MB       <-- direct user import
```

The two aws processes alone account for ~280-400 MB of RSS, more than
double the single-aws baseline.

### Implication

Programs that mix AWSX with direct `@pulumi/aws` resources (a common
real-world pattern: AWSX components for VPC/ECS scaffolding alongside
hand-written aws resources for things AWSX doesn't cover) pay the
memory cost of running the aws provider plugin twice. Aligning
versions in the npm tree does not help, because the engine selects
plugin versions from each provider's declared plugin spec, not from
the npm SDK.

### Reproducing yourself

```sh
./measure.sh
cat results/comparison.md
```
