set PROJECT_NAME "soc"
set IMEM_HEX "src/imem.hex"
set DMEM_HEX "src/dmem.hex"
set TOP_MODULE "Computer"

puts ">>> [1/7] Open project..."
open_project "soc/$PROJECT_NAME.xpr"

puts ">>> [2/7] Set Top Module..."
set_property top $TOP_MODULE [current_fileset]
update_compile_order -fileset sources_1

puts ">>> [3/7] Set property..."
set_property SEVERITY {Warning} [get_drc_checks REQP-1839]
set_property {STEPS.SYNTH_DESIGN.ARGS.MORE OPTIONS} {} [get_runs synth_1]

puts ">>> [4/7] Update Hex..."
add_files -norecurse -force $IMEM_HEX
add_files -norecurse -force $DMEM_HEX

puts ">>> [5/7] Reset Synthesis..."
reset_run synth_1

puts ">>> [6/7] Launch Synthesis only..."
launch_runs synth_1 -jobs 1

puts ">>> [7/7] Waiting for synth_1..."
wait_on_run synth_1

if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    puts "ERROR: Synthesis failed"
    puts ">>> print Log <<<"
    set log_file "soc/$PROJECT_NAME.runs/synth_1/runme.log"
    if {[file exists $log_file]} {
        exec tail -n 100 $log_file >@stdout
    }
    exit 1
}

puts ">>> Synthesis finished successfully."
