#!/usr/bin/env python3
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# listing.py KERNEL: writes ../src/Stub/Listing.antt and ../src/Stub/Gate.antt from a linked kernel: its bytes from `machine_run` on, and
# what instruction of the model each of them is. Needs objdump, and `antt` on the PATH; the project file has to find its libraries.
# Run it after a change of `gate.S`. The names of the other proofs go by the places and the numbers of the instructions.
import json,os,re,subprocess,sys
here=os.path.dirname(os.path.abspath(__file__)); project=os.path.dirname(here)
START,PADDING,TRAPS,END=0x40100100,0x40100355,0x40100360,0x40100660
def run(*a): return subprocess.run(a,capture_output=True,text=True,check=True,cwd=project).stdout
rows=[]
for l in run('objdump','-d','-M','intel','-w',f'--start-address={START}',f'--stop-address={END}',os.path.abspath(sys.argv[1])).split('\n'):
    m=re.match(r'\s*([0-9a-f]+):\t((?:[0-9a-f]{2} )+)\s*\t?(.*)',l)
    if not m or PADDING<=int(m[1],16)<TRAPS or m[3].startswith('nop') and any(t.startswith('nop') for _,_,t in rows): continue
    rows.append((int(m[1],16),bytes.fromhex(m[2].replace(' ','')),re.sub(r'\s+',' ',m[3].strip())))
order=[]
for a,b,t in rows:
    if b not in order: order.append(b)
trial='src/Stub/Trial.antt'; cache=project+'/.forms.json'
HEADER="""from X86.Base.Bits use Byte
use X86.Config.Feature
from X86.Decode.Encodable use decodeBytes
from X86.Encode.Portable use baseline
from X86.Init use List, Option, [], ◌#◌, ◌∷◌
from X86.State.Mode use Mode
from X86.Syntax.Instr use Instr
"""
stub=open(project+'/src/Stub.antt').read()
try:
    open(project+'/src/Stub.antt','a').write('pub mod Trial\n')
    open(project+'/'+trial,'w').write(HEADER+''.join(f"\nd{i} : Option Instr\nd{i} = decodeBytes (baseline Mode.long64 [ Feature.xsave ]) [ {', '.join('0x%02X # 8'%x for x in b)} ]\n" for i,b in enumerate(order)))
    # Forms that are known already need no second look.
    known=json.load(open(cache)) if os.path.exists(cache) else {}
    for i,b in enumerate(order):
        if b.hex() not in known: known[b.hex()]=run('antt','nf',trial,f'd{i}')
    json.dump(known,open(cache,'w'))
    forms=[known[b.hex()] for b in order]
finally:
    open(project+'/src/Stub.antt','w').write(stub); os.remove(project+'/'+trial)
def term(s):
    s=re.sub(r'^std\.Option\.some ','',re.sub(r'\s+',' ',s[s.index('std.Option.some'):]).strip())
    s=re.sub(r'record \{‹private X86\.Std\.BitVec\.BitVec\.val› = (\d+); ‹private X86\.Std\.BitVec\.BitVec\.isLt› = record \{\}\}',r'(bits \1)',s)
    return re.sub(r' \{sz = [\w.]+\}','',s).replace('{A = X86.State.Regs.Gpr} ','')
terms=[term(f) for f in forms]

SHORT=[('X86.Syntax.Instr.','I.'),('X86.Syntax.General.','G.'),('X86.Syntax.System.','S.'),('X86.Syntax.Operand.','O.'),('X86.Base.Size.','Z.'),('X86.State.Regs.','R.'),('std.Option.','')]
def clean(t):
    for a,b in SHORT: t=t.replace(a,b)
    t=re.sub(r'\brecord \{(.*?)\}',lambda m:'(record {'+m[1]+'})',t)
    return re.sub(r'\(record \{([^{}]*)\}\)',r'(record { \1; })',t)
