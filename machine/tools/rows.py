#!/usr/bin/env python3
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# rows.py: expands each `@row{ OFFSET RULE ;; ... }row REST` in in/*.antt to nested calls of `calm` and `go`, and writes the files to ../src/Stub.
#   calm: OFFSET RULE            memory stays
#   go:   OFFSET ! RULE ! KEEPS  memory changes; KEEPS proves that the code stays
import re,sys,glob,os
here=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,here); sys.dont_write_bytecode=True
from lift import lift
index={}
for l in open(here+'/../src/Stub/Gate.antt'):
    m=re.match(r'  pub at_(\d+) : .*L\.bytes_(\d+)$',l)
    if m: index[int(m[1])]=int(m[2])
A='layout profile cpu text Then'
def expand(m):
    ind=m[1]; body=m[2]; rest=m[3]; out=[]; used=[]
    items=[x.strip() for x in body.split(';;') if x.strip()]
    for at,it in enumerate(items):
        C=f' {{count = more {len(items)-1-at} count}}'
        o,t=it.split(None,1); q=re.match(r'@count\((.*? count)\) ',t)
        if q: C=' {count = '+q[1]+'}'; t=t[q.end():]
        o=int(o); k=index[o]; used.append(o)
        plain='plain'
        mm=re.search(r'\s*@plain\((.*)\)$',t,re.S)
        if mm: plain='('+mm[1]+')'; t=t[:mm.start()]
        dec=f'(L.decodes_{k} cpu)'
        if '@xsave' in t: t=t.replace('@xsave',''); dec=f'(L.decodes_{k} cpu has_xsave)'
        t=re.sub(r'\bS\.(\w+)',lambda q: 'S.'+q[1]+(' layout profile cpu' if not q[1].startswith(('is_','forwards')) else ''),t)
        if t.startswith('!'):
            _,rule,keeps=[x.strip() for x in t.split('!')]
            out.append(f'{ind}go {A}{C} {dec} (at_{o} gate) ({rule}) {plain} ({keeps}) (')
        else: out.append(f'{ind}calm {A}{C} {dec} (at_{o} gate) ({t.strip()}) {plain} refl (')
    out.append(f'{ind}{rest.strip()}'+')'*len(items))
    USED.update(used)
    return '\n'.join(out)+'\n'
for f in glob.glob(here+'/in/*.antt'):
    USED=set(); s=lift(open(f).read())
    s=re.sub(r'(?m)^( *)@row\{(.*?)\}row((?:(?!\n\n|\n      (?:either|others)|\n    where).)*)\n',expand,s,flags=re.S)
    s=s.replace('@GATE','Gate, '+', '.join('at_%d'%o for o in sorted(USED)))
    s=re.sub(r'(from Ring0\.Stub\.Gate use )(.*)',lambda m: m[1]+re.sub(r'((?:[^,]+, ){14}[^,]+), ',r'\1,\n    ',m[2]) if len(m[2])>100 else m[0],s)
    open(here+'/../src/Stub/'+os.path.basename(f),'w').write(s)
