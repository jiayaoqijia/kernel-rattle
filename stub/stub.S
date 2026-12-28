# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# The only code in this kernel that isn't Rattle, and so the only code of it that no proof covers.
#
# It starts the processor, enters and leaves user mode, and reaches the devices. It decides nothing:
# each function here keeps a contract of ../kernel/src/machine.rt, which the kernel's verdict assumes.
#
# One processor. The timer interrupts a program, or the kernel while `machine_pause` waits, and nothing else. For the kernel
# every address below 4 GiB is mapped to itself. A program has the first GiB of addresses for its own pages, and sees
# the kernel's above that only as pages that it can't use. So the image and all the kernel's memory lie above 1 GiB.

.intel_syntax noprefix

# ../kernel/src/machine.rt has the same numbers.
.set PROGRAMS, 16
.set TABLES, 0x44000000             # Where the page tables of the programs lie, 515 for each
.set TREE, 515 * 4096
.set TABLE_WORDS, PROGRAMS * 515 * 512
.set OWNERS, 0x46040000             # A word for each frame, and one more
.set OWNERS_LENGTH, 262145
.set PIPES, 0x46250000
.set PIPES_LENGTH, 16 * 65536
.set QUEUE, 0x46350000              # Three pages that the disk and the kernel share, and the bytes that go to and fro
.set BUFFER, 0x46360000
.set BUFFER_LENGTH, 65536
.set ARENA, 0x46400000              # Files and the kernel's heap, up to the archive
.set USER, 0x1000000                # The programs' memory: all from 16 MiB to 1 GiB
.set USER_LENGTH, 0x3f000000

# Offsets into `Frame`.
.set at_rax, 0; .set at_rbx, 8; .set at_rcx, 16; .set at_rdx, 24; .set at_rsi, 32; .set at_rdi, 40; .set at_rbp, 48; .set at_rsp, 56
.set at_r8, 64; .set at_r9, 72; .set at_r10, 80; .set at_r11, 88; .set at_r12, 96; .set at_r13, 104; .set at_r14, 112; .set at_r15, 120
.set at_rip, 128; .set at_flags, 136; .set at_cause, 144; .set at_code, 152; .set at_address, 160
.set at_base, 168

# The kernel's own stack grows down from 1 GiB and 64 MiB, and its image ends below that.
.set stack_top, 0x44000000
.set stack_size, 16 << 20

.set KERNEL_CODE, 0x08
.set KERNEL_DATA, 0x10
.set USER_DATA, 0x18 + 3
.set USER_CODE, 0x20 + 3
.set TASK, 0x28

# The timer (an 8254) and the interrupt controller (a pair of 8259s) are the PC's old ones, which are reached through ports.
.set TURN, 11932                    # How far the timer counts for a turn: 10 ms of its 1193182 Hz
.set MEASURE, 59659                 # and to measure the processor's clock: 50 ms, which are so many nanoseconds:
.set MEASURED, 49999916

# QEMU's `-kernel` looks for this note, and starts at `start` in 32-bit mode without paging.
.section .note.pvh, "a", @note
    .long 4, 8, 18
    .asciz "Xen"
    .quad start

.section .text, "ax", @progbits

.code32
.globl start
start:
    cli
    cld
    mov esp, stack_top
    mov dword ptr [start_info], ebx

    # 2 MiB pages from 0 to 4 GiB, for the kernel only. 0xe3 is present, writable, accessed, dirty, large.
    mov edi, offset directories
    mov eax, 0xe3
    xor ecx, ecx
1:  mov dword ptr [edi + ecx * 8], eax
    mov dword ptr [edi + ecx * 8 + 4], 0
    add eax, 0x200000
    inc ecx
    cmp ecx, 2048
    jne 1b
    mov eax, offset directories + 0x63
    xor ecx, ecx
