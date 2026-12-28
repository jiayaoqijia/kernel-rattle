#!/usr/bin/env python3
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# gen_leave.py: writes in/Leave.antt
off={'rax':0,'rbx':8,'rcx':16,'rdx':24,'rsi':32,'rdi':40,'rbp':48,'rsp':56,'r8':64,'r9':72,'r10':80,'r11':88,'r12':96,'r13':104,'r14':112,'r15':120,'rip':128,'flags':136,'cause':144,'code':152,'address':160}
num={'rax':0,'rcx':1,'rdx':2,'rbx':3,'rsp':4,'rbp':5,'rsi':6,'rdi':7,**{f'r{i}':i for i in range(8,16)}}
P='layout profile cpu text Then'
def nest(st,m='memory'):
    for n,a,v in st: m=f'(store_bytes {m} {n} {a} {v})'
    return m[1:-1]
def fr(d): return f'(frame + {d})'
def wr(d): return f'(part layout frame_writable (frame + {d}) 8 omega omega)'
def store_reg(o,d,r,flat='ds',base='rdi',src=None):
    return f'''{o} ! S.mov_store64 (S.is_off IsFlat.{flat} {d} S.is_{base}) S.is_{r} (stores_at layout same_perm 8 (frame + {d}) (omega far) {wr(d)}) ! keeps_code layout _ 8 (frame + {d}) _ {wr(d)}'''
def store_imm(o,d,v):
    return f'''{o} ! S.mov_store_imm64 {v} (S.is_off IsFlat.ds {d} S.is_rdi) (stores_at layout same_perm 8 (frame + {d}) (omega far) {wr(d)}) ! keeps_code layout _ 8 (frame + {d}) _ {wr(d)}'''
