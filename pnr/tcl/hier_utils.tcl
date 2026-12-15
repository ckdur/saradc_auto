# Helpers of the hierarchical PnR (on top of the procedures in pnr_legacy/tcl)

# Make a pin of the special wires of a net on a layer that reach the given die
# edges (any of bottom, top, left, right). The whole wire becomes the pin, so
# the top level can continue it by abutment.
proc saradc_pins_from_swires {net layer edges} {
  set netobj [$::block findNet $net]
  set bterm [$::block findBTerm $net]
  if {$bterm == "NULL"} {
    utl::error ORD 501 "No port for net $net"
  }
  set die [$::block getDieArea]
  set n 0
  foreach swire [$netobj getSWires] {
    foreach sbox [$swire getWires] {
      if {[$sbox isVia] || [[$sbox getTechLayer] getName] != $layer} {
        continue
      }
      set touch 0
      foreach edge $edges {
        switch $edge {
          bottom { set touch [expr $touch || [$sbox yMin] <= [$die yMin]] }
          top    { set touch [expr $touch || [$sbox yMax] >= [$die yMax]] }
          left   { set touch [expr $touch || [$sbox xMin] <= [$die xMin]] }
          right  { set touch [expr $touch || [$sbox xMax] >= [$die xMax]] }
        }
      }
      if {!$touch} {
        continue
      }
      # One pin with all the shapes (the router takes one pin per port)
      if {$n == 0} {
        set bpins [$bterm getBPins]
        if {[llength $bpins] > 0} {
          set bpin [lindex $bpins 0]
        } else {
          set bpin [odb::dbBPin_create $bterm]
        }
      }
      odb::dbBox_create $bpin [$sbox getTechLayer] [$sbox xMin] [$sbox yMin] [$sbox xMax] [$sbox yMax]
      $bpin setPlacementStatus FIRM
      incr n
    }
  }
  puts "\[saradc_pins_from_swires\] $net: $n pins on $layer"
  return $n
}

# add_stripe_over_area marks every net it draws as POWER. Put back the signal
# type of all nets except the supplies, so the LEF pins and DEF are right.
proc saradc_signal_nets {supplies} {
  foreach netobj [$::block getNets] {
    if {[lsearch -exact $supplies [$netobj getName]] >= 0} {
      continue
    }
    set sigTyp [$netobj getSigType]
    if {$sigTyp == "GROUND" || $sigTyp == "POWER"} {
      $netobj setSigType "SIGNAL"
    }
  }
}

# Collinear ring segments of different nets on a horizontal layer closer than the wide-metal spacing
# (the larger spacing of the LEF table, or 0.5 um): the right one starts later. Returns the count.
proc saradc_ring_gaps {layer} {
  set l [$::tech findLayer $layer]
  set sp [ord::microns_to_dbu 0.5]
  foreach s [list [$l getSpacing]] { if {$s > $sp} { set sp $s } }
  set boxes {}
  foreach n [$::block getNets] {
    if {![$n isSpecial]} { continue }
    foreach sw [$n getSWires] {
      foreach b [$sw getWires] {
        if {![$b isVia] && [$b getTechLayer] == $l && [$b getWireShapeType] == "RING" && [$b getDX] > [$b getDY]} {
          lappend boxes [list $b $sw [$n getName]]
        }
      }
    }
  }
  set fix {}
  foreach a $boxes {
    foreach c $boxes {
      lassign $a ba swa na; lassign $c bc swc nc
      if {$na == $nc || [$ba yMin] != [$bc yMin] || [$ba yMax] != [$bc yMax]} { continue }
      set gap [expr {[$bc xMin] - [$ba xMax]}]
      if {$gap >= 0 && $gap < $sp} {
        lappend fix [list $bc $swc [expr {[$ba xMax] + $sp}] [$bc yMin] [$bc xMax] [$bc yMax]]
      }
    }
  }
  foreach f $fix {
    lassign $f bc swc x0 y0 x1 y1
    # the pins made by pdngen on the ring (-pins) have the same box
    foreach bt [[$swc getNet] getBTerms] {
      foreach bp [$bt getBPins] {
        foreach pb [$bp getBoxes] {
          if {[$pb getTechLayer] == $l && [$pb xMin] == [$bc xMin] && [$pb yMin] == $y0 && [$pb yMax] == $y1} {
            odb::dbBox_create $bp $l $x0 $y0 $x1 $y1
            odb::dbBox_destroy $pb
          }
        }
      }
    }
    odb::dbSBox_create $swc $l $x0 $y0 $x1 $y1 RING
    odb::dbSBox_destroy $bc
  }
  return [llength $fix]
}

