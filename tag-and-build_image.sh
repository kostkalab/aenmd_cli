#!/bin/bash
set -e
set -u

tag=${1:-}
if [[ $# -ne 1 || ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    printf 'Usage: %s vMAJOR.MINOR.PATCH\n' "$0" >&2
    exit 2
fi

image="ghcr.io/kostkalab/aenmd_cli:$tag"
podman build -t "$image" .
git tag "$tag"
podman login ghcr.io
podman push "$image"