out='''-- Copyright 2026 The kernel-rattle Authors
-- SPDX-License-Identifier: GPL-3.0-only

-- The ways back into the kernel: `system_call`, `trap` and `leave`.

from Prim.Native.Nat use bit_and, bit_or, suc, zero, ℕ, ◌%◌, ◌*◌, ◌+◌, ◌-◌, ◌<◌, ◌^◌, ◌≤◌
from RattleLemmas.Memory use Permission, load_bytes, store_bytes, update
from RattleLemmas.Processor use Core, load, set_flags, set_gpr, set_mem, store
from Ring0.Stub.Gate use @GATE, at_569, at_571, at_573, at_575, at_577
use Ring0.Stub.Listing as L
from Ring0.Stub.Memory use Readable, Writable, keeps_code, loads, loads_as, part, reads, stores, stores_at, word
from Ring0.Stub.Row use Row, any_then as go_on, calm, go, more
use Ring0.Stub.Simple as S
use Ring0.Stub.System as Y
from Ring0.Stub.World use Layout, Tests, stub
from Ring0.Execution.User use IsFlat
from X86.Base.Bits use Bits
from X86.Syntax.Operand use LoadableSeg
from X86.Base.Address use Contents
from X86.Std.BitVec use toNat_lt
from X86.Base.Bits use ofNat, toNat
from X86.Config.Config use CpuModel
from X86.Config.Profile use Profile
from X86.Init use Bool, false, true, ◌#◌, ◌≡◌
from X86.State.Mode use Regs-runsPlainly
from X86.State.Regs use Regs
from RattleLemmas.Proofs.Memory use load_bytes-lt, load_bytes-store_bytes, load_bytes-store_bytes_apart, store_bytes_outside
from native.Bool use eqb, ltb
from std.Logic use inl, inr, ◌⊎◌
from std.Option use none, some
from std.Path use ap, refl, sym, ◌∙◌

mod _ {layout : Layout} {profile : Profile} {cpu : CpuModel} {text : ℕ → ℕ} {Then : Regs → Contents → Type 0}
    (gate : Gate layout text) where
  -- Where the program's registers go, and the kernel's notes. They lie apart.
  pub record Places (frame : ℕ) : Type 0 where
    pub far : frame + 176 < 2 ^ 47
    pub writable : Writable layout frame 176
    pub notes : Writable layout 0x40205000 0x9489
    pub apart : (frame + 176 ≤ 0x40205000) ⊎ (0x4020e489 ≤ frame)

'''
G='load_bytes-store_bytes, load_bytes-store_bytes_apart'
# --- system_call
st=[(8,'0x4020e470','(gpr 4)')]+[(8,fr(off[a]),v) for a,v in [('rdi','(gpr 7)'),('rax','(gpr 0)'),('rip','(gpr 1)'),('flags','(gpr 11)'),('rsp','(gpr 4)'),('cause','256'),('code','0'),('address','0')]]
facts=[('rax','gpr 0',0),('rdi','gpr 7',7),('rsp','gpr 4',4),('rip','gpr 1',1),('flags','gpr 11',11),('cause','256',None),('code','0',None),('address','0',None)]
out+='''  -- What a system call leaves in the program's frame, first part.
  pub record Called (frame : ℕ) (gpr memory : ℕ → ℕ) : Type 0 where
'''+''.join(f'    pub {a} : word memory (frame + {off[a]}) ≡ {v}\n' for a,v,_ in facts)+f'''
  abbrev called : (frame : ℕ) (gpr memory : ℕ → ℕ) → ℕ → ℕ
  called frame gpr memory = {nest(st)}

  called_so : (frame : ℕ) (gpr memory : ℕ → ℕ) → Places frame → ((n : ℕ) → n < 16 → gpr n < 2 ^ 64) → Called frame gpr (called frame gpr memory)
  called_so frame gpr memory places fits = record {{
'''+''.join(f"    {a} = grind only ({G}{f', fits {n} omega' if n is not None else ''});\n" for a,v,n in facts)+f'''  }}

  called_elsewhere : (frame : ℕ) (gpr memory : ℕ → ℕ) (address : ℕ)
      → (address < frame) ⊎ (frame + 168 ≤ address)
      → (address < 0x4020e470) ⊎ (0x4020e478 ≤ address)
      → called frame gpr memory address ≡ memory address
  called_elsewhere frame gpr memory address outside notes = grind only (store_bytes_outside, outside, notes)

  -- After `system_call`, at `leave`.
  pub record Taken (frame stack : ℕ) (before after : Core stub) : Type 0 where
    pub same_vec : after.vec ≡ before.vec
    pub same_high : after.high ≡ before.high
    pub same_perm : after.perm ≡ before.perm
    pub at_frame : after.gpr 7 ≡ frame
    pub at_stack : after.gpr 4 ≡ stack
    pub same_gpr : (n : ℕ) → eqb n 0 ≡ false → eqb n 4 ≡ false → eqb n 7 ≡ false → after.gpr n ≡ before.gpr n
    pub called : Called frame before.gpr after.mem
    pub elsewhere : (address : ℕ)
        → (address < frame) ⊎ (frame + 168 ≤ address)
        → (address < 0x4020e470) ⊎ (0x4020e478 ≤ address)
        → after.mem address ≡ before.mem address

  pub system_call : {{rest : Regs}} {{core : Core stub}} {{count : ℕ}} (frame stack : ℕ)
      → Regs-runsPlainly rest ≡ true
      → core.perm ≡ layout.permissions
      → ((n : ℕ) → n < 16 → core.gpr n < 2 ^ 64)
      → Places frame
      → load_bytes core.mem 1 0x4020e488 ≡ 1
      → word core.mem 0x4020e478 ≡ frame
      → word core.mem 0x4020e468 ≡ stack
      → ((after : Core stub) → Taken frame stack core after → Row {P} count rest after 0x401002d4)
      → Row {P} (more 16 count) rest core 0x4010021a
  unfolding update
  system_call {{rest}} {{core}} {{count}} frame stack plain same_perm fits places flag frame_note stack_note rest_runs =
      let far = places.far in
      let frame_writable = places.writable in
      let note : (a n : ℕ) → 0x40205000 ≤ a → a + n ≤ 0x4020e489 → Writable layout a n = λ a n. part layout places.notes a n in
      let m1 = store_bytes core.mem 8 0x4020e470 (core.gpr 4) in
      let m2 = store_bytes m1 8 (frame + 40) (core.gpr 7) in
      let m3 = store_bytes (store_bytes (store_bytes m2 8 (frame + 0) (core.gpr 0)) 8 (frame + 128) (core.gpr 1)) 8 (frame + 136) (core.gpr 11) in
      let apart = places.apart in
      let one : word m1 0x4020e478 ≡ frame = grind only ({G}, frame_note) in
      let two : word m2 0x4020e468 ≡ stack = grind only ({G}, stack_note, apart) in
      let three : word m3 0x4020e470 ≡ core.gpr 4 = grind only ({G}, apart, fits 4 omega) in
      @row{{
        282 S.cmp_mem8 0 (S.is_fixed IsFlat.ds 0x4020e488 omega) (loads_as layout {{core = core}} same_perm 1 0x4020e488 refl (reads layout (note 0x4020e488 1 omega omega)) flag) ;;
        290 S.je_not_taken 1085 refl ;;
        296 ! S.mov_store64 (S.is_fixed IsFlat.ds 0x4020e470 omega) S.is_rsp (stores layout same_perm 8 0x4020e470 _ (note 0x4020e470 8 omega omega)) ! keeps_code layout _ 8 0x4020e470 _ (note 0x4020e470 8 omega omega) ;;
        304 S.mov_load64 S.is_rsp (S.is_fixed IsFlat.ds 0x4020e478 omega) (loads_as layout {{core = set_mem core m1}} same_perm 8 0x4020e478 refl (reads layout (note 0x4020e478 8 omega omega)) one) ;;
        {store_reg(312,40,'rdi','ss','rsp')} ;;
        317 S.mov_reg64 S.is_rdi S.is_rsp ;;
        320 S.mov_load64 S.is_rsp (S.is_fixed IsFlat.ds 0x4020e468 omega) (loads_as layout {{core = set_mem core m2}} same_perm 8 0x4020e468 refl (reads layout (note 0x4020e468 8 omega omega)) two) ;;
        {store_reg(328,0,'rax')} ;;
        {store_reg(331,128,'rcx')} ;;
        {store_reg(338,136,'r11')} ;;
        345 S.mov_load64 S.is_rax (S.is_fixed IsFlat.ds 0x4020e470 omega) (loads_as layout {{core = set_mem core m3}} same_perm 8 0x4020e470 refl (reads layout (note 0x4020e470 8 omega omega)) three) ;;
        {store_reg(353,56,'rax')} ;;
        {store_imm(357,144,256)} ;;
        {store_imm(368,152,0)} ;;
        {store_imm(379,160,0)} ;;
        390 S.jmp 76 refl omega
      }}row (rest_runs _ (record {{
        same_vec = refl;
        same_high = refl;
        same_perm = refl;
        at_frame = refl;
        at_stack = refl;
        same_gpr = λ n a b c. rw (a, b, c) refl;
        called = called_so frame core.gpr core.mem places fits;
        elsewhere = called_elsewhere frame core.gpr core.mem;
      }}))

'''
# --- leave, the registers
rs=[(468,'rbx'),(472,'rcx'),(476,'rdx'),(480,'rsi'),(484,'rbp'),(488,'r8'),(492,'r9'),(496,'r10'),(500,'r11'),(504,'r12'),(508,'r13'),(512,'r14'),(516,'r15')]
st=[(8,fr(off[r]),f'(gpr {num[r]})') for _,r in rs]
out+='''  -- The other registers, in the frame.
  pub record Kept (frame : ℕ) (gpr memory : ℕ → ℕ) : Type 0 where
'''+''.join(f'    pub {r} : word memory (frame + {off[r]}) ≡ gpr {num[r]}\n' for _,r in rs)+f'''
  abbrev kept : (frame : ℕ) (gpr memory : ℕ → ℕ) → ℕ → ℕ
  kept frame gpr memory = {nest(st)}

  kept_so : (frame : ℕ) (gpr memory : ℕ → ℕ) → ((n : ℕ) → n < 16 → eqb n 0 ≡ false → eqb n 4 ≡ false → eqb n 7 ≡ false → gpr n < 2 ^ 64) → Kept frame gpr (kept frame gpr memory)
  kept_so frame gpr memory fits = record {{
'''+''.join(f"    {r} = grind only ({G}, fits {num[r]} omega refl refl refl);\n" for _,r in rs)+f'''  }}

  -- Those bytes of the frame that hold other things stay, and so does all else.
  abbrev pub Untouched : (frame address : ℕ) → Type 0
  Untouched frame address =
      (address < frame + 8) ⊎ (((frame + 40 ≤ address) × (address < frame + 48)) ⊎ (((frame + 56 ≤ address) × (address < frame + 64)) ⊎ (frame + 128 ≤ address)))

  kept_elsewhere : (frame : ℕ) (gpr memory : ℕ → ℕ) (address : ℕ) → Untouched frame address → kept frame gpr memory address ≡ memory address
  kept_elsewhere frame gpr memory address outside = grind only (store_bytes_outside, outside)

  pub record Stored (frame : ℕ) (before after : Core stub) : Type 0 where
    pub same_vec : after.vec ≡ before.vec
    pub same_high : after.high ≡ before.high
    pub same_perm : after.perm ≡ before.perm
    pub same_gpr : after.gpr ≡ before.gpr
    pub kept : Kept frame before.gpr after.mem
    pub elsewhere : (address : ℕ) → Untouched frame address → after.mem address ≡ before.mem address

  pub stores_registers : {{rest : Regs}} {{core : Core stub}} {{count : ℕ}} (frame : ℕ)
      → Regs-runsPlainly rest ≡ true
      → core.perm ≡ layout.permissions
      → ((n : ℕ) → n < 16 → eqb n 0 ≡ false → eqb n 4 ≡ false → eqb n 7 ≡ false → core.gpr n < 2 ^ 64)
      → Places frame
      → core.gpr 7 ≡ frame
      → ((after : Core stub) → Stored frame core after → Row {P} count rest after 0x40100308)
      → Row {P} (more 13 count) rest core 0x401002d4
  unfolding update
  stores_registers {{rest}} {{core}} {{count}} frame plain same_perm fits places at_frame rest_runs =
      let far = places.far in
      let frame_writable = places.writable in
      @row{{
        '''+' ;;\n        '.join(store_reg(o,off[r],r).replace('(omega far)','(rw at_frame (omega far))') for o,r in rs)+f'''
      }}row (rest_runs _ (record {{
        same_vec = refl;
        same_high = refl;
        same_perm = refl;
        same_gpr = refl;
        kept = kept_so frame core.gpr core.mem fits;
        elsewhere = kept_elsewhere frame core.gpr core.mem;
      }}))
'''

