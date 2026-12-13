#!/bin/bash
# Copies a file of the PDK named by a key of cells/tech/<TECH>.json (techlef, lefdef_map) to
# <out>. The path may use $PDK_ROOT and $ICS55_PDK_DIR. When the file is not on the host
# (gf180mcuD), it is read from the asic-all docker image.
#
#   pdk_file.sh <tech.json> <key> <out>
J=$1; K=$2; O=$3
raw=$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))[sys.argv[2]])" "$J" "$K") || exit 1
src=$(python3 -c "import os,sys;print(os.path.expandvars(sys.argv[1]))" "$raw")
mkdir -p "$(dirname "$O")"
if [ -f "$src" ]; then
  cp "$src" "$O.tmp" && mv "$O.tmp" "$O"
else
  docker run --rm "${DOCKER_IMAGE:-factory.symbioticeda.com/asic-all:dev}" bash -lc "cat $raw" 2>/dev/null > "$O.tmp" && mv "$O.tmp" "$O"
fi
[ -s "$O" ]
