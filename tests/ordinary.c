// Copyright 2026 The kernel-rattle Authors
// SPDX-License-Identifier: GPL-3.0-only

// An ordinary C program that uses much of its library. ordinary.sh builds it with glibc and with musl, and what it says on the
// kernel has to be what it says on Linux.
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <poll.h>
#include <setjmp.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/uio.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;
static volatile int hits, order[8], n;
static sigjmp_buf jump;
static int compare(const void *a, const void *b) { return *(const int *)a - *(const int *)b; }
static void count(int s) { hits += s; }
static void note(int s) { order[n++ % 8] = s; }
static void leap(int s) { siglongjmp(jump, s); }
static void told(int s, siginfo_t *i, void *c) { hits = s * 100; (void)i; (void)c; }
#define SAY(...) do { printf(__VA_ARGS__); fflush(stdout); } while (0)
#define TRY(e) do { errno = 0; long r = (long)(e); SAY("%s: %s %s\n", #e, r < 0 ? "no" : "yes", r < 0 ? strerror(errno) : ""); } while (0)

static void memory(void) {
    int *a = malloc(4000000);
    for (int i = 0; i < 1000000; i++) a[i] = (int)((i * 7919LL) % 1000003);
    qsort(a, 1000000, sizeof *a, compare);
    SAY("sorted %d %d %d\n", a[0], a[500000], a[999999]);
    a = realloc(a, 40000000); a[9999999] = 5; SAY("grown %d %d\n", a[1], a[9999999]); free(a);
    char *m = mmap(0, 65536, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    m[0] = 1; m[65535] = 2;
    TRY(mprotect(m, 4096, PROT_READ));
    pid_t p = fork();
    if (!p) { m[0] = 9; _exit(0); }
    int s; waitpid(p, &s, 0); SAY("a write to a page that can only be read: signal %d\n", WTERMSIG(s));
    TRY(mprotect(m, 4096, PROT_READ | PROT_WRITE)); m[0] = 7; SAY("now %d %d\n", m[0], m[65535]);
    char *f = mmap(m + 8192, 4096, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED, -1, 0);
    SAY("the same place: %d, and zero there: %d\n", f == m + 8192, f[0]);
    TRY(munmap(m, 65536)); TRY(munmap((void *)1, 4096));
    void *b = sbrk(0), *g = sbrk(100000); // musl doesn't allow this
    if (g != (void *)-1) { memset(b, 3, 100000); SAY("%d\n", ((char *)b)[99999]); TRY(sbrk(-100000)); }
}

static void files(void) {
    char b[200] = ""; struct stat t;
    FILE *f = fopen("out.txt", "w"); for (int i = 0; i < 1000; i++) fprintf(f, "line %d\n", i); fclose(f);
    f = fopen("out.txt", "r+"); fseek(f, -9, SEEK_END); fgets(b, 50, f); SAY("%s", b); fseek(f, 5, SEEK_SET); fputs("ONE", f); fclose(f);
    int d = open("out.txt", O_RDWR); pread(d, b, 12, 0); b[12] = 0; SAY("%s\n", b); pwrite(d, "two", 3, 20); lseek(d, 18, SEEK_SET); read(d, b, 6); b[6] = 0; SAY("%s\n", b);
    SAY("%ld %ld\n", (long)lseek(d, 0, SEEK_END), (long)lseek(d, 100, SEEK_CUR)); write(d, "end", 3); fstat(d, &t); SAY("size %ld\n", (long)t.st_size);
    pread(d, b, 4, 8890 + 50); SAY("a gap: %d\n", b[0]); TRY(lseek(d, -1, SEEK_SET)); TRY(ftruncate(d, 10)); fstat(d, &t); SAY("size %ld\n", (long)t.st_size); close(d);
    d = open("out.txt", O_WRONLY | O_APPEND); int e = dup(d); write(d, "abc", 3); write(e, "def", 3); close(d); write(e, "g", 1); close(e);
    d = open("out.txt", O_RDONLY); struct iovec v[2] = {{b, 3}, {b + 10, 5}}; SAY("some: %d\n", readv(d, v, 2) > 0); TRY(write(d, "x", 1)); close(d);
    TRY(open("none", O_RDONLY)); TRY(open("out.txt", O_CREAT | O_EXCL | O_RDWR, 0600)); TRY(open("out.txt/x", O_RDONLY)); TRY(open(".", O_WRONLY)); TRY(open("out.txt", O_DIRECTORY));
    TRY(read(77, b, 1)); TRY(close(77)); TRY(mkdir("folder", 0755)); TRY(mkdir("folder", 0755)); TRY(mkdir("no/folder", 0755)); TRY(rename("out.txt", "folder/in.txt")); TRY(rmdir("folder"));
    TRY(rename("folder", "folder/x")); TRY(unlink("folder")); TRY(chdir("folder")); TRY(access("in.txt", R_OK)); TRY(access("in.txt", X_OK)); TRY(chdir("..")); TRY(chdir("folder/in.txt"));
    DIR *o = opendir("folder"); struct dirent *x; int k = 0; while ((x = readdir(o))) k += x->d_name[0] == '.' ? 1 : 10; closedir(o); SAY("entries %d\n", k);
    d = open("folder/in.txt", O_RDONLY); TRY(unlink("folder/in.txt")); SAY("still %ld\n", (long)read(d, b, 100)); close(d); TRY(rmdir("folder")); TRY(rmdir("folder")); TRY(stat("folder", &t));
}

static void programs(char *self) {
    int p[2], s; char b[200];
    pipe(p);
    if (!fork()) { dup2(p[1], 1); close(p[0]); close(p[1]); execl(self, self, "child", "of", "fork", (char *)0); _exit(9); }
    close(p[1]); long r = read(p[0], b, sizeof b - 1); b[r > 0 ? r : 0] = 0; wait(&s); SAY("%s%d\n", b, WEXITSTATUS(s)); SAY("the end: %ld\n", (long)read(p[0], b, 1)); close(p[0]);
    pid_t q; char *w[] = {self, "spawned", 0}; posix_spawn(&q, self, 0, 0, w, environ); waitpid(q, &s, 0); SAY("%d\n", WEXITSTATUS(s));
    TRY(wait(&s)); TRY(waitpid(99999, &s, 0)); TRY(execl("none", "none", (char *)0)); TRY(kill(99999, 0)); TRY(kill(getpid(), 0));
    pipe(p); close(p[0]); signal(SIGPIPE, SIG_IGN); TRY(write(p[1], "x", 1)); signal(SIGPIPE, SIG_DFL); close(p[1]);
    q = fork(); if (!q) { signal(SIGALRM, SIG_DFL); pause(); _exit(0); }
    SAY("nothing yet: %d\n", waitpid(q, &s, WNOHANG)); kill(q, SIGTERM); waitpid(q, &s, 0); SAY("signal %d\n", WTERMSIG(s));
    q = fork(); if (!q) { volatile int *z = 0; *z = 1; } waitpid(q, &s, 0); SAY("signal %d\n", WTERMSIG(s));
    FILE *f = popen("echo from popen; exit 3", "r"); if (f) { while (fgets(b, 50, f)) SAY("%s", b); SAY("%d\n", WEXITSTATUS(pclose(f))); }
    SAY("%d\n", WEXITSTATUS(system("exit 3")));
}

static void signals(void) {
    struct sigaction a = {0}; sigset_t set, old; struct timespec t = {0, 50000000};
    signal(SIGUSR1, count); raise(SIGUSR1); SAY("hits %d\n", hits); a.sa_flags = SA_SIGINFO; a.sa_sigaction = told; sigaction(SIGUSR2, &a, 0); raise(SIGUSR2); SAY("hits %d\n", hits);
    signal(SIGUSR1, note); signal(SIGUSR2, note); signal(SIGTERM, note); sigemptyset(&set); sigaddset(&set, SIGUSR1); sigaddset(&set, SIGUSR2); sigprocmask(SIG_BLOCK, &set, &old);
    raise(SIGUSR2); raise(SIGUSR1); raise(SIGTERM); SAY("before %d\n", n); sigprocmask(SIG_SETMASK, &old, 0); SAY("after %d: first %d\n", n, order[0]);
    signal(SIGUSR1, leap); int k = sigsetjmp(jump, 1); if (!k) { raise(SIGUSR1); SAY("never\n"); } SAY("leapt %d\n", k); k = sigsetjmp(jump, 1); if (!k) raise(SIGUSR1); SAY("again %d\n", k);
    pid_t me = getpid(), q = fork(); if (!q) { nanosleep(&t, 0); kill(me, SIGTERM); _exit(0); }
    t.tv_sec = 5; struct timespec rest; k = nanosleep(&t, &rest); SAY("woken %d %s\n", k, strerror(errno)); while (waitpid(q, 0, 0) < 0 && errno == EINTR) {}
    a.sa_flags = SA_RESETHAND; a.sa_handler = count; sigaction(SIGUSR2, &a, 0); raise(SIGUSR2); sigaction(SIGUSR2, 0, &a); SAY("usual again: %d\n", a.sa_handler == SIG_DFL);
}

static void waiting(void) {
    int p[2]; char b[4]; pipe(p); struct pollfd f[2] = {{p[0], POLLIN, 0}, {p[1], POLLOUT, 0}}; struct timespec a, c;
    SAY("poll %d %d %d\n", poll(f, 2, 0), f[0].revents, f[1].revents); clock_gettime(CLOCK_MONOTONIC, &a); SAY("poll %d\n", poll(f, 1, 60)); clock_gettime(CLOCK_MONOTONIC, &c);
    SAY("it took that long: %d\n", (c.tv_sec - a.tv_sec) * 1000 + (c.tv_nsec - a.tv_nsec) / 1000000 >= 59); write(p[1], "x", 1); SAY("poll %d %d\n", poll(f, 1, 1000), f[0].revents);
    read(p[0], b, 4); close(p[1]); f[0].revents = 0; SAY("poll %d %d\n", poll(f, 1, 1000), f[0].revents & POLLHUP); close(p[0]); SAY("poll %d %d\n", poll(f, 1, 0), f[0].revents);
}

int main(int c, char **v) {
    if (c > 1) { for (int i = 1; i < c; i++) printf("%s ", v[i]); printf("%d\n", c); return 4; }
    memory(); files(); programs("/proc/self/exe"); signals(); waiting();
    SAY("%.10f %g %.3e\n", sin(1.0), pow(2, 0.5), exp(100)); char *e = getenv("NONE"); SAY("%s %s\n", e ? e : "none", getenv("SOME")); abort();
}
