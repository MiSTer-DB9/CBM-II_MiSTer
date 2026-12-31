module cbm2_8088_bus (
   input             clk,
   input             cpu_clk,
   input             reset,
   input             ready,
   input             intr,
   input       [7:0] din,
   output      [7:0] dout,
   output reg [19:0] addr,
   output            io,
   output            rd_n,
   output            wr_n,
   output            inta_n
);

wire [19:0] ad;
wire [2:0] status;
wire ale, ior_n, iow_n, memr_n, memw_n;
reg clk_d1, clk_d2;

// Match the edge detectors in the maximum-mode bus interface.
always @(posedge clk) begin
   clk_d1 <= cpu_clk;
   clk_d2 <= clk_d1;
   if (ale) addr <= ad;
end

i8088 cpu (
   .CORE_CLK(clk), .CLK(cpu_clk), .RESET(reset), .READY(ready),
   .INTR(intr), .NMI(1'b0), .ad_out(ad), .din(din), .dout(dout),
   .lock_n(), .s6_3_mux(), .s2_s0_out(status), .SEGMENT(), .biu_done(),
   .cycle_accrate(1'b1), .clock_cycle_counter_division_ratio(8'd0),
   .clock_cycle_counter_decrement_value(8'd1), .shift_read_timing(1'b0),
   .is8086(1'b0), .fake286_flags(1'b0),
   .word_read_request(), .word_write_request(), .data_bus_word_out(),
   .data_bus_word(16'd0), .word_access_possible(1'b0)
);

KF8288 u9 (
   .clock(clk), .reset(reset),
   .cpu_ce_posedge(clk_d1 && !clk_d2), .cpu_ce_negedge(!clk_d1 && clk_d2),
   .address_enable_n(1'b0), .command_enable(1'b1), .io_bus_mode(1'b0),
   .processor_status(status), .address_latch_enable(ale),
   .io_read_command_n(ior_n), .advanced_io_write_command_n(iow_n),
   .memory_read_command_n(memr_n), .advanced_memory_write_command_n(memw_n),
   .interrupt_acknowledge_n(inta_n),
   .io_write_command_n(), .memory_write_command_n(),
   .enable_io_command(), .enable_memory_command(),
   .direction_transmit_or_receive_n(), .data_enable(),
   .master_cascade_enable(), .peripheral_data_enable_n()
);

// Start writes in T2 so the shared memory bridge can extend READY.
assign io = !ior_n || !iow_n;
assign rd_n = ior_n && memr_n;
assign wr_n = iow_n && memw_n;

endmodule
