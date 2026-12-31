module cbm2_8088 (
   input              clk_sys,
   input              clk_sdr,
   input              reset,
   input              pause,
   input              profile,
   input        [1:0] ramSize,
   input              dramon,
   input              tod,

   input        [7:0] cia_pa,
   input        [7:0] cia_pb,
   output       [7:0] cia_pa_in,
   output       [7:0] cia_pb_in,
   output             cia_flag_n,
   output logic       busy2_n,

   input              slot_start,
   input              slot_end,
   output             mem_ce,
   output logic       mem_we,
   output logic [24:0] mem_addr,
   output logic [7:0] mem_dout,
   input        [7:0] mem_din
);

// Ten half-cycles per 96 SDRAM clocks give the Business models a 5 MHz 8088.
logic [5:0] cpu_phase;
logic cpu_clk;

(* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
logic [1:0] reset_sdr = '1;
(* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
logic [1:0] pause_sdr;
(* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
logic [2:0] irq_meta, irq_sdr;

always_ff @(posedge clk_sdr) begin
   reset_sdr <= {reset_sdr[0], reset};
   pause_sdr <= {pause_sdr[0], pause};
   irq_meta <= {cia_pb[7], tod, ~cia_pb[6]};
   irq_sdr <= irq_meta;

   if (reset_sdr[1]) begin
      cpu_phase <= 0;
      cpu_clk <= 0;
   end
   else if (!pause_sdr[1]) begin
      if (cpu_phase + 6'd5 >= 6'd48) begin
         cpu_phase <= cpu_phase + 6'd5 - 6'd48;
         cpu_clk <= ~cpu_clk;
      end
      else cpu_phase <= cpu_phase + 6'd5;
   end
end

wire [19:0] cpu_addr;
wire [7:0] cpu_din, cpu_dout;
wire io, rd_n, wr_n, inta_n, intr, ready;

cbm2_8088_bus cpu (
   .clk(clk_sdr),
   .cpu_clk(cpu_clk),
   .reset(reset_sdr[1]),
   .ready(ready),
   .intr(intr),
   .addr(cpu_addr),
   .din(cpu_din),
   .dout(cpu_dout),
   .io(io),
   .rd_n(rd_n),
   .wr_n(wr_n),
   .inta_n(inta_n)
);

wire pic_port = io && cpu_addr[7:5] == 3'd0;
wire tpi_port = io && cpu_addr[7:5] == 3'd1;
wire bus_strobe = !rd_n || !wr_n;
wire sys_access = inta_n && bus_strobe && (!io || tpi_port);
wire [7:0] pic_data;

KF8259 pic (
   .clock(clk_sdr),
   .reset(reset_sdr[1]),
   .chip_select_n(!(pic_port && inta_n)),
   .read_enable_n(rd_n),
   .write_enable_n(wr_n),
   .address(cpu_addr[0]),
   .data_bus_in(cpu_dout),
   .data_bus_out(pic_data),
   .data_bus_io(),
   .slave_program_n(1'b1),
   .cascade_in(3'b000),
   .cascade_out(),
   .cascade_io(),
   .buffer_enable(),
   .slave_program_or_enable_buffer(),
   .interrupt_acknowledge_n(inta_n),
   .interrupt_to_cpu(intr),
   .interrupt_request({irq_sdr[2], 4'b0000, irq_sdr[1], 1'b0, irq_sdr[0]})
);

typedef enum logic [1:0] { CPU_IDLE, CPU_POST, CPU_WAIT, CPU_DONE } cpu_state_t;
cpu_state_t cpu_state;

logic request, response;
logic [19:0] request_addr;
logic [7:0] request_data, response_data, cpu_result;
logic request_io, request_we;

(* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
logic [1:0] response_sdr;
(* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
logic [1:0] request_sys;

assign ready = !pause_sdr[1] && (!sys_access || cpu_state == CPU_DONE);
assign cpu_din = (!inta_n || pic_port) ? pic_data
                : sys_access ? cpu_result : 8'hFF;

always_ff @(posedge clk_sdr) begin
   if (reset_sdr[1]) begin
      response_sdr <= 0;
      request <= 0;
      cpu_state <= CPU_IDLE;
      cpu_result <= 8'hFF;
   end
   else begin
      response_sdr <= {response_sdr[0], response};
      case (cpu_state)
         CPU_IDLE: if (sys_access && !pause_sdr[1]) begin
            request_addr <= cpu_addr;
            request_io <= io;
            request_we <= !wr_n;
            cpu_state <= CPU_POST;
         end
         CPU_POST: begin
            // Allow the multiplexed bus to switch from address to data.
            request_data <= cpu_dout;
            request <= ~request;
            cpu_state <= CPU_WAIT;
         end
         CPU_WAIT: if (response_sdr[1] == request) begin
            cpu_result <= response_data;
            cpu_state <= CPU_DONE;
         end
         CPU_DONE: if (!bus_strobe) cpu_state <= CPU_IDLE;
      endcase
   end
end

typedef enum logic [1:0] { BUS_IDLE, BUS_TPI, BUS_MEM, BUS_ACCESS } bus_state_t;
bus_state_t bus_state;

wire pending = request_sys[1] != response;
wire tpi_select = bus_state == BUS_IDLE && pending && request_io && !pause && !reset;
wire [7:0] tpi_data;
wire [7:0] tpi_pa, tpi_pb, tpi_pc;
wire [3:0] ipc_pb = cia_pb[5:2] & tpi_pb[5:2];
wire [1:0] busy = {busy2_n, !(dramon && busy2_n)};
logic old_pc5;

assign cia_pa_in = cia_pa & tpi_pa;
assign cia_pb_in = {cia_pb[7:6], ipc_pb, busy};
assign cia_flag_n = tpi_pb[6];

mos_tpi #(.MODEL(0)) u16 (
   .clk(clk_sys),
   .res_n(!reset),
   .cs_n(!tpi_select),
   .rw(!request_we),
   .rs(request_addr[2:0]),
   .db_in(request_data),
   .db_out(tpi_data),
   .pa_in(cia_pa_in),
   .pa_out(tpi_pa),
   .pa_oe(),
   .pb_in({tpi_pb[7:6], ipc_pb, busy}),
   .pb_out(tpi_pb),
   .pb_oe(),
   .pc_in(tpi_pc),
   .pc_out(tpi_pc),
   .pc_oe()
);

always_ff @(posedge clk_sys) begin
   if (reset) begin
      busy2_n <= 1;
      old_pc5 <= 1;
   end
   else if (!pause) begin
      old_pc5 <= tpi_pc[5];
      if (!cia_pb[6]) busy2_n <= 0;
      else if (tpi_pc[5] && !old_pc5) busy2_n <= 1;
   end
end

wire [3:0] address_bank = request_addr[19:16];
wire select_rom = busy2_n || address_bank == 4'hF;
wire [3:0] last_dram_bank = ramSize == 0 ? 4'd2 : ramSize == 1 ? 4'd4 : 4'd14;
wire [3:0] dram_bank = address_bank + 1'b1;
wire select_dram = !select_rom && address_bank < last_dram_bank;

assign mem_ce = slot_start && bus_state == BUS_MEM;

always_ff @(posedge clk_sys) begin
   if (reset) begin
      request_sys <= 0;
      response <= 0;
      response_data <= 8'hFF;
      bus_state <= BUS_IDLE;
      mem_we <= 0;
      mem_addr <= 0;
      mem_dout <= 0;
   end
   else begin
      // Each sender holds its payload until the reply toggle comes back.
      request_sys <= {request_sys[0], request};
      case (bus_state)
         BUS_IDLE: if (pending && !pause) begin
            if (request_io) bus_state <= BUS_TPI;
            else if (select_dram || (select_rom && !request_we)) begin
               mem_addr <= select_rom ? {8'h80, profile, 4'hB, request_addr[11:0]}
                                      : {5'b00000, dram_bank, request_addr[15:0]};
               mem_we <= request_we;
               mem_dout <= request_data;
               bus_state <= BUS_MEM;
            end
            else begin
               response_data <= 8'hFF;
               response <= request_sys[1];
            end
         end
         BUS_TPI: begin
            response_data <= tpi_data;
            response <= request_sys[1];
            bus_state <= BUS_IDLE;
         end
         BUS_MEM: if (slot_start) bus_state <= BUS_ACCESS;
         BUS_ACCESS: if (slot_end) begin
            response_data <= mem_din;
            response <= request_sys[1];
            bus_state <= BUS_IDLE;
         end
      endcase
   end
end

endmodule
