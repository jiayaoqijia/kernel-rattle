// Copyright 2026 The kernel-rattle Authors
// SPDX-License-Identifier: GPL-3.0-only

// random SEED COUNT: so many system calls with arguments that make little sense, some from several programs at once. The kernel
// has to give each an answer, or end the program. gcc -O1 -static -o random random.c
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>

static uint64_t state;
static uint64_t next(void) { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state; }
static char *room;
static const int calls[] = {0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 14, 16, 17, 18, 19, 20, 21, 22, 24, 28, 32, 33, 39, 63, 72, 74, 76, 77, 79, 80, 81,
    82, 83, 84, 85, 87, 89, 90, 91, 92, 93, 95, 96, 97, 98, 99, 100, 102, 110, 132, 158, 162, 186, 201, 217, 228, 229, 257, 258, 262, 263, 264, 267, 268, 269,
    280, 292, 293, 302, 316, 318, 439, 59, 61, 57, 62, 7, 35, 230, 271};
static uint64_t word(void) {
    static const uint64_t odd[] = {0, 1, 2, 3, 7, 8, 16, 31, 32, 63, 64, 100, 511, 512, 4095, 4096, 4097, 65536, 0x40000000, 0x3fffffff, 0x3ffff000, 0x40100000, 0x44000000,
        0x46040000, 0xfee00000, 0x7fffffff, 0x80000000, 0xffffffff, 0xffffff9c, 0x100000000, 0x7fffffffffff, 0x800000000000, 0x7fffffffffffffff, 0x8000000000000000,
        0xffffffffffffffff, 0xfffffffffffff000, 0xffffffffffffff9c, 0x22, 0x32, 0x241, 0x442, 0x80000};
    switch (next() % 6) {
    case 0: return odd[next() % (sizeof odd / sizeof *odd)];
    case 1: return next() % 40;
    case 2: return (uint64_t)room + next() % 65536;
    case 3: return (uint64_t)room + next() % 16 * 4096 - next() % 32;
    case 4: return next() % 8192;
    default: return next() >> next() % 64;
    }
}
static long ask(long n, long a, long b, long c, long d, long e) {
    register long r10 __asm__("r10") = d; register long r8 __asm__("r8") = e; long r;
    __asm__ volatile("syscall" : "=a"(r) : "a"(n), "D"(a), "S"(b), "d"(c), "r"(r10), "r"(r8) : "rcx", "r11", "memory");
    return r;
}
int main(int c, char **v) {
    state = strtoull(v[1], 0, 10) * 0x9e3779b97f4a7c15u + 1; long count = atol(v[2]); pid_t first = getpid();
    room = mmap(0, 65536, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    for (int i = 0; i < 65536; i++) room[i] = next() % 4 ? "/ab.x\0/.d"[next() % 10] : next();
    for (int i = 0; i < 3; i++) if (!fork()) { state += i * 77777 + 1; break; }
    for (long i = 0; i < count; i++) {
        long n = next() % 50 ? calls[next() % (sizeof calls / sizeof *calls)] : next() % 500;
        if (n == 60 || n == 231 || n == 34 || n == 130 || n == 15) continue;
        if ((n == 57 || n == 56 || n == 58) && next() % 4) continue;
        uint64_t a = word(), b = word(), d = word(), e = word(), f = word();
        if (n == 62 || n == 200) b = next() % 3 ? 17 : 0;
        if (n == 234) d = next() % 3 ? 17 : 0;
        if (n == 61 || n == 7 || n == 271 || n == 35 || n == 230) { if (n == 61) d = 1; if (n == 7) d = next() % 5; if (n > 7 && n != 61) continue; }
        if (n == 56) { a = 17; b = 0; }
        // No file of hundreds of megabytes: the kernel gives all files to the host in the end, byte by byte.
        if (n == 8 || n == 76 || n == 77) b %= 100000;
        if (n == 18) e %= 100000;
        // New memory over its own code would let it run zeros for minutes.
        if (n == 9 || n == 10) d &= 3;
        ask(n, a, b, d, e, f);
    }
    _exit(0);
}
