`timescale 1ns/1ps
module i8088_bus_tb;
   bit passed;
   bit clk, reset = 1;
   int ticks, writes;
   wire [19:0] addr;
   wire [7:0] data;
   wire io, wr_n, rd_n;
   bit [7:0] rom[0:255];

   cbm2_8088_bus cpu (
      .clk(clk), .cpu_clk(ticks % 20 < 10), .reset(reset),
      .ready(1'b1), .intr(1'b0), .addr(addr),
      .din(rom[addr[7:0]]), .dout(data), .io(io), .wr_n(wr_n), .inta_n(), .rd_n(rd_n)
   );

   always #5 clk = ~clk;
   always @(negedge clk) ticks++;

   initial begin
      // FFFF:0000 -> F000:0000
      rom[240:244] = '{8'hEA, 0, 0, 0, 8'hF0};
      rom[0:14] = '{
         8'hB8, 8'h40, 0, 8'h8E, 8'hD8, // DS = 0040
         8'hB8, 8'hCD, 8'hAB,           // AX = ABCD
         8'hA3, 8'hFF, 8'hFB,           // MOV [FBFF],AX
         8'hA3, 8'hFF, 8'hFF,           // MOV [FFFF],AX
         8'hF4                          // HLT
      };
      repeat (128) @(negedge clk);
      reset = 0;
      // Reset during the first fetch at both CPU clock levels.
      for (int phase = 0; phase < 20; phase++) begin
         @(negedge rd_n);
         if (addr !== 20'hFFFF0) $fatal(1, "Bad reset address %h", addr);
         repeat (phase+1) @(negedge clk);
         reset = 1;
         repeat (2) @(negedge clk);
         reset = 0;
      end
      repeat (10000) @(posedge clk);
      if (writes != 4) $fatal(1, "Expected four byte writes, got %0d", writes);
      passed = 1;
      $display("PASS mid-fetch reset, segmented word writes and HLT");
      $finish;
   end

   initial #200000 $fatal(1, "Bus test timeout");

   always @(negedge wr_n) if (!reset) begin
      repeat (2) @(negedge clk);
      if (io) $fatal(1, "Unexpected I/O write at %h", addr);
      case (writes)
         0: if ({addr,data} !== 28'h0FFFFCD) $fatal(1, "Bad first low byte");
         1: if ({addr,data} !== 28'h10000AB) $fatal(1, "Lost physical address carry");
         2: if ({addr,data} !== 28'h103FFCD) $fatal(1, "Bad second low byte");
         3: if ({addr,data} !== 28'h00400AB) $fatal(1, "Offset failed to wrap");
         default: $fatal(1, "Unexpected extra write at %h", addr);
      endcase
      writes++;
   end
endmodule
