#!/usr/bin/env bash
# A symlink would break upstream's launcher, which locates files relative to itself.
exec /opt/lichtfeld/bin/run_lichtfeld.sh "$@"
