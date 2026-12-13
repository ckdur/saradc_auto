##############################################################################
## PnR settings of sky130f (sky130A). Sourced by setup.tcl; what is not set here
## is derived from the tech LEF (pnr/tcl/tech/README.md).
##############################################################################
# The cell pins and the rails of the float cells are on li1 (the rails also on
# met1), so li1 is metal1, like Metal1 of sg13g2; the directions alternate as there
# (li1 vertical, met1 horizontal, ...) and met5 takes the role of TopMetal1.
set tech_metals {li1 met1 met2 met3 met4 met5}
set tech_pwr_h met5
set tech_pwr_v met4
# The signals are not routed on li1 (12.8 ohm/sq); the router reaches the li1 pins through mcon
set tech_route_bottom met1
# The latch-up rule of sky130A (magic tech file): 15 um at most from a tap. tapcell puts the
# taps in a checkerboard, so a point between two taps of its row is next to one of the rows
# above and below: at 18 the taps of a row are about 34 um apart and no point is more than
# about 11 um from a tap. With less (OpenLane uses 13), NR3D4 (27.72 um) and BUFFD16 fit
# nowhere between the taps (1.44 um wide).
set tech_tap_distance 18
