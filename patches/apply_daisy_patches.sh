#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DAISY_DIR="${1:-$SCRIPT_DIR/../daisy}"

if [ ! -d "$DAISY_DIR/.git" ]; then
    echo "Cloning nullmoth/daisy (v1.3 / ad7f83d) into $DAISY_DIR ..."
    git clone https://github.com/nullmoth/daisy "$DAISY_DIR"
    git -C "$DAISY_DIR" checkout ad7f83d
fi

echo "Applying DAISY Heavy Gear 2 Apple Silicon patchset..."
git -C "$DAISY_DIR" apply "$SCRIPT_DIR/daisy-hg2-arm64.patch"
cp "$SCRIPT_DIR/daisy-files/runtime/d3d6.m" "$DAISY_DIR/runtime/d3d6.m"
cp "$SCRIPT_DIR/daisy-files/runtime/ddraw_priv.h" "$DAISY_DIR/runtime/ddraw_priv.h"
echo "Done. Ready to build Heavy Gear 2.app with DAISY."
