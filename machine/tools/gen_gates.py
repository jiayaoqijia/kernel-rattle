#!/usr/bin/env python3
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# gen_gates.py: writes in/Gates.antt, about the 48 entries that begin at `traps`
P='layout profile cpu text Then'
coded={8,10,11,12,13,14,17,21,29,30}
out='''-- Copyright 2026 The kernel-rattle Authors
-- SPDX-License-Identifier: GPL-3.0-only

-- The entries of the 48 exceptions and interrupts: each puts its number on the stack, and a zero where the processor has pushed no error code.

from Prim.Native.Nat use suc, zero, ℕ, ◌%◌, ◌*◌, ◌+◌, ◌-◌, ◌<◌, ◌^◌, ◌≤◌
from RattleLemmas.Memory use store_bytes, update
from RattleLemmas.Processor use Core, set_gpr, set_mem
from RattleLemmas.Proofs.Memory use load_bytes-store_bytes, load_bytes-store_bytes_apart, store_bytes-lt, store_bytes_outside
from Ring0.Stub.Gate use @GATE
use Ring0.Stub.Listing as L
from Ring0.Stub.Memory use Writable, keeps_code, part, stores, word
from Ring0.Stub.Row use Row, go, calm, more
use Ring0.Stub.Simple as S
from Ring0.Stub.World use Layout, stub
from X86.Base.Address use Contents
from X86.Config.Config use CpuModel
from X86.Config.Profile use Profile
from X86.Init use false, true, ◌≡◌
from X86.State.Mode use Regs-runsPlainly
from X86.State.Regs use Regs
from native.Bool use eqb
from std.Logic use ◌⊎◌
from std.Path use refl

mod _ {layout : Layout} {profile : Profile} {cpu : CpuModel} {text : ℕ → ℕ} {Then : Regs → Contents → Type 0}
    (gate : Gate layout text) where
  -- `trap` finds the number at the top of the stack, and the error code or zero above it.
  pub record Named (number : ℕ) (before after : Core stub) : Type 0 where
    pub same_perm : after.perm ≡ before.perm
    pub same_vec : after.vec ≡ before.vec
    pub same_high : after.high ≡ before.high
    pub are_bytes : ((address : ℕ) → before.mem address < 256) → (address : ℕ) → after.mem address < 256
    pub sp : after.gpr 4 ≡ before.gpr 4 - 8
    pub same_gpr : (n : ℕ) → eqb n 4 ≡ false → after.gpr n ≡ before.gpr n
    pub number_there : word after.mem (before.gpr 4 - 8) ≡ number
    pub elsewhere : (address : ℕ) → (address < before.gpr 4 - 8) ⊎ (before.gpr 4 ≤ address) → after.mem address ≡ before.mem address

  pub record Zero (number : ℕ) (before after : Core stub) : Type 0 where
    pub same_perm : after.perm ≡ before.perm
    pub same_vec : after.vec ≡ before.vec
    pub same_high : after.high ≡ before.high
    pub are_bytes : ((address : ℕ) → before.mem address < 256) → (address : ℕ) → after.mem address < 256
    pub sp : after.gpr 4 ≡ before.gpr 4 - 16
    pub same_gpr : (n : ℕ) → eqb n 4 ≡ false → after.gpr n ≡ before.gpr n
    pub number_there : word after.mem (before.gpr 4 - 16) ≡ number
    pub no_code : word after.mem (before.gpr 4 - 8) ≡ 0
    pub elsewhere : (address : ℕ) → (address < before.gpr 4 - 16) ⊎ (before.gpr 4 ≤ address) → after.mem address ≡ before.mem address

  abbrev Entry : (What : Core stub → Core stub → Type 0) (steps at : ℕ) → Type 0
  Entry What steps at =
      (rest : Regs) (core : Core stub) (count : ℕ)
      → Regs-runsPlainly rest ≡ true
      → core.perm ≡ layout.permissions
      → 4096 ≤ core.gpr 4
      → core.gpr 4 < 2 ^ 47
      → Writable layout (core.gpr 4 - 16) 16
      → ((after : Core stub) → What core after → Row '''+P+''' count rest after 0x40100288)
      → Row '''+P+''' (more steps count) rest core at

'''
out+='''  zeroed : (number : ℕ) {core : Core stub} → 4096 ≤ core.gpr 4 → number < 256
      → Zero number core (set_mem (set_gpr (set_gpr core 4 (core.gpr 4 - 8)) 4 (core.gpr 4 - 16))
          (store_bytes (store_bytes core.mem 8 (core.gpr 4 - 8) 0) 8 (core.gpr 4 - 16) number))
  unfolding update
  zeroed number {core} high small = record {
    same_perm = refl;
    same_vec = refl;
    same_high = refl;
    are_bytes = λ old. store_bytes-lt (store_bytes core.mem 8 (core.gpr 4 - 8) 0) 8 (core.gpr 4 - 16) number (store_bytes-lt core.mem 8 (core.gpr 4 - 8) 0 old);
    sp = refl;
    same_gpr = λ n a. rw a refl;
    number_there = grind only (load_bytes-store_bytes, load_bytes-store_bytes_apart, high, small);
    no_code = grind only (load_bytes-store_bytes, load_bytes-store_bytes_apart, high);
    elsewhere = λ address apart. grind only (store_bytes_outside, high, apart);
  }

  named : (number : ℕ) {core : Core stub} → 4096 ≤ core.gpr 4 → number < 256
      → Named number core (set_mem (set_gpr core 4 (core.gpr 4 - 8)) (store_bytes core.mem 8 (core.gpr 4 - 8) number))
  unfolding update
  named number {core} high small = record {
    same_perm = refl;
    same_vec = refl;
    same_high = refl;
    are_bytes = λ old. store_bytes-lt core.mem 8 (core.gpr 4 - 8) number old;
    sp = refl;
    same_gpr = λ n a. rw a refl;
    number_there = grind only (load_bytes-store_bytes, load_bytes-store_bytes_apart, high, small);
    elsewhere = λ address apart. grind only (store_bytes_outside, high, apart);
  }

'''
import re,os
here=os.path.dirname(os.path.abspath(__file__))
at=[(int(m[1]),m[2]) for m in re.finditer(r'-- (?:push|jmp)[^\n]*\n  pub at_(\d+) : Code layout profile cpu text \(base \+ \d+\) L\.(bytes_\d+)',open(here+'/../src/Stub/Gate.antt').read())]
offs=[o for o,_ in at if o>=608]
for v in range(48):
    b=608+16*v; items=[]
    es=[o for o in offs if b<=o<b+16]
    sp='core.gpr 4'
    pushes=[0,v] if v not in coded else [v]
    for i,x in enumerate(pushes):
        t=f'({sp} - {8*(i+1)})'
        wr=f'(part layout writable {t} 8 omega omega)'
        items.append(f'{es[i]} ! S.push_imm {{top = {t[1:-1]}}} {x} (omega (high, low)) (stores layout same_perm 8 {t} {x} {wr}) ! keeps_code layout _ 8 {t} _ {wr}')
    dist=0x40100288-(0x40100100+es[-1]+5)
    items.append(f'{es[-1]} S.jmp {2**64+dist} omega omega')
    what='Zero' if v not in coded else 'Named'
    m='core.mem'
    out+=f'  pub entry_{v} : Entry ({what} {v}) {len(items)} {0x40100100+b}\n  unfolding update\n  entry_{v} rest core count plain same_perm high low writable rest_runs =\n      @row{{\n        '+' ;;\n        '.join(items)+'\n      }row (rest_runs _ '+(f'(zeroed {v} high omega)' if what=='Zero' else f'(named {v} high omega)')+')\n\n'
open(here+'/in/Gates.antt','w').write(out)
