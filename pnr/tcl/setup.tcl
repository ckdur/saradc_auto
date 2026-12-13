##############################################################################
## Common setup of the hierarchical PnR (cdac.tcl, top.tcl)
## Libraries, netlists, tracks, the ADC configuration, and the placement and
## routing procedures of the flat flow (pnr_legacy/tcl).
##############################################################################
set TOP $env(TOP)
set PNR_DIR $env(PNR_DIR)
# outputs/, reports/ for sg13g2f; outputs_<TECH>, reports_<TECH> for the others (TECH_SFX, settings.mk)
set TECH_SFX [expr {[info exists env(TECH_SFX)] ? $env(TECH_SFX) : ""}]
set PNR_OUT $PNR_DIR/outputs$TECH_SFX
set PNR_REP $PNR_DIR/reports$TECH_SFX
set ROOT_DIR $env(ROOT_DIR)
set LEGACY_TCL $ROOT_DIR/pnr_legacy/tcl

###############################################################
## Library setup
###############################################################
source $ROOT_DIR/cells/settings.tcl

# Macros made by this flow (LEF and CDL in $PNR_OUT)
set MACROS {}
if {[info exists env(MACROS)]} {
  set MACROS $env(MACROS)
}
foreach macro $MACROS {
  lappend LEFS $PNR_OUT/$macro.lef
  lappend CDLS $PNR_OUT/$macro.cdl
}

# We assume the first LIB is the standard cell lib
set LIBMAIN [lindex $LIBS 0]
set LIBBCMAIN [lindex $LIBS_BC 0]
set LIBWCMAIN [lindex $LIBS_WC 0]

define_corners typ
read_liberty -corner typ "$LIBMAIN"
read_liberty -min -corner typ "$LIBBCMAIN"
read_liberty -max -corner typ "$LIBWCMAIN"

# We assume the first LEF is the tech lef
read_lef [lindex $LEFS 0]
foreach LEFFILE [lrange $LEFS 1 end] {
  read_lef "$LEFFILE"
}

foreach netlist $env(NETLISTS) {
  puts "Reading: $netlist"
  read_verilog $netlist
}
link_design ${TOP}

file mkdir $PNR_OUT $PNR_REP

####################################
## Cells declaration
####################################
set BUFCells [list ${TECH}_BUFFD1]
set INVCells [list ${TECH}_INVD1]
set FILLERCells [list ${TECH}_FILL1 ${TECH}_FILL2 ${TECH}_FILL4 ${TECH}_FILL8]
set TAPCells [list ${TECH}_TAPCELL]
set DCAPCells [list ]
set DIODECells [list ${TECH}_ANTENNA]

####################################
## Technology
####################################
set ::chip [[::ord::get_db] getChip]
set ::tech [[::ord::get_db] getTech]
set ::block [$::chip getBlock]
set dbu [$tech getDbUnitsPerMicron]

set siteobj [[[::ord::get_db] findLib $TECH] findSite obssite]
set row   [expr 1.0*[$siteobj getHeight] / $dbu]
set track [expr 1.0*[$siteobj getWidth] / $dbu]
set pitch [expr 32*$row]
set margin [expr 3*$row]

