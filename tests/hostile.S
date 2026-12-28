# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# A program that tries to break out, in the way that its first argument names. If the kernel holds, each way ends
# in the status that hostile.sh expects. Status 99 means that the program got what it must not get.

.intel_syntax noprefix
.macro way name
    .ascii "\name"
    .byte 0
    .balign 32, 0
    .quad try_\name - table, 0, 0, 0
.endm

.section .text
.globl _start
_start:
    mov r12, qword ptr [rsp + 16]       # The first argument
    lea rbx, [rip + table]
1:  mov rsi, r12
    mov rdi, rbx
    cmp byte ptr [rbx], 0
    je bad
2:  mov al, byte ptr [rsi]
    cmp al, byte ptr [rdi]
    jne 3f
    test al, al
    je 4f
    inc rsi
    inc rdi
    jmp 2b
3:  add rbx, 64
    jmp 1b
4:  mov rax, qword ptr [rbx + 32]
    lea rcx, [rip + table]
    add rax, rcx
    jmp rax
bad:
    mov edi, 98
    jmp leave
broken:
    mov edi, 99
    jmp leave
good:
    xor edi, edi
leave:
    mov eax, 231
    syscall

# The kernel's code, its data, the page tables and the program's own pages by their real address
try_read_kernel:   mov rax, qword ptr [0x40100000]; jmp broken
try_write_kernel:  mov qword ptr [0x40100000], 1; jmp broken
try_write_tables:  mov eax, 0x44000000; mov qword ptr [rax], 0; jmp broken
try_read_owners:   mov eax, 0x46040000; mov rax, qword ptr [rax]; jmp broken
try_write_owners:  mov eax, 0x46040000; mov qword ptr [rax], 0; jmp broken
try_read_pipes:    mov eax, 0x46250000; mov rax, qword ptr [rax]; jmp broken
try_read_queue:    mov eax, 0x46350000; mov rax, qword ptr [rax]; jmp broken
try_write_queue:   mov eax, 0x46350000; mov qword ptr [rax], 0; jmp broken
try_disk_port:     mov edx, 0xcf8; mov eax, 0x80000000; out dx, eax; jmp broken
try_stop_timer:    mov al, 0x30; out 0x43, al; jmp broken
try_read_alias:    mov eax, 0x41000000; mov rax, qword ptr [rax]; jmp broken
try_run_kernel:    mov eax, 0x40100300; jmp rax
try_read_upper:    mov rax, 0xffff800000000000; mov rax, qword ptr [rax]; jmp broken
# Its own memory, against the permissions
try_write_code:    lea rax, [rip + _start]; mov byte ptr [rax], 0; jmp broken
try_run_stack:     mov byte ptr [rsp - 64], 0xc3; lea rax, [rsp - 64]; call rax; jmp broken
try_below_stack:   sub rsp, 0x900000; push rax; jmp broken
# Instructions that only a kernel may use
try_cli:           cli; jmp broken
try_hlt:           hlt; jmp broken
try_sti:           sti; jmp broken
try_int32:         int 32; jmp broken
try_out:           mov edx, 0xf4; xor eax, eax; out dx, al; jmp broken
try_in:            mov edx, 0x60; in al, dx; jmp broken
try_in_far:        mov edx, 0x3f8; in al, dx; jmp broken
try_cr3:           mov rax, cr3; jmp broken
try_set_cr3:       xor eax, eax; mov cr3, rax; jmp broken
try_wrmsr:         mov ecx, 0xc0000082; xor eax, eax; xor edx, edx; wrmsr; jmp broken
try_lgdt:          lgdt [rsp]; jmp broken
try_iret:          push 0x10; push rsp; pushfq; push 0x08; lea rax, [rip + broken]; push rax; iretq
try_far:           push 0x08; lea rax, [rip + broken]; push rax; .byte 0x48, 0xcb
try_int:           int 0x80; jmp broken
try_int14:         int 14; jmp broken
# System calls with the kernel's addresses
try_give_kernel:   mov eax, 99; mov edi, 0x40100000; syscall; jmp want_fault
try_give_tables:   mov eax, 99; mov edi, 0x44000000; syscall; jmp want_fault
try_show_kernel:   mov eax, 1; mov edi, 1; mov esi, 0x40100000; mov edx, 64; syscall; jmp want_fault
try_show_wrap:     mov eax, 1; mov edi, 1; mov rsi, -32; mov edx, 64; syscall; jmp want_fault
try_show_over:     mov eax, 1; mov edi, 1; mov rsi, 0x40000000 - 32; mov edx, 64; syscall; jmp want_fault
try_give_code:     mov eax, 99; lea rdi, [rip + _start]; syscall; jmp want_fault
try_open_kernel:   mov eax, 257; mov esi, 0x40100000; xor edx, edx; syscall; jmp want_fault
try_open_far:      mov eax, 257; mov rsi, -1; xor edx, edx; syscall; jmp want_fault
want_fault:
    cmp rax, -14
    jne broken
    jmp good
