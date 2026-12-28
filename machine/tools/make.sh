#!/bin/sh
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# make.sh: writes Enter.antt, Leave.antt and Gates.antt of ../src/Stub from the texts here. Those three have a line for each instruction.
set -e
cd "$(dirname "$0")"
python3 gen_leave.py
python3 gen_gates.py
python3 rows.py
rm -f in/Leave.antt in/Gates.antt
