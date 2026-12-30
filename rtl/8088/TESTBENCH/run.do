onerror {quit -code 1 -force}
onbreak {resume}
file mkdir simulation
if {![file isdirectory simulation/work]} {vlib simulation/work}
vlog -work simulation/work -sv -mfcu -timescale 1ns/1ps +incdir+rtl/8088/KF8259 rtl/8088/KF8259/*.sv rtl/8088/*.sv rtl/mos_tpi.sv rtl/cbm2_8088.sv rtl/8088/TESTBENCH/*.sv

vsim -onfinish stop -lib simulation/work i8088_bus_tb
run -all
if {![examine -radix unsigned /i8088_bus_tb/passed]} {quit -code 1 -force}
quit -sim
vsim -onfinish stop -lib simulation/work cbm2_8088_tb +dos "+disk=$1"
run -all
if {![examine -radix unsigned /cbm2_8088_tb/passed]} {quit -code 1 -force}
quit -sim
vsim -onfinish stop -lib simulation/work cbm2_8088_tb "+disk=$2"
run -all
if {![examine -radix unsigned /cbm2_8088_tb/passed]} {quit -code 1 -force}
quit -force