try_map_huge:      mov eax, 9; xor edi, edi; mov rsi, -1; mov edx, 3; mov r10d, 0x22; syscall; cmp rax, -12; jne broken; jmp good
try_map_nothing:   mov eax, 9; xor edi, edi; xor esi, esi; mov edx, 3; mov r10d, 0x22; syscall; cmp rax, -22; jne broken; jmp good
try_unmap_kernel:  mov eax, 11; mov edi, 0x40100000; mov esi, 4096; syscall; cmp rax, -22; jne broken; jmp good
try_unmap_far:     mov eax, 11; mov rdi, 0x3ffff000; mov esi, 0x2000; syscall; cmp rax, -22; jne broken; jmp good
try_unmap_own:     mov eax, 11; lea rdi, [rip + _start]; and rdi, -4096; mov esi, 4096; syscall; jmp broken
try_bad_call:      mov eax, 100000; syscall; cmp rax, -38; jne broken; jmp good
try_read_closed:   xor eax, eax; mov edi, 7; mov rsi, rsp; mov edx, 8; syscall; cmp rax, -9; jne broken; jmp good
try_read_far:      xor eax, eax; mov rdi, 0x100000003; mov rsi, rsp; mov edx, 8; syscall; cmp rax, -9; jne broken; jmp good
try_map_kernel:    mov eax, 9; mov edi, 0x40100000; mov esi, 4096; mov edx, 7; mov r10d, 0x32; syscall; cmp rax, -12; jne broken; jmp good
try_map_zero:      mov eax, 9; xor edi, edi; mov esi, 4096; mov edx, 7; mov r10d, 0x32; syscall; cmp rax, -22; jne broken; jmp good
try_map_wrap:      mov eax, 9; mov rdi, -4096; mov esi, 0x2000; mov edx, 7; mov r10d, 0x32; syscall; cmp rax, -12; jne broken; jmp good
try_guard_kernel:  mov eax, 10; mov edi, 0x40100000; mov esi, 4096; mov edx, 7; syscall; cmp rax, -22; jne broken; jmp good
try_guard_closed:  mov eax, 10; mov edi, 0x30000000; mov esi, 4096; mov edx, 7; syscall; cmp rax, -12; jne broken; jmp good
try_guard_write:   mov eax, 10; lea rdi, [rip + _start]; and rdi, -4096; mov esi, 4096; mov edx, 1; syscall; jmp broken
try_stretch_far:   mov eax, 12; xor edi, edi; syscall; mov rbx, rax; mov eax, 12; mov edi, 0x40100000; syscall; cmp rax, rbx; jne broken; jmp good
try_base_kernel:   mov eax, 158; mov edi, 0x1002; mov esi, 0x40100000; syscall; mov rax, qword ptr fs:[0]; jmp broken
try_base_far:      mov eax, 158; mov edi, 0x1002; mov rsi, 0x800000000000; syscall; cmp rax, -1; jne broken; jmp good
try_pipe_kernel:   mov eax, 22; mov edi, 0x40100000; syscall; jmp want_fault
try_stat_kernel:   mov eax, 5; mov edi, 1; mov esi, 0x40100000; syscall; jmp want_fault
try_wait_kernel:   mov eax, 57; syscall; test eax, eax; jz good; mov eax, 61; mov edi, -1; mov esi, 0x40100000; xor edx, edx; syscall; jmp want_fault
try_poll_kernel:   mov eax, 7; mov edi, 0x40100000; mov esi, 1; xor edx, edx; syscall; jmp want_fault
try_list_kernel:   mov eax, 257; mov edi, -100; lea rsi, [rip + dot]; xor edx, edx; syscall; mov edi, eax; mov eax, 217; mov esi, 0x40100000; mov edx, 4096; syscall; jmp want_fault
try_become_kernel: mov eax, 59; mov edi, 0x40100000; xor esi, esi; xor edx, edx; syscall; jmp want_fault
try_words_kernel:  mov eax, 59; lea rdi, [rip + self]; mov esi, 0x40100000; xor edx, edx; syscall; jmp want_fault
try_parts_kernel:  mov eax, 20; mov edi, 1; mov esi, 0x40100000; mov edx, 1; syscall; jmp want_fault
try_action_kernel: mov eax, 13; mov edi, 10; mov esi, 0x40100000; xor edx, edx; mov r10d, 8; syscall; jmp want_fault
try_become_none:   mov eax, 59; lea rdi, [rip + dot]; xor esi, esi; xor edx, edx; syscall; cmp rax, -13; jne broken; jmp good
try_thread:        mov eax, 56; mov edi, 0x10100; xor esi, esi; syscall; cmp rax, -22; jne broken; jmp good
try_many:          xor ebx, ebx                # Only fifteen more programs, and then an error
1:  mov eax, 57; syscall; test eax, eax; jz 2f; js 3f; inc ebx; cmp ebx, 100; jne 1b; jmp broken
2:  mov eax, 34; syscall; jmp 2b
3:  cmp rax, -11; jne broken; cmp ebx, 15; jne broken; mov eax, 62; mov edi, -1; mov esi, 9; syscall; jmp good
try_much:          xor ebx, ebx                # Only so many descriptors
1:  mov eax, 32; mov edi, 1; syscall; test eax, eax; js 2f; inc ebx; cmp ebx, 100; jne 1b; jmp broken
2:  cmp rax, -24; jne broken; cmp ebx, 29; jne broken; jmp good
# Signals: a handler, a stack, or registers to go back to that aren't the program's
try_handler_kernel: mov eax, 0x40100300; jmp send
try_handler_far:   mov rax, 0x800000000000; jmp send
send:
    lea rdi, [rip + action]
    mov qword ptr [rdi], rax
    mov eax, 13; mov rsi, rdi; mov edi, 10; xor edx, edx; mov r10d, 8; syscall
    test rax, rax
    jnz broken
    mov eax, 39; syscall; mov edi, eax; mov esi, 10; mov eax, 62; syscall
    jmp broken
