# saradc_auto: notes for Claude

Differential SAR ADC generator for IHP sg13g2, 2 to 8 bits; the chip has 5 (the default, `NBITS`).
The ADC is assembled from custom cells (`cells/$TECH`, `cells/sg13g2f` for the chip): unit capacitors are MOS gates
(`SARADC_CELL_INVX16_ASCAP`, 720 instances at 5 bits), switches `SARADC_CELL_INVX0_ASSW` (1452), plus the
`sg13g2f` standard cells for the SAR logic and comparator. It is a macro of the ASICONE chip
(parent repo `asicone_sg13g2`, which has this repo as a submodule). The chip is fabricated and measured.

## Technologies (`TECH`, branch `multitech`)
- `TECH` (settings.mk, default `sg13g2f`) selects `cells/$TECH` (`CELLS_DIR`, exported); cells/settings.tcl
  is generic (same file names for every technology). `cells/README.md` has the files and the state.
- `sg13g2f` = the taped-out cells, moved unchanged (the full flow still gives DRC 0 / LVS match).
- `sky130f`, `gf180mcuf` (3.3 V devices), `ics55f`: float standard cells from stdcell-gen
  (~/Documents/IIZUKA_LAB/stdcell-gen, docs/float.md there) and the ADC cells derived from them by
  `make -C cells TECH=<t>` (cells/tools/build_cells.py: INVD0 -> switch, INVD12 -> unit cap, TAPCELL
  -> FILLTIE2, FILL1 -> FILL1/FILL1_NOPOWER; LEFs written from the layout). `make -C cells TECH=<t>
  check`: DRC clean and LVS match (ics55: translated DRC deck in icsprout55-pdk, no LVS deck yet).
- gf180mcuD exists only in the docker image factory.symbioticeda.com/asic-all:dev (the checks use it).
- Liberty/verilog of the new ones: lctime in stdcell-gen (`make -f Makefile.<t> char_lib`, tt only),
  merged by cells/tools/merge_lib.py (`make -C cells TECH=<t>`); the SAR logic maps and simulates on them.
- RTL: the `SARADC_CELL_*` wrappers map to the cells of TECH in `rtl/cell_def/<TECH>.v` (`CELL_DEF`,
  settings.mk; sg13g2f.v is the old rtl/cell_def.v; INVD1 of stdcell-gen has its output on `z`, not `zn`).
  The synthesis gives the same analog netlists in every technology. pnr/tcl uses `${TECH}_` for its cell
  lists, tie cells and site; the legacy procedures it sources take the tap cell from `TAPCells`.
- Results per technology: sg13g2f keeps `<stage>/outputs` and `reports` (the parent chip reads
  pnr/outputs, signoff/outputs); the others write `outputs_<TECH>`, `reports_<TECH>`, logs
  `*_<TECH>.log` (`TECH_SFX` in settings.mk; syn, pnr, signoff and the gate-level sim of sim/), with
  their own NBITS stamp `.nbits_<TECH>`. `make clean` removes only the results of TECH.
  pnr_legacy/ (the tapeout flow) refuses any TECH other than sg13g2f.
- PnR: `pnr/tcl/tech/<TECH>.tcl` names the layers (roles metal1..metal6) and the rules the LEF lacks
  (`pnr/tcl/tech/README.md`); sg13g2f.tcl holds the tapeout values (outputs byte-identical). `make -C pnr
  cdac top TECH=<t>` finishes with 0 router violations for all three. `make -C signoff TECH=<t> gds` writes
  the GDS (layer map cells/<t>/<t>.map); `signoff/tcl/drc_tech.sh` runs the PDK deck. The CDAC macro of
  sky130f/gf180mcuf is not DRC clean yet (2026-11-12): overlapping via stacks of the cap/switch wiring (all), vias off the 5 nm
  grid (gf180), implant spacing where ADC cells abut (sky130 nsdm.1, ics55 NP/PP), taps too far in the
  array (gf180 DF.13/14). No LVS yet.
