##############################################################################
## PnR settings of sg13g2f (IHP sg13g2), the taped-out chip. Sourced by setup.tcl.
## These are the values the layout was made with; setup.tcl derives them from
## the tech LEF for the technologies that do not set them (pnr/tcl/tech/README.md).
##############################################################################
# Layers, bottom to top: metal1 (the layer of the cell pins and rails) .. metal6
# (the top thick metal of the supplies), metal7 if any
set tech_metals {Metal1 Metal2 Metal3 Metal4 Metal5 TopMetal1 TopMetal2}
# Supply ring and the supply stripe across the channel: horizontal and vertical layer
set tech_pwr_h TopMetal1
set tech_pwr_v Metal5
set tech_ring_w {3.2 3.0}
set tech_ring_s {1.64 1.64}
# Width of the Metal1 followpins
set tech_rail_w 0.3
# Distance of the tap columns (tapcell)
set tech_tap_distance 40
# Grid of the macros: common multiple of the track pitches (0.42 and 0.48)
set macro_grid 3.36
# Margin around the CDAC array (cell rails go 0.15 um over the cell edges)
set tech_cdac_mgn [expr $macro_grid - 1.8]
# The flat flow adds 0.02 to the Metal2 pitch of the switch/capacitor wiring
set tech_metal2_px_extra 0.02

# Copied from flow/platforms/ihp-sg13g2/make_tracks.tcl inside OpenROAD-flow-scripts
# NOTE: Newer OpenROAD removes the tracks on every initialize_floorplan, so
# this has to be called again after re-initializing the floorplan
proc saradc_make_tracks {} {
  make_tracks Metal1 -x_offset 0.0  -x_pitch 0.48 -y_offset 0.0 -y_pitch  0.48
  make_tracks Metal2 -x_offset 0.0  -x_pitch 0.42 -y_offset 0.0 -y_pitch  0.42
  make_tracks Metal3 -x_offset 0.0  -x_pitch 0.48 -y_offset 0.0 -y_pitch  0.48
  make_tracks Metal4 -x_offset 0.0  -x_pitch 0.42 -y_offset 0.0 -y_pitch  0.42
  make_tracks Metal5 -x_offset 0.0  -x_pitch 3.48 -y_offset 0.0 -y_pitch  0.48
  make_tracks TopMetal1 -x_offset 1.46 -x_pitch 2.28 -y_offset 1.46 -y_pitch 2.28
  make_tracks TopMetal2 -x_offset 2.0  -x_pitch 4.0  -y_offset 2.0 -y_pitch 4.0
}

# Parasitics for the CTS and the repair (correlateRC.py of ORFS; cap units pf/um)
proc saradc_set_rc {} {
  set_layer_rc -layer Metal1    -capacitance 3.49E-05 -resistance 0.135e-03
  set_layer_rc -layer Metal2    -capacitance 1.81E-05 -resistance 0.103e-03
  set_layer_rc -layer Metal3    -capacitance 2.14962E-04 -resistance 0.103e-03
  set_layer_rc -layer Metal4    -capacitance 1.48128E-04 -resistance 0.103e-03
  set_layer_rc -layer Metal5    -capacitance 1.54087E-04 -resistance 0.103e-03
  set_layer_rc -layer TopMetal1 -capacitance 1.54087E-04 -resistance 0.021e-03
  set_layer_rc -layer TopMetal2 -capacitance 1.54087E-04 -resistance 0.0145e-03
  set_layer_rc -via Via1    -resistance 2.0E-3
  set_layer_rc -via Via2    -resistance 2.0E-3
  set_layer_rc -via Via3    -resistance 2.0E-3
  set_layer_rc -via Via4    -resistance 2.0E-3
  set_layer_rc -via TopVia1 -resistance 0.4E-3
  set_layer_rc -via TopVia2 -resistance 0.22E-3
  set_wire_rc -signal -layer Metal2
  set_wire_rc -clock  -layer Metal5
}
