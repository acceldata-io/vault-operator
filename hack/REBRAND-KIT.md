# Rebrand kit

This branch (`feat/rebrand-kit`) holds **only the tooling** to produce a rebranded,
internal build of vault-operator from any upstream release. It does **not** carry an
applied rebrand — the kit is copied onto a fresh branch cut from a chosen tag/branch,
and the rebrand happens there.

Why the CRD rebrand: a CRD is a cluster-scoped singleton. Moving the API group
(`vault.banzaicloud.com` → `vault.acceldata.io`) makes our CRD
(`vaults.vault.acceldata.io`) coexist with an upstream Bank-Vaults install in a shared
cluster. Behavior is unchanged.

## Contents

| File | Purpose |
|------|---------|
| `hack/rebrand-core.sh` | CRD-group rebrand engine (idempotent; `--dry-run` / `--verify` / `--branch`) |
| `hack/rebrand-test.sh` | Local-k8s correctness suite (CRD-level: coexistence, admission, isolation, parity) |
| `hack/rebrand.conf` | Config for this operator (`vault.banzaicloud.com=vault.acceldata.io`) |
| `hack/rebrand.conf.example` | Documented template of all config options |
| `RUNBOOK-image-and-crd.md` | Ops steps to build the linux/amd64 image and emit the CRD |

## Workflow — rebrand a release

Pick the upstream tag/branch to base on (e.g. `v1.24.0`):

```bash
BASE=v1.24.0
BRANCH=feature/rebrand-$BASE

# 1. start from the base (detached)
git fetch --all --tags
git checkout "$BASE"

# 2. bring in the kit from this branch
git checkout feat/rebrand-kit -- \
  hack/rebrand-core.sh hack/rebrand-test.sh hack/rebrand.conf \
  hack/rebrand.conf.example RUNBOOK-image-and-crd.md

# 3. rebrand onto the new branch (creates $BRANCH, applies, commits)
hack/rebrand-core.sh --branch-name "$BRANCH"

# 4. verify
hack/rebrand-core.sh --verify

# 5. (optional) local-cluster correctness checks
hack/rebrand-test.sh --install-old        # add --cleanup afterwards

# 6. push to the internal repo
git push -u <internal-remote> "$BRANCH"
```

Then follow `RUNBOOK-image-and-crd.md` to build the amd64 image and produce the CRD
for the (external) Helm chart team.

## Re-syncing with a newer upstream release

Repeat the workflow with a newer `BASE`. This kit branch stays stable — only bump it
when the **tooling itself** changes (edit the scripts here, commit, done). Rebrand
branches are always cut fresh from a release, so they never drift from the kit.

## Notes

- The API group is compiled into the operator binary via `SchemeGroupVersion`, so the
  operator image must be built from the rebranded branch (see the runbook).
- Cluster-scoped RBAC names also collide in shared clusters — the external chart should
  set a distinct `fullnameOverride` (e.g. `accel-vault-operator`).
- Existing old-group CRs are not migrated (distinct kind, no conversion webhook).
