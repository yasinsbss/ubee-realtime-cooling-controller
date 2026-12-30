# Run from a fresh Vivado Tcl Console
set hw4root [file normalize [file dirname [info script]]]
if {[current_project -quiet] ne ""} {error "Save and close the current project, then source run.tcl again."}
set hw4out [file join $hw4root results]
file mkdir $hw4out
set hw4hdr [open [file join $hw4root rtl paths.svh] w]
puts $hw4hdr "`define ROM_FILE \"$hw4root/fw/imem.hex\""
puts $hw4hdr "`define RESULTS \"$hw4out/\""
close $hw4hdr
set hw4fd [open [file join $hw4out status.txt] w]
puts $hw4fd "RUNNING"
close $hw4fd
set hw4parts [get_parts -quiet xc7a100tcsg324-1]
if {![llength $hw4parts]} {set hw4parts [get_parts -quiet]}
if {![llength $hw4parts]} {error "No FPGA device support installed"}
set hw4build [file join $hw4root build]
set hw4idx 0
while {[file exists $hw4build]} {incr hw4idx; set hw4build [file join $hw4root build$hw4idx]}
create_project hw4 $hw4build -part [lindex $hw4parts 0]
add_files -norecurse [glob [file join $hw4root core *.sv]]
add_files -norecurse [file join $hw4root rtl cooling.sv]
add_files -fileset sim_1 -norecurse [file join $hw4root sim tb.sv]
foreach fs {sources_1 sim_1} {
    set_property include_dirs [list [file join $hw4root core] [file join $hw4root rtl]] [get_filesets $fs]
}
set_property top cooling [get_filesets sources_1]
set_property top tb [get_filesets sim_1]
set_property xsim.simulate.runtime 0ns [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
foreach sig {clk rst_n scenario heat stress emergency d/tick d/pc d/due d/pending d/done d/expired d/miss d/temp d/sample_temp d/duty pwm tx d/irq d/ack d/watchdog d/flags safe} {
    catch {add_wave /tb/$sig}
}
run all
catch {save_wave_config [file join $hw4out hw4.wcfg]}
source [file join $hw4root analyze.tcl]
hw4_analyze $hw4out