out+=f"""
  -- Ready for `xsave`.
  pub record Asking (area : ℕ) (before after : Core stub) : Type 0 where
    pub same_vec : after.vec ≡ before.vec
    pub same_high : after.high ≡ before.high
    pub same_mem : after.mem ≡ before.mem
    pub same_perm : after.perm ≡ before.perm
    pub low_half : after.gpr 0 ≡ 7
    pub high_half : after.gpr 2 ≡ 0
    pub at_area : after.gpr 1 ≡ area
    pub same_gpr : (n : ℕ) → eqb n 0 ≡ false → eqb n 1 ≡ false → eqb n 2 ≡ false → after.gpr n ≡ before.gpr n

  pub asks_save : {{rest : Regs}} {{core : Core stub}} {{count : ℕ}} (area : ℕ)
      → Regs-runsPlainly rest ≡ true
      → core.perm ≡ layout.permissions
      → Writable layout 0x40205000 0x9489
      → word core.mem 0x4020e480 ≡ area
      → ((after : Core stub) → Asking area core after → Row {P} count rest after 0x40100317)
      → Row {P} (more 3 count) rest core 0x40100308
  unfolding update
  asks_save {{rest}} {{core}} {{count}} area plain same_perm notes area_note rest_runs =
      @row{{
        520 S.mov_imm32 7 S.is_rax ;;
        525 S.xor_self32 S.is_rdx ;;
        527 S.mov_load64 S.is_rcx (S.is_fixed IsFlat.ds 0x4020e480 omega) (loads_as layout {{core = core}} same_perm 8 0x4020e480 refl (reads layout (part layout notes 0x4020e480 8 omega omega)) area_note)
      }}row (rest_runs _ (record {{
        same_vec = refl;
        same_high = refl;
        same_mem = refl;
        same_perm = refl;
        low_half = refl;
        high_half = refl;
        at_area = refl;
        same_gpr = λ n a b c. rw (a, b, c) refl;
      }}))

  -- Back on the kernel's own tables, and ready for `xrstor` of the registers that every program starts with.
  pub record Home (before after : Core stub) : Type 0 where
    pub same_perm : after.perm ≡ before.perm
    pub low_half : after.gpr 0 ≡ 7
    pub at_area : after.gpr 1 ≡ 0x4020a000
    pub same_gpr : (n : ℕ) → eqb n 0 ≡ false → eqb n 1 ≡ false → after.gpr n ≡ before.gpr n
    pub flag : load_bytes after.mem 1 0x4020e488 ≡ 0
    pub elsewhere : (address : ℕ) → (address < 0x4020e488) ⊎ (0x4020e489 ≤ address) → after.mem address ≡ before.mem address

  pub goes_home : {{rest : Regs}} {{core : Core stub}} {{count : ℕ}}
      → Y.SystemState rest
      → Regs-runsPlainly rest ≡ true
      → core.perm ≡ layout.permissions
      → Writable layout 0x40205000 0x9489
      → ((after : Core stub) → Home core after → Row {P} count (Y.with_root rest 0x40205000) after 0x40100334)
      → Row {P} (more 5 count) rest core 0x4010031a
  unfolding update
  goes_home {{rest}} {{core}} {{count}} system plain same_perm notes rest_runs =
      let flag_place = part layout notes 0x4020e488 1 omega omega in
      let plain_after : Regs-runsPlainly (Y.with_root rest 0x40205000) ≡ true = Y.root_plain 0x40205000 ∙ plain in
      @row{{
        538 S.mov_imm32 0x40205000 S.is_rax ;;
        543 Y.load_root_from_rax 0x40205000 system refl refl omega (Y.is_physical cpu 0x40205000 omega) @plain(plain_after) ;;
        546 ! S.mov_store_imm8 0 (S.is_fixed IsFlat.ds 0x4020e488 omega) (stores layout same_perm 1 0x4020e488 0 flag_place) ! keeps_code layout _ 1 0x4020e488 _ flag_place @plain(plain_after) ;;
        554 S.mov_imm32 7 S.is_rax @plain(plain_after) ;;
        559 S.mov_imm32 0x4020a000 S.is_rcx @plain(plain_after)
      }}row (rest_runs _ (record {{
        same_perm = refl;
        low_half = refl;
        at_area = refl;
        same_gpr = λ n a b. rw (a, b) refl;
        flag = load_bytes-store_bytes core.mem 1 0x4020e488 0 omega;
        elsewhere = λ address apart. store_bytes_outside core.mem 1 0x4020e488 0 address (grind only apart);
      }}))

  -- The kernel's registers are as they were, and it goes on where it was called.
  pub record Returned (stack back : ℕ) (before after : Core stub) : Type 0 where
    pub same_mem : after.mem ≡ before.mem
    pub same_perm : after.perm ≡ before.perm
    pub sp : after.gpr 4 ≡ stack + 56
    pub r15 : after.gpr 15 ≡ word before.mem stack
    pub r14 : after.gpr 14 ≡ word before.mem (stack + 8)
    pub r13 : after.gpr 13 ≡ word before.mem (stack + 16)
    pub r12 : after.gpr 12 ≡ word before.mem (stack + 24)
    pub rbp : after.gpr 5 ≡ word before.mem (stack + 32)
    pub rbx : after.gpr 3 ≡ word before.mem (stack + 40)

  pub returns : {{rest : Regs}} {{core : Core stub}} {{count : ℕ}} (stack back : ℕ)
      → Regs-runsPlainly rest ≡ true
      → core.perm ≡ layout.permissions
      → Writable layout 0x40205000 0x9489
      → word core.mem 0x4020e468 ≡ stack
      → Readable layout stack 56
      → stack + 56 < 2 ^ 47
      → word core.mem (stack + 48) ≡ back
      → back < 2 ^ 47
      → ((after : Core stub) → Returned stack back core after → Row {P} count rest after back)
      → Row {P} (more 8 count) rest core 0x40100342
  unfolding update
  returns {{rest}} {{core}} {{count}} stack back plain same_perm notes stack_note readable low to_back back_low rest_runs =
      let slot : (d : ℕ) → d ≤ 48 → Readable layout (stack + d) 8 = λ d fits. record {{ out = λ a b c. readable.out a omega omega }} in
      @row{{
        578 S.mov_load64 S.is_rsp (S.is_fixed IsFlat.ds 0x4020e468 omega) (loads_as layout {{core = core}} same_perm 8 0x4020e468 refl (reads layout (part layout notes 0x4020e468 8 omega omega)) stack_note) ;;
        586 S.pop_reg S.is_r15 (loads_as layout {{core = core}} same_perm 8 (stack + 0) (omega low) (slot 0 omega) refl) ;;
        588 S.pop_reg S.is_r14 (loads_as layout {{core = core}} same_perm 8 (stack + 8) (omega low) (slot 8 omega) refl) ;;
        590 S.pop_reg S.is_r13 (loads_as layout {{core = core}} same_perm 8 (stack + 16) (omega low) (slot 16 omega) refl) ;;
        592 S.pop_reg S.is_r12 (loads_as layout {{core = core}} same_perm 8 (stack + 24) (omega low) (slot 24 omega) refl) ;;
        594 S.pop_reg S.is_rbp (loads_as layout {{core = core}} same_perm 8 (stack + 32) (omega low) (slot 32 omega) refl) ;;
        595 S.pop_reg S.is_rbx (loads_as layout {{core = core}} same_perm 8 (stack + 40) (omega low) (slot 40 omega) refl) ;;
        596 S.ret (loads_as layout {{core = core}} same_perm 8 (stack + 48) (omega low) (slot 48 omega) to_back) back_low
      }}row (rest_runs _ (record {{
        same_mem = refl;
        same_perm = refl;
        sp = omega low;
        r15 = ap (word core.mem) omega;
        r14 = refl;
        r13 = refl;
        r12 = refl;
        rbp = refl;
        rbx = refl;
      }}))
"""