2:  mov dword ptr [kernel_pointers + ecx * 8], eax
    add eax, 0x1000
    inc ecx
    cmp ecx, 4
    jne 2b
    mov dword ptr [kernel_root], offset kernel_pointers + 0x63

    mov eax, offset kernel_root
    mov cr3, eax
    mov eax, 0x40620                # PAE, OSFXSR, OSXMMEXCPT, OSXSAVE
    mov cr4, eax
    mov ecx, 0xc0000080             # EFER: SYSCALL, long mode, no-execute
    mov eax, 0x901
    xor edx, edx
    wrmsr
    mov eax, 0x80010033             # Paging, write protection, FPU errors, FPU, protection
    mov cr0, eax
    lgdt [segments_pointer]
    ljmp KERNEL_CODE, offset start64

.code64
start64:
    mov eax, KERNEL_DATA
    mov ds, eax
    mov es, eax
    mov ss, eax
    xor eax, eax
    mov fs, eax
    mov gs, eax
    mov rsp, stack_top

    xor ecx, ecx                    # x87, SSE and AVX registers
    mov eax, 7
    xor edx, edx
    xsetbv
    mov edi, offset registers       # Each program starts with the default modes, and zeros
    mov ecx, PROGRAMS * 2 + 1
4:  mov word ptr [rdi], 0x37f
    mov dword ptr [rdi + 24], 0x1f80
    add edi, 1024
    dec ecx
    jnz 4b

    # The task segment, whose address is spread over its descriptor.
    mov eax, offset task
    mov word ptr [segments + TASK + 2], ax
    shr eax, 16
    mov byte ptr [segments + TASK + 4], al
    mov byte ptr [segments + TASK + 7], ah
    mov word ptr [task + 102], 104  # Its table of ports begins past its end, so the program may use none
    mov eax, TASK
    ltr ax

    # 32 exceptions and 16 interrupts, each through an interrupt gate for the kernel only.
    mov esi, offset traps
    mov edi, offset gates
    mov ecx, 48
3:  mov word ptr [rdi], si
    mov word ptr [rdi + 2], KERNEL_CODE
    mov word ptr [rdi + 4], 0x8e00
    mov eax, esi
    shr eax, 16
    mov word ptr [rdi + 6], ax
    mov qword ptr [rdi + 8], 0
    add esi, 16
    add edi, 16
    dec ecx
    jnz 3b
    lidt [gates_pointer]

    # Interrupt 32 is the timer's, once for each count. Nothing else may interrupt. The controllers get their four words each:
    # begin, the first number, how the two are joined, and that an interrupt is over once the processor has taken it.
    mov al, 0x11
    out 0x20, al
    out 0xa0, al
    mov al, 32
    out 0x21, al
    mov al, 40
    out 0xa1, al
    mov al, 4
    out 0x21, al
    mov al, 2
    out 0xa1, al
    mov al, 3
    out 0x21, al
    out 0xa1, al
    mov al, 0xfe
    out 0x21, al
    mov al, 0xff
    out 0xa1, al

    # How long a tick of the processor's clock is, in 2^-32 ns: the timer's third counter runs once while the clock does.
    in al, 0x61
    and al, 0xfc
    or al, 1
    out 0x61, al
    mov al, 0xb0
    out 0x43, al
    mov al, MEASURE & 0xff
    out 0x42, al
    mov al, MEASURE >> 8
    out 0x42, al
    rdtsc
    mov dword ptr [clock_start], eax
    mov dword ptr [clock_start + 4], edx
5:  in al, 0x61
    test al, 0x20
    jz 5b
    rdtsc
    shl rdx, 32
    or rax, rdx
    sub rax, qword ptr [clock_start]
    mov rcx, rax
    mov rax, MEASURED << 32
    xor edx, edx
    div rcx
    mov qword ptr [clock_tick], rax

    mov ecx, 0xc0000081             # STAR
    xor eax, eax
    mov edx, KERNEL_CODE
    wrmsr
    mov ecx, 0xc0000082             # LSTAR
    mov eax, offset system_call
    xor edx, edx
    wrmsr
    mov ecx, 0xc0000084             # SFMASK: every flag
    mov eax, 0xfffffffd
    xor edx, edx
    wrmsr

    # `main` with one argument, its name. The runtime takes the page of `argv` as the stack's first.
    sub rsp, 4096
    mov rax, 0x006c656e72656b       # "kernel"
    push rax
    mov rcx, rsp
    push 0                          # The end of the auxiliary vector, of the environment, of `argv`
    push 0
    push 0
    push 0
    push rcx
    push 1
    mov edi, 1
    lea rsi, [rsp + 8]
    lea rdx, [rsp + 24]
    call main
    jmp stop

