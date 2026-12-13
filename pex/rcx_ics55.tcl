# OpenRCX of an ics55f DEF with the PDK rules (env: ICS55 pdk dir, DEFIN, CORNER typ|rcworst|rcbest|cworst|cbest, OUT, TAG). Use pex/swires2wires.py first: OpenRCX ignores special wires.
set P $::env(ICS55)
set C /home/ckdur/Documents/SymbioticEDA/saradc_auto/cells/ics55f
read_lef $C/ics55f.tech.lef
read_lef $C/ics55f.lef
foreach f [glob $C/SARADC_*.lef] { read_lef $f }
read_def $::env(DEFIN)
define_process_corner -ext_model_index 0 X
extract_parasitics -ext_model_file $P/librelane/rcx/ics55_$::env(CORNER).rules -max_res 0 -coupling_threshold 0.001 -lef_res
write_spef $::env(OUT)/$::env(TAG)_$::env(CORNER).spef
exit
