##############################################################################
## PnR settings of ics55f (ICsprout 55, 1P6M: MET1-MET5, T4M2, RDL). Sourced by
## setup.tcl; what is not set here is derived from the tech LEF (pnr/tcl/tech/README.md).
##############################################################################
# T4M2 (thick, vertical) takes the role of TopMetal1; RDL is not used
set tech_metals {MET1 MET2 MET3 MET4 MET5 T4M2 RDL}
set tech_pwr_h MET5
set tech_pwr_v T4M2
# LU_S_2_NTAP/PTAP: 35 um at most from a pickup
set tech_tap_distance 35
# The enclosure of the MET1 via rule (0.04 0) is along the vertical, across the horizontal MET1:
# the pad of a stack on a pin is as wide as the pin (switch: zn and i are 0.09 apart)
set tech_via_swap_enc {MET1}
# MET2 (vertical, 0.1 wide): the 0.04 enclosure of the via goes along the stripe, no pads sideways (M2_S_1)
set tech_via_swap_enc_vert {MET2}
# Tracks between the switches of a group / between the groups: the 12 switches of a unit (0.8 um each)
# must fit in the 12 um of the three caps (the sg13g2 values 2 and 8 need 16.4 um and overlap the taps)
set tech_sw_spc 1
set tech_sw_spcend 1
# MET2 stripe of the non-zn supply over the rail stubs (local x 0.65-0.75), not over the i pin
set tech_sw_znn_dx 0.55
# every capacitor has its own VSH column at x 0.385-0.485 of the cap (over its i pad, clear of the MET2 stripes of the switches: zn x.5, stubs x.05, mod 1 um)
set tech_vsh_i_dx -0.065
set tech_vsh_i_percap 1
# V1_EN: the via1 (0.09) on the tie-row rail needs 0.04 above and below: rail 0.17 or more (cell rail 0.16)
set tech_cdac_rail_w 0.18
# MET5 supply stripes across the channel (top.tcl): 1.4 um, below the 1.5 um of the wide-metal spacing
# (M5_S_3: 0.5 um, against the DRCFILL pads of the ring via stacks); 0.5 um from the MET5 pads of the rail stacks
set tech_pwr_stripe_w 1.4
