##############################################################################
## PnR settings of gf180mcuf (gf180mcuD, 5 metals). Sourced by setup.tcl; what is
## not set here is derived from the tech LEF (pnr/tcl/tech/README.md).
##############################################################################
# Only five metals: Metal5 is both metal5 and metal6 (the supplies). The 2-5 bit
# CDAC (nested pattern) does not use metal6; the circle pattern (bridges on metal5
# and metal6) cannot be made. The ring is on Metal5 (horizontal) and Metal4 (vertical).
set tech_metals {Metal1 Metal2 Metal3 Metal4 Metal5 Metal5}
set tech_pwr_h Metal5
set tech_pwr_v Metal4
# DF.13_LV/DF.14_LV: 20 um at most from a tap
set tech_tap_distance 20
