#!/usr/bin/env python3
"""Drops the VIA1 variants of a tech LEF whose MET1 pad is wider than <max pad> in x.

  narrow_vias.py <tech.lef> <max pad um>

The ADC cells (switch: zn and i 0.09 um apart) leave room only for a via with a narrow MET1 pad;
with the wide ones the router puts a pad within 0.05 um of the next pin (MET1_S_1). The file is
rewritten in place; the vias that stay are the ones with the pad longer in y.
"""
import re, sys

path, maxpad = sys.argv[1], float(sys.argv[2])
text = open(path).read()
out, dropped = [], []
for blk in re.split(r"(?m)^(?=VIA )", text):
    m = re.match(r"VIA (\S+)", blk)
    if m:
        # the first layer of a via is the bottom one
        lay = re.search(r"LAYER (\S+) ;\s*RECT\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)", blk)
        if lay and lay.group(1) == "MET1" and float(lay.group(4)) - float(lay.group(2)) > maxpad + 1e-6:
            dropped.append(m.group(1))
            # keep what follows END <via> (blank lines, next section) of the block
            rest = blk.split("END " + m.group(1), 1)[1]
            out.append(rest.lstrip("\n"))
            continue
    out.append(blk)
open(path, "w").write("".join(out))
print("narrow_vias: dropped", " ".join(dropped))