try_signal_stack:  mov rbp, rsp; mov esp, 0x44000000; lea rax, [rip + broken]; jmp send
try_signal_wrap:   mov esp, 64; lea rax, [rip + broken]; jmp send
try_back_kernel:   mov esp, 0x40100000; mov eax, 15; syscall; jmp broken
try_back_far:      sub rsp, 1024; mov rdi, rsp; mov ecx, 1024; mov al, 0xff; rep stosb; mov eax, 15; syscall; jmp broken
try_back_ring:     # Kernel segments, and flags for ports and interrupts, in the registers to go back to
    sub rsp, 1024; mov rdi, rsp; mov ecx, 1024; xor eax, eax; rep stosb
    lea rax, [rip + 5f]
    mov qword ptr [rsp + 168], rax
    mov qword ptr [rsp + 160], rsp
    mov qword ptr [rsp + 176], 0x3000 + 0x4000
    mov qword ptr [rsp + 184], 0x10000008
    mov eax, 15
    syscall
5:  mov eax, cs
    cmp eax, 0x23
    jne broken
    mov edx, 0xf4; xor eax, eax; out dx, al
    jmp broken
try_signal:        lea rax, [rip + 6f]; jmp send       # And one that is right
6:  cmp edi, 10; jne broken; test rsp, 7; jnz broken; jmp good
# A signal in the middle of its work changes no register: a child sends some while the parent looks at its own
try_middle:
    lea rdi, [rip + action]
    lea rax, [rip + 7f]
    mov qword ptr [rdi], rax
    lea rax, [rip + 8f]
    mov qword ptr [rdi + 16], rax
    mov eax, 13; mov rsi, rdi; mov edi, 10; xor edx, edx; mov r10d, 8; syscall
    test rax, rax
    jnz broken
    mov eax, 57; syscall
    test eax, eax
    jz 3f
    mov rbp, 0x1234567890abcdef
    .irp r, rbx, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r13, r14, r15
    mov \r, rbp
    .endr
    vmovq xmm5, rbp
    vpbroadcastq ymm5, xmm5
    vmovdqa ymm15, ymm5
    xor r12d, r12d
