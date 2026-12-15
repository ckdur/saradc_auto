# STA of the routed top of a non-sg13g2 technology with OpenRCX parasitics of the PDK rules
# (regular nets; the CDAC macro is a black box). Liberty: tt only (the ss/ff timing comes from the
# transistor-level corner simulations, src/adc_char.py --corner).
#   ICS55=<icsprout55-pdk> TECH=ics55f CORNERS="typ rcworst rcbest" openroad -threads 1 -exit signoff/tcl/sta_ics55.tcl
# The paths through the comparator latch (cross-coupled OAI211) are broken loops for STA: the
# worst setup path from the CLK fall through CCMP and the comparator is not a real constraint.
set R [file normalize [file dirname [info script]]/../..]
set T $::env(TECH)
set C $R/cells/$T
set O $R/pnr/outputs_$T
read_liberty $C/$T.lib
read_lef $C/$T.tech.lef
read_lef $C/$T.lef
foreach f [glob $C/SARADC_*.lef] { read_lef $f }
read_lef $O/SARADC_CDAC.lef
read_def $O/SARADC.def
read_sdc $R/syn/tcl/SARADC.sdc.tcl
set_propagated_clock [all_clocks]
define_process_corner -ext_model_index 0 X
foreach corner $::env(CORNERS) {
  extract_parasitics -ext_model_file $::env(ICS55)/librelane/rcx/ics55_$corner.rules -lef_res
  puts "==== RC corner $corner"
  report_checks -path_delay max -group_path_count 3 -format full_clock_expanded -fields {slew cap fanout}
  report_checks -path_delay min -group_path_count 3
  report_worst_slack -max
  report_worst_slack -min
  report_tns
  report_check_types -max_slew -max_capacitance -max_fanout -violators
  report_clock_skew
}
exit
