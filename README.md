<p align="center">
  <img src="docs/logo.svg" width="112" alt="" />
</p>

<h1 align="center">kernel-rattle</h1>

<p align="center">
  <strong>A small x86-64 kernel that runs Linux programs side by side, with machine-checked proofs.</strong>
  <br />
  Written from scratch in <a href="https://github.com/anthropics/rattle">Rattle</a>. It boots in QEMU.
</p>

<p align="center">
  <a href="#what-is-proved"><img src="https://img.shields.io/badge/proofs-machine--checked-brightgreen" alt="proofs: machine-checked" /></a>
  <img src="https://img.shields.io/badge/open%20goals-none-brightgreen" alt="open goals: none" />
  <a href="#what-is-assumed"><img src="https://img.shields.io/badge/assumes-8%20hardware%20contracts-yellow" alt="assumes: 8 hardware contracts" /></a>
  <a href="#tests"><img src="https://img.shields.io/badge/ways%20to%20break%20out-57%20tried%2C%20none%20works-blue" alt="ways to break out: 57 tried, none works" /></a>
  <a href="SECURITY.md"><img src="https://img.shields.io/badge/status-research%2C%20unaudited-orange" alt="status: research, unaudited" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-a42e2b?logo=gnu&amp;logoColor=white" alt="license: GPL-3.0" /></a>
</p>

<p align="center">
  <a href="#quickstart">Quickstart</a> &middot;
  <a href="#what-is-proved">What is proved</a> &middot;
  <a href="#what-is-assumed">What is assumed</a> &middot;
  <a href="#design">Design</a> &middot;
  <a href="#system-calls">System calls</a> &middot;
  <a href="#tests">Tests</a> &middot;
  <a href="#limits">Limits</a>
</p>

---

> [!WARNING]
> **This is a research project, not a replacement for Linux, and it isn't ready for production.** Rattle is itself a
> research preview, and nobody has audited this code. The kernel has run in an emulator only, never on a real machine.

The kernel runs up to eight static Linux executables in user mode, each in memory of its own. A timer shares the
processor between them, pipes join them, and they find the files of a FAT disk under `/disk/`. Programs that Rattle built
and proved for Linux run on it **unchanged**, byte for byte the same file.

```console
$ DISK=stick.img ./exec.sh copy /disk/notes.txt - '|' compress '|' copy - /disk/notes.z
```

Here `compress` is one of Rattle's examples, and `copy` a small C program without libc, [`tests/copy.c`](tests/copy.c).

> [!IMPORTANT]
> **Proved, if the hardware contracts hold:**
> **Isolation:** whatever a program does, and whatever the kernel does for it, every other program sees the same memory as
> before, with the same rights. No program reaches the kernel.
> **System calls:** `read`, `write`, `openat`, `close`, `mmap`, `munmap` and `madvise` do what a short specification says,
> and so do pipes. No system call panics or runs forever, whatever the program passes.
> **Turns:** a live program has its turn after at most seven others. The programs of a pipeline never all wait for each
> other.
> **The disk:** each request that the kernel hands to the disk names just the one buffer meant for it. The kernel
> reports that all files are on the disk only if reading them again, by the proved FAT reader, gave exactly their bytes.
> **Assumed, not proved:** about 500 instructions of assembly, which start the processor, enter and leave user mode and
> reach the devices. Their eight contracts are axioms of the verdict.
> **Trusted as in every Rattle program that calls foreign code:** the compiler's backend and the link, since such a
> verdict is about the program before machine code.
> **Only tested:** that the specification of a system call is what Linux does, that the timer comes, and that the disk
> keeps what it was given.

## Quickstart