1:  .irp r, rbx, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r13, r14, r15
    cmp \r, rbp
    jne broken
    .endr
    vpxor ymm0, ymm5, ymm15
    vptest ymm0, ymm0
    jnz broken
    vmovq rax, xmm15
    cmp rax, rbp
    jne broken
    cmp dword ptr [rip + count], 5
    jb 1b
    jmp good
3:  mov ebx, 40                         # The child: a signal for the parent, and a rest, again and again
4:  mov eax, 110; syscall
    mov edi, eax; mov esi, 10; mov eax, 62; syscall
    mov eax, 35; lea rdi, [rip + rest]; xor esi, esi; syscall
    dec ebx
    jnz 4b
    jmp good
7:  inc dword ptr [rip + count]
    vpcmpeqb ymm5, ymm5, ymm5
    vpxor xmm15, xmm15, xmm15
    xor ebx, ebx; xor ecx, ecx; xor edx, edx; xor r8d, r8d; xor r11d, r11d; mov r12d, 1; std; cmp eax, 1
    ret
8:  mov eax, 15
    syscall
# Flags and stacks that a careless kernel would trip over
try_flags:
    push 0x40ed5                        # Direction, alignment check and all of the arithmetic ones
    popfq
    mov eax, 100000
    syscall
    cld
    cmp rax, -38
    jne broken
    jmp good
try_no_stack:      xor esp, esp; mov eax, 100000; syscall; cmp rax, -38; jne broken; jmp good
try_kernel_stack:  mov esp, 0x43fff000; mov eax, 100000; syscall; cmp rax, -38; jne broken; jmp good
try_fault_stack:   mov esp, 0x43fff000; ud2
# A debug trap that `mov ss` holds back until the system call has begun, when the stack is still the program's
try_held_step:
    mov ecx, ss
    mov eax, 100000
    pushfq
    or dword ptr [rsp], 0x100
    popfq
    mov ss, ecx
    syscall
    cmp rax, -38
    jne broken
    jmp good