####################################
## Layers and rules of the technology
####################################
# pnr/tcl/tech/<TECH>.tcl names the layers (metal1 .. metal6, the roles of Metal1 ..
# TopMetal1 of sg13g2) and the rules; what it does not set is derived here from the
# tech LEF (pnr/tcl/tech/README.md)
set tech_file $PNR_DIR/tcl/tech/$TECH.tcl
if {![file exists $tech_file]} {
  error "No PnR settings for TECH=$TECH ($tech_file)"
}
source $tech_file
set i 0
foreach layer $tech_metals {
  incr i
  set layerobj [$tech findLayer $layer]
  if {$layerobj == "NULL"} {
    error "$tech_file: layer $layer is not in the tech LEF"
  }
  set metal$i $layer
  set metal${i}_px [::ord::dbu_to_microns [$layerobj getPitchX]]
  set metal${i}_py [::ord::dbu_to_microns [$layerobj getPitchY]]
  set metal${i}_w [::ord::dbu_to_microns [$layerobj getWidth]]
  set metal${i}_s [::ord::dbu_to_microns [$layerobj getSpacing]]
}
if {$i < 6} {
  error "$tech_file: tech_metals needs six layers (metal1 .. metal6)"
}
# Fewer than six different metals: metal6 is metal5 (only the circle pattern needs both)
set tech_metal6_shared [expr {$metal6 == $metal5}]
# Bottom layer of the signal routing (the router reaches lower pins through vias)
if {![info exists tech_route_bottom]} {
  set tech_route_bottom $metal1
}
set route_layers "$tech_route_bottom-$metal5"
# Supply ring: widths and spacings as in sg13g2 (3.2/3.0, 1.64), at least twice the minimum
foreach {var dflt} {tech_ring_w {3.2 3.0} tech_ring_s {1.64 1.64}} {
  if {![info exists $var]} {
    set v {}
    foreach layer [list $tech_pwr_h $tech_pwr_v] d $dflt {
      set lo [$tech findLayer $layer]
      set m [::ord::dbu_to_microns [expr {$var == "tech_ring_w" ? [$lo getWidth] : [$lo getSpacing]}]]
      lappend v [expr max($d, 2*$m)]
    }
    set $var $v
  }
}
if {![info exists tech_tap_distance]} {
  set tech_tap_distance 20
}
if {![info exists tech_metal2_px_extra]} {
  set tech_metal2_px_extra 0
}
# Tracks from the pitches and offsets of the tech LEF
if {[info procs saradc_make_tracks] == ""} {
  proc saradc_make_tracks {} {
    foreach layer [lsort -unique $::tech_metals] {
      make_tracks $layer
    }
  }
}
# Grid of the macros: the least common multiple of the track pitches of metal1 ..
# metal5, so that the tracks of a macro are the ones of the top
proc saradc_gcd {a b} {
  while {$b} {
    lassign [list $b [expr $a % $b]] a b
  }
  return $a
}
if {![info exists macro_grid]} {
  set g 1
  foreach layer [lrange $tech_metals 0 4] {
    set lo [$tech findLayer $layer]
    foreach p [list [$lo getPitchX] [$lo getPitchY]] {
      if {$p > 0} {
        set g [expr $g / [saradc_gcd $g $p] * $p]
      }
    }
  }
  set macro_grid [::ord::dbu_to_microns $g]
}
puts "\[setup\] $TECH: metal1..6 = [lrange $tech_metals 0 5], routing $route_layers, supplies $tech_pwr_h/$tech_pwr_v, macro grid $macro_grid"
# Parasitics: the RC of the tech LEF unless the technology gives them
if {[info procs saradc_set_rc] == ""} {
  proc saradc_set_rc {} {
    set_wire_rc -signal -layer $::metal2
    set_wire_rc -clock  -layer $::metal5
  }
}

# Set some globals that are necessary for the SARADC pos utilities
set saradc_fill_nopower SARADC_FILL1_NOPOWER
set saradc_fill SARADC_FILL1
set saradc_tap SARADC_FILLTIE2
# As in the flat flow
set metal2_px [expr $metal2_px + $tech_metal2_px_extra]

# Configuration of the ADC
# Capacitor WxH (3x2 in this case)
set pw 3
set ph 2
# Number of bits of the ADC (NBITS of settings.mk)
set nbits [expr {[info exists env(NBITS)] ? $env(NBITS) : 5}]
# Number of rows (in stdcells) for the distance between a CDAC and the switch
set nrow_hl_sw 5
# Number in tracks of the distance between the CAP and the SW in the CDAC unit
set ntrack_capsw 3
# sw number
set nsw_vouthl 3

# Get the abutment VDD (or VSS) size from the filler
set fill_lib [[::ord::get_db] findLib SARADC_FILL1]
set fill_obj [$fill_lib findMaster SARADC_FILL1]
set fill_rail_obj [lindex [$fill_obj getMTerms] 0]
set abutsizey [::ord::dbu_to_microns [[$fill_rail_obj getBBox] dy]]
set fill_sx [::ord::dbu_to_microns [$fill_obj getWidth]]

# The followpins (on metal1): as wide as the metal1 shape of the rails of the cells (sky130:
# 0.17 on li1, while the met1 part of the rails, which gives abutsizey, is 0.27)
if {![info exists tech_rail_w]} {
  set tech_rail_w $abutsizey
  foreach mpin [$fill_rail_obj getMPins] {
    foreach box [$mpin getGeometry] {
      if {[[$box getTechLayer] getName] == $metal1} {
        set tech_rail_w [::ord::dbu_to_microns [$box getDY]]
      }
    }
  }
}
# Margin around the CDAC array (cdac.tcl): about 1.5 um, on the site grid
if {![info exists tech_cdac_mgn]} {
  set tech_cdac_mgn [expr ceil(1.5/$track - 1e-9)*$track]
}

set tie_lib [[::ord::get_db] findLib $saradc_tap]
set tie_master [$tie_lib findMaster $saradc_tap]
set sizetap [::ord::dbu_to_microns [$tie_master getWidth]]

# Width and spacing of the vertical Metal4 stripes (VOUTH, VOUTL, VREF, VIP,
# VIN over every column of CDAC units)
set wthird [expr 4*$metal4_w]
set sthird [expr 2*$metal4_s]

####################################
## Procedures of the flat flow
####################################
foreach f {compat stripe saradc_pos saradc_conn comp_pos filler_utils} {
  source $LEGACY_TCL/$f.tcl
}
source $PNR_DIR/tcl/hier_utils.tcl