# Adds the instances whose name matches pattern and that are in no group (e.g. made by the resizer)
# to the group of the power domain (UPF create_power_domain): the legalizer keeps them in its area.
proc saradc_group_domain {domain pattern} {
  set group [$::block findGroup $domain]
  set n 0
  foreach inst [$::block getInsts] {
    if {[$inst getGroup] == "NULL" && [regexp $pattern [$inst getName]]} {
      $group addInst $inst
      incr n
    }
  }
  return $n
}

# Connect the supply pins of the fillers and taps (ADC and standard cells)
proc saradc_global_fill {vdd vss} {
  global FILLERCells TAPCells
  set masters [concat SARADC_FILLTIE2 SARADC_FILL1 $TAPCells $FILLERCells]
  foreach inst [$::block getInsts] {
    if {[lsearch -exact $masters [[$inst getMaster] getName]] < 0} {
      continue
    }
    set name [reEscape [$inst getName]]
    add_global_connection -net $vdd -inst_pattern $name -pin_pattern {^(vdd|VDD)$} -power
    add_global_connection -net $vss -inst_pattern $name -pin_pattern {^(vss|VSS)$} -ground
  }
}

# The vertical Metal2 supply stripes over the taps of the CDAC columns, as
# create_stripes_vdd_vss, but only between y1 and y2
proc saradc_vdd_vss_stripes {x sizex nx y1 y2 tapcap netvdd netvss w} {
  global metal1 metal2 metal6 dbu
  set tap_lib [[::ord::get_db] findLib $tapcap]
  set tap_master [$tap_lib findMaster $tapcap]
  set sizetap [expr 1.0*[$tap_master getWidth] / $dbu]
  set area [list [expr $x - $sizetap] $y1 [expr $x + $sizex*$nx + $sizetap] $y2]
  setAddStripeMode -ignore_nondefault_domains true
  setAddStripeMode -orthogonal_only true -stacked_via_top_layer $metal6 -stacked_via_bottom_layer $metal1
  add_stripe_over_area [list $netvdd] $metal2 vertical $w 0.0 $sizex [expr $sizetap/2.0 - $w/2.0 + $sizetap] $area
  add_stripe_over_area [list $netvss] $metal2 vertical $w 0.0 $sizex [expr $sizetap/2.0 - $w/2.0] $area
  setAddStripeMode -reset
}

# Deletes the special wires without shapes (add_stripe_over_area makes one per stripe, even
# when nothing is drawn; KLayout cannot read them back from the DEF)
proc saradc_drop_empty_swires {} {
  set n 0
  foreach net [$::block getNets] {
    foreach sw [$net getSWires] {
      if {[llength [$sw getWires]] == 0} {
        odb::dbSWire_destroy $sw
        incr n
      }
    }
  }
  if {$n} {
    puts "\[saradc\] $n empty special wires deleted"
  }
}