- ics55f is through signoff and simulation: section "ics55f" below. sky130f/gf180mcuf: PnR only (the
  macro DRC issues above, no LVS, no simulation). The Makefile drc/lvs targets of signoff/ are sg13g2f only;
  the other technologies use the scripts of signoff/tcl (signoff/README.md).

## ics55f (ICsprout 55, 2026-12-15)
Commands for the whole flow: README.md "Technologies". Details: cells/README.md, pnr/tcl/tech/README.md,
signoff/README.md, pex/README.md "ics55f", sim/README.md section 5.
- Cells: 12 tracks, 2.4 um rows, 1.2 V SVT (`nm1p2/pm1p2_svt_lp`, L 0.06); switch 0.8 x 2.4 (widened by
  `stretch`, cells/tech/ics55f.json), unit cap 4.0 x 2.4, site 0.2. `make -C cells TECH=ics55f regen`
  rebuilds everything from stdcell-gen (writes cells/ics55f/SOURCES; plain `make -C cells TECH=ics55f` only
  the ADC cells). `check`: DRC 0, LVS match. stdcell-gen's test/float/check_cell.sh takes `vdd`/`vss` as
  tapless power/ground and waives FRAME_R_1/SR_CORNER_1 (uncommitted there). Std-cell pins VDD/VSS, ADC
  cells vdd/vss/vnw/vpw: the PnR connects both cases, the ADC-cell CDL/CKT ports follow the LEF case.
  The ics55f standard cells have no well contacts; the tap cells are `ics55f_TAPCELL` and `SARADC_FILLTIE2`.
- PnR knobs (pnr/tcl/tech/ics55f.tcl): `tech_sw_spc/spcend 1/1`, `tech_sw_znn_dx 0.55`, `tech_vsh_i_dx -0.065`,
  `tech_vsh_i_percap 1`, `tech_via_swap_enc` MET1, `tech_via_swap_enc_vert` MET2, `tech_cdac_rail_w 0.18`,
  `tech_pwr_stripe_w 1.4`; cell patches in cells/tech/ics55f.json (`add_rects`, `std_add_rects`).
  top.tcl, non-sg13g2 only: MET5 supply stripes one per row between the rails, spanning the rings, stack
  ordered by routing level; `saradc_ring_gaps` (ring ends and pins of the two domains); CTS on CLK only
  (`-clk_nets CLK -no_insertion_delay`, no `repair_clock_inverters`: it cloned and rewired the keepers of
  the analog line buffers lnbuf_*, CPRE/CCMP never toggled, clones landed on VDD; the latency balancing
  segfaults without -no_insertion_delay); `saradc_group_domain` keeps resizer cells of analog/ in the
  ANALOG rows. comp_pos.tcl: the comparator VOUTH/VOUTL stripe lands on the MET1 pad of a2.
  sg13g2 outputs stay byte-identical.
- Signoff (signoff/README.md): macro DRC clean (only the 5 die-level markers), LVS match (hierarchical,
  tapless); top LVS match (flat, supplies from the DEF connections), antenna 0 (macro and top), STA tt
  slack 3.93/0.10 ns. Top DRC 17 + die-level (line-end spacings at std-cell pins, one switch next to its
  filler, one V2_EN, one recommended rule). The earlier "top LVS match" (028c509) took the supplies from
  the rails and hid analog cells on VDD.
- Post-layout netlist: `pex/hier_pex_ics55.sh` (split kpex 0.11 2.5D, 0 mismatches), 3334 MOS.
  RCX test (`pex/rcx_ics55.tcl`): corner scaling within 1-2 % of kpex, typ 20 % lower.
- Simulation (`TECH=ics55f python3 src/adc_char.py ...`, ngspice BSIM4, `tt_mos`, 1.2 V, refs 0.3/0.9 V,
  10 MHz, trtol 1). `--corner`, `--temp`, `--mismatch SEED` (Monte Carlo with per-device instance
  parameters). trtol 7 (the sg13g2 default) is wrong on ics55: a time step jumps over a clock edge, a
  SAR flip-flop misses its update (stalled state machine or a wrong bit; ss -40 C DNL 0.5 LSB with 7,
  0.03 with 1). adc_char.py reruns jobs with missing conversions at trtol 1. The results with trtol 7
  (post-layout DNL 0.25, sine ENOB 4.6-4.8, corners) are being redone with trtol 1 (2026-12-15):
  sim/README.md section 5.