# --- The functions of machine.rt ---

# memory() -> Memory, whose address is in rdi: nine slices.
.globl machine_memory
machine_memory:
    cmp byte ptr [given], 0
    jne stop
    mov byte ptr [given], 1
    mov eax, dword ptr [start_info]
    cmp dword ptr [rax], 0x336ec578
    jne stop
    cmp dword ptr [rax + 12], 1     # One module, which QEMU puts at the end of memory
    jne stop
    mov rsi, qword ptr [rax + 16]
    mov rcx, qword ptr [rsi]        # Its address, and its size
    mov rdx, qword ptr [rsi + 8]
    mov qword ptr [rdi + 80], rcx
    mov qword ptr [rdi + 88], rdx
    and rcx, -4096
    mov qword ptr [arena_end], rcx  # The last quarter is the kernel's heap
    sub rcx, ARENA
    jbe poor
    mov rdx, rcx
    shr rdx, 2
    and rdx, -4096
    sub rcx, rdx
    lea rdx, [rcx + ARENA]
    mov qword ptr [arena_next], rdx
    mov qword ptr [rdi], TABLES
    mov qword ptr [rdi + 8], TABLE_WORDS
    mov qword ptr [rdi + 16], OWNERS
    mov qword ptr [rdi + 24], OWNERS_LENGTH
    mov qword ptr [rdi + 32], PIPES
    mov qword ptr [rdi + 40], PIPES_LENGTH
    mov qword ptr [rdi + 48], USER
    mov qword ptr [rdi + 56], USER_LENGTH
    mov qword ptr [rdi + 64], ARENA # The rest is for files
    mov qword ptr [rdi + 72], rcx
    mov rsi, qword ptr [rax + 24]   # The command line, up to its zero
    mov qword ptr [rdi + 96], rsi
    xor ecx, ecx
2:  cmp byte ptr [rsi + rcx], 0
    je 3f
    inc rcx
    jmp 2b
3:  mov qword ptr [rdi + 104], rcx
    mov qword ptr [rdi + 112], QUEUE
    mov qword ptr [rdi + 120], 8
    mov qword ptr [rdi + 128], BUFFER
    mov qword ptr [rdi + 136], BUFFER_LENGTH
    mov rax, rdi
    ret

# console(text, length, other): each byte to the first serial port or the second, once it has room.
.globl machine_console
machine_console:
    mov r8, rsi
    mov rsi, rdi
    mov r9d, 0x3f8                  # The first port's registers. The second's are 0x100 lower
    test dl, dl
    jz 1f
    mov r9d, 0x2f8
1:  test r8, r8
    jz 3f
    lea edx, [r9 + 5]
2:  in al, dx
    test al, 0x20
    jz 2b
    mov edx, r9d
    lodsb
    out dx, al
    dec r8
    jmp 1b
3:  ret

# input() -> the next byte that came in on the first serial port, or 256 if there is none.
.globl machine_input
machine_input:
    mov edx, 0x3fd
    in al, dx
    test al, 1
    mov eax, 256
    jz 1f
    mov edx, 0x3f8
    in al, dx
    movzx eax, al
1:  ret

# pause(): rests until the timer has counted a turn.
.globl machine_pause
machine_pause:
    mov al, 0x30                    # The timer's first counter, once
    out 0x43, al
    mov al, TURN & 0xff
    out 0x40, al
    mov al, TURN >> 8
    out 0x40, al
    mov byte ptr [resting], 1
    sti                             # No interrupt comes before the next instruction
    hlt
    cmp byte ptr [resting], 0       # The interrupt has turned them off again
    jne stop
    ret

