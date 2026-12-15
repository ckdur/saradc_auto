# Simulation of the SARADC

Transistor-level characterization of the SARADC (schematic level, October 2026), its PDF report,
and the helpers for post-layout netlists. Producing the extracted netlists is in `pex/`
(`pex/README.md`). The results were compared with the chip measurement in
`RISCVConsole/software/mso` (branch `adc-sim-comparison`, see its `README.md`).

All commands run from the root of `saradc_auto` after `source ~/init_openlane.sh`. The tools take
the number of bits from the environment variable `NBITS` (default 5, as `settings.mk`); the results
below are for the 5-bit chip. Everything
below `sim/outputs/` is git-ignored: the scripts here regenerate it.

| Path | What it does | Output (git-ignored) |
|---|---|---|
| `char.sh` | static and sine characterization with ngspice, Xyce cross-check, report | `sim/outputs/char/`, `sim/outputs/SARADC.flat.ckt` |
| `report/` | `make_sim_report.py`: the PDF report and `sim_summary.json` | `<char dir>/report/` |
| `pex/` | helpers for simulations with extracted netlists: `stitch.py` (joins the pieces of split extractions into one flat netlist and checks it against the schematic), `dacpar.py` (wiring C of the DAC plates per bit and unit), `cfilter.py` (keeps or drops capacitors by net, for decompositions), `capsum.py` (per-net capacitance totals, merges the `name$N` pieces), `unitcap.py` (device capacitance of one CDAC unit, ngspice AC) | `sim/outputs/pex/`, `sim/pex/unitcap/` |
| `tools/build_models.sh` | rebuilds the PSP103/r3_cmc models of the PDK (OSDI for ngspice, plugins for Xyce) | `$PDK_ROOT/$PDK/libs.tech/{ngspice/osdi,xyce/plugins}` |
| `tools/*-reconfigure.sh` | cmake configurations of Trilinos 14 and Xyce as built for these runs | |

## 1. Inputs

The schematic-level results of October 2026 were made from the taped-out netlists (2025-10-17):
`SARADC.cdl` (schematic netlist) and `SARADC.spice` (LVS schematic) of the flat PnR. The flat PnR
is now `pnr_legacy/`; `pnr_legacy/outputs/` and `signoff/outputs_legacy/` hold its re-run with the
current tools (new Yosys, so the SAR logic netlist can differ), and the taped-out copies are in
`pnr_legacy/outputs.tapeout/` and `signoff/outputs.tapeout/` (git-ignored, never delete them).
`src/adc_char.py` flattens `pnr_legacy/outputs/SARADC.cdl`, so to repeat the October results
exactly, run it with the taped-out CDL in that place.

`sim/outputs/SARADC.xyce.ckt` and the per-cell `.ckt` files come from the existing `sim/Makefile`
(Xyce netlists of the cells); `pex/magic/magic_pex.sh` only uses it for the port order.

## 2. Tools

Versions used (installed in `/opt/ext/OpenLane`, venv `~/Documents/SymbioticEDA/venv`):

| Tool | Version | Notes |
|---|---|---|
| IHP-Open-PDK | branch `dev`, `7c783c7c` (2026-10-21) | `/opt/ext/OpenPDKs/IHP-Open-PDK`; later commits up to `cb743f75` do not touch the models |
| ngspice | 47 | built from the `ngspice-47` tag, see below |
| OpenVAF | `openvaf-r` | used by the PDK's `openvaf-compile-va.sh` |
| Xyce | 7.10.0-59-gcac8ebf9, MPI, plugin support | on Trilinos 14.0.0 (`sim/tools/`) |
| magic | 8.3.623 | |
| netgen | 1.5.287 | |
| KLayout | 0.30.10 | |
| KLayout-PEX (kpex) | 0.3.12 | `pip install klayout-pex` in the venv |

ngspice-47 (KLU and OSDI are on by default):

```bash
cd ~/Documents/SymbioticEDA/ngspice-ngspice && git checkout ngspice-47 && ./autogen.sh
mkdir -p release-47 && cd release-47
../configure --prefix=/opt/ext/OpenLane --with-x --enable-cider --disable-debug CFLAGS="-O2 -march=native"
make -j24 && make install
```

