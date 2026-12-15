##############################################################################
## SARADC: top of the hierarchical PnR
## Same floorplan as the flat flow (pnr_legacy/tcl/pnr.tcl), with the CDAC
## halves as the SARADC_CDAC macro: H at the bottom, L mirrored (MX) at the
## top. The channel between them (the bands of VREF/VIN/VIP/VOUTH/VOUTL, the
## switch that joins VOUTH and VOUTL, the comparator and the logic buffers) and
## the digital part are made with the procedures of the flat flow. The column
## stripes and the supply stripes of the macros are continued from their edges.
##############################################################################
source $env(PNR_DIR)/tcl/setup.tcl
source $PNR_OUT/SARADC_CDAC.geom.tcl
set SYN_DIR $env(SYN_DIR)

puts "SDC reading: ${TOP}.sdc.tcl"
read_sdc $SYN_DIR/tcl/${TOP}.sdc.tcl
unset_propagated_clock [all_clocks]

####################################
## Floorplan
####################################
# Analog / digital boundary and die width: those of the 5-bit layout (macro 429.48 wide), moved by the
# growth of the macro width in whole sites, so that other NBITS keep the same alignment. Never
# narrower than for 5 bits: the channel (switch, comparator, logic buffers) needs that width
# (with 3 bits and the boundary moved in, the buffers cannot be legalized).
# Std-cell area of the channel (comparator, logic buffers) and of the digital part
proc saradc_cell_area {pattern} {
  set a 0.0
  foreach inst [$::block getInsts] {
    set m [$inst getMaster]
    if {[string match $pattern [$inst getName]] && [string match "${::TECH}_*" [$m getName]]} {
      set a [expr $a + [::ord::dbu_to_microns [$m getWidth]]*[::ord::dbu_to_microns [$m getHeight]]]
    }
  }
  return $a
}
if {$TECH == "sg13g2f"} {
  set dig_to_ana [expr 451.92 + max(0, ceil(($cdac_W - 429.48)/$track - 1e-9))*$track]
  set X [expr $dig_to_ana + 114.52]
} else {
  # Other technologies: just after the macro, but with at least the row length per channel
  # cell area of the 5-bit sg13g2 layout (433.56 um of rows of 6.12 um for 10811.8 um2), plus
  # 15 % (sg13g2 is at its limit there: 3 bits did not legalize with less)
  set chan_len [expr 1.15 * 433.56*6.12/10811.8 * [saradc_cell_area analog/*] / $row]
  set dig_to_ana [expr max([saradc_ceil_grid $margin $macro_grid] + $cdac_W + 6*$track, $margin + $chan_len)]
  set dig_to_ana [expr $margin + ceil(($dig_to_ana - $margin)/$track - 1e-9)*$track]
}
set corex [expr $margin]
set corey [expr $margin]

# Rows (from the bottom of the core) over a height
proc saradc_ceil_row {y} {
  global corey row
  return [expr $corey + $row*ceil(($y - $corey)/$row - 1e-9)]
}

# Positions, from the bottom: H macro, H band, switch row, L band, L macro.
# The macros are on the macro grid, the bands and the switch on the rows.
set cdac_x [saradc_ceil_grid $corex $macro_grid]
set cdach_y [saradc_ceil_grid $corey $macro_grid]
set cdach_uy [expr $cdach_y + $cdac_H]
set band_h_y [saradc_ceil_row $cdach_uy]
set posy_sw [expr $band_h_y + $row*$nrow_hl_sw]
# The switch and the comparator are placed for an R0 row (the even rows from
# the bottom of the core; the odd ones are mirrored)
if {int(round(($posy_sw - $corey)/$row)) % 2} {
  set band_h_y [expr $band_h_y + $row]
  set posy_sw [expr $posy_sw + $row]
}
set band_l_y [expr $posy_sw + $row]
set band_l_uy [expr $band_l_y + $row*$nrow_hl_sw]
set cdacl_y [saradc_ceil_grid $band_l_uy $macro_grid]
set cdacl_uy [expr $cdacl_y + $cdac_H]
set Y [expr [saradc_ceil_row $cdacl_uy] + $margin]
if {$TECH != "sg13g2f"} {
  # The digital column with the cell density of sg13g2 (114.52 um wide for 2563.5 um2 of
  # cells over a core 373.32 um high), and at least 20 rows wide for its placement box
  set dig_w [expr 114.52*373.32/2563.5 * [saradc_cell_area digital/*] / ($Y - 2*$margin)]
  set dig_w [expr max($dig_w, 3*$margin + 21*$row)]
  set X [expr $dig_to_ana + ceil($dig_w/$track - 1e-9)*$track]
}
# Origin of the first CDAC unit (as posx_cdach in the flat flow)
set posx_cdach [expr $cdac_x + $cdac_posx_cdac]
set cdacx_h $cdac_cdacx
set nx_h $cdac_nx
puts "\[top\] die $X x $Y, CDAC H at ($cdac_x, $cdach_y), L at ($cdac_x, $cdacl_y) MX, switch row at $posy_sw"

set digcorearea "[expr $dig_to_ana] [expr $margin] [expr $X-$margin] [expr $Y-$margin]"
set anacorearea "[expr $margin] [expr $margin] [expr $dig_to_ana] [expr $Y-$margin]"
set coreuy [expr $Y-$margin]
set fPlan_height [expr $Y-2*$margin]

# The switch that joins VOUTH and VOUTL, on the site grid of the analog rows
# (they start at the core), as near as possible to the first column of the
# macros (the macro origin is on the track grid, not on the site grid)
set posx_sw [expr $corex + round(($posx_cdach - $corex)/$track)*$track]
set sw_w $cdacx_h
set cmp_x [expr $posx_sw + $sw_w + 20*$track]
# Region of the middle switch: blocked, and without rows (the switch cells use
# their rails for VOUTH/VOUTL, so no tap or filler can abut them)
set sw_region [list [expr $posx_sw-$sizetap] [expr $posy_sw-1*$row] [expr $cmp_x-$sizetap] [expr $posy_sw+2*$row]]

read_upf -file $LEGACY_TCL/${TOP}.upf.tcl
set_domain_area CORE -area $digcorearea
set_domain_area ANALOG -area $anacorearea
# The whole core (the flat flow gives the digital one): initialize_floorplan
# checks that the macros fit in it. The rows come from the domain areas.
initialize_floorplan -site obssite -die_area "0 0 $X $Y" \
  -core_area "$margin $margin [expr $X-$margin] [expr $Y-$margin]"
saradc_make_tracks
saradc_cut_rows {*}$sw_region
saradc_core_from_rows
create_blockage -region $sw_region

# Only add the global connection to the digitals
add_global_connection -net VDD -inst_pattern digital/.* -pin_pattern {^(vdd|VDD)$} -power
add_global_connection -net VSS -inst_pattern digital/.* -pin_pattern {^(vss|VSS)$} -ground
# Just to declare AVDD as a power net
add_global_connection -net AVDD -pin_pattern {nothinghere} -power

set_voltage_domain -region ANALOG -power AVDD -ground VSS -secondary_power VDD
set_voltage_domain -power VDD -ground VSS -secondary_power AVDD

insert_tiecells "${TECH}_TIEL/zn" -prefix "TIE_ZERO_"
insert_tiecells "${TECH}_TIEH/z" -prefix "TIE_ONE_"

set die_width $X
set fo [open FPlanFinal$TECH_SFX.size w]
puts $fo "Floorplan size: \{X Y\} = \{$X $Y\}"
close $fo

####################################
## ADC Macro placement
####################################
saradc_place_inst -name analog/cdac_h -location "$cdac_x $cdach_y" -orientation R0 -status LOCKED
saradc_place_inst -name analog/cdac_l -location "$cdac_x $cdacl_y" -orientation MX -status LOCKED

# Positioning of the additional switch that joins VOUTH and VOUTL
set ret_sw [pos_sw_wtap $posx_sw $posy_sw analog/sw_vouth2voutl $cdacx_h $saradc_tap $nsw_vouthl]
set nrow_sw 1


# connect the fillers
add_global_connection -net AVDD -inst_pattern analog/buflogic.* -pin_pattern {^(vdd|VDD)$} -power
add_global_connection -net VSS -inst_pattern analog/buflogic.* -pin_pattern {^(vss|VSS)$} -ground
add_global_connection -net AVDD -inst_pattern {analog/cdac_[hl]} -pin_pattern {^VDD$} -power
add_global_connection -net VSS -inst_pattern {analog/cdac_[hl]} -pin_pattern {^VSS$} -ground
add_global_connection -net AVDD -inst_pattern analog/.* -pin_pattern {^vnw$} -power
add_global_connection -net VSS -inst_pattern analog/.* -pin_pattern {^vpw$} -ground
do_global_from_areas
global_connect

####################################
## Power planning
####################################
# The ring on tech_pwr_h (horizontal) and tech_pwr_v (vertical): TopMetal1 and Metal5 in sg13g2
set pwr_h $tech_pwr_h
set pwr_v $tech_pwr_v
set pwr_v_py [::ord::dbu_to_microns [[$tech findLayer $pwr_v] getPitchY]]
define_pdn_grid -name stdcell_core_grid -starts_with POWER -voltage_domain CORE -pins "$pwr_h $pwr_v"
define_pdn_grid -name stdcell_analog_grid -starts_with POWER -voltage_domain ANALOG -pins "$pwr_h $pwr_v"
add_pdn_connect -grid stdcell_core_grid -layers "$pwr_v $pwr_h"
add_pdn_connect -grid stdcell_analog_grid -layers "$pwr_v $pwr_h"
add_pdn_stripe -grid stdcell_core_grid -layer $metal1 -width $tech_rail_w -followpins -extend_to_core_ring
add_pdn_stripe -grid stdcell_analog_grid -layer $metal1 -width $tech_rail_w -followpins -extend_to_core_ring
# NOTE: The vertical Metal5 straps of the analog grid of the flat flow are not
# drawn: they crossed the arrays (now the macros) without connecting there.
add_pdn_connect -grid stdcell_core_grid -layers "$metal1 $pwr_v"
add_pdn_connect -grid stdcell_analog_grid -layers "$metal1 $pwr_v"
add_pdn_connect -grid stdcell_analog_grid -layers "$metal1 $pwr_h"
add_pdn_ring -grid stdcell_core_grid -layers "$pwr_h $pwr_v" -widths $tech_ring_w -spacings $tech_ring_s \
    -core_offset "$pwr_v_py $pwr_v_py" -starts_with GROUND -allow_out_of_die
add_pdn_ring -grid stdcell_analog_grid -layers "$pwr_h $pwr_v" -widths $tech_ring_w -spacings $tech_ring_s \
    -core_offset "$pwr_v_py $pwr_v_py" -starts_with GROUND -allow_out_of_die
pdngen
if {$TECH != "sg13g2f"} {
  # the rings of the two domains share the tracks: where the outer ones meet at the boundary they
  # are 0.1 um apart (M5_S_2/M5_S_3)
  puts "\[top\] ring ends trimmed: [saradc_ring_gaps $pwr_h]"
}

####################################
## ADC Routing
####################################
puts "\[Routing\] Supply stripes of the CDAC columns, outside the macros"
set w_vdd_vss [expr 2*$metal2_w]
saradc_vdd_vss_stripes $posx_cdach $cdacx_h $nx_h 0 $cdach_y $saradc_tap AVDD VSS $w_vdd_vss
saradc_vdd_vss_stripes $posx_cdach $cdacx_h $nx_h $cdach_uy $cdacl_y $saradc_tap AVDD VSS $w_vdd_vss
saradc_vdd_vss_stripes $posx_cdach $cdacx_h $nx_h $cdacl_uy $Y $saradc_tap AVDD VSS $w_vdd_vss

# Positioning of the comparator
# NOTE: We do it AFTER the vdd and vss to avoid some silly DRC
set ret_poscmp [pos_stdcell_comp $cmp_x $posy_sw analog/cmp]
set compx [lindex $ret_poscmp 0]
set compy [lindex $ret_poscmp 1]
if {$TECH != "sg13g2f"} {
  # The supply stripes of the columns cross the comparator cells and block their pins (with
  # the wider cells of the other technologies the router cannot always reach them): cut them
  # over the comparator, one spacing and one track around its cells
  set cb {}
  foreach inst [filter_by_regex {^analog/cmp\.} [$::block getInsts]] {
    set b [$inst getBBox]
    set cb [expr {$cb == {} ? [list [$b xMin] [$b yMin] [$b xMax] [$b yMax]] :
      [list [expr min([lindex $cb 0], [$b xMin])] [expr min([lindex $cb 1], [$b yMin])] \
            [expr max([lindex $cb 2], [$b xMax])] [expr max([lindex $cb 3], [$b yMax])]]}]
  }
  set d [expr $metal2_s + $metal2_px]
  set cb [list [expr [ord::dbu_to_microns [lindex $cb 0]] - $d] [expr [ord::dbu_to_microns [lindex $cb 1]] - $d] \
               [expr [ord::dbu_to_microns [lindex $cb 2]] + $d] [expr [ord::dbu_to_microns [lindex $cb 3]] + $d]]
  puts "\[top\] supply stripes cut over the comparator ($cb): [saradc_cut_swires {AVDD VSS} $metal2 $cb] shapes"
}

puts "\[Routing\] Trace horizontal stripes for connecting VREFH, VIN, VIP for down, and VREFL, VIN, VIP for up"
set midoff [expr $metal3_s+$metal3_py]
set midspc [expr 6*$midoff]
set midwidth [expr $row - $midspc]
set x1 0
set x2 $die_width
set y1 $band_h_y
set y2 [expr $y1 + $row*$nrow_hl_sw]
setAddStripeMode -orthogonal_only true
add_stripe_over_area {analog/VOUTH analog/VOUTL VREFH VIN VIP} $metal3 horizontal \
  $midwidth $midspc 100 $midoff "$x1 $y1 $x2 $y2"
place_pin -pin_name VREFH -layer $metal3 -location [list [expr $midwidth/2] [expr $y1+$midwidth/2+$midoff+2*($midwidth+$midspc)]] -pin_size [list $midwidth $midwidth]
place_pin -pin_name VIN -layer $metal3 -location [list [expr $midwidth/2] [expr $y1+$midwidth/2+$midoff+3*($midwidth+$midspc)]] -pin_size [list $midwidth $midwidth]
place_pin -pin_name VIP -layer $metal3 -location [list [expr $midwidth/2] [expr $y1+$midwidth/2+$midoff+4*($midwidth+$midspc)]] -pin_size [list $midwidth $midwidth]

set y1 $band_l_y
set y2 $band_l_uy
add_stripe_over_area {VIP VIN VREFL analog/VOUTL analog/VOUTH} $metal3 horizontal \
  $midwidth $midspc 100 $midoff "$x1 $y1 $x2 $y2"
place_pin -pin_name VIP -layer $metal3 -location [list [expr $midwidth/2] [expr $y1+$midwidth/2+$midoff+0*($midwidth+$midspc)]] -pin_size [list $midwidth $midwidth]
place_pin -pin_name VIN -layer $metal3 -location [list [expr $midwidth/2] [expr $y1+$midwidth/2+$midoff+1*($midwidth+$midspc)]] -pin_size [list $midwidth $midwidth]
place_pin -pin_name VREFL -layer $metal3 -location [list [expr $midwidth/2] [expr $y1+$midwidth/2+$midoff+2*($midwidth+$midspc)]] -pin_size [list $midwidth $midwidth]

puts "\[Routing\] Column stripes from the macros into the bands"
# The nets of the column stripes of each macro (cdac_strip: VOUTH VOUTL VREF
# VIP VIN), as connected in saradc_analog_hier.v. L has them inverted.
set strip_h {analog/VOUTH analog/VOUTL VREFH VIP VIN}
set strip_l {analog/VOUTL analog/VOUTH VREFL VIN VIP}
# create_stripes starts half a rail below the given y
create_stripes $posx_cdach [expr $cdach_uy + $abutsizey/2] $cdacx_h $nx_h \
  [expr $band_h_y + $row*$nrow_hl_sw - $midoff] $strip_h $wthird $sthird
create_stripes $posx_cdach [expr $band_l_y + $midoff + $abutsizey/2] $cdacx_h $nx_h \
  $cdacl_y $strip_l $wthird $sthird

puts "\[Routing\] Switch and comparator"
create_sw_conn $posx_sw $posy_sw analog/sw_vouth2voutl $cdacx_h $wthird $sthird $nsw_vouthl
route_vouts_comp [expr $posy_sw-5*$row] [expr $posy_sw+5.5*$row] analog/cmp

# A third one just for the switch. Only VOUTH and VOUTL
set x1 [expr $posx_sw]
set x2 [expr $x1 + 4*$wthird + 3*$sthird]
if {$TECH != "sg13g2f"} {
  # add_stripe_over_area drops a stripe that ends past the area: with the rounding of 4w+3s the last
  # one (VIP, which joins the VIP stripes of the two bands) was lost
  set x2 [expr $x2 + 0.001]
}
set y1 [expr $band_h_y + $midoff]
set y2 [expr $band_l_uy - $midoff]
setAddStripeMode -orthogonal_only true
add_stripe_over_area {analog/VOUTH analog/VOUTL VIN VIP} $metal4 vertical \
  $wthird $sthird 100 0 "$x1 $y1 $x2 $y2"

# Trace a long-ass AVDD, VDD, and VSS stripe to connect the two domains
set pwr_w [lindex $tech_ring_w 0]
set pwr_s [lindex $tech_ring_s 0]
set pwr_y $posy_sw
if {$TECH != "sg13g2f"} {
  # pwr_h is also the layer of the pads of the via stacks from the vertical supply stripes down to
  # the MET1 rails of every row: a stripe over a rail of another supply shorts the two (and cutting
  # those vias leaves the rails of the band floating). One stripe per row, between the rails, clear of
  # the MET5 pads of the stacks (0.4 um tall: T4V2 0.36 + enclosure)
  set pwr_w [expr {[info exists tech_pwr_stripe_w] ? $tech_pwr_stripe_w : $row - 0.8}]
  set pwr_s [expr $row - $pwr_w]
  set pwr_y [expr $posy_sw + $pwr_s/2]
}
# over the whole width of the rings (they may be outside the die): the stripes join the rings
set pwr_x0 0
set pwr_x1 $X
if {$TECH != "sg13g2f"} {
  foreach n {AVDD VDD VSS} {
    foreach sw [[$::block findNet $n] getSWires] {
      foreach b [$sw getWires] {
        if {![$b isVia] && [[$b getTechLayer] getName] == $pwr_v} {
          set pwr_x0 [expr min($pwr_x0, [ord::dbu_to_microns [$b xMin]])]
          set pwr_x1 [expr max($pwr_x1, [ord::dbu_to_microns [$b xMax]])]
        }
      }
    }
  }
}
# the stack between the two supply layers, bottom to top by routing level (in ics55 the vertical T4M2 is
# above the horizontal MET5; with them swapped the stack is empty and the stripes get no vias)
if {[[$::tech findLayer $pwr_h] getRoutingLevel] > [[$::tech findLayer $pwr_v] getRoutingLevel]} {
  setAddStripeMode -stacked_via_top_layer $pwr_h -stacked_via_bottom_layer $pwr_v
} else {
  setAddStripeMode -stacked_via_top_layer $pwr_v -stacked_via_bottom_layer $pwr_h
}
add_stripe_over_area {AVDD VDD VSS} $pwr_h horizontal \
  $pwr_w $pwr_s 100 0 "$pwr_x0 $pwr_y $pwr_x1 [expr $pwr_y + 4*$pwr_w + 3*$pwr_s]"
setAddStripeMode -reset
if {$TECH != "sg13g2f"} {
  puts "\[top\] vias of a supply on the long stripes of the others: [saradc_cut_foreign_vias {AVDD VDD VSS} $pwr_h] cut"
}

# Put the main clock buffer near the digital domain
# (it ends at the end cap of the row: dig_to_ana - sizetap)
set clkbuf "analog/buflogic.conv.smpcs.clkbuf.impl"
set clkbuf_w [::ord::dbu_to_microns [[[$::block findInst $clkbuf] getMaster] getWidth]]
saradc_place_inst -name $clkbuf -location "[expr $dig_to_ana-$sizetap-$clkbuf_w] $posy_sw" -orientation R0 -status LOCKED

## Tapcell insertion
tapcell -distance $tech_tap_distance -endcap_master "$TAPCells" -tapcell_master "$TAPCells"

add_global_connection -net AVDD -inst_pattern analog/buflogic.* -pin_pattern {^(vdd|VDD)$} -power
add_global_connection -net VSS -inst_pattern analog/buflogic.* -pin_pattern {^(vss|VSS)$} -ground
add_global_connection -net AVDD -inst_pattern analog/.* -pin_pattern {^vnw$} -power
add_global_connection -net VSS -inst_pattern analog/.* -pin_pattern {^vpw$} -ground
do_global_from_areas
global_connect

# Dummy positioning of the buffers
pos_stdcell_box [expr $cmp_x+$compx+$row] [expr $posy_sw-2*$row] [expr $dig_to_ana-($cmp_x+$compx+$row)-3*$margin] analog/buflogic
pos_stdcell_box [expr $dig_to_ana+$row+2*$margin] [expr $posy_sw-10*$row] [expr ($X-$dig_to_ana)-3*$margin-$row] digital

write_def $PNR_OUT/${TOP}.pre.def

###################################
## Placement
####################################
foreach blockage [$::block getBlockages] {
  odb::dbBlockage_destroy $blockage
}

place_pins {*}[saradc_pin_layers $metal4 $metal3] \
  -exclude top:* -exclude left:* -exclude bottom:*

# NOTE: It diverges (GPL-0305) in every OpenROAD version tried, and leaves the
# cells wherever it stopped. Go back to the positions above if it fails.
set gpl_saved {}
foreach inst [$::block getInsts] {
  if {[$inst getPlacementStatus] == "PLACED"} {
    lappend gpl_saved [list $inst [$inst getOrient] {*}[$inst getLocation]]
  }
}
if { [catch {global_placement -skip_initial_place -density 0.82} errmsg] } {
  puts stderr $errmsg
  puts "Global placement failed, but is ignored on purpose"
  foreach saved $gpl_saved {
    lassign $saved inst orient x y
    $inst setOrient $orient
    $inst setLocation $x $y
    $inst setPlacementStatus PLACED
  }
}

set_placement_padding -global -right 0 -left 0
# Displacement of the later legalizations (after CTS and the repair): the default for sg13g2,
# as the first one for the others, whose rows are fuller of taps (tech_tap_distance)
set dpl_disp [expr {$TECH == "sg13g2f" ? {} : {-max_displacement {500 100}}}]
set_placement_padding -masters $DIODECells -left 2

detailed_placement -max_displacement [subst { "500" "100" }] {*}[saradc_dpl_args]
optimize_mirroring
if { [catch {check_placement -verbose} errmsg] } {
  puts stderr $errmsg
  puts "Check placement failed, but is ignored on purpose"
}

####################################
# CTS
####################################
set_global_routing_layer_adjustment $route_layers 0.05
set_routing_layers -signal $route_layers -clock $route_layers
# Parasitics (pnr/tcl/tech/<TECH>.tcl, or the RC of the tech LEF)
saradc_set_rc

estimate_parasitics -placement
set cts_nets {}
if {$TECH == "sg13g2f"} {
  repair_clock_inverters
} else {
  # The clock tree is CLK only (the registers and the main clock buffer of the analog part), which is
  # all the CTS of sg13g2f sees. Otherwise CTS takes the analog control logic behind that buffer as
  # clock tree (CLKBUF, PRE, CPRE, CCMP, ...): repair_clock_inverters clones the keeper inverters of
  # the line buffers (lnbuf_*: a BUFFD16 against a cross-coupled INVD8 pair) and rewires them so that
  # CPRE/CCMP never toggle (the ADC is dead), some clones in the digital rows (VDD instead of AVDD);
  # without it CTS crashes in those latches. set_disable_timing does not stop either of them.
  # (-no_insertion_delay: the latency balancing between the CLK and CLK_regs trees crashes)
  set cts_nets [list -clk_nets CLK -no_insertion_delay]
  puts "\[top\] repair_clock_inverters skipped, CTS on CLK only"
}
clock_tree_synthesis -buf_list $BUFCells -root_buf [lindex $BUFCells 0] -sink_clustering_size 25 -sink_clustering_max_diameter 50 -sink_clustering_enable {*}$cts_nets
if {$TECH != "sg13g2f"} {
  # Resizer cells of the analog part, if any, stay in the area of the ANALOG power domain
  puts "\[top\] analog cells added to the ANALOG domain: [saradc_group_domain ANALOG {^analog/}]"
}
set_propagated_clock [all_clocks]
estimate_parasitics -placement
repair_clock_nets -max_wire_length 0
estimate_parasitics -placement

detailed_placement {*}$dpl_disp {*}[saradc_dpl_args]
optimize_mirroring
if { [catch {check_placement -verbose} errmsg] } {
  puts stderr $errmsg
  puts "Check placement failed, but is ignored on purpose"
}
report_cts -out_file $PNR_REP/cts.rpt

###############################################
# Global routing
###############################################
set_propagated_clock [all_clocks]
set_macro_extension 0
pin_access
if { [catch {global_route -allow_congestion -congestion_iterations 50 -verbose -congestion_report_file $PNR_REP/congestion.rpt} errmsg] } {
  puts stderr $errmsg
  puts "Global routing failed with congestions, but is ignored on purpose"
}
set_placement_padding -global -left 0 -right 0
estimate_parasitics -global_routing

# NOTE: Fails (RSZ-0074) on the comparator nets that are partially routed with
# special wires. At tapeout this repaired nothing anyway.
if { [catch {repair_design -verbose} errmsg] } {
  puts stderr $errmsg
  puts "Repair design failed, but is ignored on purpose"
}
global_route -start_incremental -allow_congestion
detailed_placement {*}$dpl_disp {*}[saradc_dpl_args]
global_route -end_incremental -allow_congestion -congestion_report_file $PNR_REP/${TOP}_congestion_post_repair_design.rpt

if { [catch {repair_timing -verbose -setup_margin 0 -repair_tns 100} errmsg] } {
  puts stderr $errmsg
  puts "Repair timing failed, but is ignored on purpose"
}
global_route -start_incremental -allow_congestion
detailed_placement {*}$dpl_disp {*}[saradc_dpl_args]
global_route -end_incremental -allow_congestion -congestion_report_file $PNR_REP/${TOP}_congestion_post_repair_timing.rpt
estimate_parasitics -global_routing

###############################################
# Fillers
###############################################
filler_placement "$FILLERCells"
add_global_connection -net VDD -inst_pattern clkbuf.* -pin_pattern {^(vdd|VDD)$} -power
add_global_connection -net VSS -inst_pattern clkbuf.* -pin_pattern {^(vss|VSS)$} -ground
add_global_connection -net VDD -inst_pattern clkload.* -pin_pattern {^(vdd|VDD)$} -power
add_global_connection -net VSS -inst_pattern clkload.* -pin_pattern {^(vss|VSS)$} -ground
add_global_connection -net AVDD -inst_pattern analog/buflogic.* -pin_pattern {^(vdd|VDD)$} -power
add_global_connection -net VSS -inst_pattern analog/buflogic.* -pin_pattern {^(vss|VSS)$} -ground
add_global_connection -net AVDD -inst_pattern analog/.* -pin_pattern {^vnw$} -power
add_global_connection -net VSS -inst_pattern analog/.* -pin_pattern {^vpw$} -ground
do_global_from_areas
global_connect

###############################################
# Detail routing
###############################################
set_thread_count [expr {[info exists ::env(NUM_THREADS)] ? $::env(NUM_THREADS) : 4}]
detailed_route -output_drc $PNR_REP/${TOP}.drc \
  -output_maze $PNR_REP/${TOP}_maze.log \
  -droute_end_iter 64 -verbose 1 -drc_report_iter_step 5

#################################################
## Write out final files
#################################################
saradc_signal_nets {AVDD VDD VSS}
saradc_drop_empty_swires
write_db $PNR_OUT/${TOP}.odb
write_verilog $PNR_OUT/${TOP}.v
write_verilog -include_pwr_gnd $PNR_OUT/${TOP}_pg.v
write_def $PNR_OUT/${TOP}.def
write_abstract_lef $PNR_OUT/${TOP}.lef
write_cdl -masters ${CDLS} $PNR_OUT/${TOP}.cdl