# Removes the special wires of nets on a layer (and the vias on them) inside a box: cuts
# the vertical supply stripes of the CDAC columns where they cross the comparator, so that
# its pins are reachable (bbox: x1 y1 x2 y2 in microns)
proc saradc_cut_swires {nets layer bbox} {
  lassign [lmap v $bbox {ord::microns_to_dbu $v}] bx1 by1 bx2 by2
  set lo [$::tech findLayer $layer]
  set ncut 0
  foreach netname $nets {
    set net [$::block findNet $netname]
    if {$net == "NULL"} {
      continue
    }
    foreach sw [$net getSWires] {
      foreach box [$sw getWires] {
        if {[$box xMax] <= $bx1 || [$box xMin] >= $bx2 || [$box yMax] <= $by1 || [$box yMin] >= $by2} {
          continue
        }
        if {[$box isVia]} {
          odb::dbSBox_destroy $box
          incr ncut
          continue
        }
        if {[$box getTechLayer] != $lo} {
          continue
        }
        lassign [list [$box xMin] [$box yMin] [$box xMax] [$box yMax] [$box getWireShapeType]] x1 y1 x2 y2 st
        odb::dbSBox_destroy $box
        if {$y1 < $by1} {
          odb::dbSBox_create $sw $lo $x1 $y1 $x2 $by1 $st
        }
        if {$y2 > $by2} {
          odb::dbSBox_create $sw $lo $x1 $by2 $x2 $y2 $st
        }
        incr ncut
      }
    }
  }
  return $ncut
}

# The via stacks of the vertical supply stripes down to the rail rows land on the horizontal
# stripes of the other supplies, where those cross a row (shorts between AVDD, VDD, VSS): destroy
# the vias of each net whose centre is inside a stripe of another net of $nets on $layer
proc saradc_cut_foreign_vias {nets layer} {
  set lo [$::tech findLayer $layer]
  set strips {}
  foreach netname $nets {
    set net [$::block findNet $netname]
    if {$net == "NULL"} { continue }
    foreach sw [$net getSWires] {
      foreach box [$sw getWires] {
        if {![$box isVia] && [$box getTechLayer] == $lo && ([$box xMax]-[$box xMin]) > 10*([$box yMax]-[$box yMin])} {
          lappend strips [list $netname [$box yMin] [$box yMax] [$box xMin] [$box xMax]]
        }
      }
    }
  }
  set n 0
  # margin: the pads of the stack (the T4V2 pad on MET5 is 0.4 um tall) plus the spacing
  set m [ord::microns_to_dbu 0.25]
  foreach netname $nets {
    set net [$::block findNet $netname]
    if {$net == "NULL"} { continue }
    foreach sw [$net getSWires] {
      foreach box [$sw getWires] {
        if {![$box isVia]} { continue }
        set yc [expr {([$box yMin]+[$box yMax])/2}]
        set xc [expr {([$box xMin]+[$box xMax])/2}]
        foreach s $strips {
          lassign $s sn y1 y2 x1 x2
          if {$sn != $netname && $yc >= $y1 - $m && $yc <= $y2 + $m && $xc >= $x1 && $xc <= $x2} {
            odb::dbSBox_destroy $box
            incr n
            break
          }
        }
      }
    }
  }
  return $n
}

# Arguments of place_pins for two layers, each given as the horizontal or the
# vertical one by its preferred direction in the tech LEF
proc saradc_pin_layers {a b} {
  set la [$::tech findLayer $a]
  if {[$la getDirection] == "HORIZONTAL"} {
    return [list -hor_layers $a -ver_layers $b]
  }
  return [list -hor_layers $b -ver_layers $a]
}

# Round up to a multiple of a grid
proc saradc_ceil_grid {v grid} {
  return [expr ceil($v/$grid - 1e-9)*$grid]
}

# Remove the sites of the rows inside a region (um), keeping the parts of each
# row left and right of it. Used where cells may not be placed next to the
# ADC cells (the switch rails carry signals).
proc saradc_cut_rows {x1 y1 x2 y2} {
  set rx1 [ord::microns_to_dbu $x1]
  set ry1 [ord::microns_to_dbu $y1]
  set rx2 [ord::microns_to_dbu $x2]
  set ry2 [ord::microns_to_dbu $y2]
  foreach rowobj [$::block getRows] {
    set bb [$rowobj getBBox]
    if {[$bb yMax] <= $ry1 || [$bb yMin] >= $ry2 || [$bb xMax] <= $rx1 || [$bb xMin] >= $rx2} {
      continue
    }
    set site [$rowobj getSite]
    set sw [$site getWidth]
    set name [$rowobj getName]
    set orient [$rowobj getOrient]
    set y [lindex [$rowobj getOrigin] 1]
    set x0 [$bb xMin]
    set x3 [$bb xMax]
    odb::dbRow_destroy $rowobj
    # Left part, up to the region; right part, from the first site after it
    set nl [expr ($rx1 - $x0) / $sw]
    if {$nl > 0} {
      odb::dbRow_create $::block ${name}_L $site $x0 $y $orient HORIZONTAL $nl $sw
    }
    set xr [expr $x0 + (($rx2 - $x0 + $sw - 1) / $sw) * $sw]
    set nr [expr ($x3 - $xr) / $sw]
    if {$nr > 0} {
      odb::dbRow_create $::block ${name}_R $site $xr $y $orient HORIZONTAL $nr $sw
    }
  }
}