- Not done: integration into a chip, liberty corners (tt only), the remaining top DRC.

## Number of bits (`NBITS`)
- `NBITS` (settings.mk, default 5; `make ... NBITS=8` or the environment) reaches every stage: the
  `` `define NBITS`` of the RTL through Yosys (`verilog_defines` in `syn/tcl/synthesis*.tcl`), `nbits` of
  both PnR flows (`pnr/tcl/setup.tcl`, `pnr_legacy/tcl/pnr.tcl`), and the Python tools in `src/`, `sim/`,
  `pex/` (`os.environ`; `adc_char.py` uses NBITS + 2 clocks per conversion). The stamp `.nbits`
  (git-ignored) re-runs the synthesis when it changes.
- CDAC pattern (`pnr/tcl/cdac.tcl`): 2 to 5 bits the nested pattern (`saradc_nested_pattern`, generic:
  bands around the lower bits, every bit connected, no bridges) with `fix 2`; above 5 bits the circle
  of the tapeout with its bit 1/3 bridges and `fix 1`. `CDAC_PATTERN=nested|circle` overrides it.
- `pnr/` derives the die width from the macro (5 bits: 566.44, as before; never narrower, the channel
  needs it); `pnr_legacy/` keeps X/Y of settings.mk (the 5-bit die).
- Tried 2026-10-25 (logs in `sim/outputs/nb{3,5,8}/`):
  - 5 bits: the full flow reproduces the fix2 layout (same die, identical plate geometry), DRC 0, LVS match.
  - 8 bits (circle): macro 1104.04 x 315.84 (20 min), die 1241.0 x 752.76; top DRC 0 (antenna rules
    included) and LVS match. The macro alone fails the antenna rules (Ant.b, switch gates of bits 4 and 6:
    their long control nets get the drivers only at the top level).
  - 3 bits (nested): macro 260.84 x 100.8, DRC 0 / LVS match; top 566.44 x 312.12 keeps one Metal1 short
    from the detailed router at `analog/cmp.buf_n0.impl` / net `analog/cmp.OUTNp` (same placement as in
    5 bits; 64 or 120 iterations), so the top LVS fails. Open.
- After trying other sizes, `pnr/outputs` and `signoff/outputs` were restored to 5 bits (the parent
  chip reads them).

## Environment
- Always `source ~/init_openlane.sh` first (OpenLane tools in /opt/ext/OpenLane, the venv
  `~/Documents/SymbioticEDA/venv` with kpex, `PDK_ROOT=/opt/ext/OpenPDKs`, `PDK=ihp-sg13g2`).
- PDK: IHP-Open-PDK, branch dev, commit cb743f75 (2026-10-23; models built at 7c783c7c, 2026-10-21). The ngspice OSDI models and the Xyce
  plugins under the PDK were rebuilt locally from that commit (git-ignored there).
- Simulators: ngspice-47 (preferred; PSP103 via OSDI, KLU) and Xyce (about 3x slower with KLU,
  about 10x with its default iterative solver; same results). The machine has 32 cores and 60 GB.
- Flow: `make -C syn all hier`, `make -C pnr all`, `make -C signoff all` (see README.md).
  `settings.mk` holds NBITS, the die size of the flat flow (X, Y) and the source lists.

## Two PnR flows
- `pnr/` (hierarchical, the current one): `pnr/tcl/cdac.tcl` builds one CDAC half as the macro
  `SARADC_CDAC` (5 bits: 429.48 x 144.48; the array in the nested pattern, switches, column stripes,
  plus a Metal3 bus that joins the columns and a row of tie cells over the array); `pnr/tcl/top.tcl` places it twice
  (H R0 at y 20.16, L MX at 241.92, so L is a true mirror of H), with the channel (switches, comparator,
  bands), the digital part and the PDN. Die 566.44 x 410.04 (taller than the legacy 361.08).
  RTL: `rtl/hier/` (`cdac_half.v`, `saradc_analog_hier.v`, `saradc_hier.v`); netlists from
  `make -C syn hier` (`syn/outputs/hier/`). Helpers in `pnr/tcl/hier_utils.tcl`; the other procedures
  are sourced from `pnr_legacy/tcl`. `make -C pnr cdac top`: about 45 s + a few min, DRT 0 violations.
- `pnr_legacy/` (the flat flow of the tapeout): `make -C pnr_legacy all`, signoff with
  `make -C signoff PNR_DIR=../pnr_legacy OUT_DIR=outputs_legacy REP_DIR=reports_legacy`.
- Signoff: `make -C signoff TOP=SARADC_CDAC gds drc lvs` (macro), `make -C signoff all` (top, with
  the macro GDS/CDL merged in). Both DRC clean, LVS match.
- The parent chip (`asicone_sg13g2`) uses `saradc_auto/pnr/outputs/SARADC.{lef,cdl}` and
  `signoff/outputs/SARADC.gds`: these now hold the hierarchical layout (taller), not the tapeout.

## Taped-out layout (moved to `*.tapeout`)
The taped-out results (2025-10-17, OpenROAD v2.0-23297-g59ef9a9457) were moved (2026-10-24) to
`syn/outputs.tapeout`, `pnr_legacy/outputs.tapeout`, `pnr_legacy/DesignLib.tapeout`,
`signoff/outputs.tapeout`, plus `*.tapeout.log` and `reports.tapeout`. All git-ignored; never delete
them. `pnr_legacy/outputs` and `signoff/outputs_legacy` hold a re-run of the flat flow with OpenROAD
26Q4-1108-g6f3f28cc85 / Yosys 0.69+75.
- `pnr_legacy/tcl/compat.tcl` holds the fixes for newer OpenROAD (`place_inst -name` quoting, core area =
  rows bbox, diamond legalizer); `pnr.tcl` also re-creates tracks after re-init, disables the empty
  digital Metal5 strap (PDN-0185), catches `repair_design/timing` (RSZ-0074), seeds the CDAC tie cells in
  the analog rows and restores positions when `global_placement` diverges (it always does).
- Re-run vs tapeout: all special nets (cap/switch/top-plate/reference routing) and all cap, switch and
  comparator placements are identical; XOR of Activ/GatPoly/Cont is zero inside both arrays. Different:
  ring corners (0.2 um), std-cell placement in the channel/digital part, CTS, and the regular nets
  routed by the detailed router, which include the switch control nets (CRH/CRL/CRHB/CRLB, CPRE,
  CHOLD; ~45 mm inside the arrays). So for post-layout of the *fabricated* chip, extract `signoff/outputs.tapeout/SARADC.gds`
  (`pex/split.py --gds ... --def pnr_legacy/outputs.tapeout/SARADC.def`), not a new PnR.
- LVS: `make -C signoff lvs` runs `sg13g2.lvs` flat with std cells flattened in the schematic
  (`signoff/tcl/flatstd.py`) and `ignore_top_ports_mismatch` (the flattened std-cell pin labels show up
  as ~256 extra top ports in strict mode). Matches for both the re-run and the tapeout GDS.

## Simulation (schematic level, done)
- `src/adc_char.py` (`sim/char.sh`, or the Makefile targets `char_static`, `char_sine`, `char_report` in `sim/`): static
  transfer (staircase + bisection) and coherent sine records, run as many short ngspice jobs in parallel.
  It flattens `pnr_legacy/outputs/SARADC.cdl` and merges parallel MOS (24198 -> 2902 devices). ngspice needs
  `--trtol 7` (default for ngspice). `--netlist` accepts another netlist, which is how a post-layout
  netlist is fed in (`--netlist sim/outputs/pex/SARADC_hier.pex.ckt`).
- Board conditions used for the measurement comparison: `--vdd 1.2 --vrefl 0.4 --vrefh 0.8 --vcm 0.6`,
  fclk 10 MHz (7 clocks per conversion), `--frontend <GBW>` for the board front-end model.
  Results: `sim/outputs/char/ngspice_SARADC.flat_mos_tt_10MHz_vdd1.2_ref0.4-0.8_cm0.6/` (git-ignored).
- Report: `sim/report/make_sim_report.py <char dir> --ref <char dir 1.8 V>/static.json`, writes
  `<char dir>/report/report.pdf`. It also writes `sim_summary.json`, which the measurement report in
  `RISCVConsole/software/mso/report/make_report.py` consumes (copy it to
  `RISCVConsole/software/mso/results/sweep_20261022/`).
- Schematic result: ideal (weights 1.000/1.998/3.999/8.001/15.992, DNL/INL within 0.01 LSB, ENOB 4.8).
  The chip measures bit weights -8 % to +7 % off binary, INL about 0.5 LSB rms, ENOB 3.8 at low
  frequency. The post-layout simulation (below) explains most of it.

## Repository layout for simulation and extraction
- `sim/`: simulations only (`sim/README.md`): `char.sh` (characterization steps), `report/`,
  `tools/` (PDK model rebuild, Trilinos/Xyce cmake configs), and `sim/pex/` for helpers that use
  extracted netlists in simulation (`stitch.py` the stitcher, `dacpar.py` plate C per bit, `cfilter.py`
  capacitor decompositions, `capsum.py` per-net C totals, `unitcap.py` unit-cap AC C).
- `pex/`: everything that produces an extracted netlist (`pex/README.md`): `split.py` + `clip.py`
  (split kpex extraction, the method that works), `hier_pex.sh <tag>` (the whole hierarchical
  extraction of one layout variant) with `nomacro.py`, `platewires.py` (DEF geometry of the plate
  couplings), `relabel.py`, `magic/` and `kpex_full/` (the whole-layout attempts). All results in
  `pex/outputs/` (git-ignored): `arrH/`, `arrL/` (legacy arrays), `cdac/`, `top/` (the hierarchical
  layout before the routing fix), `cdac_<tag>/`, `top_<tag>/` (variants: fix1, fix2), `tapeout/`,
  `hier/` (tests), `tests/`, `magic/`, `kpex_full/`.
- `docs/dac_wiring.md`: the report on the DAC wiring causes and the corrections.

## Layout extraction: what failed (whole layout, details in pex/README.md)
- Magic 8.3.623: device counts match, capacitances about 100x too large, netgen cannot compare
  (transistors as calls to undefined `sg13_lv_nmos`/`pmos`).
- kpex 2.5D on the whole flat layout: single-threaded, never finished (4 h, 12 h, 10 h, 16 h runs).
  Its LVS only matches with the std cells flattened in the schematic.

## Split extraction (works, `pex/split.py`)
- Clips the GDS into a grid of pieces between tiles, labels every DEF wire segment (`clip.py`), runs
  the kpex IHP LVS deck with the unconditional `purge` in `rfmos_model_mapping.lvs` patched out
  (it drops device-less nets, which kpex then never extracts), then `kpex --lvsdb ... --2.5D --mode CC`.
  28 jobs: ~2.5 min per array (30 pieces), 0 um2 of wire missing. Done on the current flow (new PnR;
  the VSH/FL plate wiring is identical to the tapeout).
- VSH totals per bit (bit0..bit4; 1, 2, 4, 8, 16 units): H 99.3/218.6/399.9/864.4/1583.8 fF,
  L 100.9/219.7/399.6/874.0/1580.6 fF. Bits 1 and 3 (the ones with the extra M5/TopMetal1 "ring"
  bridges in pnr.tcl) have ~9 % more wiring C per unit. Unit device C (6 cap cells): 67.8 fF with FL
  floating, 158.5 fF with FL AC-grounded.
- First-order weight estimate (N*67.8 fF + wiring) gives -2/+4/-1/+4/-2 %, while the chip measures
  -7.8/-5.7/+6.7/-8.4/+3.5 %: wiring C alone does not explain the measurement.

## Post-layout netlist of the hierarchical layout (done)
- Macro: `split.py pex/outputs/cdac` (30 pieces, 2.3 min). VSH per bit within ~1 % of the legacy
  arrH; VOUTL/VREF/VIP/VIN get ~+100 fF from the bus.
- Top: `pex/outputs/top/SARADC_nomacro.gds` (written by `pex/nomacro.py`: the macro
  instances deleted with `prune_cell`, never `delete_cell_rec`, which also deletes the vias and cells
  shared with the top), split on xs 0 109.18 233.54 320.32 452.0 566.44 and ys at row boundaries
  (0 48.96 79.56 110.16 140.76 171.36 189.72 214.2 232.56 263.16 293.76 324.36 410.04): 60 pieces,
  2.4 min. The cuts may only cross fillers and taps (y 164.64/241.92 cut digital rows on the right).
  Couplings between top-level wires and the macro content are not extracted (only the pin stubs and
  one M1 followpin rail at y 244.8 overlap the L macro).
- `sim/pex/stitch.py sim/outputs/pex/SARADC_hier.pex.ckt --cdl pnr/outputs/SARADC.cdl --top
  pex/outputs/top/split/pieces.txt --macro SARADC_CDAC=pex/outputs/cdac/pieces.txt:pnr/outputs/SARADC_CDAC.cdl
  --check sim/outputs/pex/SARADC_hier.flat.ckt`: 24208 MOS, ~58k C; MOS W per role on all 569 named
  nets equal to the flattened schematic.
- Single-piece kpex scaling on the macro (`pex/outputs/hier/b*`): 895 um2 25 s / 1.2 GB, 3582 um2
  141 s / 4.4 GB, 10746 um2 742 s / 13 GB, 30919 um2 (half macro) 3691 s / 30 GB: time ~ area^1.5,
  so small pieces in parallel are the only practical way. kpex on the whole macro hit its 4 h
  timeout (single-threaded in the 2.5D engine despite `--threads 4`).

## Post-layout static results (board conditions, done)
Char dirs `sim/outputs/char/ngspice_SARADC_<name>.pex_mos_tt_10MHz_vdd1.2_ref0.4-0.8_cm0.6/` (static.json +
plate_par.json from `sim/pex/dacpar.py`). The staircase now extends itself until codes 0 and 31 are
reached (`adc_char.py cmd_static`), so the attenuated post-layout DAC gets all 31 transitions.
- Tapeout netlist: `pex/outputs/tapeout/{ana,dig}` (81 pieces, grids in pex/README.md; the cut at
  y 177.48, not 180.54, which cuts cells), stitched with only `--top` into
  `sim/outputs/pex/SARADC_tapeout.pex.ckt` (24198 MOS, 68519 C, check 572 nets 0 mismatches).
  Static 7.2 h with 26 workers.
- Bit weight errors (%, bit0..4), LSB, INL rms, ENOB of a quantized sine (static_enob):
  schematic 0/0/0/0/0, 25.14 mV, 0.01, 4.81; tapeout -12.5/-6.8/+3.3/-5.2/+2.3, 26.78 mV, 0.33, 4.26;
  hier -13.5/-4.7/+0.4/-2.5/+1.0, 27.88 mV, 0.17, 4.60; tapeout with only the plate C (cfilter.py
  `--keep '(VSH|FL)(\[\d+\])?$'`) -6.2/-3.7/+2.6/-3.9/+1.6, 26.88 mV, 0.25; without them -10.6/-7.3/+1.7/-2.6/+1.6, 24.88 mV,
  0.20 (each part has the pattern, not additive; the attenuation is all from the plates).
  Chip: -7.8/-5.7/+6.7/-8.4/+3.5, INL 0.51, ENOB 3.81. Tapeout vs chip: same sign on all bits, INL
  correlation 0.98, about half of the lost ENOB. Main cause: plate wiring C to VOUTH/VOUTL that differs
  per bit (bit 1/3 bridges, MSB VSH 11.3 fF/unit to its own top plate, LSB FL 7-10 fF/unit to the
  other one) and between halves in the tapeout (hier L is an exact mirror, tapeout L is not).
- Reports: `make_sim_report.py <schematic dir> --ref <1.8 V dir>/static.json --pex tapeout=<dir>
  --pex hier=<dir> --pex plates=<dir> --pex noplates=<dir>` (sim/report/pex.tex), then copy
  sim_summary.json to RISCVConsole/software/mso/results/sweep_20261022/ and `make -C
  RISCVConsole/software/mso/report` (comparison.tex, Section "Post-layout simulation").

## DAC wiring corrections (branch `dac-routing-fix`, `docs/dac_wiring.md`)
The bad linearity of the chip is the DAC wiring. `docs/dac_wiring.md` traces each coupling of the
taped-out layout to the code; `pex/platewires.py <def> [--style legacy|macro]` measures them from the
DEF in seconds. Causes (per unit): switch-row Metal3 rails with FL at minimum spacing next to the
opposite top plate (7.2 fF) and the MSB VSH next to its own VOUT (11.3 fF); the per-tile Metal4 VSH/FL
stripes next to the VOUTH column stripe (3 fF); halves not mirrored in the flat flow (L FL to VOUTH
~10 fF); the bit 1/3 bridges (+9 fF on each plate, VSH-FL +3.5 fF).
- Step 1 (fix1): `create_sw_cap_conn ... $fix $tops` (`pnr_legacy/tcl/saradc_conn.tcl`; fix 0 = tapeout,
  what the legacy flow uses). Switch-row Metal3 rails by role [VOUTH-port VI VSH VI VOUTL-port] (MSB:
  [VI VIP VSH VIN VI], VI = VOUT), no FL rail in the switch row (FL Metal2 rails stop at the caps),
  VSH/FL Metal4 tile stripes in the last two column slots. FL to VOUTH/VOUTL 3.0/7.2 -> 0.6/0.4 fF, MSB
  VSH to its VOUT 11.3 -> 5.2 (= the other bits per side), VSH to VREF/VIN 12 -> 21 (the shields, static).
- Step 2 (fix2, the 5-bit default): the nested pattern (no bridges) + `fix 2` (Metal4 VSH/FL stripes only
  where the unit above/below is the same bit). Per unit (H): VSH total 97.7-101.0 fF for all bits
  (baseline 97.9-109.0), FL 46.0-48.0 (64-76), FL to VOUTH/VOUTL <= 0.5, VSH-FL 19.1-20.7 (24-28).
  DRC 0, LVS match, `pex/hier_pex.sh fix2` 0 mismatches (`sim/outputs/pex/SARADC_fix2.*`).
- Left between bits: bits 3/4 +2 fF from their Metal4 joins, the MSB VSH shielded by VIP/VIN (24 fF)
  instead of VREF (19-20 fF), the MSB VSH coupled to its own VOUT only (the circuit).
- Knobs: `ROUTE_FIX=0|1|2`, `CDAC_PATTERN=nested|circle` (environment of `make -C pnr cdac`).

## Next tasks
1. Post-layout static of the fix2 layout: `python3 src/adc_char.py static --k 4 --workers 26 --netlist
   sim/outputs/pex/SARADC_fix2.pex.ckt --vdd 1.2 --vrefh 0.8 --vrefl 0.4 --vcm 0.6` (~7 h), compare
   the weights with the hier/tapeout ones. `make_sim_report.py --pex` only knows the tags tapeout,
   hier, plates, noplates (PEX_LABEL/PEX_TAG/PEX_FIG): add fix2 there first (a LaTeX tag without
   digits; unknown tags are listed under the tapeout decomposition).
2. 3 bits: the router short at `analog/cmp.buf_n0.impl` (top LVS fails).
3. 8 bits: the antenna violations of the macro alone (clean at the top), if a standalone-clean macro
   is wanted (`repair_antennas` in `pnr/tcl/cdac.tcl`, diodes in the tie row).
4. Localize the rest of bit 0 (-10.6 % in the tapeout even without the plate C): decompose with
   `cfilter.py` (control nets CRH/CRL/CRI only; VOUTH/VOUTL only).
5. Still open: the remaining difference to the chip (bit 0 less reduced, bit 2 larger, bit 3 smaller):
   unit-cap mismatch, wiring resistance (not extracted), undecoupled board references.

## Conventions
- Commit only when the user asks; end commit messages with
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
