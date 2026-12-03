# Run from a case-local build directory with Bender's sources.f.
lassign $argv part clock_period data_width depth lane latency resource init_mode has_init_file
set flow_dir [file dirname [file normalize [info script]]]
set_param general.maxThreads 4
create_project -in_memory -part $part
set_property XPM_LIBRARIES XPM_MEMORY [current_project]
set f [open sources.f r]
set sources [split [read $f] \n]
close $f
foreach source $sources {
    if {[string match "+incdir+*" $source]} {
        set_property include_dirs [concat [get_property include_dirs [current_fileset]] \
            [list [string range $source 8 end]]] [current_fileset]
    } elseif {[string match "+define+*" $source]} {
        set_property verilog_define [concat [get_property verilog_define [current_fileset]] \
            [list [string range $source 8 end]]] [current_fileset]
    } elseif {[string trim $source] ne ""} {
        read_verilog -sv $source
    }
}
set init_file ""
if {$has_init_file == 1} { set init_file "unqualified.mem" }
set generics [list DATA_WIDTH=$data_width DEPTH=$depth WRITE_GRANULARITY=$lane \
    READ_LATENCY=$latency RESOURCE=$resource INIT_MODE=$init_mode]
if {$has_init_file == 1} { lappend generics INIT_FILE=\"$init_file\" }
# Read constraints before synthesis so register absorption uses the real clock.
read_xdc [file join $flow_dir constraints.xdc]
synth_design -top ftl_ram_sp_synth_top -part $part -mode out_of_context -generic $generics
if {[llength [get_cells -quiet -hier -filter {IS_BLACKBOX}]] != 0} {
    error "FTL_SYNTH_BLACKBOX: unresolved cells remain"
}
report_utilization -hierarchical -file utilization.rpt
report_timing_summary -delay_type min_max -report_unconstrained -file timing.rpt
check_timing -verbose -file check_timing.rpt
report_clocks -file clocks.rpt
report_exceptions -file exceptions.rpt
set block_cells [get_cells -quiet -hier -filter {REF_NAME =~ RAMB*}]
set lut_cells [get_cells -quiet -hier -filter {REF_NAME =~ RAM* && REF_NAME !~ RAMB*}]
set ff_cells [get_cells -quiet -hier -filter {REF_NAME =~ FD*}]
set f [open cells.txt w]
foreach cell [get_cells -quiet -hier -filter {IS_PRIMITIVE}] {
    puts $f "$cell [get_property REF_NAME $cell]"
}
close $f
if {$resource == 1 && ([llength $block_cells] == 0 || [llength $lut_cells] != 0)} {
    error "FTL_SYNTH_MAPPING: explicit BLOCK storage not found exclusively"
}
if {$resource == 2 && ([llength $lut_cells] == 0 || [llength $block_cells] != 0)} {
    error "FTL_SYNTH_MAPPING: explicit DISTRIBUTED storage not found exclusively"
}
set f [open mapping.txt w]
puts $f "part=$part vivado=[version -short] clock_period=$clock_period"
puts $f "block=[llength $block_cells] lutram=[llength $lut_cells] ff=[llength $ff_cells]"
foreach cell $block_cells {
    puts $f "$cell [get_property REF_NAME $cell] DOA_REG=[get_property DOA_REG $cell] DOB_REG=[get_property DOB_REG $cell]"
}
close $f
set f [open clock-period.txt w]
set clocks [get_clocks -quiet ram_clk]
if {[llength $clocks] == 1} {
    puts $f [get_property PERIOD $clocks]
} else {
    puts $f "NA"
}
close $f
write_checkpoint -force synthesized.dcp
write_verilog -force -mode funcsim synthesized.v
puts "FTL_SYNTH_PASS"
exit
