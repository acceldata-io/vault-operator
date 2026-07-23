# Runbook — Build the Acceldata Vault Operator image (amd64) + CRD

**Audience:** Ops / release engineers.
**Goal:** Produce two artifacts for testing and hand them to the platform/chart team:

1. A **linux/amd64** container image of the vault-operator.
2. The **CRD YAML** (`vaults.vault.acceldata.io`).

> Helm charts are maintained in a **separate repo** — this runbook does **not** deploy
> anything. It only builds the image and emits the CRD file for the chart team to consume.

This build is rebranded so its CRD (`vaults.vault.acceldata.io`) does **not** clash with
an upstream Bank-Vaults install (`vaults.vault.banzaicloud.com`) in a shared cluster.

---

## 0. Prerequisites

| Tool | Needed for | Notes |
|------|-----------|-------|
| `git` | clone | |
| `docker` (with BuildKit / buildx) | build image | Docker 23+ has BuildKit on by default |
| registry access | push image | your internal registry creds (`docker login <registry>`) |
| `make` + Go 1.26+ | **only** if regenerating the CRD | not needed if you use the committed CRD (step 3A) |

The image builds Go **inside** the container (multi-stage Dockerfile with cross-compile
support), so you do **not** need Go installed just to build the image.

---

## 1. Get the code (rebranded branch)

```bash
git clone git@github.com:acceldata-io/vault-operator.git
cd vault-operator
git checkout feature/rebrand-v1.24.0     # rebranded from Bank-Vaults v1.24.0
```

Sanity check — the API group must be `vault.acceldata.io`:

```bash
grep -n 'SchemeGroupVersion' pkg/apis/vault/v1alpha1/groupversion_info.go
# expect: ...Group: "vault.acceldata.io"...
ls deploy/crd/bases/
# expect: vault.acceldata.io_vaults.yaml
```

> ⚠️ The API group is compiled into the operator binary. You **must** build from this
> rebranded branch — an upstream build would watch the wrong group.

---

## 2. Build the linux/amd64 image

Set your registry and tag first:

```bash
export REGISTRY=<your-registry>            # e.g. docker.io/acceldata  or  <account>.dkr.ecr.<region>.amazonaws.com
export IMAGE=vault-operator
export TAG=v1.24.0-acceldata               # pick your convention
export IMAGE_REF="$REGISTRY/$IMAGE:$TAG"
```

### Option A — build and push in one step (recommended, needs registry login)

```bash
docker login "$REGISTRY"
docker buildx build --platform linux/amd64 -t "$IMAGE_REF" --push .
```

### Option B — build locally, then push

```bash
docker buildx build --platform linux/amd64 -t "$IMAGE_REF" --load .
docker push "$IMAGE_REF"
```

### Option C — air-gapped (save to a tar to transfer)

```bash
docker buildx build --platform linux/amd64 -t "$IMAGE_REF" --load .
docker save "$IMAGE_REF" -o vault-operator-$TAG-amd64.tar
# load on the target host with:  docker load -i vault-operator-$TAG-amd64.tar
```

> **On an Apple-Silicon / arm64 host?** `--platform linux/amd64` cross-builds fine
> (the Dockerfile uses `tonistiigi/xx`). If buildx complains about the platform, run
> `docker buildx create --use` once to get a builder that supports it.

---

## 3. Get the CRD YAML

### Option A — use the committed CRD (recommended, no toolchain)

The rebranded CRD is already generated and committed. Just copy it out:

```bash
cp deploy/crd/bases/vault.acceldata.io_vaults.yaml ./vaults.vault.acceldata.io.crd.yaml
```

### Option B — regenerate (only if the API types were changed)

```bash
make gen-manifests
# CRD is written to deploy/crd/bases/vault.acceldata.io_vaults.yaml
git diff --stat        # expect empty — proves the committed CRD matches codegen
```

> If `make gen-manifests` reports `controller-gen: command not found`, run `make deps`
> first (installs pinned tools into `./bin`) and ensure `./bin` is on `PATH`, or just
> use Option A.

---

## 4. Verify the artifacts

```bash
# Image is amd64:
docker buildx imagetools inspect "$IMAGE_REF" | grep -i platform      # linux/amd64
#   (or, if loaded locally)
docker image inspect "$IMAGE_REF" --format 'arch={{.Architecture}} os={{.Os}}'   # arch=amd64 os=linux

# CRD has the rebranded group/name:
grep -E '^  name:|^  group:' vaults.vault.acceldata.io.crd.yaml
# expect:
#   name: vaults.vault.acceldata.io
#   group: vault.acceldata.io
```

Optional smoke test in a throwaway cluster (kind/minikube):

```bash
kubectl apply -f vaults.vault.acceldata.io.crd.yaml
kubectl get crd vaults.vault.acceldata.io          # should be present / Established
kubectl delete -f vaults.vault.acceldata.io.crd.yaml
```

---

## 5. Hand-off

Give the platform / chart team:

| Artifact | Value |
|----------|-------|
| Image | `$IMAGE_REF` (linux/amd64) — e.g. `docker.io/acceldata/vault-operator:v1.24.0-acceldata` |
| CRD | `vaults.vault.acceldata.io.crd.yaml` |
| Source | `acceldata-io/vault-operator` @ `feature/rebrand-v1.24.0` |

Notes for the chart team (the external Helm chart):

- Point the operator image at `$IMAGE_REF`.
- Ship the CRD above (or install it out-of-band).
- **Use a distinct release / `fullnameOverride`** (e.g. `accel-vault-operator`) so the
  operator's cluster-scoped RBAC (`ClusterRole`/`ClusterRoleBinding`) doesn't collide
  with an existing upstream install in a shared cluster.
- Existing old-group CRs (`vaults.vault.banzaicloud.com`) are **not** migrated — this is
  a distinct kind. Fresh installs are clean; for a cutover, re-create CRs under
  `apiVersion: vault.acceldata.io/v1alpha1`.

---

## Quick reference (copy-paste)

```bash
git clone git@github.com:acceldata-io/vault-operator.git && cd vault-operator
git checkout feature/rebrand-v1.24.0

export IMAGE_REF=<your-registry>/vault-operator:v1.24.0-acceldata
docker login <your-registry>
docker buildx build --platform linux/amd64 -t "$IMAGE_REF" --push .

cp deploy/crd/bases/vault.acceldata.io_vaults.yaml ./vaults.vault.acceldata.io.crd.yaml
```
