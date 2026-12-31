derive_pll_clocks

# Preserve the startup Professional PAL clocks. pll_reconfig_manager selects
# one set of C0 (SDRAM), C1 (video) and C2 (system) frequencies at a time.
# Round VCO periods down to whole ps so the divider ratios remain exact.
foreach {index output ntsc business} {0 sdr 10.182 10.416  1 vid 15.273 13.888  2 sys 30.546 27.776} {
    set pin [get_pins -compatibility_mode [format {*|pll|pll_inst|altera_pll_i|*[%d].*|divclk} $index]]
    create_clock -add -name ntsc_$output -period $ntsc $pin
    create_clock -add -name b_$output -period $business $pin
}
set_clock_groups -exclusive -group [get_clocks {ntsc_sdr ntsc_vid ntsc_sys}]
set_clock_groups -exclusive -group [get_clocks {b_sdr b_vid b_sys}]
derive_clock_uncertainty

# The 8088 daughter board is held in reset on the P500. Exclude only the PIC
# endpoints from the two Professional SDRAM clocks.
set_false_path -from [get_clocks {*|pll|pll_inst|altera_pll_i|*[0].*|divclk ntsc_sdr}] -to {emu|main|board8088|pic|*}

# Bound first-stage synchronizers and held data to one fast clock. The
# receiver consumes the data only after the toggle crosses two stages.
set_max_delay 10.416 -from b_sdr -to {emu|main|board8088|request_sys[0]}
set_max_delay 10.416 -from b_sys -to {emu|main|board8088|reset_sdr[0] emu|main|board8088|pause_sdr[0] emu|main|board8088|irq_meta* emu|main|board8088|response_sdr[0]}
set_max_delay 10.416 -from {emu|main|board8088|request_addr* emu|main|board8088|request_data* emu|main|board8088|request_io emu|main|board8088|request_we} -to b_sys
set_max_delay 10.416 -from {emu|main|board8088|response_data*} -to b_sdr

# core specific constraints

set_multicycle_path -from {emu|main|*} -to {emu|sdram|*} -setup 3
set_multicycle_path -from {emu|main|*} -to {emu|sdram|*} -hold 2

set_false_path -to   {emu|sdram|*}
set_false_path -from {emu|sdram|*}

set_multicycle_path -to {*Hq2x*} -setup 2
set_multicycle_path -to {*Hq2x*} -hold 1
set_multicycle_path -from [get_clocks {*|pll|pll_inst|altera_pll_i|*[1].*|divclk ntsc_vid b_vid}] -to {ascal|*} -setup 2
set_multicycle_path -from [get_clocks {*|pll|pll_inst|altera_pll_i|*[1].*|divclk ntsc_vid b_vid}] -to {ascal|*} -hold 1
