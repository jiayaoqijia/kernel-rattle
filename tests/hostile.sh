#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# hostile.sh: runs each way of hostile.S on the kernel. A way that must fail ends with a signal's status, and the others
# with 0. In no case may the kernel itself get an exception.

set -u
here=$(cd "$(dirname "$0")" && pwd); box=$(mktemp -d); trap 'rm -rf "$box"' EXIT; cd "$box" || exit 1
gcc -nostdlib -static-pie -o hostile "$here/hostile.S" || exit 1
fault=139 trap=133 none=0 bad=0 n=0
check() {
    local want=$1; shift
    for way in "$@"; do
        n=$((n + 1)); "$here/../exec.sh" hostile "$way" > out 2> err; got=$?
        if [ $got != "$want" ] || grep -q "kernel itself" err; then echo "$way: status $got, not $want: $(head -c 200 err)"; bad=$((bad + 1)); fi
        [ -s out ] && { echo "$way: it showed something"; bad=$((bad + 1)); }
    done
}
check $fault read_kernel write_kernel write_tables read_alias read_owners write_owners read_pipes read_queue write_queue disk_port stop_timer run_kernel \
    read_upper write_code run_stack below_stack cli sti hlt out in in_far cr3 set_cr3 wrmsr lgdt iret far int int14 int32 unmap_own after_unmap \
    guard_write base_kernel handler_kernel handler_far signal_stack signal_wrap back_kernel back_far back_ring
check $none give_kernel give_tables show_kernel show_wrap show_over give_code open_kernel open_far map_huge map_nothing \
    unmap_kernel unmap_far bad_call read_closed read_far flags no_stack kernel_stack clean registers \
    map_kernel map_zero map_wrap guard_kernel guard_closed stretch_far base_far pipe_kernel stat_kernel wait_kernel poll_kernel list_kernel \
    become_kernel words_kernel parts_kernel action_kernel become_none thread many much signal middle
check 132 undefined fault_stack
check 136 divide
check 139 step
check 139 held_step # QEMU traps before the system call. A processor that holds the trap back would end this with 0
echo "$n ways, $bad of them wrong"
[ $bad = 0 ]