# random() -> 64 bits of the processor's random numbers.
.globl machine_random
machine_random:
    rdrand rax
    jnc machine_random
    ret

# floats(to, from): copies vector and floating-point registers from one place to another. Places 0 to 15 are the programs', 16
# has those of a new program, and the others are for the kernel to keep some.
.globl machine_floats
machine_floats:
    cmp rdi, PROGRAMS * 2 + 1
    jae stop
    cmp rdi, PROGRAMS
    je stop
    cmp rsi, PROGRAMS * 2 + 1
    jae stop
    shl edi, 10
    add edi, offset registers
    shl esi, 10
    add esi, offset registers
    mov ecx, 128
    rep movsq
    ret

# output(bytes, length): each byte to QEMU's debug port, which writes them to a file.
.globl machine_output
machine_output:
    mov rcx, rsi
    mov rsi, rdi
    mov edx, 0xe9
    rep outsb
    ret

# clock() -> nanoseconds: the processor's clock since the start.
.globl machine_clock
machine_clock:
    rdtsc
    shl rdx, 32
    or rax, rdx
    sub rax, qword ptr [clock_start]
    mul qword ptr [clock_tick]
    shrd rax, rdx, 32
    ret

# pci(eax: a register of the bus) -> eax: its value
pci:
    mov edx, 0xcf8
    out dx, eax
    mov edx, 0xcfc
    in eax, dx
    ret

# disk_size() -> sectors: looks for a virtio disk on the first bus and starts it. 0 if there is none.
.globl machine_disk_size
machine_disk_size:
    push rbx
    mov ebx, 0x80000000
1:  mov eax, ebx
    call pci
    cmp eax, 0x10011af4             # A disk with the old interface, which has its registers in ports
    je 2f
    add ebx, 0x800
    cmp ebx, 0x80010000
    jb 1b
    jmp 9f
2:  lea eax, [rbx + 4]              # It may use its ports, and memory by itself
    call pci
    or eax, 5
    out dx, eax
    lea eax, [rbx + 0x10]
    call pci
    test al, 1
    jz 9f
    and eax, -4
    mov ebx, eax                    # Its first port
    lea edx, [rbx + 0x12]
    xor eax, eax                    # Reset, seen, known
    out dx, al
    mov al, 1
    out dx, al
    mov al, 3
    out dx, al
    lea edx, [rbx + 4]              # None of its extras. So a write is durable when the disk says that it is done
    xor eax, eax
    out dx, eax
    lea edx, [rbx + 0xe]            # The first queue, and its length
    out dx, ax
    lea edx, [rbx + 0xc]
    in ax, dx
    movzx eax, ax
    test eax, eax
    jz 9f
    cmp eax, 256
    ja 9f
    mov dword ptr [queue_length], eax
    mov ecx, eax                    # Its requests, 16 bytes each, then what the kernel offers, and what the disk has done
    shl ecx, 4
    add ecx, QUEUE
    mov qword ptr [offered], rcx
    lea ecx, [rcx + rax * 2 + 6 + 4095]
    and ecx, -4096
    mov qword ptr [done], rcx
    push rdi
    mov edi, QUEUE
    mov ecx, 3 * 4096
    xor eax, eax
    rep stosb
    pop rdi
    lea edx, [rbx + 8]
    mov eax, QUEUE >> 12
    out dx, eax
    lea edx, [rbx + 0x12]           # Ready
    mov al, 7
    out dx, al
    mov dword ptr [disk], ebx
    lea edx, [rbx + 0x14]
    in eax, dx
    mov ecx, eax
    add edx, 4
    in eax, dx
    shl rax, 32
    or rax, rcx
    pop rbx
    ret
9:  xor eax, eax
    pop rbx
    ret

