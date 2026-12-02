# Custom Heterogeneous SoC

A custom heterogeneous System-on-Chip (SoC) designed and developed using SystemVerilog, integrating multiple processing units with shared memory and an interconnect system.

The project demonstrates modular RTL design, hardware integration, and functional verification of a simplified heterogeneous computing architecture.

## Project Overview

This SoC integrates three different processing units — CPU, GPU, and NPU — into a unified architecture. Each processing unit performs its respective computational operations while utilizing shared SRAM memory and a common BUS subsystem for data communication.

The design is developed as a modular RTL project, with individual hardware components integrated into a top-level SoC module.

## Architecture

```text
                  CUSTOM HETEROGENEOUS SoC
        +------------------------------------------+
        |                                          |
        |    +---------+   +---------+   +-------+ |
        |    |   CPU   |   |   GPU   |   |  NPU  | |
        |    +----+----+   +----+----+   +---+---+ |
        |         |             |            |     |
        |    +----+-------------+------------+--+  |
        |    |          BUS INTERCONNECT       |  |
        |    +----------------+----------------+  |
        |                     |                   |
        |              +------+-------+           |
        |              |  Shared SRAM |           |
        |              |    Memory    |           |
        |              +--------------+           |
        |                                          |
        +------------------------------------------+
```

## Hardware Modules

| Module | Description |
|---|---|
| ALU | Performs arithmetic and logical operations on input operands. |
| CPU | Represents the general-purpose processing unit for executing computational operations. |
| GPU | Represents a processing unit designed for parallel-style computational workloads. |
| NPU | Represents a processing unit for neural-network-oriented computations. |
| Shared SRAM | Provides shared on-chip memory for storing and accessing data. |
| BUS Interconnect | Enables communication and data transfer between processing units and shared memory. |
| SoC Top Module | Integrates the individual hardware modules into a complete SoC architecture. |

## Key Features

- Heterogeneous architecture integrating CPU, GPU, and NPU processing units.
- Modular RTL design using SystemVerilog.
- Shared SRAM memory subsystem.
- BUS-based communication between processing units and memory.
- Top-level integration of individual hardware modules.
- Simulation-based functional verification using a SystemVerilog testbench.
- Waveform analysis for debugging and observing signal behavior.

## Tools and Technologies

| Tool / Technology | Purpose |
|---|---|
| SystemVerilog | RTL design and testbench development |
| Icarus Verilog | RTL compilation and simulation |
| GTKWave | Simulation waveform visualization |
| Ubuntu Linux | Development and simulation environment |
| Git and GitHub | Version control and project documentation |




## Simulation and Verification

The project is simulated using Icarus Verilog, with GTKWave used to inspect signal transitions and verify the behavior of the integrated design.

The testbench applies input stimulus to the SoC and observes the resulting outputs. Waveform dumping is enabled to support debugging and functional analysis. 

Designed and Developed by P.N.V.S.Hemanth
