#!/usr/bin/env bash
#
# Install Chaos Mesh (this is how we'll introduce realistic inter-node latencies
# and failure scenarios).

set -euo pipefail

CHAOS_MESH_VERSION="${CHAOS_MESH_VERSION:-2.8.3}"

helm repo add chaos-mesh https://charts.chaos-mesh.org >/dev/null
helm repo update chaos-mesh >/dev/null

helm upgrade --install chaos-mesh chaos-mesh/chaos-mesh \
  --namespace chaos-mesh \
  --create-namespace \
  --version "${CHAOS_MESH_VERSION}" \
  --set chaosDaemon.runtime=containerd \
  --set chaosDaemon.socketPath=/run/k3s/containerd/containerd.sock \
  --wait

kubectl -n chaos-mesh get pods