# disk(request, 8, buffer, its length, sector, count, write) -> done: hands the request to the disk, and waits.
.globl machine_disk
machine_disk:
    mov r10d, dword ptr [disk]
    test r10d, r10d
    jz stop
    cmp rdi, QUEUE
    jne stop
    cmp rsi, 8
    jne stop
    cmp rdx, BUFFER
    jne stop
    cmp rcx, BUFFER_LENGTH
    jne stop
    mov byte ptr [rdi + 64], 0xff   # Where the disk writes how it went
    mov rax, qword ptr [offered]
    movzx ecx, word ptr [rax + 2]
    mov edx, dword ptr [queue_length]
    dec edx
    and edx, ecx
    mov word ptr [rax + rdx * 2 + 4], 0
    inc ecx
    mov word ptr [rax + 2], cx
    lea edx, [r10 + 0x10]
    xor eax, eax
    out dx, ax
    mov rax, qword ptr [done]
1:  pause
    cmp word ptr [rax + 2], cx
    jne 1b
    xor eax, eax
    cmp byte ptr [rdi + 64], 0
    sete al
    ret

# off(status): gives the status to the host as the last byte of the output, and ends QEMU.
.globl machine_off
machine_off:
    mov eax, edi
    mov edx, 0xe9
    out dx, al
    mov edx, 0xf4
    out dx, eax
stop:
    cli
    hlt
    jmp stop

# run(frame, tables, their length, who, user, its length, fresh): runs program `who` until it enters the kernel.
.globl machine_run
machine_run:
    cmp rsi, TABLES                 # The contract is about this memory, so stop at any other
    jne stop
    cmp rdx, TABLE_WORDS
    jne stop
    cmp rcx, PROGRAMS
    jae stop
    cmp r8, USER
    jne stop
    cmp r9, USER_LENGTH
    jne stop
    cmp byte ptr [rsp + 8], 0       # A new turn: the timer starts again
    je 1f
    mov al, 0x30
    out 0x43, al
    mov al, TURN & 0xff
    out 0x40, al
    mov al, TURN >> 8
    out 0x40, al
1:  imul eax, ecx, TREE
    add rsi, rax                    # The root of its tables
    shl ecx, 10
    add ecx, offset registers

    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov qword ptr [kernel_stack], rsp
    mov qword ptr [task + 4], rsp   # Where an exception in the program pushes
    mov qword ptr [frame], rdi
    mov qword ptr [saved], rcx
    mov byte ptr [in_program], 1
    mov eax, 7
    xor edx, edx
    xrstor [rcx]
    mov ecx, 0xc0000100             # Where `fs` begins
    mov eax, dword ptr [rdi + at_base]
    mov edx, dword ptr [rdi + at_base + 4]
    wrmsr
    mov cr3, rsi

    push USER_DATA
    push qword ptr [rdi + at_rsp]
    mov rax, qword ptr [rdi + at_flags]
    and eax, 0xcd5                  # Only what arithmetic sets, and the direction
    or eax, 0x202                   # and it can be interrupted
    push rax
    push USER_CODE
    push qword ptr [rdi + at_rip]
    mov rax, qword ptr [rdi + at_rax]
    mov rbx, qword ptr [rdi + at_rbx]
    mov rcx, qword ptr [rdi + at_rcx]
    mov rdx, qword ptr [rdi + at_rdx]
    mov rsi, qword ptr [rdi + at_rsi]
    mov rbp, qword ptr [rdi + at_rbp]
    mov r8, qword ptr [rdi + at_r8]
    mov r9, qword ptr [rdi + at_r9]
    mov r10, qword ptr [rdi + at_r10]
    mov r11, qword ptr [rdi + at_r11]
    mov r12, qword ptr [rdi + at_r12]
    mov r13, qword ptr [rdi + at_r13]
    mov r14, qword ptr [rdi + at_r14]
    mov r15, qword ptr [rdi + at_r15]
    mov rdi, qword ptr [rdi + at_rdi]
    iretq

# --- The ways back ---

