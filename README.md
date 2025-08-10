# INTRODUCTION
This repository contains the source code related to the article **DynHaMo: Dynamic Hardware-based Monitoring dedicated to Attacks Detection**.

DynHaMo is a micro-decoding unit added to the RISC-V CVA6 core (https://github.com/openhwgroup/cva6, commit: 6eea97f60e21a386bcdd95bf505a43c99e4f95f4) and used to monitor the microarchitecture of the CVA6. DynHaMo is used in particular to detect CSCA or ROP attacks.

# ORGANIZATION OF THIS REPOSITORY

This repository is organised as follow: **src_dynhamo**: contains source code in systemverilog, **include**: contains headers to use dedicated macroinstructions in application code.

# ADD SOURCE CODE OF DYNHAMO TO CVA6 CORE
DynHaMo as been added to the CVA6 core as a dedicated pipeline stage DYNHAMO between the ID stage and the ISSUE stage.

# RUN TESTS
The CVA6 core enhanced with DynHaMo has been implemented on a Genesys II FPGA board running a Linux kernel (https://github.com/openhwgroup/cva6-sdk, commit: 176923f60efb9348dfa907412873dadbfd59319c).

Application code can be compiled using the dedicated toolchain (https://github.com/riscv-collab/riscv-gnu-toolchain, commit: cf485f70111a3c525931250a8c3f3294e6fcbcb1).
