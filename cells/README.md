# Cell libraries

One directory per technology, selected by `TECH` (settings.mk, `make ... TECH=sky130f`); the flow
gets it as `CELLS_DIR` (cells/settings.tcl lists the files). Every technology has the same files:

| File | What |
|---|---|
| `<TECH>.gds`, `.lef`, `.cdl`, `.ckt`, `.port.csv` | the float standard cells (no bulk taps inside the cells), named `<TECH>_<CELL>`; the LEF starts with the site `obssite` |
| `<TECH>.tech.lef` | the tech LEF of the PDK |
| `<TECH>.lib`, `<TECH>.v` | liberty (tt, nominal voltage) and verilog models of the logic cells |
| `<TECH>_blackboxes.v` | blackboxes of the ADC cells and of the standard cells the RTL instantiates |
| `SARADC_CELL_INVX0_ASSW.*` | the switch: an INVD0 with its bodies on the pins `vnw`/`vpw` |
| `SARADC_CELL_INVX16_ASCAP.*` | the unit capacitor: an INVD12, the gates (`i`) are the top plate (VSH), drains, sources and rails the bottom plate (FL); bodies on `vnw`/`vpw` |
| `SARADC_FILLTIE2.*` | the body tie of the arrays: `vss`/`vdd` are substrate/N-well taps |
| `SARADC_FILL1.*`, `SARADC_FILL1_NOPOWER.*` | one-site fillers, with and without rails |

| TECH | PDK | Devices | Site (um) | Switch / unit cap (um) | DRC / LVS of the ADC cells |
|---|---|---|---|---|---|
| `sg13g2f` | IHP sg13g2 | `sg13_lv_nmos/pmos`, L 0.13 | 0.34 x 6.12 | 1.70 / 12.24 x 6.12 | taped out |
| `sky130f` | sky130A | `sky130_fd_pr__nfet/pfet_01v8`, L 0.15 | 0.36 x 6.12 | 1.80 / 13.68 x 6.12 | clean / match |
| `gf180mcuf` | gf180mcuD | `nfet_03v3/pfet_03v3` (3.3 V), L 0.28 | 0.56 x 7.84 | 2.24 / 15.68 x 7.84 | clean / match |
| `ics55f` | ICsprout 55 | `nm1p2/pm1p2_svt_lp` (1.2 V SVT), L 0.06 | 0.2 x 2.4 | 0.80 / 4.00 x 2.4 | clean (translated deck) / match (translated deck, tapless) |

`sg13g2f` holds the cells of the taped-out chip: they are kept as they are, with their own
Makefile (`cells/sg13g2f/Makefile`, LVS with `lvs/sg13g2_custom.lvs`).

## Building a technology

The standard cells come from stdcell-gen (`STDCELL_GEN`, ~/Documents/IIZUKA_LAB/stdcell-gen),
`docs/float.md` there:

```
make -C $STDCELL_GEN -f Makefile.sky130f -j12 layouts   # the float cells, DRC/LVS: test/verify_float.sh
make -C $STDCELL_GEN -f Makefile.sky130f -j8 PYTHON3=$STDCELL_GEN/.venv/bin/python char_lib  # liberty
make -C cells TECH=sky130f                              # cells/sky130f
make -C cells TECH=sky130f check                        # DRC/LVS of the ADC cells, cells/sky130f/reports
```

`make -C cells TECH=<t> regen` does all of the above from the sources (stdcell-gen layouts and
liberty with at most `JOBS=4` processes, then the ADC cells) and writes `cells/<t>/SOURCES`: the
commit of stdcell-gen (marked `(modified)` if its tree has changes), of icsprout55-pdk for ics55f,
and a hash of `tech/<t>.json`. The files of `cells/<t>` in the repository are that result. Plain
`make -C cells TECH=<t>` (the default goal `all`) only rebuilds the ADC cells from what is there. The
checks (`check`) use stdcell-gen's `test/float/check_cell.sh`, which needs its `vdd`/`vss` tapless
names and the waiver of FRAME_R_1/SR_CORNER_1 (die-level rules): commit them there.

