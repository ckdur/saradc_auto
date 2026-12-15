# PnR settings per technology

`setup.tcl` sources `<TECH>.tcl` from here, after reading the LEFs. The flow (cdac.tcl, top.tcl
and the procedures of pnr_legacy/tcl) uses the roles `metal1` .. `metal6` of the layers, whose
widths, spacings and pitches come from the tech LEF; the wiring of the CDAC follows the cell pin
shapes. A technology file only names the layers and the rules the LEF does not have:

| Variable | What | Default |
|---|---|---|
| `tech_metals` | the layers of metal1 .. metal6 (metal7), bottom to top: metal1 is the layer of the cell pins and rails, metal6 the thick top metal of the supplies (TopMetal1 of sg13g2) | required |
| `tech_pwr_h`, `tech_pwr_v` | the horizontal and vertical layer of the supply ring and of the supply stripe across the channel | required |
| `tech_route_bottom` | lowest layer of the signal routing | metal1 |
| `tech_tap_distance` | `tapcell -distance` (latch-up rule of the PDK) | 20 |
| `tech_ring_w`, `tech_ring_s` | widths and spacings of the ring (h, v) | 3.2/3.0 and 1.64, at least twice the minimum |
| `tech_rail_w` | width of the metal1 followpins | the metal1 rail of `SARADC_FILL1` |
| `tech_sw_spc`, `tech_sw_spcend` | tracks between the switches of a group and between the groups of a CDAC unit / channel row | 2 and 8 |
| `tech_sw_znn_dx` | x offset (um, from the zn strip) of the MET2 stripe of the non-zn supply of a switch | unset (2 MET2 pitches left of zn) |
| `tech_vsh_i_dx` | x shift (um) of the two VSH MET2 columns of a CDAC unit | 0 |
| `tech_vsh_i_percap` | if set, a VSH column on every capacitor of a unit (at `tech_vsh_i_dx`) instead of left/right end | unset |
| `tech_cdac_mgn` | empty margin around the CDAC array | about 1.5 um, on the site grid |
| `macro_grid` | grid of the macros (their tracks are the ones of the top) | least common multiple of the pitches of metal1 .. metal5 |
| `saradc_make_tracks` (proc) | the tracks | `make_tracks` of each layer (pitch and offset of the LEF) |
| `saradc_set_rc` (proc) | the parasitics of the CTS and the repair | the RC of the tech LEF, signal metal2, clock metal5 |
| `tech_via_swap_enc_vert` | vertical metals whose via enclosure is met along the stripe (no pads sideways) | unset (ics55f: MET2) |
| `tech_cdac_rail_w` | width of the tie-row followpin rail of the CDAC macro | `tech_rail_w` (ics55f: 0.18) |
| `tech_pwr_stripe_w` | width of the horizontal supply stripes (AVDD, VDD, VSS) across the channel, one per row between the rails | row height - 0.8 (ics55f: 1.4, below the wide-metal rule) |

`sg13g2f.tcl` sets all of them to the values the chip was made with, so its layout is unchanged.

| TECH | metal1 .. metal6 | Supplies (h/v) | Routing | Tap distance |
|---|---|---|---|---|
| `sg13g2f` | Metal1 .. Metal5, TopMetal1 | TopMetal1 / Metal5 | Metal1-Metal5 | 40 |
| `sky130f` | li1, met1 .. met5 (the cell pins are on li1) | met5 / met4 | met1-met4 | 18 (15 um rule, checkerboard) |
| `gf180mcuf` | Metal1 .. Metal5, Metal5 again (5 metals) | Metal5 / Metal4 | Metal1-Metal5 | 20 |
| `ics55f` | MET1 .. MET5, T4M2 | MET5 / T4M2 | MET1-MET5 | 35 |

Derived in top.tcl for the technologies other than sg13g2 (sg13g2 keeps the numbers of its
5-bit layout):
- the analog/digital boundary: just after the macro, but with at least the row length per
  channel cell area of the 5-bit sg13g2 layout, plus 15 %;
- the width of the digital part: the cell density of the sg13g2 one;
- the later legalizations (after CTS and the repair) get the displacement of the first one;
- the supply stripes of the CDAC columns are cut over the comparator cells.
- the supply stripes across the channel are one per row between the followpin rails (a stripe over a
  rail of another supply shorts it through the pads of the rail via stacks), span the rings, and get
  their via stack ordered by routing level (`saradc_cut_foreign_vias` is kept as a guard);
- the collinear ring segments of the two power domains meet at the boundary: `saradc_ring_gaps`
  trims them to 0.5 um;
- CTS builds the tree of `CLK` only (`-clk_nets CLK -no_insertion_delay`) and skips
  `repair_clock_inverters`: behind the main clock buffer of the analog part the control logic
  (CPRE, CCMP, ...) is not a clock tree, and the repair cloned and rewired the keeper inverters of its
  line buffers (the ADC stopped converting). Resizer cells of `analog/` join the ANALOG domain group
  (`saradc_group_domain`), so they stay in the analog rows (AVDD).

With five metals (gf180mcuD) metal6 is metal5: the nested pattern of the CDAC (2 to 5 bits)
does not use metal6, the circle pattern (more bits, bridges on metal5 and metal6) is refused.
