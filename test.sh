#!/bin/bash
# Tests the version checking and the finding of apps, in a temporary folder that is removed at the end.
set -euo pipefail
cd "$(dirname "$0")"
WORK="$(mktemp -d /tmp/mizzlebar-test.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
swiftc -swift-version 5 Apps.swift SelfTest/main.swift -o "$WORK/selftest"
"$WORK/selftest"
