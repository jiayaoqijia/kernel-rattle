#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# run.sh: builds the kernel with its proofs, checks how it lies in memory, and runs the tests.
# RATTLE names the checkout whose programs compare.sh runs.

set -u
here=$(cd "$(dirname "$0")" && pwd); cd "$here/.." || exit 1
rattle=$(cd "${RATTLE:-../rattle/rattle}" && pwd) || exit 1
bazel build //kernel || exit 1
bad=0

# The kernel's stack begins at 1 GiB and 48 MiB, so everything else has to end below.
end=$(readelf -lW bazel-bin/kernel/kernel | awk '$1 == "LOAD" { print $3, $6 }' | while read -r at size; do echo $(( at + size )); done | sort -n | tail -1)
if (( end < 1072 << 20 )); then echo "the kernel ends at $end"; else echo "the kernel reaches its stack: $end"; bad=1; fi

python3 tests/gate.py || bad=1
tests/hostile.sh || bad=1
tests/random.sh || bad=1
tests/several.sh || bad=1
tests/shell.sh || bad=1
tests/bash.sh || bad=1
tests/ordinary.sh || bad=1
python3 tests/terminal.py || bad=1
python3 tests/nmi.py || bad=1
if command -v mkfs.fat > /dev/null && sudo -n true 2> /dev/null; then tests/disk.sh || bad=1; else echo "left out: tests/disk.sh, which needs mkfs.fat and sudo"; fi

programs="hello cat head quadratic"
(cd "$rattle" && bazel build $(for p in $programs; do echo "//tests/programs/$p"; done) //examples/zlib/{compress,decompress,round_trip}) || exit 1
box=$(mktemp -d); trap 'rm -rf "$box"' EXIT
cp README.md "$box/text"; : > "$box/empty"; head -c 100000 /dev/urandom > "$box/random"
"$rattle/bazel-bin/examples/zlib/compress/compress" < README.md > "$box/small.z"
cd "$box" || exit 1
for input in text empty random small.z; do
    for p in $programs; do INPUT=$input "$here/compare.sh" "$rattle/bazel-bin/tests/programs/$p/$p" || bad=1; done
    for p in compress decompress round_trip; do INPUT=$input "$here/compare.sh" "$rattle/bazel-bin/examples/zlib/$p/$p" || bad=1; done
done
for p in $programs; do cp "$rattle/bazel-bin/tests/programs/$p/$p" .; done
for p in compress decompress round_trip; do cp "$rattle/bazel-bin/examples/zlib/$p/$p" .; done
head -c 400000 /dev/urandom > big
for input in text empty big; do
    INPUT=$input "$here/pipes.sh" cat '|' cat || bad=1
    INPUT=$input "$here/pipes.sh" cat '|' compress '|' decompress || bad=1
    INPUT=$input "$here/pipes.sh" compress '|' cat '|' cat '|' cat '|' cat '|' cat '|' cat '|' decompress || bad=1
done
INPUT=text "$here/pipes.sh" cat '|' head || bad=1
INPUT=text "$here/pipes.sh" head '|' cat || bad=1
[ $bad = 0 ] && echo "all tests passed"
exit $bad