The ADC cells are not stdcell-gen cells, they are derived here, with these options of
`tech/<TECH>.json` (all optional, only ics55f uses them):
- `stretch`: `{"<ADC cell>": [x, dx]}`, widens the cell by `dx` um at `x` (everything right of the cut
  moves, the shapes crossing it are extended). ics55f: the switch is 0.8 um wide, not 0.6, so that a
  via of the router (MET1 pad 0.10 um) fits between its `zn` and `i` pins (MET1 spacing 0.09 um, tracks
  on a 0.2 um pitch).
- `obs_supply_pins`: the shapes of the supply pins of the ADC cells also go in the LEF as OBS, because
  the router does not treat `USE POWER` pins of the switch (`zn`, tied to a plate) as obstacles.
- `max_via_pad`: `tools/narrow_vias.py` drops the VIA1 variants of the tech LEF with a MET1 pad wider
  than this in x.
The PnR side is `tech_via_swap_enc` in `pnr/tcl/tech/ics55f.tcl` (pad of the stacked vias of the
CDAC wiring as wide as the pin).

- `tools/build_cells.py` (KLayout): copies the cells, renames them, derives the ADC cells, and writes
  the netlists, the blackboxes and the LEFs. The LEF is written from the layout, not with magic
  (whose sky130 boundary scale and pin purposes did not work for these cells): SIZE from the
  boundary, the pins from the nets of the pin texts on the layers the tech LEF has, OBS from the
  other nets, ANTENNAGATEAREA/ANTENNADIFFAREA from the gate and diffusion of each pin net.
- `tech/<TECH>.json`: GDS layers, text layers and tech LEF names of the conductors, the device
  models, the layers kept in `SARADC_FILL1_NOPOWER`, and the tech LEF of the PDK.
- `tools/merge_lib.py`: merges the per-cell liberty files of lctime (`char_lib` in stdcell-gen,
  `docs/float.md` there) into `<TECH>.lib`, with the cells renamed, the table templates of all
  files, the areas from the LEF (lctime's template has a placeholder), and the constant
  `clear`/`preset` that lctime writes for DFQD1 dropped. It also writes `<TECH>.v` from the liberty
  functions and `ff` groups (for `sim/`, the gate-level simulation). Corners: tt only, at 1.8 V
  (sky130f), 3.3 V (gf180mcuf), 1.2 V (ics55f).
- `tools/check_cells.sh`: the per-cell checks of stdcell-gen (`test/float/check_cell.sh`). The
  switch and the capacitor are compared with `vnw`/`vpw` on `vdd`/`vss`, which is how the deck ties
  the floating wells. gf180mcuD runs in the asic-all docker image.
- On a single cell some rules cannot pass by construction and are waived: the distance to a tap
  (gf180 DF.13/DF.14, ics55 LU_S_*), floating N-well (ics55 NW1_R_1), density. An isolated
  `SARADC_FILL1` of ics55f has its rail stubs below the M1 minimum area (MET1_A_1) until they abut.

The libraries load in OpenSTA and yosys; the SAR logic (`rtl/sar_logic_wreset.v`) maps onto each
of them, and its gate-level simulation with `<TECH>.v` gives the same testbench waveforms as the
RTL (after the reset). The RTL wrappers (`SARADC_CELL_*`) map to these cells in
`rtl/cell_def/<TECH>.v`, and the synthesis (`make -C syn all hier TECH=<t>`) gives the same analog
netlists as sg13g2f, in `syn/outputs_<TECH>` (each technology has its own `outputs_<TECH>` and
`reports_<TECH>` in syn, pnr and signoff; sg13g2f keeps `outputs`). The PnR settings are in `pnr/tcl/tech/` (README there);
the PnR runs for every technology. ics55f is through signoff (macro DRC clean, LVS match, post-layout
netlist and simulation: `README.md` "Technologies"); sky130f and gf180mcuf are not DRC clean yet
(CLAUDE.md).

Supply pin names: the standard cells of stdcell-gen have `VDD`/`VSS` in ics55f (upper case), the
ADC cells `vdd`/`vss`/`vnw`/`vpw` (lower case, the GDS labels). `build_cells.py` writes the ports and
nodes of the ADC-cell CDL/CKT in the case of their LEF pins (`with_port_names`), since OpenROAD's
`write_cdl` matches the pins by name, and the PnR connects both cases (`{^(vdd|VDD)$}`);
`rtl/cell_def/ics55f.v` instantiates the standard cells with `.VDD/.VSS`.
