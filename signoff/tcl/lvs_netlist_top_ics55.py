#!/usr/bin/env python3
"""Schematic for the LVS of the top level of ics55f (tapless deck, hierarchical compare).
  lvs_netlist_top_ics55.py <top def> <top cdl> <macro def> <macro cdl> <cells dir> <out.sp>
The standard cells and the macro instances come from the CDL of the top (write_cdl); the pins of the ADC
cells (switches: the vdd/vss are signal pins) from the DEF. The macro SARADC_CDAC is the schematic of
lvs_netlist_ics55.py (from its own DEF); the standard cell subcircuits are those of cells/<tech>/ics55f.cdl.
Fillers and taps are dropped."""
import re,sys,subprocess,os,tempfile
tdef,tcdl,mdef,mcdl,cells,out=sys.argv[1:7]
here=os.path.dirname(os.path.abspath(__file__))
un=lambda s: s.replace('\\','')
def logical(path):
    L=[]
    for l in open(path):
        l=l.rstrip('\n')
        if l.startswith('+') and L: L[-1]+=' '+l[1:].strip()
        elif l.strip() and not l.startswith('*'): L.append(l.strip())
    return L
mac=tempfile.mktemp(suffix='.sp')
subprocess.check_call([sys.executable,os.path.join(here,'lvs_netlist_ics55.py'),mdef,mcdl,cells,mac])
DROP=re.compile(r'^(ics55f_(FILL\d+|TAPCELL)|SARADC_FILL.*)$')
t=open(tdef).read()
comp={}
cb=t[t.index('\nCOMPONENTS'):t.index('END COMPONENTS')]
for st in re.split(r';\s*\n',cb)[1:]:
    m=re.match(r'\s*- (\S+) (\S+)',st)
    if m: comp[un(m.group(1))]=m.group(2)
pins={}
nb=t[t.index('\nNETS '):t.index('END NETS')]
for st in re.split(r';\s*\n',nb)[1:]:
    m=re.match(r'\s*- (\S+)',st)
    if not m: continue
    for i,p in re.findall(r'\( (\S+) (\w+) \)',st):
        if i!='PIN': pins.setdefault(un(i),{})[p]=un(m.group(1))
# power pins (vdd, vss, vnw, vpw): only in the SPECIALNETS (write_cdl leaves them unconnected)
spins_def={}
sb=t[t.index('\nSPECIALNETS'):t.index('END SPECIALNETS')]
for st in re.split(r';\s*\n',sb)[1:]:
    m=re.match(r'\s*- (\S+)',st)
    if not m: continue
    head=st.split('+')[0]
    for i,p in re.findall(r'\( (\S+) (\w+) \)',head):
        if i!='PIN' and i!='*': spins_def.setdefault(un(i),{})[p.lower()]=un(m.group(1))   # std cells: VDD/VSS
for i,d in spins_def.items():
    for p,n in d.items(): pins.setdefault(i,{}).setdefault(p,n)
# The supplies of the standard cells come from the SPECIALNETS (their LEF pins are VDD/VSS, matched by the
# {^(vdd|VDD)$} rules of global_connect); a cell missing there (an older DEF, whose rules only matched vdd)
# gets the net of the MET1 followpin under its top / bottom edge (N: vss at the bottom, vdd at the top; FS flipped)
fp=[]
for st in re.split(r';\s*\n',sb)[1:]:
    m=re.match(r'\s*- (\S+)',st)
    if not m: continue
    for w in re.finditer(r'MET1 \d+ \+ SHAPE FOLLOWPIN \( (-?\d+) (-?\d+) \) \( (-?\d+) (-?\d+) \)',st):
        x1,y1,x2,y2=map(int,w.groups()); fp.append((un(m.group(1)),y1,min(x1,x2),max(x1,x2)))
place={}
for st in re.split(r';\s*\n',cb)[1:]:
    m=re.match(r'\s*- (\S+) (\S+) .*?\+ (?:PLACED|FIXED) \( (-?\d+) (-?\d+) \) (\S+)',st,re.S)
    if m: place[un(m.group(1))]=(int(m.group(3)),int(m.group(4)),m.group(5))
ROWH=2400
def rail(x,y):
    for n,yy,a,b in fp:
        if yy==y and a<=x+100<=b: return n
    return None
def cell_supplies(inst):
    if inst not in place: return None
    x,y,o=place[inst]
    top,bot=rail(x,y+ROWH),rail(x,y)
    return (top,bot) if o in ('N','FN') else (bot,top)
ORDER={'SARADC_CELL_INVX0_ASSW':['i','zn','vdd','vss','vnw','vpw']}
cd=logical(tcdl)
hdr=[l for l in cd if l.upper().startswith('.SUBCKT')][0]
o=open(out,'w')
# macro and ADC cell subcircuits (the macro file starts with its own top subckt, SARADC_CDAC)
o.write(open(mac).read())
# standard cells: float cells (no body ties), the wells are the extra pins vnw (pmos bulk) and vpw (nmos bulk),
# connected at the instance to the nets of the cell's vdd and vss; pin names lowercase like the layout labels
on=False; skip={'ics55f_TIEH','ics55f_TIEL'}; spins={}
for l in logical(cells+'/ics55f.cdl'):
    u=l.upper()
    if u.startswith('.SUBCKT'):
        w=l.split(); nm=w[1]; on=nm not in skip and nm.startswith('ics55f_') and not DROP.match(nm)
        if on:
            spins[nm]=[x.lower() for x in w[2:]]
            o.write(' '.join(w[:2]+spins[nm]+['vnw','vpw'])+'\n')
    elif u.startswith('.ENDS'):
        if on: o.write('.ENDS\n')
        on=False
    elif on:
        w=[x.lower() for x in l.split()]
        if w[0].startswith('m') and len(w)>5:
            w[4]='vpw' if w[5].startswith('nm') else 'vnw'
        o.write(' '.join(w)+'\n')
o.write(hdr+'\n')
for l in cd:
    if not l.upper().startswith('X'): continue
    x=un(l).split('$')[0].split()
    nm,cell,nets=x[0],x[-1],x[1:-1]
    if DROP.match(cell): continue
    if cell in ORDER:
        p=pins.get(nm[1:],{})
        nets=[p.get(k,{'vdd':'VDD','vss':'VSS'}.get(k,'nc_'+nm+'_'+k)) for k in ORDER[cell]]
    if cell in spins:
        pn=spins[cell]; sp=dict(spins_def.get(nm[1:],{}))
        cs=cell_supplies(nm[1:])
        if cs and cs[0] and cs[1]: sp.setdefault('vdd',cs[0]); sp.setdefault('vss',cs[1])
        else: print('no rails for',nm,file=sys.stderr)
        nets=[sp.get(k,n) for k,n in zip(pn,nets)]
        nets=nets+[sp.get('vnw',nets[pn.index('vdd')]),sp.get('vpw',nets[pn.index('vss')])]
    o.write(' '.join([nm]+nets+[cell])+'\n')
o.write('.ENDS\n')