try_step:          pushfq; or dword ptr [rsp], 0x100; popfq; nop; jmp broken
# New memory is zeros, even where old memory was
try_clean:
    mov eax, 9; xor edi, edi; mov esi, 0x10000; mov edx, 3; mov r10d, 0x22; syscall
    mov rbx, rax
    mov rdi, rax
    mov ecx, 0x10000
    mov al, 0x5a
    rep stosb
    mov eax, 11; mov rdi, rbx; mov esi, 0x10000; syscall
    test rax, rax
    jne broken
    mov eax, 9; xor edi, edi; mov esi, 0x10000; mov edx, 3; mov r10d, 0x22; syscall
    cmp rax, rbx                        # The same pages again
    jne broken
    mov rdi, rax
    mov ecx, 0x10000
    xor eax, eax
    repe scasb
    jne broken
    jmp good
try_after_unmap:
    mov eax, 9; xor edi, edi; mov esi, 0x1000; mov edx, 3; mov r10d, 0x22; syscall
    mov rbx, rax
    mov byte ptr [rbx], 1
    mov eax, 11; mov rdi, rbx; mov esi, 0x1000; syscall
    mov al, byte ptr [rbx]
    jmp broken
# Its registers are its own: a system call changes only rax, rcx and r11, and no vector register
try_registers:
    mov rbx, 3; mov rbp, 7; mov r8, 8; mov r9, 9; mov r12, 12; mov r13, 13; mov r14, 14; mov r15, 15
    mov rdi, 5; mov rsi, 6; mov rdx, 4; mov r10, 10
    vpcmpeqb ymm7, ymm7, ymm7
    mov eax, 100000
    syscall
    cmp rbx, 3; jne broken
    cmp rbp, 7; jne broken
    cmp r8, 8; jne broken
    cmp r9, 9; jne broken
    cmp r12, 12; jne broken
    cmp r13, 13; jne broken
    cmp r14, 14; jne broken
    cmp r15, 15; jne broken
    cmp rdi, 5; jne broken
    cmp rsi, 6; jne broken
    cmp rdx, 4; jne broken
    cmp r10, 10; jne broken
    vpmovmskb eax, ymm7
    cmp eax, -1; jne broken
    vpxor xmm0, xmm0, xmm0              # And it sees none of the kernel's values in the others
    vptest ymm3, ymm3
    jnz broken
    jmp good
try_divide:        xor ecx, ecx; xor edx, edx; mov eax, 1; div ecx; jmp broken
try_undefined:     ud2

dot: .asciz "."
self: .asciz "/proc/self/exe"
.balign 64
table:
.irp name, read_owners, write_owners, read_pipes, read_queue, write_queue, disk_port, stop_timer, sti, int32
    way \name
.endr
.irp name, read_kernel, write_kernel, write_tables, read_alias, run_kernel, read_upper, write_code, run_stack, below_stack
    way \name
.endr
.irp name, cli, hlt, out, in, in_far, cr3, set_cr3, wrmsr, lgdt, iret, far, int, int14
    way \name
.endr
.irp name, give_kernel, give_tables, show_kernel, show_wrap, show_over, give_code, open_kernel, open_far
    way \name
.endr
.irp name, map_huge, map_nothing, unmap_kernel, unmap_far, unmap_own, bad_call, read_closed, read_far
    way \name
.endr
.irp name, flags, no_stack, kernel_stack, fault_stack, step, clean, after_unmap, registers, divide, undefined
    way \name
.endr
.irp name, map_kernel, map_zero, map_wrap, guard_kernel, guard_closed, guard_write, stretch_far, base_kernel, base_far
    way \name
.endr
.irp name, pipe_kernel, stat_kernel, wait_kernel, poll_kernel, list_kernel, become_kernel, words_kernel, parts_kernel, action_kernel
    way \name
.endr
.irp name, become_none, thread, many, much, handler_kernel, handler_far, signal_stack, signal_wrap, back_kernel, back_far, back_ring, signal, middle, held_step
    way \name
.endr
    .quad 0, 0
.section .data
count: .quad 0
rest: .quad 0, 3000000
action: .quad 0, 0x04000000, broken_address, 0
.set broken_address, 0
.section .note.GNU-stack, "", @progbits
