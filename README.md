# SAR ADC Generator 

This is an ADC generator. Will create an ADC of N bits using open-source tools.
The generator works by assembling several existing standard cells. The chip was made in IHP
sg13g2; the same flow runs in sky130, gf180mcu and ICsprout 55 (ics55) with float standard cells
from stdcell-gen (see "Technologies"). The repository contains scripts for the assembly of the ADC
using Yosys and OpenROAD mainly.

This ADC is not designed for industrial purposes.

# How to run

Run the following in order to generate the GDS:

```bash
make -C syn all
make -C pnr all
make -C signoff all
```

Once the GDS is ran, you can perform several tests from the `sim` folder.

## Number of bits

The ADC has 5 bits by default (`NBITS` in `settings.mk`); 2 to 8 bits are supported. Give the number
to every stage, e.g. for 8 bits:

```bash
make -C syn all hier NBITS=8
make -C pnr all NBITS=8
make -C signoff all NBITS=8
```

or `export NBITS=8` once (the simulation tools in `src/` and `sim/` read it from the environment as
well). `NBITS` sets the `` `define NBITS`` of the RTL (through Yosys) and `nbits` of the PnR, and a
change of it re-runs the synthesis. Up to 5 bits the CDAC macro of `pnr/` uses the bridgeless
nested pattern (`saradc_nested_pattern`, `docs/dac_wiring.md`); above 5 bits it uses the circle
pattern of the tapeout, with its bridges. The die of `pnr/` follows the size of the macro; the flat
flow (`pnr_legacy/`) keeps the die of `settings.mk` (`X`, `Y`), which is that of 5 bits.
Status: 5 and 8 bits pass DRC and LVS; at 3 bits the detailed router leaves one short at the
comparator (see `CLAUDE.md`).

## Technologies

`TECH` (settings.mk, default `sg13g2f`) selects the cell library `cells/$TECH` (`cells/README.md`);
every stage takes it (`make -C syn all hier TECH=ics55f`, ...). sg13g2f writes `outputs/` and
`reports/`, the others `outputs_<TECH>/` and `reports_<TECH>/`. The flat tapeout flow
(`pnr_legacy/`) is sg13g2f only.

| TECH | Cells (DRC/LVS) | PnR | Macro DRC / LVS | Top LVS | Post-layout netlist | Simulation |
|---|---|---|---|---|---|---|
| `sg13g2f` | taped out | done | clean / match | match | yes (`pex/`) | schematic, post-layout, measured chip |
| `sky130f` | clean / match | router clean | not clean | no | no | no |
| `gf180mcuf` | clean / match | router clean | not clean | no | no | no |
| `ics55f` | clean / match | router clean | clean / match | match | yes | schematic and post-layout, corners |

ics55f, the whole flow (ICsprout 55 PDK in `~/Documents/SymbioticEDA/ics55/icsprout55-pdk`,
`ICS55_PDK_DIR`):

```bash
T=TECH=ics55f
make -C cells $T && make -C cells $T check            # ADC cells (from stdcell-gen) + DRC/LVS
make -C syn all hier $T
make -C pnr cdac top $T                                # macro SARADC_CDAC + top SARADC
make -C signoff gds TOP=SARADC_CDAC $T && make -C signoff gds $T   # signoff/outputs_ics55f/*.gds
bash signoff/tcl/drc_tech.sh ics55f signoff/outputs_ics55f/SARADC_CDAC.gds SARADC_CDAC signoff/reports_ics55f/drc
bash signoff/tcl/lvs_ics55.sh pnr/outputs_ics55f signoff/outputs_ics55f signoff/reports_ics55f SARADC_CDAC
bash signoff/tcl/lvs_ics55.sh pnr/outputs_ics55f signoff/outputs_ics55f signoff/reports_ics55f SARADC
bash signoff/tcl/antenna_ics55.sh signoff/outputs_ics55f/SARADC.gds SARADC signoff/reports_ics55f/ant
ICS55=$ICS55_PDK_DIR TECH=ics55f CORNERS="typ rcworst" openroad -exit signoff/tcl/sta_ics55.tcl
bash pex/hier_pex_ics55.sh                             # sim/outputs_ics55f/pex/SARADC.pex.ckt
TECH=ics55f python3 src/adc_char.py static --workers 4 [--netlist sim/outputs_ics55f/pex/SARADC.pex.ckt]
```

`signoff/README.md`, `pex/README.md` and `sim/README.md` describe each step and its results.

# Acknoledge

- SARADC paper: [Read it here.](https://ieeexplore.ieee.org/document/11002493)
- Symbiotic EDA used the design of this ADC to evaluate the OpenSource tools.
- The University of Tokyo, which uses the ADC for research purposes.
- IHP for the tapeout.
