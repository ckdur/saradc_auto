#!/bin/bash
# Post-layout netlist of the ics55f layout (pnr/outputs_ics55f + signoff/outputs_ics55f) in one go:
# split extraction of the SARADC_CDAC macro and of the top without the macros (kpex 0.11 2.5D, CC, the
# ics55 technology of icsprout55-pdk/kpex), stitching, and the check against the flat LVS schematic.
#   pex/hier_pex_ics55.sh      -> pex/outputs_ics55f/{cdac,top}/, sim/outputs_ics55f/pex/SARADC.pex.ckt
# Run from the root of saradc_auto after source ~/init_openlane.sh and the top LVS
# (signoff/tcl/lvs_ics55.sh ... SARADC writes the schematic signoff/reports_ics55f/SARADC.lvs.sp).
# 4 jobs (JOBS), one thread each. ~25 min on a loaded machine.
# The grids assume the macro (144.8 x 60.6) and the die (250.6 x 168.0) of today. The cuts may only
# cross fillers and taps (no device cut in two), and every well segment of a piece needs a tap in the
# same piece: the logic/switch/cap cells have no well contacts of their own (the tap cells tie the
# wells), a well cut off from its taps floats (stitch.py warns).
set -e
J=${JOBS:-4}
P=pnr/outputs_ics55f
G=signoff/outputs_ics55f
X=pex/outputs_ics55f
O=sim/outputs_ics55f/pex
mkdir -p $X/top $O
python3 pex/split.py $X/cdac --tech ics55f --gds $G/SARADC_CDAC.gds --def $P/SARADC_CDAC.def -j $J \
  --xs 0 30.0 58.4 86.4 114.4 144.8 --ys 0 20.8 40.0 60.6
klayout -b -r pex/nomacro.py -rd gds=$G/SARADC.gds -rd out=$X/top/SARADC_nomacro.gds
python3 pex/split.py $X/top/split --tech ics55f --gds $X/top/SARADC_nomacro.gds --def $P/SARADC.def -j $J \
  --xs 0 65.6 135.6 185.0 250.6 --ys 0 69.6 98.4 168.0
# Flat schematic (the one of the top LVS), for the check
python3 - $O/SARADC.flat.ckt <<'PY'
import sys
sys.path.insert(0, 'src')
import adc_char as A
A.flatten(['signoff/reports_ics55f/SARADC.lvs.sp'], 'SARADC', sys.argv[1])
PY
python3 sim/pex/stitch.py $O/SARADC.pex.ckt --cdl $P/SARADC.cdl --top $X/top/split/pieces.txt \
  --macro SARADC_CDAC=$X/cdac/pieces.txt:$P/SARADC_CDAC.cdl --check $O/SARADC.flat.ckt
