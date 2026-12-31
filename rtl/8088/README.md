# 8088, 8288 and 8259A cores

Imported from [MiSTer-devel/PCXT_MiSTer at `bd02ffabf1f45bf4a19efbfd482f86188229c67d`](https://github.com/MiSTer-devel/PCXT_MiSTer/tree/bd02ffabf1f45bf4a19efbfd482f86188229c67d).

- The MCL86 adder, maximum-mode bus interface, execution unit, and microcode ROM come from upstream `rtl/8088/`. The `i8088` wrapper comes from `rtl/8088/wrappers/`. See [LICENSE.MCL86](LICENSE.MCL86) and the HDL license headers.
- The KF8288 bus controller comes from upstream `rtl/KFPC-XT/HDL/KF8288/HDL/`. See [LICENSE.KF8288](LICENSE.KF8288).
- The KF8259 modules and package come from upstream `rtl/KFPC-XT/HDL/KF8259/HDL/`. See [KF8259/LICENSE](KF8259/LICENSE) for the upstream license.

`8088.qip` registers the HDL, PIC include directory, and microcode image.
Both `$readmemh` calls use `rtl/8088/mcl86_ucode.mem` relative to the project root.

On Commodore schematic 326235, sheet 1, U1 pin 33 (MN/MX#) is grounded. This selects maximum mode. U9 is the 8288 bus controller. The [PCXT top level](https://github.com/MiSTer-devel/PCXT_MiSTer/blob/bd02ffabf1f45bf4a19efbfd482f86188229c67d/PCXT.sv#L2247) uses the same CPU configuration. Our `cbm2_8088_bus.sv` latches the multiplexed address on ALE and uses the 8288's early write strobes to allow wait states for shared RAM.

## Simulation

Run ModelSim from the project root. Replace the two paths with the extracted D80 files from [Steve Gray's board page](http://cbmsteve.ca/8088/index.html).

```sh
vsim -c -do "do rtl/8088/TESTBENCH/run.do /path/msdos125.d80 /path/cpm8611.d80"
```

The CPU test checks word stores across a physical bank boundary and a segment boundary, then checks that HLT produces no writes.
The board test reads U14 from the B7x0 bundle and preloads the sectors each disk loader places in bank 1. It emulates the host side of the handshake and checks ownership, IPC command 18h and four reply bytes. Testing the 6509 loader and IEEE drive requires a full system boot.
