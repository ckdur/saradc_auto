#!/usr/bin/env python3
"""Rewrites the special wires of the signal nets of a DEF as regular wires, so that OpenRCX (which
ignores special wires) sees the stripes of the CDAC.  swires2wires.py <in.def> <out.def> [--no-vias]
Rectangles become centre-line paths of the default layer width (a wider stripe is shrunk: the
count is printed).  USE POWER/GROUND nets keep their special wires."""
import re,sys
src,dst=sys.argv[1:3]
NOVIA='--no-vias' in sys.argv
t=open(src).read()
i=t.index('\nSPECIALNETS'); k=t.index('END SPECIALNETS'); k2=k+len('END SPECIALNETS')
sb=t[i:k]
dbu=int(re.search(r'UNITS DISTANCE MICRONS (\d+)',t).group(1))
W={'MET1':90,'MET2':100,'MET3':100,'MET4':100,'MET5':100}   # default widths of the tech lef (dbu 1000)
wires={}; keep=[]; shrunk=0; n=0
for st in re.split(r';\s*\n',sb)[1:]:
    m=re.match(r'\s*- (\S+)',st)
    if not m: continue
    name=m.group(1)
    if 'USE POWER' in st or 'USE GROUND' in st:
        keep.append(st); continue
    segs=[]
    for seg in re.split(r'\+ ROUTED|\bNEW\b',st)[1:]:
        s=seg.split()
        layer=s[0]; w=int(s[1])
        pts=re.findall(r'\( (\S+) (\S+) \)',seg)
        rest=re.search(r'\)\s+(\S+)\s*$',seg.strip()+' ')
        if len(pts)==1:
            via=seg.split(')')[1].split()[0]
            if not NOVIA: segs.append(f'{layer} ( {pts[0][0]} {pts[0][1]} ) {via}')
            continue
        (xa,ya),(xb,yb)=pts
        xb=xa if xb=='*' else xb; yb=ya if yb=='*' else yb
        xa,ya,xb,yb=map(int,(xa,ya,xb,yb))
        x0,x1=sorted((xa,xb)); y0,y1=sorted((ya,yb))
        if ya==yb: y0,y1=ya-w//2,ya+w//2
        else: x0,x1=xa-w//2,xa+w//2
        if (y1-y0)>(x1-x0):
            xc=(x0+x1)//2; wd=x1-x0; segs.append(f'{layer} ( {xc} {y0} ) ( {xc} {y1} )')
        else:
            yc=(y0+y1)//2; wd=y1-y0; segs.append(f'{layer} ( {x0} {yc} ) ( {x1} {yc} )')
        if wd!=W[layer]: shrunk+=1
        n+=1
    wires[name]=segs
t2=t[:i]+'\n'+t[k2:] if not keep else t[:i]+'\nSPECIALNETS %d ;\n'%len(keep)+';\n'.join(keep)+';\nEND SPECIALNETS'+t[k2:]
# nets section
j=t2.index('\nNETS '); e=t2.index('END NETS')
sts=re.split(r'(;\s*\n)',t2[j:e])
out=[]
for idx in range(0,len(sts)):
    s=sts[idx]
    m=re.match(r'\s*- (\S+)',s)
    if m and m.group(1) in wires and wires[m.group(1)]:
        segs=wires[m.group(1)]
        add=''
        if '+ ROUTED' in s:
            add=''.join(f'\n      NEW {g}' for g in segs)
        else:
            add='\n      + ROUTED '+segs[0]+''.join(f'\n      NEW {g}' for g in segs[1:])
        s=s.rstrip()+add+' '
    out.append(s)
t3=t2[:j]+''.join(out)+t2[e:]
open(dst,'w').write(t3)
print(f'{len(wires)} nets, {n} stripes -> wires, {shrunk} with a width other than the default')