# SYSCALL comes here, with the program's stack, its next address in rcx and its flags in r11.
system_call:
    cmp byte ptr [in_program], 0
    je from_runtime
    mov qword ptr [program_stack], rsp
    mov rsp, qword ptr [frame]
    mov qword ptr [rsp + at_rdi], rdi
    mov rdi, rsp
    mov rsp, qword ptr [kernel_stack]
    mov qword ptr [rdi + at_rax], rax
    mov qword ptr [rdi + at_rip], rcx
    mov qword ptr [rdi + at_flags], r11
    mov rax, qword ptr [program_stack]
    mov qword ptr [rdi + at_rsp], rax
    mov qword ptr [rdi + at_cause], 256
    mov qword ptr [rdi + at_code], 0
    mov qword ptr [rdi + at_address], 0
    jmp leave

# Each exception pushes an error code or a zero, and its number. So does each interrupt.
.balign 16
traps:
.set number, 0
.rept 48
    .balign 16
    .if (number == 8) || (number >= 10 && number <= 14) || (number == 17) || (number == 21) || (number == 29) || (number == 30)
    .else
    push 0
    .endif
    push number
    jmp trap
    .set number, number + 1
.endr
.balign 16

trap:
    test byte ptr [rsp + 24], 3     # The code segment that it interrupted
    jz in_kernel
    push rdi
    mov rdi, qword ptr [frame]
    mov qword ptr [rdi + at_rax], rax
    pop qword ptr [rdi + at_rdi]
    pop qword ptr [rdi + at_cause]
    pop qword ptr [rdi + at_code]
    pop qword ptr [rdi + at_rip]
    pop rax
    pop qword ptr [rdi + at_flags]
    pop qword ptr [rdi + at_rsp]
    pop rax
    mov rax, cr2
    mov qword ptr [rdi + at_address], rax

leave:
    mov qword ptr [rdi + at_rbx], rbx
    mov qword ptr [rdi + at_rcx], rcx
    mov qword ptr [rdi + at_rdx], rdx
    mov qword ptr [rdi + at_rsi], rsi
    mov qword ptr [rdi + at_rbp], rbp
    mov qword ptr [rdi + at_r8], r8
    mov qword ptr [rdi + at_r9], r9
    mov qword ptr [rdi + at_r10], r10
    mov qword ptr [rdi + at_r11], r11
    mov qword ptr [rdi + at_r12], r12
    mov qword ptr [rdi + at_r13], r13
    mov qword ptr [rdi + at_r14], r14
    mov qword ptr [rdi + at_r15], r15
    mov eax, 7
    xor edx, edx
    mov rcx, qword ptr [saved]
    xsave [rcx]
    mov eax, offset kernel_root
    mov cr3, rax
    mov byte ptr [in_program], 0
    xor eax, eax                    # The next program sees nothing in these
    mov ds, eax
    mov es, eax
    mov fs, eax
    mov gs, eax
    fninit                          # The kernel's own modes for floats
    ldmxcsr dword ptr [default_modes]
    vzeroupper
    cld
    mov rsp, qword ptr [kernel_stack]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

# The timer, while the kernel rests: it goes on, without interrupts.
in_kernel:
    cmp dword ptr [rsp], 32         # Or 39, where a controller reports an interrupt that has gone again
    jb fault
    cmp byte ptr [resting], 0
    je fault
    mov byte ptr [resting], 0
    add rsp, 16
    and dword ptr [rsp + 16], 0xfffffdff
    iretq

# An exception in the kernel itself. Says so, and stops with status 125.
fault:
    mov edi, offset fault_text
    mov esi, offset fault_length
    mov edx, 1
    call machine_console
    mov edi, 125
    jmp machine_off

# The archive lies where the files should.
poor:
    mov edi, offset poor_text
    mov esi, offset poor_length
    mov edx, 1
    call machine_console
    mov edi, 127
    jmp machine_off

# --- What Rattle's runtime expects of libc and Linux ---

# It makes a few system calls of its own as it starts, from kernel mode.
from_runtime:
    cmp eax, 97                     # getrlimit: the stack below
    jne 1f
    mov qword ptr [rsi], stack_size
    mov qword ptr [rsi + 8], stack_size
    xor eax, eax
    jmp rcx
