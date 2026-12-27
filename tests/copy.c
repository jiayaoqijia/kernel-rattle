// Copyright 2026 The kernel-rattle Authors
// SPDX-License-Identifier: GPL-3.0-only

// copy FROM TO: copies a file, 5000 bytes at a time. `-` is the standard input or output. It needs no libc:
// gcc -O1 -nostdlib -static-pie -ffreestanding -fno-stack-protector -o copy copy.c
static long call(long n, long a, long b, long c, long d) {
    register long r10 __asm__("r10") = d;
    long r;
    __asm__ volatile("syscall" : "=a"(r) : "a"(n), "D"(a), "S"(b), "d"(c), "r"(r10) : "rcx", "r11", "memory");
    return r;
}
static char buffer[5000];
__attribute__((used)) static void run(long *stack) {
    char **words = (char **)(stack + 1);
    long from = 0, to = 1, n = 0, status = 0;
    if (stack[0] != 3) call(231, 2, 0, 0, 0);
    if (words[1][0] != '-') from = call(257, -100, (long)words[1], 0, 0);
    if (from < 0) call(231, -from, 0, 0, 0);
    if (words[2][0] != '-') to = call(257, -100, (long)words[2], 01 | 0100 | 01000, 0644);
    if (to < 0) call(231, 100 - to, 0, 0, 0);
    while ((n = call(0, from, (long)buffer, sizeof buffer, 0)) > 0)
        for (long done = 0; done < n;) {
            long m = call(1, to, (long)buffer + done, n - done, 0);
            if (m <= 0) call(231, 200, 0, 0, 0);
            done += m;
        }
    if (n < 0) status = 201;
    call(231, status, 0, 0, 0);
}
__asm__(".globl _start\n_start: mov %rsp, %rdi\n and $-16, %rsp\n call run\n");
