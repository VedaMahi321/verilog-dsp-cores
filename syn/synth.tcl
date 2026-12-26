# Out-of-context synthesis + placement + routing for an Artix-7 (XC7A35T-1).
# Usage: vivado -mode batch -source syn/synth.tcl
set part xc7a35tcpg236-1
set coef [exec python -c "print(open('vectors/fir_coeffs.vh').read().split(\"'h\")[1].split(';')[0])"]
set hbc  [exec python -c "print(open('vectors/hb_coeffs.vh').read().split(\"'h\")[1].split(';')[0])"]
foreach {top params} [list \
    fir_tdf    [list COEFFS 128'h$coef] \
    cordic_rot {} \
    nco        {} \
    cic_dec    {} \
    hb_dec     [list HC 108'h$hbc] ] {
    create_project -in_memory -part $part
    read_verilog [glob rtl/*.v]
    if {[llength $params]} {
        synth_design -top $top -part $part -mode out_of_context -generic [lindex $params 0]=[lindex $params 1]
    } else {
        synth_design -top $top -part $part -mode out_of_context
    }
    create_clock -period 4.0 -name clk [get_ports clk]
    opt_design; place_design; route_design
    report_utilization -file syn/${top}_util.rpt
    report_timing_summary -file syn/${top}_timing.rpt
    close_project
}