# Unit positions of a bridgeless pattern for pos_cdac_circle, for 2 to 5 bits (above that the
# circle is used): the same grid of units as the circle (2n x n, columns 1..2n, rows 1..n, row 1
# next to the bus after the flip), every bit one connected group of units, so the plates need no
# bridges, and bits 1 and up symmetric about the vertical axis. Bit 1 takes the two middle units
# of row 1 with bit 0 and the termination unit (T) beside it; every next bit is a band around the
# units placed so far: the row above them (from the middle out), its two corners, the columns at
# both sides downwards, then the holes left inside, in symmetric pairs. 5 bits:
#   row 4: M M M M M M M M
#   row 3: M 3 3 3 3 3 3 M
#   row 2: M 3 2 2 2 2 3 M
#   row 1: M M 0 1 1 T M M
# Order: bit 0, the termination unit, bit 1 x2, bit 2 x4, ..., MSB x2^(nbits-1).
proc saradc_nested_pattern {nbits} {
  if {$nbits < 2 || $nbits > 5} {
    utl::error ORD 502 "saradc_nested_pattern is defined for 2 to 5 bits, not $nbits"
  }
  # Grid of circle_gen for 2^nbits units
  set sum [expr 1 << $nbits]
  set n 1
  while {2*$n*$n < $sum} {
    incr n
  }
  set c $n
  set p [list "[expr $c-1] 1" "[expr $c+2] 1" "$c 1" "[expr $c+1] 1"]
  set used [dict create]
  foreach q $p {
    dict set used $q 1
  }
  set L [expr $c-1]
  set R [expr $c+2]
  set top 1
  for {set b 2} {$b < $nbits} {incr b} {
    # Candidate pairs (left right), in order
    set cand {}
    for {set k 0} {$c-$k >= $L} {incr k} {
      lappend cand [list "[expr $c-$k] [expr $top+1]" "[expr $c+1+$k] [expr $top+1]"]
    }
    lappend cand [list "[expr $L-1] [expr $top+1]" "[expr $R+1] [expr $top+1]"]
    for {set r $top} {$r >= 1} {incr r -1} {
      lappend cand [list "[expr $L-1] $r" "[expr $R+1] $r"]
    }
    for {set r [expr $top+1]} {$r >= 1} {incr r -1} {
      for {set k 0} {$c-$k >= $L-1} {incr k} {
        lappend cand [list "[expr $c-$k] $r" "[expr $c+1+$k] $r"]
      }
    }
    set need [expr 1 << $b]
    foreach pair $cand {
      if {$need == 0} {
        break
      }
      set ok 1
      foreach q $pair {
        lassign $q i j
        if {$i < 1 || $i > 2*$n || $j < 1 || $j > $n || [dict exists $used $q]} {
          set ok 0
        }
      }
      if {$ok} {
        foreach q $pair {
          lappend p $q
          dict set used $q 1
        }
        incr need -2
      }
    }
    if {$need > 0} {
      utl::error ORD 503 "saradc_nested_pattern: no room for bit $b"
    }
    # Bounding box of what is placed
    foreach q $p {
      lassign $q i j
      set L [expr min($L, $i)]
      set R [expr max($R, $i)]
      set top [expr max($top, $j)]
    }
  }
  return $p
}
