#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Run one command in src/fpga/ inside the Quartus container ($IMAGE).
# Usage (from the repository root): quartus.sh "quartus_sh --flow compile pocket_spacefish"
set -euo pipefail
: "${IMAGE:?IMAGE is required}"
docker run --rm -e HOME=/tmp -v "$(pwd):/build" -w /build/src/fpga "$IMAGE" /bin/bash -lc '
  set -e
  if ! command -v quartus_sh >/dev/null 2>&1; then
    found=$(find /opt /root /usr/local -type f -name quartus_sh -path "*quartus/bin*" 2>/dev/null | head -n 1)
    [ -n "$found" ] || { echo "quartus_sh not found in the image"; exit 1; }
    export PATH="$(dirname "$found"):$PATH"
  fi
  quartus_sh --version | head -n 3
  '"$1"