1:  cmp eax, 9                      # mmap: whole pages of an arena, which nothing frees
    jne 2f
    mov r11, qword ptr [arena_next]
    lea rax, [r11 + rsi + 4095]
    and rax, -4096
    cmp rax, qword ptr [arena_end]
    ja 5f
    mov qword ptr [arena_next], rax
    mov qword ptr [saved_rdi], rdi  # Zeros, as Linux gives them
    mov qword ptr [saved_rcx], rcx
    mov rdi, r11
    mov rcx, rax
    sub rcx, r11
    xor eax, eax
    rep stosb
    mov rcx, qword ptr [saved_rcx]
    mov rdi, qword ptr [saved_rdi]
    mov rax, r11
    jmp rcx
5:  mov rax, -12
    jmp rcx
2:  cmp eax, 14                     # rt_sigprocmask, which it asks whether the stack goes down to rsi
    jne 3f
    mov rax, -22                    # It does
    cmp rsi, stack_top - stack_size
    jae 4f
    mov rax, -14                    # It doesn't
4:  jmp rcx
3:  mov rax, -38                    # No such call
    jmp rcx

# One thread, so its values lie in one array.
.globl pthread_key_create
.hidden pthread_key_create
pthread_key_create:
    mov eax, dword ptr [keys]
    mov dword ptr [rdi], eax
    inc dword ptr [keys]
    xor eax, eax
    ret
.globl pthread_getspecific
.hidden pthread_getspecific
pthread_getspecific:
    mov edi, edi
    mov rax, qword ptr [values + rdi * 8]
    ret
.globl pthread_setspecific
.hidden pthread_setspecific
pthread_setspecific:
    mov edi, edi
    mov qword ptr [values + rdi * 8], rsi
    xor eax, eax
    ret
.globl pthread_self
.hidden pthread_self
pthread_self:
    mov eax, 1
    ret
.globl pthread_create, pthread_detach
.hidden pthread_create, pthread_detach
pthread_create:
pthread_detach:
    mov eax, 11
    ret
.globl mprotect
.hidden mprotect
mprotect:
    xor eax, eax
    ret
.globl exit
.hidden exit
exit:
    jmp machine_off

.section .rodata, "a", @progbits
fault_text:
    .ascii "kernel: an exception in the kernel itself\n"
.set fault_length, . - fault_text
poor_text:
    .ascii "kernel: too little memory\n"
.set poor_length, . - poor_text
.balign 8
default_modes:
    .long 0x1f80

.section .data, "aw", @progbits
.balign 16
segments:
    .quad 0
    .quad 0x00af9a000000ffff        # Kernel's code and data
    .quad 0x00cf92000000ffff
    .quad 0x00cff2000000ffff        # The program's data and code
    .quad 0x00affa000000ffff
    .quad 0x0000890000000067        # The task, whose address `start64` fills in
    .quad 0
arena_next:                         # First these few pages, and later the kernel's heap
    .quad arena
arena_end:
    .quad arena + 16 * 4096
segments_pointer:
    .word . - segments - 1
    .quad segments
gates_pointer:
    .word 48 * 16 - 1
    .quad gates
.section .bss, "aw", @nobits
.balign 4096
kernel_root: .skip 4096
kernel_pointers: .skip 4096
registers: .skip (PROGRAMS * 2 + 1) * 1024 # XSAVE's area for each program, one that never changes, and one more for each program
arena: .skip 16 * 4096
gates: .skip 48 * 16
task: .skip 104
kernel_stack: .skip 8
program_stack: .skip 8
frame: .skip 8
saved: .skip 8
offered: .skip 8
done: .skip 8
saved_rdi: .skip 8
saved_rcx: .skip 8
clock_start: .skip 8
clock_tick: .skip 8
values: .skip 64 * 8
keys: .skip 4
start_info: .skip 4
disk: .skip 4
queue_length: .skip 4
in_program: .skip 1
resting: .skip 1
given: .skip 1

# The programs' tables name these four pages by their addresses, so the linker puts them at fixed ones.
.section .directories, "aw", @nobits
.globl directories
directories: .skip 4 * 4096

.section .note.GNU-stack, "", @progbits
