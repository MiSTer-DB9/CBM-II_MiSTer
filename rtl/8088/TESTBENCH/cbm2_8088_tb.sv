`timescale 1ns/1ps
module cbm2_8088_tb;
   bit passed;
   bit clk_sys, clk_sdr, reset = 1, dramon = 1;
   always #13.889 clk_sys = ~clk_sys;
   always #5.208 clk_sdr = ~clk_sdr;

   int slot = 0;
   wire slot_start = slot == 8;
   wire slot_end = slot == 11;
   wire ce, we, flag_n, busy2_n;
   wire [24:0] addr;
   wire [7:0] dout, pa_in, pb_in;
   logic [7:0] din;
   bit [7:0] cia_pb = 8'hF7;
   bit [7:0] cia_pa = 8'hFF;
   logic [7:0] rom [0:4095];
   bit [7:0] ram [0:131071];

   cbm2_8088 dut (
      .clk_sys(clk_sys), .clk_sdr(clk_sdr), .reset(reset), .pause(1'b0),
      .profile(1'b1), .ramSize(2'd0), .dramon(dramon), .tod(1'b0),
      .cia_pa(cia_pa), .cia_pb(cia_pb), .cia_pa_in(pa_in), .cia_pb_in(pb_in),
      .cia_flag_n(flag_n), .busy2_n(busy2_n), .slot_start(slot_start),
      .slot_end(slot_end), .mem_ce(ce), .mem_we(we), .mem_addr(addr),
      .mem_dout(dout), .mem_din(din)
   );

   initial begin : check_cpu_clock
      int ticks;
      logic level;
      @(posedge dut.cpu_clk);
      @(negedge clk_sdr);
      repeat (100) begin
         ticks = 0;
         repeat (10) begin
            int width;
            width = 0;
            level = dut.cpu_clk;
            do begin
               @(negedge clk_sdr);
               width++;
            end while (dut.cpu_clk === level);
            if (width != 9 && width != 10) $fatal(1, "8088 half-cycle lasted %0d ticks", width);
            ticks += width;
         end
         if (ticks != 96) $fatal(1, "Five 8088 cycles took %0d SDRAM ticks", ticks);
      end
      $display("PASS 500 CPU cycles in 9600 SDRAM ticks (5 MHz)");
   end

   always @(posedge clk_sys) begin
      slot <= slot == 17 ? 0 : slot + 1;
      if (ce) begin
         if (addr[24:12] == 13'h101B) begin
            if (we) $fatal(1, "Write to U14");
            din <= rom[addr[11:0]];
         end
         else if (addr[24:16] == 9'd1 || addr[24:16] == 9'd2) begin
            if (busy2_n) $fatal(1, "DRAM access without grant");
            din <= ram[addr[16:0] ^ 17'h10000];
            if (we) ram[addr[16:0] ^ 17'h10000] <= dout;
         end
         else $fatal(1, "Unmapped SDRAM address %h", addr);
      end
   end

   task automatic load_bank1_sectors(input int fd, sector, count, page);
      if ($fseek(fd, sector * 256, 0) != 0 ||
          $fread(ram, fd, page * 256, count * 256) != count * 256)
         $fatal(1, "Cannot read boot sectors at block %0d", sector);
   endtask

   task automatic acknowledge;
      @(negedge clk_sys);
      cia_pb[3] = 1;
      wait (!pb_in[2]);
      @(negedge clk_sys);
      cia_pb[3] = 0;
   endtask

   string image;
   int buffer_addr;
   integer fd;
   initial begin
      fd = $fopen("releases/boot2.rom", "rb");
      if (!fd || $fseek(fd, 'hB000, 0) != 0 || $fread(rom, fd) != 4096)
         $fatal(1, "Missing U14 in B7x0 bundle");
      $fclose(fd);
      if (!$value$plusargs("disk=%s", image)) $fatal(1, "Pass +disk=<D80 path>");
      fd = $fopen(image, "rb");
      if (!fd) $fatal(1, "Cannot open %s", image);
      if ($test$plusargs("dos")) begin
         buffer_addr = 'h44A;
         load_bank1_sectors(fd, 21, 2, 0);
         load_bank1_sectors(fd, 29, 23, 2);
         load_bank1_sectors(fd, 58, 23, 25);
         load_bank1_sectors(fd, 87, 6, 48);
      end
      else begin
         buffer_addr = 'h295A;
         load_bank1_sectors(fd, 3, 1, 0);
         load_bank1_sectors(fd, 4, 53, 4);
      end
      $fclose(fd);

      repeat (128) @(negedge clk_sdr);
      reset = 0;
      repeat (18000) @(negedge clk_sys);
      if (pb_in[1:0] !== 2'b10) $fatal(1, "6509 should own DRAM");
      dramon = 0;
      @(negedge clk_sys);
      if (pb_in[1:0] !== 2'b11) $fatal(1, "6509 failed to release DRAM");
      cia_pb[6] = 0;
      repeat (216) @(negedge clk_sys);
      cia_pb[6] = 1;
      if (pb_in[1:0] !== 2'b01) $fatal(1, "8088 failed to take DRAM");
      @(negedge flag_n);
      if (pa_in !== 8'h18 || !pb_in[2]) $fatal(1, "Invalid IPC request %h %h", pa_in, pb_in);
      acknowledge();
      if (!$test$plusargs("dos")) repeat (6) begin
         wait (pb_in[2]);
         acknowledge();
      end
      for (int i = 0; i < 4; i++) begin
         wait (pb_in[2]);
         cia_pa = 8'hA0 + i;
         acknowledge();
         if (ram[buffer_addr+i] !== cia_pa) $fatal(1, "Reply byte %0d lost", i);
         cia_pa = 8'hFF;
      end
      passed = 1;
      $display("PASS %s sent IPC command 18 and received four bytes", image);
      $finish;
   end

   initial #2500000 $fatal(1, "Timed out waiting for IPC request");
endmodule
