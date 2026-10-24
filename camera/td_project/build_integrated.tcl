# TD command template. build_integrated.ps1 resolves these directory tokens
# from its own location and emits run_build.cmds in the isolated snapshot.
# The generated script runs with td_project as its working directory because
# TD normalizes source/IP entries back to paths relative to the .al project.
import_device ph1_35p.db -package PH1P35MDG324 -speed 3
open_project {@PROJECT_DIR@/camera.al} -single_run
load_run_param -run syn_1
elaborate -top design_top_wrapper
read_adc {@SOURCE_DIR@/constraints_source/pin.adc}
read_sdc {@PROJECT_DIR@/camera.sdc}
read_ip_adc -ip ddr2 -file {@SOURCE_DIR@/hdl_source/ph1p35_ddr/ddr2/src/adc/ddr2.adc}
optimize_rtl
optimize_gate
export_db {@OUTPUT_DIR@/gate.db}
report_area -file {@OUTPUT_DIR@/gate_area.rpt} -verbose
report_timing_summary -file {@OUTPUT_DIR@/gate_timing.rpt}
report_design_cell_num -hier -top 30
place
export_db {@OUTPUT_DIR@/placed.db}
report_area -file {@OUTPUT_DIR@/place_area.rpt} -verbose
report_timing_summary -file {@OUTPUT_DIR@/place_timing.rpt}
route
update_timing -mode final
export_db {@OUTPUT_DIR@/routed.db}
report_area -file {@OUTPUT_DIR@/routed_area.rpt} -verbose
report_timing_summary -file {@OUTPUT_DIR@/final_timing.rpt}
bitgen -bit {@OUTPUT_DIR@/camera_integrated.bit} -gen_mask
set visionStatus [open {@OUTPUT_DIR@/build.ok} w]
puts $visionStatus {Synthesis, place, route, final timing report and bitgen completed.}
close $visionStatus
exit
