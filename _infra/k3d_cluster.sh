#!/usr/bin/env bash
#
# Spin up a k3d cluster with ports exposed, ready for load balancing.

k3d cluster create local \
  --registry-use k3d-mirror:5000 \
  --registry-config "$(dirname "$0")/registries.yaml" \
  --api-port 6550 \
  -p "26257:26257@loadbalancer" \
  -p "8080:8080@loadbalancer" \
  -p "1521:1521@loadbalancer" \
  -p "5432:5432@loadbalancer" \
  -p "5433:5433@loadbalancer" \
  --agents 2 \
  --runtime-ulimit nofile=1048576:1048576 \
  --k3s-node-label "topology.kubernetes.io/region=local@server:0" \
  --k3s-node-label "topology.kubernetes.io/region=local@agent:0" \
  --k3s-node-label "topology.kubernetes.io/region=local@agent:1" \
  --k3s-node-label "topology.kubernetes.io/zone=a@server:0" \
  --k3s-node-label "topology.kubernetes.io/zone=b@agent:0" \
  --k3s-node-label "topology.kubernetes.io/zone=c@agent:1" \
  --k3s-arg "--kubelet-arg=eviction-hard=nodefs.available<2%@all" \
  --k3s-arg "--kubelet-arg=eviction-minimum-reclaim=nodefs.available=500Mi@all"

kubectl config use-context k3d-local