Xyce (only for the cross-check): Trilinos 14 with `sim/tools/trilinos-14-reconfigure.sh` (GCC 15 needs the
`-include cstdint -Wno-template-body` flags in it), then Xyce with `sim/tools/xyce-reconfigure.sh`, both
from a `build-mpi5/` directory inside the source tree, `make -j && make install`.

Then rebuild the device models of the PDK checkout (the shipped binaries are outdated):

```bash
sim/tools/build_models.sh
```

## 3. Characterization and report

```bash
sim/char.sh                 # all steps: ref static sine sinefe xyce report
sim/char.sh static report   # or only some steps
```

| Step | Conditions | Result directory under `sim/outputs/char/` |
|---|---|---|
| `ref` | design testbench, VDD 1.8 V, static only | `ngspice_SARADC.flat_mos_tt_10MHz/` |
| `static` | board: VDD 1.2 V, VREF 0.4/0.8 V, VCM 0.6 V | `ngspice_SARADC.flat_mos_tt_10MHz_vdd1.2_ref0.4-0.8_cm0.6/` |
| `sine` | board, ideal differential input, 27 LSB pk-pk, 256 samples, 17 kHz ... 650 kHz | same directory, `sine_*.json` |
| `sinefe` | board, inputs through the linear front-end model (GBW 1.4 MHz) | same directory, `sinefe_*.json` |
| `xyce` | 3 conversions of the same flat netlist in ngspice and Xyce | `ngspice_SARADC.flat_*`, `xyce_SARADC.flat_*` (`bench_k3*`) |

What `src/adc_char.py` does: flattens `pnr_legacy/outputs/SARADC.cdl` with the cell netlists into
`sim/outputs/SARADC.flat.ckt`, merges parallel MOS (24198 -> 2902), and runs many short ngspice jobs
in parallel (PSP103 via OSDI, KLU, gear, reltol 1e-4, trtol 7). Each result directory gets a
`pdk.json` with the git state of the PDK at simulation time. On 32 cores the static runs take
hours and each sine frequency many CPU-hours; lower `--workers` in `char.sh` on smaller machines.

The `report` step builds `<board dir>/report/report.pdf` and `sim_summary.json`. For the measurement
report, copy that JSON to `RISCVConsole/software/mso/results/sweep_20261022/` and rebuild there
(`make -C software/mso/report`).

## 4. Post-layout static transfer

The extracted pieces come from `pex/split.py` (`pex/README.md`). Stitch, simulate, report:

```bash
O=sim/outputs/pex; B="--vdd 1.2 --vrefh 0.8 --vrefl 0.4 --vcm 0.6"
# Taped-out layout (flat): only top-level pieces
python3 sim/pex/stitch.py $O/SARADC_tapeout.pex.ckt --cdl pnr_legacy/outputs.tapeout/SARADC.cdl \
  --top pex/outputs/tapeout/ana/pieces.txt pex/outputs/tapeout/dig/pieces.txt --check $O/SARADC_tapeout.flat.ckt
# Hierarchical layout: the top without the macros, plus the macro pieces for each instance
python3 sim/pex/stitch.py $O/SARADC_hier.pex.ckt --cdl pnr/outputs/SARADC.cdl --top pex/outputs/top/split/pieces.txt \
  --macro SARADC_CDAC=pex/outputs/cdac/pieces.txt:pnr/outputs/SARADC_CDAC.cdl --check $O/SARADC_hier.flat.ckt
# Decomposition: only / without the capacitors on the DAC plates
python3 sim/pex/cfilter.py $O/SARADC_tapeout.pex.ckt $O/SARADC_tapeout_plates.pex.ckt --keep '(VSH|FL)(\[\d+\])?$'
python3 sim/pex/cfilter.py $O/SARADC_tapeout.pex.ckt $O/SARADC_tapeout_noplates.pex.ckt --drop '(VSH|FL)(\[\d+\])?$'
python3 src/adc_char.py static --k 4 --workers 26 --netlist $O/SARADC_tapeout.pex.ckt $B   # ~7 h
python3 sim/pex/dacpar.py $O/SARADC_tapeout.pex.ckt --style legacy --json <char dir>/plate_par.json
C=sim/outputs/char/ngspice_SARADC; S=_mos_tt_10MHz_vdd1.2_ref0.4-0.8_cm0.6
python3 sim/report/make_sim_report.py $C.flat$S --ref $C.flat_mos_tt_10MHz/static.json \
  --pex tapeout=${C}_tapeout.pex$S --pex hier=${C}_hier.pex$S --pex plates=${C}_tapeout_plates.pex$S \
  --pex noplates=${C}_tapeout_noplates.pex$S
```