out+=f"""
  -- No program's selector stays in a data segment, and strings go forwards.
  abbrev pub cleared : (rest : Regs) (ds es fs gs : Bits 64) → Regs
  cleared rest ds es fs gs =
      S.forwards (Y.with_segment (Y.with_segment (Y.with_segment (Y.with_segment rest LoadableSeg.ds (Y.null_segment ds))
        LoadableSeg.es (Y.null_segment es)) LoadableSeg.fs (Y.null_segment fs)) LoadableSeg.gs (Y.null_segment gs))

  pub record Zeroed (before after : Core stub) : Type 0 where
    pub same_mem : after.mem ≡ before.mem
    pub same_perm : after.perm ≡ before.perm
    pub same_gpr : (n : ℕ) → eqb n 0 ≡ false → after.gpr n ≡ before.gpr n

  pub clears : {{rest : Regs}} {{core : Core stub}} {{count : ℕ}}
      → Y.SystemState rest
      → Regs-runsPlainly rest ≡ true
      → ((after : Core stub) (ds es fs gs : Bits 64)
          → Zeroed core after
          → Row {P} count (cleared rest ds es fs gs) after 0x40100342)
      → Row {P} (more 6 count) rest core 0x40100337
  unfolding update
  clears {{rest}} {{core}} {{count}} system plain rest_runs =
      let zero = set_flags (set_gpr core 0 0) S.lost in
      let still = λ (address : ℕ) (may : _). refl in
      @row{{
        567 @count(more 5 count) S.xor_self32 S.is_rax
      }}row (
        go_on {P} {{count = more 4 count}} (L.decodes_112 cpu) (at_569 gate) (Y.load_null_ds system refl) λ _ _ _ first.
          let system1 = Y.segment_system LoadableSeg.ds (Y.null_segment first.base) system in
          let plain1 = Y.segment_plain LoadableSeg.ds (Y.null_segment first.base) ∙ plain in
          rw (first.is_new, first.same_core, first.same_next) (plain1, still,
        go_on {P} {{count = more 3 count}} (L.decodes_113 cpu) (at_571 gate) (Y.load_null_es system1 refl) λ _ _ _ second.
          let system2 = Y.segment_system LoadableSeg.es (Y.null_segment second.base) system1 in
          let plain2 = Y.segment_plain LoadableSeg.es (Y.null_segment second.base) ∙ plain1 in
          rw (second.is_new, second.same_core, second.same_next) (plain2, still,
        go_on {P} {{count = more 2 count}} (L.decodes_114 cpu) (at_573 gate) (Y.load_null_fs system2 refl) λ _ _ _ third.
          let system3 = Y.segment_system LoadableSeg.fs (Y.null_segment third.base) system2 in
          let plain3 = Y.segment_plain LoadableSeg.fs (Y.null_segment third.base) ∙ plain2 in
          rw (third.is_new, third.same_core, third.same_next) (plain3, still,
        go_on {P} {{count = more 1 count}} (L.decodes_115 cpu) (at_575 gate) (Y.load_null_gs system3 refl) λ _ _ _ fourth.
          let plain4 = Y.segment_plain LoadableSeg.gs (Y.null_segment fourth.base) ∙ plain3 in
          rw (fourth.is_new, fourth.same_core, fourth.same_next) (plain4, still,
        calm {P} {{count = count}} (L.decodes_116 cpu) (at_577 gate) (S.cld layout profile cpu) (S.forwards_plainly _ ∙ plain4) refl
          (rest_runs zero first.base second.base third.base fourth.base (record {{ same_mem = refl; same_perm = refl; same_gpr = λ n a. rw a refl }})))))))
"""

