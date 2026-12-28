# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# lift.py: in a generated file, moves records and abbreviations out of the big module, so that they take only the arguments they need
import re
def lift(s):
    i=s.index('mod _ {layout : Layout} {profile'); head,main=s[:i],s[i:]
    j=main.index('where\n')+6; sig,main=main[:j],main[j:]
    blocks=re.split(r'\n\n',main); plain=[]; lay=[]; keep=[]
    for b in blocks:
        body='\n'.join(l for l in b.split('\n') if not l.strip().startswith('--'))
        if re.match(r'\s*(pub record|abbrev( pub)?) ',body.lstrip('\n')) and not re.search(r'\bRow\b',body):
            b=b.strip('\n')
            if re.search(r'\blayout\b',b): lay.append(b)
            else: plain.append('\n'.join(l[2:] for l in b.split('\n')))
        else: keep.append(b)
    out=head
    if plain: out+='\n\n'.join(plain)+'\n\n'
    names=[]
    if lay:
        out+='mod _ (layout : Layout) where\n'+'\n\n'.join(lay)+'\n\n'
        for b in lay: names+=re.findall(r'pub record (\w+)',b)
    main='\n\n'.join(keep).lstrip('\n')
    for n in names: main=re.sub(r'(?<![\w.])%s (?=[\w(])'%n,n+' layout ',main)
    return out+sig+main
