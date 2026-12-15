# Signoff

GDS, DRC, LVS, antenna and STA of the PnR results. Everything runs from the root of `saradc_auto`
after `source ~/init_openlane.sh`. Outputs go to `signoff/outputs<TECH_SFX>/`, reports to
`signoff/reports<TECH_SFX>/` (no suffix for sg13g2f, `_<TECH>` for the others).

## sg13g2f (the chip)

The Makefile does everything with the IHP decks:

```bash
make -C signoff TOP=SARADC_CDAC gds drc lvs   # the macro
make -C signoff all                           # the top, with the macro GDS/CDL merged in
make -C signoff PNR_DIR=../pnr_legacy OUT_DIR=outputs_legacy REP_DIR=reports_legacy   # the flat flow
```

LVS runs `sg13g2.lvs` flat, with the standard cells flattened in the schematic (`tcl/flatstd.py`) and
`ignore_top_ports_mismatch`. Both layouts are DRC clean and match.

## Other technologies

`make -C signoff gds TECH=<t>` (and `TOP=SARADC_CDAC`) writes the GDS from the DEF with the cell
GDS of `cells/<t>` and the layer map `cells/<t>/<t>.map`. The checks are scripts, one per tool:

| Script | What |
|---|---|
| `tcl/drc_tech.sh <tech> <gds> <topcell> <report dir>` | DRC with the KLayout deck of the PDK (sky130A_mr.drc, gf180mcuD run_drc.py in the asic-all docker image, ics55.drc of icsprout55-pdk); prints the counts per rule, the density rules waived (no fill) |
| `tcl/lvs_ics55.sh <pnr dir> <gds dir> <report dir> [SARADC_CDAC\|SARADC]` | ics55f LVS with `klayout/tech/ics55.lvs` |
| `tcl/antenna_ics55.sh <gds> <topcell> <report dir>` | ics55f antenna rules, `klayout/tech/ics55_antenna.drc` |
| `tcl/sta_ics55.tcl` | STA of the routed top with OpenRCX parasitics (OpenROAD) |

### ics55f LVS

- Macro (`SARADC_CDAC`): hierarchical compare in tapless mode (`tapless=true`, power VDD, ground
  VSS): the float ADC cells have no well contacts, the deck ties the wells by name. Schematic from
  `tcl/lvs_netlist_ics55.py` (the connections of the DEF, the cell netlists of `cells/ics55f`; the
  `vdd`/`vss` pins of the capacitor cells are its bottom plate `zn`).
- Top (`SARADC`): flat compare; the tap cells (`ics55f_TAPCELL`, `SARADC_FILLTIE2`) tie the wells.
  Schematic from `tcl/lvs_netlist_top_ics55.py`: the standard cells with their wells as pins
  `vnw`/`vpw`, the supply of each cell from its DEF connection (the followpin rail under it only as
  a fallback). The supplies used to come from the rails only, which hid analog cells on VDD rails.
- The deck writes its report relative to the folder of the input: the script makes the paths absolute.

### ics55f STA

```bash
ICS55=~/Documents/SymbioticEDA/ics55/icsprout55-pdk TECH=ics55f CORNERS="typ rcworst rcbest" \
  openroad -threads 1 -exit signoff/tcl/sta_ics55.tcl
```

Liberty tt only (lctime of stdcell-gen); the ss/ff behaviour comes from the transistor-level corner
simulations (`sim/README.md`). The SDC has only `create_clock -period 10.0 CLK` (100 MHz; the ADC
runs at 10 MHz). The worst setup path goes from the falling CLK through CCMP and the comparator
latch (cross-coupled OAI211, a broken loop for STA) into the SAR registers: not a real constraint.

### ics55f results (2026-12-15, 5 bits)

| Check | Macro `SARADC_CDAC` | Top `SARADC` |
|---|---|---|
| DRC (`ics55.drc`) | clean: only the die-level CHIPEDGE_EN_1/FRAME_R_1/SR_CORNER_1 (no seal ring) | 17 + the die-level ones: MET1_S_5 10, M2_S_5 2 (dense line-end spacing at standard-cell pins, a rule the tech LEF does not have, so the router does not see it), M2_A_1/M2_S_1/M3_A_1 at one switch of `sw_vouth2voutl` next to its filler (x 10.6, y 86.4), V2_EN 1 (a wrong-way MET2 jog into a via), T4V2_S_2 1 (recommended rule, ring corner) |
| LVS (`ics55.lvs`) | match (hierarchical, tapless) | match (flat) |
| Antenna (`ics55_antenna.drc`) | 0 | 0 (28 rules) |
| STA (tt, OpenRCX typ/rcworst/rcbest) | | setup slack 3.93 ns at 100 MHz, hold 0.10 ns, no slew/cap/fanout violations |

Density rules are waived (no fill). Fixed in the PnR for the top DRC (441 -> 22): the MET5 supply
stripes across the channel are 1.4 um (`tech_pwr_stripe_w`; at 1.6 um the wide-metal spacing
M5_S_3 hit the fill pads of the ring vias), and `saradc_ring_gaps` trims the ring segments (and
their pins) where the rings of the two domains meet. Tried and dropped: LEF end-of-line rules for
MET1..MET5 (top 22 -> 13, but the macro got a V2_EN from a changed route), and signal routing of the
top from MET2 (moves the line-end violations to MET3).
