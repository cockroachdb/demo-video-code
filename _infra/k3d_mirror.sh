#!/usr/bin/env bash
#
# Prepare a local registry (this can be used to reduce your network traffic
# if you already have the images on your machine).

docker run --rm --privileged --pid=host alpine:3 \
  nsenter -t 1 -m -u -n -i sh -c \
  "sysctl -w fs.inotify.max_user_instances=1024 fs.inotify.max_user_watches=1048576"

mkdir -p ~/.local/share/k3d-registries/mirror

k3d registry create mirror -p 5000 \
  -v ~/.local/share/k3d-registries/mirror:/var/lib/registry