HEAD="""-- Copyright 2026 The kernel-rattle Authors
-- SPDX-License-Identifier: GPL-3.0-only

-- Made by listing.py from the linked kernel: the bytes of `gate.S`, and the instructions that they encode on every processor.

from RattleX86Decoding.Decoding use Decodes, user_dialect
from X86.Base.Bits use Bits, Byte, ofNat
use X86.Base.Size as Z
from X86.Config.Config use CpuModel, CpuModel-has, Vendor
from X86.Config.Feature use Feature, eqFeature, xsave
from X86.Decode.Decoder use decode
from X86.Init use Bool, List, [], false, true, if◌then◌else◌, ◌#◌, ◌==◌, ◌∷◌, ◌≡◌
from X86.Proofs.Encode.Feed use Parser-feed
from X86.Syntax.Instr use Instr
use X86.Syntax.General as G
use X86.Syntax.Instr as I
use X86.Syntax.Operand as O
use X86.Syntax.System as S
use X86.State.Regs as R
from Prim.Native.Nat use ℕ
from std.Option use none, some
from RattleLists.Cases use by_test
from X86.Proofs.Basics use eq_of_beq
from std.Path use ap, fun_ext, refl, subst, sym, ◌∙◌

abbrev pub bits : {width : ℕ} → ℕ → Bits width
bits {width} value = ofNat width value

"""
SAVES="""-- With these two the processor has to have XSAVE.
saves : (cpu : CpuModel) → Feature → Bool
saves cpu f = if f == xsave then true else cpu.features f

saves_already : (cpu : CpuModel) → CpuModel-has cpu xsave ≡ true → saves cpu ≡ cpu.features
unfolding saves CpuModel-has
saves_already cpu has = fun_ext {f = saves cpu} {g = cpu.features} λ f. by_test (f == xsave) (λ same. rw same (sym has ∙ ap cpu.features (sym (eq_of_beq f xsave same)))) λ differs. rw differs refl

"""
def gate(b):
    base=0x40100100; end=0x40100660-base
    out='''-- Copyright 2026 The kernel-rattle Authors
-- SPDX-License-Identifier: GPL-3.0-only

-- Made by listing.py from the linked kernel: all bytes of `gate.S` but its last three jumps, and which instruction lies where.

from Prim.Native.Nat use suc, zero, ℕ, ◌+◌, ◌<◌, ◌≤◌
from RattleLemmas.Memory use Permission, can_fetch
from Ring0.Stub.Step use Code
from Ring0.Stub.World use Layout
from X86.Base.Bits use Byte, toNat
from X86.Config.Config use CpuModel
from X86.Config.Profile use Profile
from X86.Init use List, [], true, ◌#◌, ◌++◌, ◌∷◌, ◌≡◌
from X86.Std.List use drop, get?, length
from native.Nat use suc-add, zero-add
from std.Option use none, some
from std.Path use ap, refl, sym, ◌∙◌
use Ring0.Stub.Listing as L

abbrev pub base : ℕ
base = %d

pub bytes : List Byte
bytes = [
%s
]

-- The linked code lies in memory that may be run, and is what `text` has.
pub record Gate (layout : Layout) (text : ℕ → ℕ) : Type 0 where
  pub runs : (index : ℕ) → index < %d → can_fetch (layout.permissions (base + index)) ≡ true
  pub has : (index : ℕ) (byte : Byte) → get? bytes index ≡ some byte → toNat byte ≡ text (base + index)

not_none : {byte : Byte} → none ≡ some byte → ⊥
not_none same = cc

get-append : (code rest : List Byte) (index : ℕ) (byte : Byte) → get? code index ≡ some byte → get? (code ++ rest) index ≡ some byte
get-append [] _ zero _ never = absurd (not_none never)
get-append [] _ (suc _) _ never = absurd (not_none never)
get-append (_ ∷ _) _ zero _ found = found
get-append (_ ∷ code) rest (suc index) byte found = get-append code rest index byte found

get-drop : (count : ℕ) (all : List Byte) (index : ℕ) → get? (drop count all) index ≡ get? all (count + index)
get-drop zero all index = ap (get? all) (sym (zero-add index))
get-drop (suc count) [] zero = ap (get? []) (sym (suc-add count 0))
get-drop (suc count) [] (suc index) = ap (get? []) (sym (suc-add count (suc index)))
get-drop (suc count) (byte ∷ all) index = get-drop count all index ∙ ap (get? (byte ∷ all)) (sym (suc-add count index))

short : (code : List Byte) (index : ℕ) (byte : Byte) → get? code index ≡ some byte → index < length code
short [] zero _ never = absurd (not_none never)
short [] (suc _) _ never = absurd (not_none never)
short (_ ∷ _) zero _ _ = omega
short (_ ∷ code) (suc index) byte found = omega (short code index byte found)

assoc : (offset index : ℕ) → base + offset + index ≡ base + (offset + index)
assoc _ _ = omega

mod _ {layout : Layout} {profile : Profile} {cpu : CpuModel} {text : ℕ → ℕ} (gate : Gate layout text) where
  lies : (offset : ℕ) (code rest : List Byte) → drop offset bytes ≡ code ++ rest → offset + length code ≤ %d
      → Code layout profile cpu text (base + offset) code
  lies offset code rest same fits = record {
    out = λ index byte found.
      let all = sym (get-drop offset bytes index) ∙ ap (λ it. get? it index) same ∙ get-append code rest index byte found in
      rw (assoc offset index) (gate.runs (offset + index) (omega (short code index byte found)), gate.has (offset + index) byte all);
  }
'''%(base,'\n'.join('  '+', '.join('0x%02X # 8'%x for x in b[i:i+16])+(',' if i+16<end else '') for i in range(0,end,16)),end,end)
    return out
