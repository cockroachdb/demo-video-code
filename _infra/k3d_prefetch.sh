#!/usr/bin/env bash
#
# Pull every image the demo needs and push it into the local k3d registry.
#
# A demo adds its own images through IMAGES, whitespace-separated:
#
#   IMAGES="docker.io/library/redis:7.4 docker.io/library/nginx:1.29" \
#     _infra/k3d_prefetch.sh

set -euo pipefail

REGISTRY="${REGISTRY:-localhost:5000}"

export CHAOS_MESH_VERSION="${CHAOS_MESH_VERSION:-2.8.3}"

EXTRA_IMAGES="${IMAGES:-}"

IMAGES=(
  docker.io/cockroachdb/cockroach:v26.4.1
  docker.io/library/postgres:18.4-alpine3.23

  docker.io/cockroachdb/cockroachdb-operator-v2:v1.1.0
  docker.io/cockroachdb/cockroachdb-init-container:v1.1.0
  docker.io/cockroachdb/cockroachdb-cert-reloader:v1.1.0

  container-registry.oracle.com/database/free:23.26.3.0-lite

  docker.io/rancher/klipper-helm:v0.9.10-build20251111
  docker.io/rancher/klipper-lb:v0.4.13
  docker.io/rancher/local-path-provisioner:v0.0.32
  docker.io/rancher/mirrored-coredns-coredns:1.13.1
  docker.io/rancher/mirrored-library-busybox:1.36.1
  docker.io/rancher/mirrored-library-traefik:3.5.1
  docker.io/rancher/mirrored-metrics-server:v0.8.0
  docker.io/rancher/mirrored-pause:3.6

  ghcr.io/chaos-mesh/chaos-mesh:v${CHAOS_MESH_VERSION}
  ghcr.io/chaos-mesh/chaos-daemon:v${CHAOS_MESH_VERSION}
  ghcr.io/chaos-mesh/chaos-dashboard:v${CHAOS_MESH_VERSION}
  ghcr.io/chaos-mesh/chaos-coredns:v0.2.8
)

IMAGES+=(${EXTRA_IMAGES})

HOST_IMAGES=(
  docker.io/rancher/k3s:v1.33.6-k3s1
  ghcr.io/k3d-io/k3d-proxy:5.8.3
  ghcr.io/k3d-io/k3d-tools:5.8.3
  docker.io/library/registry:2
  docker.io/library/alpine:3
)

CRDB_VALUES="$(dirname "$0")/values_cockroachdb.yaml"

if [ -f "${CRDB_VALUES}" ]; then
  CRDB_VALUES_IMAGE="$(sed -n 's|^ *name: *\(cockroachdb/cockroach[^ "]*\) *$|\1|p' "${CRDB_VALUES}")"

  if [ -z "$CRDB_VALUES_IMAGE" ]; then
    echo "Couldn't find the CockroachDB image in ${CRDB_VALUES}." >&2
    exit 1
  fi

  if ! printf '%s\n' "${IMAGES[@]}" | grep -qx "docker.io/${CRDB_VALUES_IMAGE}"; then
    echo "${CRDB_VALUES} runs ${CRDB_VALUES_IMAGE}, which isn't in" >&2
    echo "this script's IMAGES list. Add docker.io/${CRDB_VALUES_IMAGE} to it." >&2
    exit 1
  fi
fi

if ! curl -sf "http://${REGISTRY}/v2/" >/dev/null; then
  echo "No registry at ${REGISTRY}. Create it first:"
  echo "  k3d registry create mirror -p 5000 -v ~/.local/share/k3d-registries/mirror:/var/lib/registry"
  exit 1
fi

FORCE="${FORCE:-0}"

have_local() {
  [ "${FORCE}" != "1" ] && docker image inspect "$1" >/dev/null 2>&1
}

have_mirrored() {
  local repo="${1%:*}" tag="${1##*:}"
  [ "${FORCE}" != "1" ] && curl -sfI \
    -H 'Accept: application/vnd.oci.image.index.v1+json' \
    -H 'Accept: application/vnd.oci.image.manifest.v1+json' \
    -H 'Accept: application/vnd.docker.distribution.manifest.list.v2+json' \
    -H 'Accept: application/vnd.docker.distribution.manifest.v2+json' \
    "http://${repo}/manifests/${tag}" >/dev/null 2>&1
}

for image in "${HOST_IMAGES[@]}"; do
  if have_local "${image}"; then
    echo "--- ${image} (already local)"
    continue
  fi
  echo "==> ${image}"
  docker pull --quiet "${image}"
done

for image in "${IMAGES[@]}"; do
  # Strip the registry host, keep the repository path, so the mirrored
  # reference resolves to the same path containerd asks for.
  local_image="${REGISTRY}/${image#*/}"
  
  # The manifest URL wants the repository path without the registry host.
  mirror_path="${REGISTRY}/v2/${image#*/}"

  if have_mirrored "${mirror_path}"; then
    echo "--- ${local_image} (already mirrored)"
    continue
  fi

  if have_local "${image}"; then
    echo "==> ${image} -> ${local_image} (local, push only)"
  else
    echo "==> ${image} -> ${local_image}"
    docker pull --quiet "${image}"
  fi

  docker tag "${image}" "${local_image}"
  docker push --quiet "${local_image}"
done

# The Helm charts are fetched over the network too, so grab them while we can.
if [ -x "$(dirname "$0")/charts.sh" ]; then
  "$(dirname "$0")/charts.sh"
fi

echo
echo "Registry now holds:"
curl -s "http://${REGISTRY}/v2/_catalog" | tr ',' '\n'