# --- trap: what the processor and the gate have pushed, at `top`: number, code, rip, cs, flags, rsp, ss
order=[('rax','(gpr 0)',0),('rdi','(gpr 7)',40),('cause','(word memory (top + 0))',144),('code','(word memory (top + 8))',152),('rip','(word memory (top + 16))',128),('flags','(word memory (top + 32))',136),('rsp','(word memory (top + 40))',56),('fault','address',160)]
st=[(8,'(top - 8)','(gpr 7)')]+[(8,fr(d),v) for a,v,d in order]
def mem_after(k): return '('+nest(st[:k])+')'
facts=[(a,v[1:-1] if v[0]=='(' else v,d) for a,v,d in order]
NL="\n"
def pop(o,k,d,v,why):
    at=f'(top + {d})' if d>=0 else '(top - 8)'
    place=f'(slot {d} omega)' if d>=0 else '(reads layout (part layout pushed.writable (top - 8) 8 omega omega))'
    v=v or f'(word memory (top + {d}))'
    return f'{o} S.pop_reg {{value = {v}}} S.is_rax (loads_as layout {{core = set_mem core {mem_after(k)}}} same_perm 8 {at} (omega (low, high)) {place} {why})'
same=f'(grind only ({G}, apart, high))'
trap_rows=' ;;\n        '.join([
  pop(415,2,-8,'(gpr 7)',f'(grind only ({G}, apart, high, fits 7 omega))'), store_reg(416,40,'rax'),
  pop(420,3,0,'',same.replace('top + 0','top')), store_reg(421,144,'rax'),
  pop(428,4,8,'',same), store_reg(429,152,'rax'),
  pop(436,5,16,'',same), store_reg(437,128,'rax'),
  pop(444,6,24,'',same), pop(445,6,32,'',same), store_reg(446,136,'rax'),
  pop(453,7,40,'',same), store_reg(454,56,'rax'),
  '458 Y.read_fault_address system', store_reg(461,160,'rax')])
