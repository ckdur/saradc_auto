#!/bin/bash
# LVS of ics55f with the PDK's klayout/tech/ics55.lvs (icsprout55-pdk).
#   lvs_ics55.sh <pnr dir> <gds dir> <report dir> [SARADC_CDAC|SARADC]
# SARADC_CDAC: hierarchical compare in tapless mode (the float ADC cells, wells tied by name);
# schematic from lvs_netlist_ics55.py (connections from the DEF).
# SARADC (the top): flat compare (the tap cells tie the wells; the cells of the schematic have their
# wells as pins vnw/vpw); schematic from lvs_netlist_top_ics55.py.
set -e
PNR=$1; GDSD=$2; REP=$3; TOP=${4:-SARADC}
mkdir -p "$REP"
# absolute paths: the deck resolves the report against the folder of the input
PNR=$(cd "$PNR" && pwd); GDSD=$(cd "$GDSD" && pwd); REP=$(cd "$REP" && pwd)
HERE=$(cd "$(dirname "$0")" && pwd)
CELLS=$(cd "$HERE/../../cells/ics55f" && pwd)
ICS55=${ICS55:-$HOME/Documents/SymbioticEDA/ics55/icsprout55-pdk}
THR=${NUM_THREADS:-4}
mkdir -p "$REP"
if [ "$TOP" = SARADC_CDAC ]; then
  python3 "$HERE/lvs_netlist_ics55.py" "$PNR/SARADC_CDAC.def" "$PNR/SARADC_CDAC.cdl" "$CELLS" "$REP/$TOP.lvs.sp"
  OPTS="-rd tapless=true -rd tapless_power=VDD -rd tapless_ground=VSS"
else
  python3 "$HERE/lvs_netlist_top_ics55.py" "$PNR/$TOP.def" "$PNR/$TOP.cdl" "$PNR/SARADC_CDAC.def" "$PNR/SARADC_CDAC.cdl" "$CELLS" "$REP/$TOP.lvs.sp"
  OPTS=""
fi
klayout -b -r "$ICS55/klayout/tech/ics55.lvs" -rd input="$GDSD/$TOP.gds" -rd schematic="$REP/$TOP.lvs.sp" \
  -rd topcell=$TOP -rd report="$REP/$TOP.lvsdb" -rd thr=$THR $OPTS > "$REP/$TOP.lvs.log" 2>&1
grep "SVRF LVS: \(layout\|schematic\)\|Netlists" "$REP/$TOP.lvs.log"
grep -q "Netlists match" "$REP/$TOP.lvs.log"
