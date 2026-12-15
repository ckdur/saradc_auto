#!/bin/bash
# Antenna check of an ics55f layout with the PDK's klayout/tech/ics55_antenna.drc (icsprout55-pdk).
#   antenna_ics55.sh <gds> <topcell> <report dir>
# Prints "<topcell> antenna=[<n> <rule>:<count> ...]" and writes it to <report dir>/ant.txt.
G=$(realpath "$1"); C=$2; O=$(mkdir -p "$3" && realpath "$3")
P=${ICS55_PDK_DIR:-$HOME/Documents/SymbioticEDA/ics55/icsprout55-pdk}/klayout/tech
STDCELL_GEN=${STDCELL_GEN:-$HOME/Documents/IIZUKA_LAB/stdcell-gen}
klayout -b -r $P/ics55_antenna.drc -rd input="$G" -rd topcell="$C" -rd report="$O/ant.lyrdb" \
  -rd thr=${NUM_THREADS:-4} > "$O/ant.log" 2>&1
echo "$C antenna=[$(python3 $STDCELL_GEN/test/float/lyrdb_count.py '' "$O/ant.lyrdb")]" | tee "$O/ant.txt"