For a layout of `pnr/` (e.g. after a routing change), `pex/hier_pex.sh <tag>` does the macro and
top extraction, the stitch with its check and `dacpar.py` in one go (`sim/outputs/pex/SARADC_<tag>.*`).
`make_sim_report.py --pex` knows the tags tapeout, hier, plates and noplates; a new variant needs
an entry in `PEX_LABEL`/`PEX_TAG`/`PEX_FIG`.

The flat schematic for `--check` is the netlist `adc_char.py` flattens (before merging). One
post-layout conversion takes minutes, so only the static transfer is simulated.

## 5. ics55f (and the other technologies)

`TECH=ics55f python3 src/adc_char.py ...` (or `export TECH=ics55f`) simulates the ics55f layout:
results in `sim/outputs_ics55f/` (`SIMOUT`). Without `--netlist` it flattens the CDLs of the
hierarchical PnR (`pnr/outputs_ics55f/SARADC_CDAC.cdl`, `SARADC.cdl`, the cell netlists of
`cells/ics55f`) into `sim/outputs_ics55f/SARADC.flat.ckt` (24298 -> ~2800 MOS after merging).

- Models: `.lib <icsprout55-pdk>/ngspice/ICsprout_55LLULP1225_V1p1_hsp.lib <corner>` (BSIM4, built into
  ngspice; `ICS55_PDK_DIR`, default `~/Documents/SymbioticEDA/ics55/icsprout55-pdk`). Corners
  `tt_mos` (default), `ss_mos`, `ff_mos`, `fnsp_mos`, `snfp_mos`. Defaults: VDD 1.2 V, VREF 0.25/0.75
  VDD (0.3/0.9 V), VCM VDD/2, 10 MHz (7 clocks per conversion), 25 C.
- `--temp T` adds `_T<T>` to the result directory (when not 25).
- `--mismatch SEED`: one Monte Carlo sample of local mismatch. ngspice draws the `agauss` of the
  model's global `sigma_mis_*` once for all devices, so the run uses a copy of the model wrapper
  (`<result dir>/models_mismatch/`) where they are instance parameters `smis_a..h` of every MOS, and
  writes them with random values (seeded) on each instance; a merged instance of m parallel devices
  gets them divided by sqrt(m). Result directory `..._mm<SEED>`.
- trtol 1 by default on ics55 (7 elsewhere with ngspice): with 7 a time step can jump over a whole
  clock edge and a flip-flop of the SAR logic misses its update. The state machine then stops (fewer
  conversions in the job: adc_char.py reruns those jobs with trtol 1) or a bit comes out wrong (not
  detectable: ss -40 C gave DNL 0.5 LSB with trtol 7, 0.034 with 1). trtol 1 costs ~1.6x the time.
- Nothing goes to /tmp: ngspice copies its deck into `tmpfile()`, which glibc always puts in /tmp
  (TMPDIR is ignored; with /tmp full every job failed with "incomplete or empty netlist").
  `adc_char.py` builds `sim/tools/tmpfile_shim.c` with cc into the result directory and preloads it
  for ngspice with `TMPDIR=<result dir>/tmp` (every technology; not done for Xyce, not checked there).
- Time with trtol 7: ~29 s per conversion on the schematic, ~63 s on the post-layout netlist (one thread).
- `--sim xyce` works on ics55 too: Xyce reads the HSPICE model library of the PDK as is (`-hspice-ext
  all`; the model card asks for BSIM4 4.5, Xyce uses its oldest BSIM4: Id within 0.6 % of ngspice),
  same netlist, cells, corners and `--mismatch` (same Id shift as ngspice), trtol 1. Result
  directories `xyce_...`. tt static of the schematic: identical to ngspice with trtol 1 (LSB 37.64 mV,
  DNL max 0.012, INL max 0.015 vs 0.018, bit weights within 0.1 %), 1 h 38 min with 4 workers.
- Results with trtol 1: being simulated (2026-12-15; corners and Monte Carlo with Xyce).

Waveforms of a post-layout run (9 conversions, the nodes of the comparator, the plates and the
control signals) are in `sim/outputs_ics55f/waves/` (made with a copy of the `bench` job that saves
more nodes, 0.2 ns step).
