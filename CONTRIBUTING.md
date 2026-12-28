# Contributing

Issues and pull requests are welcome. For a large change, please open an issue first. For a security problem, see
[SECURITY.md](SECURITY.md) instead.

## What a change needs

1. `bazel build //kernel` ends with exit status 0. `bazel run //kernel:kernel.dev` is faster, and lists open goals.
2. `tests/run.sh` passes.
3. No `unsafe` block, no `unproved`, no `proved = False`, and no contract that promises less than before.
4. A change of `stub/gate.S` needs its proofs brought up to date, as [`machine/README.md`](machine/README.md) says. A change of `stub/stub.S` or of a contract in `machine.rt` says in the pull request why the contract still holds. Keep the
   assembly short: whatever can be in Rattle belongs there.
5. No code from Linux or another kernel. Its documentation and its behaviour are fine to follow.

There is no CI, because checking the proofs needs a large machine. Please say which commands you ran.
