#!/bin/bash
# DRC of a layout of the PnR with the KLayout deck of the PDK, for the technologies other than
# sg13g2f (signoff/Makefile runs the IHP deck for that one).
#
#   drc_tech.sh <tech> <gds> <topcell> <report dir>
#
# Prints "<topcell> drc=[<n> <rule>:<count> ... waived ...]" and writes it to <report dir>/drc.txt.
# The counts come from stdcell-gen (test/float/lyrdb_count.py). Waived: the density rules (the
# layout has no fill yet).
#   sky130f    sky130A_mr.drc (feol, beol, offgrid; no floating metal, no seal)
#   gf180mcuf  run_drc.py --variant=D, in the asic-all docker image (the PDK is only there)
#   ics55f     klayout/tech/ics55.drc of icsprout55-pdk (translated from the Calibre deck)
T=$1; G=$(realpath "$2"); C=$3; O=$(mkdir -p "$4" && realpath "$4")
STDCELL_GEN=${STDCELL_GEN:-$HOME/Documents/IIZUKA_LAB/stdcell-gen}
COUNT="python3 $STDCELL_GEN/test/float/lyrdb_count.py"
case $T in
sky130f)
  P=${PDK_ROOT:-/opt/ext/OpenPDKs}/sky130A/libs.tech
  klayout -b -r $P/klayout/drc/sky130A_mr.drc -rd input="$G" -rd top_cell="$C" -rd report="$O/drc.lyrdb" \
    -rd feol=true -rd beol=true -rd offgrid=true -rd floating_met=false -rd seal=false -rd thr=4 > "$O/drc.log" 2>&1
  drc=$($COUNT '' "$O/drc.lyrdb")
  ;;
gf180mcuf)
  if [ -z "$IN_DOCKER" ]; then
    docker run --rm -u $(id -u):$(id -g) -e HOME=/tmp -e IN_DOCKER=1 -e STDCELL_GEN=$STDCELL_GEN \
      -v $STDCELL_GEN:$STDCELL_GEN -v $(dirname $G):$(dirname $G) -v $O:$O \
      -v $(dirname $(realpath $0)):$(dirname $(realpath $0)) \
      ${DOCKER_IMAGE:-factory.symbioticeda.com/asic-all:dev} \
      bash -lc "bash $(realpath $0) $T $G $C $O" 2>&1 | grep -v tini
    exit ${PIPESTATUS[0]}
  fi
  P=${PDK_ROOT:-/usr/local/share/OpenPDKs}/gf180mcuD/libs.tech
  rm -rf "$O/drc"
  python3 $P/klayout/tech/drc/run_drc.py --path="$G" --variant=D --topcell="$C" --run_dir="$O/drc" \
    --thr=4 --run_mode=flat > "$O/drc.log" 2>&1
  drc=$($COUNT '' "$O"/drc/*.lyrdb)
  ;;
ics55f)
  P=${ICS55_PDK_DIR:-$HOME/Documents/SymbioticEDA/ics55/icsprout55-pdk}
  klayout -b -r $P/klayout/tech/ics55.drc -rd input="$G" -rd topcell="$C" -rd report="$O/drc.lyrdb" \
    -rd log="$O/drc.log" > "$O/drc.stdout" 2>&1
  drc=$($COUNT '_D_[0-9]+' "$O/drc.lyrdb")
  ;;
*) echo "drc_tech.sh: unknown technology $T"; exit 1 ;;
esac
echo "$C drc=[$drc]" | tee "$O/drc.txt"
