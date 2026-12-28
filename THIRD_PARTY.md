# Third-party sources

The code here is new, but for the proofs named at the end, under the [GNU General Public License, version 3](LICENSE). None of it comes from Linux or another
kernel. The numbers and meanings of the system calls follow Linux's documented interface, and the assembly follows Intel's
and AMD's manuals and the PVH boot protocol.

[Rattle](https://github.com/anthropics/rattle) and its standard library are under the Apache License 2.0. Their code isn't part of
this repository, but the kernel that you build contains parts of them, and an unused start-up routine of Rust's standard
library.

[fatfs-rattle](https://github.com/jiayaoqijia/fatfs-rattle) reads and writes the FAT volume on the disk. Bazel fetches it at the
commit in `MODULE.bazel`. It is under the GPL, version 3 only, and
follows the Rust crate [`fatfs`](https://github.com/rafalh/rust-fatfs) (MIT) in places, which its own `THIRD_PARTY.md` lists.

The tests and `shell.sh` run `busybox` and `bash` as Linux distributions build them. Neither is part of this repository.

[RattleOS](https://github.com/johnmai-dev/RattleOS) (MIT) showed that a Rattle program can be joined to an image without
libc. No code comes from it. It is a much larger system, with a desktop and a network, and without a verdict.

[`machine/src/Execution`](machine/src/Execution), [`machine/src/Instructions`](machine/src/Instructions) and a few files of
[`machine/src/Stub`](machine/src/Stub) that say so in their first lines are changed copies of Rattle's proofs about its processor model. They are under the
[Apache License 2.0](machine/LICENSE-APACHE), Copyright 2026 Anthropic PBC, with [this notice](machine/NOTICE).