out+=f"""
  -- What a trap leaves in the program's frame, first part. The processor and the gate pushed seven words from `top` on.
  pub record Trapped (frame top address : ℕ) (gpr memory after : ℕ → ℕ) : Type 0 where
{NL.join(f'    pub {a} : word after (frame + {d}) ≡ {v}' for a,v,d in facts)}

  abbrev trapped : (frame top address : ℕ) (gpr memory : ℕ → ℕ) → ℕ → ℕ
  trapped frame top address gpr memory = {nest(st)}

  -- The seven words, and the place below them, lie apart from the frame and the notes.
  pub record Pushed (frame top : ℕ) : Type 0 where
    pub high : 4096 ≤ top
    pub low : top + 56 < 2 ^ 47
    pub writable : Writable layout (top - 8) 64
    pub apart : (top + 56 ≤ frame) ⊎ (frame + 176 ≤ top - 8)
    pub from_notes : (top + 56 ≤ 0x40205000) ⊎ (0x4020e489 ≤ top - 8)

  trapped_so : (frame top address : ℕ) (gpr memory : ℕ → ℕ) → Pushed frame top
      → ((n : ℕ) → n < 16 → gpr n < 2 ^ 64) → ((place : ℕ) → memory place < 256) → address < 2 ^ 64
      → Trapped frame top address gpr memory (trapped frame top address gpr memory)
  trapped_so frame top address gpr memory pushed fits are_bytes small =
      let bound : (a : ℕ) → word memory a < 2 ^ 64 = λ a. load_bytes-lt memory are_bytes 8 a in
      record {{
        rax = grind only ({G}, fits 0 omega);
        rdi = grind only ({G}, fits 7 omega);
        cause = grind only ({G}, bound (top + 0));
        code = grind only ({G}, bound (top + 8));
        rip = grind only ({G}, bound (top + 16));
        flags = grind only ({G}, bound (top + 32));
        rsp = grind only ({G}, bound (top + 40));
        fault = grind only ({G}, small);
      }}

  trapped_elsewhere : (frame top address : ℕ) (gpr memory : ℕ → ℕ) (place : ℕ)
      → (place < frame) ⊎ (frame + 168 ≤ place)
      → (place < top - 8) ⊎ (top ≤ place)
      → 8 ≤ top
      → trapped frame top address gpr memory place ≡ memory place
  trapped_elsewhere frame top address gpr memory place outside stack high = grind only (store_bytes_outside, outside, stack, high)

  -- After `trap`, at `leave`.
  pub record Stopped (frame top address : ℕ) (before after : Core stub) : Type 0 where
    pub same_vec : after.vec ≡ before.vec
    pub same_high : after.high ≡ before.high
    pub same_perm : after.perm ≡ before.perm
    pub at_frame : after.gpr 7 ≡ frame
    pub same_gpr : (n : ℕ) → eqb n 0 ≡ false → eqb n 4 ≡ false → eqb n 7 ≡ false → after.gpr n ≡ before.gpr n
    pub trapped : Trapped frame top address before.gpr before.mem after.mem
    pub elsewhere : (place : ℕ) → (place < frame) ⊎ (frame + 168 ≤ place) → (place < top - 8) ⊎ (top ≤ place) → after.mem place ≡ before.mem place

  pub trap : {{rest : Regs}} {{core : Core stub}} {{count : ℕ}} (frame top : ℕ)
      → Y.SystemState rest
      → Regs-runsPlainly rest ≡ true
      → core.perm ≡ layout.permissions
      → ((n : ℕ) → n < 16 → core.gpr n < 2 ^ 64)
      → ((place : ℕ) → core.mem place < 256)
      → Places frame
      → Pushed frame top
      → core.gpr 4 ≡ top
      → eqb (bit_and (load_bytes core.mem 1 (top + 24)) 3) 0 ≡ false
      → word core.mem 0x4020e478 ≡ frame
      → ((after : Core stub) → Stopped frame top (toNat rest.cr2) core after → Row {P} count rest after 0x401002d4)
      → Row {P} (more 20 count) rest core 0x40100288
  unfolding update
  trap {{rest}} {{core}} {{count}} frame top system plain same_perm fits are_bytes places pushed at_top from_program frame_note rest_runs =
      let far = places.far in
      let high = pushed.high in
      let low = pushed.low in
      let apart = pushed.apart in
      let from_notes = pushed.from_notes in
      let frame_writable = places.writable in
      let memory = core.mem in
      let gpr = core.gpr in
      let slot : (d : ℕ) → d ≤ 48 → Readable layout (top + d) 8 = λ d fits. reads layout (part layout pushed.writable (top + d) 8 omega omega) in
      let is_note : word (store_bytes memory 8 (top - 8) (gpr 7)) 0x4020e478 ≡ frame = grind only ({G}, frame_note, from_notes, high) in
      @row{{
        392 S.test_mem8 3 (S.is_off IsFlat.ss 24 S.is_rsp) (loads_as layout {{core = core}} same_perm 1 (top + 24) (omega (at_top, low)) (reads layout (part layout pushed.writable (top + 24) 1 omega omega)) refl) ;;
        397 S.je_not_taken 983 (ap some from_program) ;;
        403 ! S.push_reg {{top = top - 8}} S.is_rdi (omega (at_top, low, high)) (stores layout same_perm 8 (top - 8) _ (part layout pushed.writable (top - 8) 8 omega omega)) ! keeps_code layout _ 8 (top - 8) _ (part layout pushed.writable (top - 8) 8 omega omega) ;;
        404 S.mov_load64 S.is_rdi (S.is_fixed IsFlat.ds 0x4020e478 omega) (loads_as layout {{core = set_mem core (store_bytes memory 8 (top - 8) (gpr 7))}} same_perm 8 0x4020e478 refl (reads layout (part layout places.notes 0x4020e478 8 omega omega)) is_note) ;;
        {store_reg(412,0,'rax')} ;;
        {trap_rows}
      }}row (rest_runs _ (record {{
        same_vec = refl;
        same_high = refl;
        same_perm = refl;
        at_frame = refl;
        same_gpr = λ n a b c. rw (a, b, c) refl;
        trapped = trapped_so frame top (toNat rest.cr2) gpr memory pushed fits are_bytes (toNat_lt rest.cr2);
        elsewhere = λ place outside stack. trapped_elsewhere frame top (toNat rest.cr2) gpr memory place outside stack (omega high);
      }}))
"""
open(__file__.replace('gen_leave.py','in/Leave.antt'),'w').write(out)
