#!/usr/bin/env python3
"""Schematic for the LVS of a macro of ics55f (tapless deck, hierarchical compare), from the DEF.
  lvs_netlist_ics55.py <pnr def> <pnr cdl> <cells dir> <out.sp>
The connections come from the DEF: the vdd/vss pins of the switches and capacitors are connected
there (the special nets of the CDAC), while the CDL of write_cdl leaves them unconnected. The CDL is
only used for the port list of the macro. The cell subcircuits take the devices of cells/<tech>/*.cdl
(pin order i zn vdd vss vnw vpw; the capacitor: i zn vnw vpw, its rails are zn); fillers and taps are dropped; a vdd/vss pin that the DEF leaves out (the tie cells, powered by the PDN)
is VDD/VSS.
Run: klayout -b -r $ICS55/klayout/tech/ics55.lvs -rd input=<gds> -rd schematic=<out.sp> -rd topcell=<top> \
 -rd report=... -rd tapless=true -rd tapless_power=VDD -rd tapless_ground=VSS"""
import re,sys
deff,cdl,cells,out=sys.argv[1:5]
def logical(path):
    L=[]
    for l in open(path):
        l=l.rstrip('\n')
        if l.startswith('+') and L: L[-1]+=' '+l[1:].strip()
        elif l.strip() and not l.startswith('*'): L.append(l.strip())
    return L
un=lambda s: s.replace('\\','')
top=[l for l in logical(cdl) if l.upper().startswith('.SUBCKT')][0]
t=open(deff).read()
comp={}
cb=t[t.index('\nCOMPONENTS'):t.index('END COMPONENTS')]
for st in re.split(r';\s*\n',cb)[1:]:
    m=re.match(r'\s*- (\S+) (\S+)',st)
    if m: comp[m.group(1)]=m.group(2)
pins={}
nb=t[t.index('\nNETS '):t.index('END NETS')]
for st in re.split(r';\s*\n',nb)[1:]:
    m=re.match(r'\s*- (\S+)',st)
    if not m: continue
    for i,p in re.findall(r'\( (\S+) (\w+) \)',st):
        if i!='PIN': pins.setdefault(i,{})[p]=un(m.group(1))
ORDER={'SARADC_CELL_INVX0_ASSW':['i','zn','vdd','vss','vnw','vpw'],
       'SARADC_CELL_INVX16_ASCAP':['i','zn','vnw','vpw'],
       'ics55f_TIEH':['vdd','vss','z'],'ics55f_TIEL':['vdd','vss','zn']}
o=open(out,'w'); o.write(top+'\n')
for inst,cell in comp.items():
    if cell not in ORDER: continue
    p=pins.get(inst,{})
    o.write(' '.join(['X'+un(inst)]+[p.get(k,{'vdd':'VDD','vss':'VSS'}.get(k,'nc_'+un(inst)+'_'+k)) for k in ORDER[cell]]+[cell])+'\n')
o.write('.ENDS\n')
HDR={'SARADC_CELL_INVX0_ASSW':'i zn vdd vss vnw vpw','SARADC_CELL_INVX16_ASCAP':'i zn vnw vpw','ics55f_TIEH':'vdd vss z','ics55f_TIEL':'vdd vss zn'}
for c,h in HDR.items():
    on=False
    for l in logical(cells+('/ics55f.cdl' if c.startswith('ics55f') else f'/{c}.cdl')):
        u=l.upper()
        if u.startswith('.SUBCKT'):
            on=l.split()[1]==c
            if on: o.write(f'.SUBCKT {c} {h}\n')
        elif u.startswith('.ENDS'):
            if on: o.write('.ENDS\n')
            on=False
        elif on:
            x=l.split('$')[0].split()
            m={'VDD':'vdd','VSS':'vss'}
            if c=='SARADC_CELL_INVX16_ASCAP': m={'VDD':'zn','VSS':'zn'}   # the capacitor cell ties its rails to zn
            for k in (1,2,3,4): x[k]=m.get(x[k].upper(),x[k])   # the cell CDLs name them vdd/vss (VDD/VSS before)
            o.write(' '.join(x)+'\n')
