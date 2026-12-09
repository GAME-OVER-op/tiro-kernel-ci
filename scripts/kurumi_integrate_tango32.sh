#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKSPACE="${GITHUB_WORKSPACE:-$SCRIPT_ROOT}"
KERNEL_PLATFORM="${1:-${KERNEL_PLATFORM:-$WORKSPACE}}"
COMMON="$KERNEL_PLATFORM/common"

TANGO32_REPO="${TANGO32_REPO:-https://github.com/AmanieuSystems/tango32-module.git}"
TANGO32_COMMIT="${TANGO32_COMMIT:-2d03f71f73e38f5c9c4a74eeb1c7a750e2d0403e}"

test -d "$COMMON"
test -f "$COMMON/drivers/Kconfig"
test -f "$COMMON/drivers/Makefile"

TMP="$(mktemp -d)"

cleanup() {
    rm -rf "$TMP"
}
trap cleanup EXIT

echo "============================================================"
echo " Integrate Tango32 built-in"
echo "============================================================"
echo "repo:   $TANGO32_REPO"
echo "commit: $TANGO32_COMMIT"

git init -q "$TMP/tango32"
git -C "$TMP/tango32" remote add origin "$TANGO32_REPO"

git -C "$TMP/tango32" fetch \
    --depth=1 \
    origin \
    "$TANGO32_COMMIT"

git -C "$TMP/tango32" checkout \
    --detach \
    FETCH_HEAD

ACTUAL="$(git -C "$TMP/tango32" rev-parse HEAD)"

if [ "$ACTUAL" != "$TANGO32_COMMIT" ]; then
    echo "ERROR: Tango32 commit mismatch"
    echo "expected: $TANGO32_COMMIT"
    echo "actual:   $ACTUAL"
    exit 1
fi

test -f "$TMP/tango32/tango32.c"
test -f "$TMP/tango32/tango32.h"

DEST="$COMMON/drivers/tango32"

rm -rf "$DEST"
mkdir -p "$DEST"

cp -a \
    "$TMP/tango32/tango32.c" \
    "$TMP/tango32/tango32.h" \
    "$DEST/"

cat > "$DEST/Kconfig" <<'EOF'
# SPDX-License-Identifier: GPL-2.0

config TANGO32
        bool "32-bit syscall support for the Tango binary translator"
        depends on 64BIT && COMPAT
        default y
        help
          This driver exposes 32-bit compat syscalls to 64-bit processes.
          It is intended for use by the Tango ARM32 binary translator.

          Kurumi integrates Tango32 directly into the GKI Image so the
          compatibility interface is available before the translated
          Android runtime starts.
EOF

cat > "$DEST/Makefile" <<'EOF'
# SPDX-License-Identifier: GPL-2.0

obj-$(CONFIG_TANGO32) += tango32.o
EOF

cat > "$DEST/UPSTREAM" <<EOF
Repository: $TANGO32_REPO
Commit: $TANGO32_COMMIT
Integration: built-in Kurumi GKI driver
EOF

# A source statement does not need to be inside a menu.
if ! grep -qF 'source "drivers/tango32/Kconfig"' "$COMMON/drivers/Kconfig"; then
    printf '\nsource "drivers/tango32/Kconfig"\n' \
        >> "$COMMON/drivers/Kconfig"
fi

if ! grep -qF 'obj-$(CONFIG_TANGO32) += tango32/' "$COMMON/drivers/Makefile"; then
    printf '\nobj-$(CONFIG_TANGO32) += tango32/\n' \
        >> "$COMMON/drivers/Makefile"
fi

grep -q '^config TANGO32$' \
    "$DEST/Kconfig"

grep -q '^[[:space:]]*depends on 64BIT && COMPAT$' \
    "$DEST/Kconfig"

grep -q '^[[:space:]]*default y$' \
    "$DEST/Kconfig"

grep -qF 'source "drivers/tango32/Kconfig"' \
    "$COMMON/drivers/Kconfig"

grep -qF 'obj-$(CONFIG_TANGO32) += tango32/' \
    "$COMMON/drivers/Makefile"

mkdir -p "$WORKSPACE/kimg"

printf '%s\n' "$TANGO32_COMMIT" \
    > "$WORKSPACE/kimg/tango32_ref"

echo
echo "Tango32 integration OK"
