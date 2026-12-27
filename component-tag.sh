#!/usr/bin/env bash
# Print the image tag of a component: its version plus a hash of its Dockerfile.
set -euo pipefail
name=$1
version=$(sed -n "s/^ARG ${name^^}_TAG=//p" "Dockerfile.$name")
hash=$(sha256sum "Dockerfile.$name" | cut -c1-12)
echo "$name-$version-$hash"