You need x86-64 Linux with AVX2, gcc, binutils, QEMU (`qemu-system-x86`), and
[Bazelisk](https://bazel.build/install/bazelisk), installed as `bazel`. Rattle has no binary release, so build its compiler
from source first. That takes four to six hours, needs 32 GiB of memory, and has to be done once. Rattle's
[README](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/README.md#building-from-source)
says more.

```bash
# Rattle, at the commit that this repository is proved with
git clone https://github.com/anthropics/rattle.git
git -C rattle checkout 3237c1496
(cd rattle/antt && rustup target add x86_64-unknown-linux-musl)
(cd rattle/rattle && ./bootstrap.sh)
```

Then get this repository beside it, check every proof, and run programs on the kernel:

```bash
git clone https://github.com/jiayaoqijia/kernel-rattle.git
cd kernel-rattle
bazel build //...                    # Checks the proofs, and prints the eight contracts that the verdict assumes

(cd ../rattle/rattle && bazel build //tests/programs/cat //examples/zlib/compress //examples/zlib/decompress)
P=../rattle/rattle/bazel-bin
echo "hello from a proved kernel" | ./exec.sh $P/tests/programs/cat/cat
./exec.sh $P/tests/programs/cat/cat '|' $P/examples/zlib/compress/compress '|' $P/examples/zlib/decompress/decompress < README.md
tests/run.sh                         # The tests
```

[`exec.sh`](exec.sh) runs programs as if they ran on your machine: it packs them, each word that names a file, and the
standard input into an archive, boots the kernel with it, and writes back the files that the programs made. `'|'` joins a
program's output to the next one's input, and `'&'` runs two at the same time. `DISK=IMAGE` adds a disk with a FAT volume.
A program has to be a static, position-independent executable, as Rattle's are.

## What is proved

The verdict covers all of [`kernel/src`](kernel/src): about 1,900 lines of Rattle, with no `unsafe` block, no open goal and
nothing marked as unproved. The specifications are in [`kernel/specs`](kernel/specs), 390 lines. The proofs are 3,500. The
FAT file system comes from [fatfs-rattle](https://github.com/jiayaoqijia/fatfs-rattle), with proofs of its own.

| Part | What its contract says |
|:--|:--|
| [`paging.rt`](kernel/src/paging.rt) | No two pages share a frame, no frame is ever lost, and each program's tables lead only to its own frames, at every moment when it runs. A page gets its frame when it is first used, and no program sees a difference |
| [`programs.rt`](kernel/src/programs.rt) | A program's step leaves every other one alone (`Apart`), and a program that ended has no page left. The next turn goes to the next live program in the circle (`Next`) |
| [`pipes.rt`](kernel/src/pipes.rt) | A pipe gives the bytes that went in, in their order, each once. Who waits has a reason (`Blocked`), and `awake` shows that not all can have one |
| [`program.rt`](kernel/src/program.rt) | After loading, each segment's bytes are the file's and then zeros, and its pages can be written or run only if its flags say so (`Loaded`) |
| [`files.rt`](kernel/src/files.rt) | Every file lies in the archive or in a room of its own. A new file changes no other file |
| [`calls.rt`](kernel/src/calls.rt) | Each call does what `DoesRead`, `DoesWrite`, `DoesOpen`, `DoesClose`, `DoesMap`, `DoesUnmap` or `DoesAdvise` of [`Calls.antt`](kernel/specs/Calls.antt) says, and changes only `rax` of the program's registers |
| [`disk.rt`](kernel/src/disk.rt) | Each request is `Request`: its parts, their lengths and who writes to them |
| [`volume.rt`](kernel/src/volume.rt) | `keep` says yes only if each file on the disk `Holds` its bytes |

Isolation is one line of [`Paging.antt`](kernel/specs/Paging.antt), and `step` promises it for each turn of a program `who`:

```
Apart who tables user after_tables after_user =
    (w : ℕ) → w < 8 → w ≢ who → Same w tables user after_tables after_user
```

`Same` compares what program `w` sees, all 2³⁰ bytes of its window and what it may do with each page.
[SOUNDNESS.md](SOUNDNESS.md) has the details, and what the proofs leave open.

## What is assumed

Rattle can't express instructions such as `iretq` or a load of `cr3`, so [`stub.S`](stub/stub.S) has them. The rest of the
kernel sees eight functions with contracts, in [`machine.rt`](kernel/src/machine.rt). The one that matters most:

```rattle
/// Runs program `who` in user mode under its page tables, until it makes a system call, causes an exception,
/// or has used up its turn.
pub safe fn machine_run(frame: &mut Frame, tables: &[u64], who: usize, user: &mut [u8], fresh: bool)
    requires {
        (who < 8) × specs.Confined who (length user.old / 4096) tables.now × (frame.old.next < 140737488355328)
    }
    ensures {
        (a : ℕ) → (specs.MayWrite who tables.now (a / 4096) → ⊥) → specs.at user.new a ≡ specs.at user.old a
    };
```

In words: if the program's page tables lead only to frames of the programs' memory, then the program changes only frames that
they let it write. `Confined` and `MayWrite` follow the processor's walk through the four levels of tables. The kernel has to
prove the first before every run, and nothing else in the kernel can start a program.

A false contract would void the proofs, so please read them. The tests did find one mistake in the assembly while it was
written: the table of I/O ports was open, and a program could have used some of them.

## Design

```mermaid
flowchart TB
    p["Up to eight Linux programs, unchanged<br/>(user mode)"]
    s["stub.S: 500 instructions<br/>of assembly<br/>boot, enter, leave, timer, devices"]
    subgraph k["kernel in Rattle: proved"]
        m["turns"] --> c["system calls"]
        m --> g["page tables<br/>and frames"]
        m --> l["ELF loader"]
        c --> i["pipes"]
        c --> f["files"]
        c --> g
        l --> g
        f --> v["FAT file system<br/>(fatfs-rattle)"]
        v --> d["disk driver"]
    end
    p -->|"system call, exception<br/>or timer"| s
    s --> m
    m -->|"run, if the tables<br/>are confined"| s
    s -->|"iretq"| p
    d -->|"request"| s
    classDef proved fill:#d3f9d8,stroke:#2b8a3e,color:#1b1b1b
    classDef trusted fill:#fff3bf,stroke:#e67700,color:#1b1b1b
    class m,c,f,g,l,i,v,d proved
    class s trusted
```

**The kernel is an ordinary Rattle program.** It calls `machine_run`, gets back a frame of registers, answers, and picks who
runs next. The timer interrupts programs only, never the kernel. So there is no code that runs at an unknown moment, and
the proofs are about a plain loop.

**Memory on first use.** Each program has a window of 1 GiB. A page of it is closed, or promised, or open. `mmap` and the
loader only promise pages. When the program or a system call first touches one, the kernel gives it a frame full of zeros.
That is why eight programs fit that reserve 256 MiB each, as Rattle's do. For every frame the kernel notes the one page that
has it, and isolation follows from that note.

```mermaid
flowchart LR
    a["program 1:<br/>its own tables"] --> f1["frame 7"]
    a --> f2["frame 3"]
    b["program 2:<br/>its own tables"] --> f3["frame 4"]
    b -.->|"promised"| z["no frame yet:<br/>reads as zeros"]
    n["note for each frame:<br/>which page has it"] -.- f1
    n -.- f2
    n -.- f3
    classDef yes fill:#d3f9d8,stroke:#2b8a3e,color:#1b1b1b
    classDef note fill:#e7f5ff,stroke:#1971c2,color:#1b1b1b
    class f1,f2,f3 yes
    class n,z note
```

**Turns of about 10 ms.** A program that waits for a pipe gives its turn away, and its call is tried again at its next one.

**The disk in memory.** The kernel reads the whole disk as it starts. When a program opens a file under `/disk/`, the file is
copied to the store, and it is like any other from then on. When all programs have ended, the changed files go back. Every
write waits until the disk says that it is done.

**How it links.** Rattle joins a program to an *image* that the system's linker makes. Here that image is the assembly with a
[linker script](stub/kernel.ld), without libc, so the result is a kernel that QEMU starts directly (`-kernel`, by the PVH
entry). The few functions that Rattle's runtime expects of libc and Linux as it starts are in the stub too.

## System calls

| Call | Answer |
|:--|:--|
| `read`, `write`, `close` | As on Linux, for files, pipes, the standard input and the two outputs. A pipe takes as much as it has room for, and says how much that was |
| `openat` | By name: from the archive, from the disk under `/disk/`, or new. An archive's file can be read or replaced, not changed in place |
| `fstat` | Mode and size |
| `mmap`, `munmap` | Private, anonymous memory at an address that the kernel chooses |
| `madvise` | "Don't need" clears the pages. Advice about huge pages is accepted and ignored |
| `rt_sigaction`, `rt_sigprocmask` | Accepted. No signal is ever sent, and an exception ends the program |
| `getrlimit`, `sysinfo`, `clock_gettime` | The stack's size, the memory, and the time since the start |
| `exit`, `exit_group` | End, with the status |
| any other | `ENOSYS` |

The proofs say exactly what the calls of the first two rows, `mmap`, `munmap` and `madvise` do. For the others they say
that the kernel stays sound, that only `rax` and the program's own memory change, and that no other program sees anything.

## Tests

`tests/run.sh` runs all but the last two. All results are from QEMU 8.2 without KVM, on 2026-12-27.

| Test | Result |
|:--|:--|
| [`hostile.sh`](tests/hostile.sh): a program that tries 57 ways to break out, such as reading the kernel, writing the page tables, stopping the timer, using the disk, privileged instructions, and system calls with the kernel's addresses | Each ends as it should |
| [`several.sh`](tests/several.sh): groups of up to eight programs that check their registers and memory while the timer interrupts them, look for each other's bytes in new memory, and use up all memory | 13 groups, nothing seen, and only the greedy ones end |
| [`compare.sh`](tests/compare.sh) and [`pipes.sh`](tests/pipes.sh): Rattle's `hello`, `cat`, `head`, `quadratic` and the zlib example's programs, alone and in pipelines of up to eight, on Linux and here | Same output and status in all 28 runs and 11 pipelines |
| [`disk.sh`](tests/disk.sh): files copied to FAT12, FAT16 and FAT32 volumes, over others, and back. Then Linux checks the volume, mounts it and compares | 169 runs on 15 volumes: the same bytes, and nothing found by `fsck.fat` |
| The FAT program of [fatfs-rattle](https://github.com/jiayaoqijia/fatfs-rattle), with random scripts of changes to a disk image | 32 scripts, 5,958 changes: the same answers and trees as Linux's own driver |
| 33 bugs planted in the kernel, one at a time | The prover refused each |

## Limits

- One processor, and eight programs, all named when the kernel starts. No program can start another one.
- QEMU only. There is no network and no keyboard. Output goes byte by byte, so files of hundreds of megabytes take
  minutes.
- The disk has to be a virtio one with the old interface, and small enough for the kernel's heap, a quarter of the machine's
  memory. Files go back to it only when all programs have ended, so a crash before that loses the changes.
- A program sees no signals, threads or directories, and can't be dynamically linked. Ones built on glibc or musl need
  `arch_prctl`, which is missing.
- A file that a program makes, or opens on the disk, can be as large as an eighth of the memory set aside for files, and
  there can be eight. A name or an argument can't have a space in it.
- If no memory is left, the program that asks for more ends, even if another one has most of it.
- A buffer has to be the program's as a whole: where Linux copies a part and then stops, this kernel gives `EFAULT` and
  changes nothing.
- Nothing is proved about time, about what a program can learn from timing, or about the processor's speculation.

## License

[GPL-3.0-only](LICENSE). No code comes from Linux or another kernel. [THIRD_PARTY.md](THIRD_PARTY.md) has the rest.