section=run('readelf','-SW',os.path.abspath(sys.argv[1]))
at,offset,size=(int(x,16) for x in re.search(r'\.gate +PROGBITS +([0-9a-f]+) ([0-9a-f]+) ([0-9a-f]+)',section).groups())
with open(sys.argv[1],'rb') as f: f.seek(offset); code=f.read(size)
out=gate(code)
for a,b,t in rows:
    if t.startswith('nop'): continue
    k=order.index(b); o=a-START
    out+=f"  -- {t}\n  pub at_{o} : Code layout profile cpu text (base + {o}) L.bytes_{k}\n  unfolding bytes\n  at_{o} = lies {o} L.bytes_{k} (drop {o+len(b)} bytes) refl omega\n"
open(project+'/src/Stub/Gate.antt','w').write(out)
out=HEAD+SAVES
for i in range(len(order)):
    b=order[i]; t=[t for a,x,t in rows if x==b][0]
    body=f"-- {t}\nabbrev pub bytes_{i} : List Byte\nbytes_{i} = [ {', '.join('0x%02X # 8'%x for x in b)} ]\nabbrev pub instr_{i} : Instr\ninstr_{i} = {clean(terms[i])}\n"
    saves='xrstor' in t or 'xsave' in t
    cpu='record cpu { vendor = vendor; features = saves cpu }' if saves else 'record cpu { vendor = vendor }'
    body+=f"pub decodes_{i} : (cpu : CpuModel) →{' CpuModel-has cpu xsave ≡ true →' if saves else ''} Decodes cpu bytes_{i} instr_{i}\nunfolding X86.Proofs.Unfold.all X86.Proofs.Encode.Feed.Parser-feed{' saves' if saves else ''}\n"
    body+=(f"decodes_{i} cpu has = subst (λ features. Decodes (record cpu {{ features = features }}) bytes_{i} instr_{i}) (saves_already cpu has) (record {{ out = each cpu.vendor }})\n" if saves else f"decodes_{i} cpu = record {{ out = each cpu.vendor }}\n")
    body+=f"  where\n    each : (vendor : Vendor) (has_apx : Bool) → Parser-feed (decode (user_dialect ({cpu}) has_apx)) bytes_{i} ≡ some (instr_{i}, [])\n    each Vendor.intel false = refl\n    each Vendor.intel true = refl\n    each Vendor.amd false = refl\n    each Vendor.amd true = refl\n"
    out+=body+"\n"
open(project+'/src/Stub/Listing.antt','w').write(out)
