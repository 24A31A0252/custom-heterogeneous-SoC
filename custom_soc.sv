`timescale 1ns/1ps

//======================================================
// 1. ALU
//======================================================
module alu (
    input  logic [7:0] a, b,
    input  logic [2:0] op,
    output logic [7:0] result
);

    always_comb begin
        case (op)
            3'b000: result = a + b;
            3'b001: result = a - b;
            3'b010: result = a & b;
            3'b011: result = a | b;
            3'b100: result = a ^ b;
            3'b101: result = a << 1;
            3'b110: result = a >> 1;
            default: result = 8'h00;
        endcase
    end

endmodule


//======================================================
// 2. CPU
//======================================================
module cpu (
    input  logic [7:0] a, b,
    input  logic [2:0] op,
    output logic [7:0] result
);

    alu cpu_alu (
        .a(a),
        .b(b),
        .op(op),
        .result(result)
    );

endmodule


//======================================================
// 3. GPU
//======================================================
module gpu (
    input  logic [7:0] a, b,
    output logic [7:0] result
);

    // Simplified parallel-processing demonstration
    always_comb begin
        result = (a * b) + a;
    end

endmodule


//======================================================
// 4. NPU
//======================================================
module npu (
    input  logic [7:0] a, b,
    output logic [15:0] result
);

    // Simplified MAC operation
    always_comb begin
        result = a * b;
    end

endmodule


//======================================================
// 5. SHARED SRAM
//======================================================
module shared_sram (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        en,
    input  logic        we,
    input  logic [3:0]  addr,
    input  logic [7:0]  wdata,

    output logic [7:0]  rdata
);

    logic [7:0] mem [0:15];
    integer i;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rdata <= 8'h00;

            for (i = 0; i < 16; i = i + 1)
                mem[i] <= 8'h00;

        end else if (en) begin

            if (we)
                mem[addr] <= wdata;

            else
                rdata <= mem[addr];

        end
    end

endmodule


//======================================================
// 6. BUS SUBSYSTEM
//======================================================
module bus_subsystem (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        cpu_req,
    input  logic        cpu_we,
    input  logic [3:0]  cpu_addr,
    input  logic [7:0]  cpu_wdata,
    output logic        cpu_ready,
    output logic [7:0]  cpu_rdata,

    input  logic        gpu_req,
    input  logic        gpu_we,
    input  logic [3:0]  gpu_addr,
    input  logic [7:0]  gpu_wdata,
    output logic        gpu_ready,
    output logic [7:0]  gpu_rdata,

    input  logic        npu_req,
    input  logic        npu_we,
    input  logic [3:0]  npu_addr,
    input  logic [7:0]  npu_wdata,
    output logic        npu_ready,
    output logic [7:0]  npu_rdata
);

    logic        mem_en, mem_we;
    logic [3:0]  mem_addr;
    logic [7:0]  mem_wdata, mem_rdata;

    logic [1:0] owner;

    // Fixed-priority arbitration
    always_comb begin

        mem_en    = 1'b0;
        mem_we    = 1'b0;
        mem_addr  = 4'h0;
        mem_wdata = 8'h00;
        owner     = 2'b00;

        cpu_ready = 1'b0;
        gpu_ready = 1'b0;
        npu_ready = 1'b0;

        if (cpu_req) begin
            mem_en    = 1'b1;
            mem_we    = cpu_we;
            mem_addr  = cpu_addr;
            mem_wdata = cpu_wdata;
            cpu_ready = 1'b1;
            owner     = 2'b01;
        end

        else if (gpu_req) begin
            mem_en    = 1'b1;
            mem_we    = gpu_we;
            mem_addr  = gpu_addr;
            mem_wdata = gpu_wdata;
            gpu_ready = 1'b1;
            owner     = 2'b10;
        end

        else if (npu_req) begin
            mem_en    = 1'b1;
            mem_we    = npu_we;
            mem_addr  = npu_addr;
            mem_wdata = npu_wdata;
            npu_ready = 1'b1;
            owner     = 2'b11;
        end

    end

    shared_sram memory (
        .clk(clk),
        .rst_n(rst_n),
        .en(mem_en),
        .we(mem_we),
        .addr(mem_addr),
        .wdata(mem_wdata),
        .rdata(mem_rdata)
    );

    // Shared bus read-data routing
    always_comb begin
        cpu_rdata = 8'h00;
        gpu_rdata = 8'h00;
        npu_rdata = 8'h00;

        case (owner)
            2'b01: cpu_rdata = mem_rdata;
            2'b10: gpu_rdata = mem_rdata;
            2'b11: npu_rdata = mem_rdata;
            default: ;
        endcase
    end

endmodule


//======================================================
// 7. TOP-LEVEL SOC
//======================================================
module custom_soc (
    input logic clk,
    input logic rst_n,

    // CPU ALU inputs
    input logic [7:0] cpu_a,
    input logic [7:0] cpu_b,
    input logic [2:0] cpu_op,
    output logic [7:0] cpu_result,

    // GPU inputs
    input logic [7:0] gpu_a,
    input logic [7:0] gpu_b,
    output logic [7:0] gpu_result,

    // NPU inputs
    input logic [7:0] npu_a,
    input logic [7:0] npu_b,
    output logic [15:0] npu_result,

    // Shared bus master interfaces
    input logic cpu_req, cpu_we,
    input logic [3:0] cpu_addr,
    input logic [7:0] cpu_wdata,
    output logic cpu_ready,
    output logic [7:0] cpu_rdata,

    input logic gpu_req, gpu_we,
    input logic [3:0] gpu_addr,
    input logic [7:0] gpu_wdata,
    output logic gpu_ready,
    output logic [7:0] gpu_rdata,

    input logic npu_req, npu_we,
    input logic [3:0] npu_addr,
    input logic [7:0] npu_wdata,
    output logic npu_ready,
    output logic [7:0] npu_rdata
);

    cpu CPU (
        .a(cpu_a),
        .b(cpu_b),
        .op(cpu_op),
        .result(cpu_result)
    );

    gpu GPU (
        .a(gpu_a),
        .b(gpu_b),
        .result(gpu_result)
    );

    npu NPU (
        .a(npu_a),
        .b(npu_b),
        .result(npu_result)
    );

    bus_subsystem BUS (
        .clk(clk),
        .rst_n(rst_n),

        .cpu_req(cpu_req),
        .cpu_we(cpu_we),
        .cpu_addr(cpu_addr),
        .cpu_wdata(cpu_wdata),
        .cpu_ready(cpu_ready),
        .cpu_rdata(cpu_rdata),

        .gpu_req(gpu_req),
        .gpu_we(gpu_we),
        .gpu_addr(gpu_addr),
        .gpu_wdata(gpu_wdata),
        .gpu_ready(gpu_ready),
        .gpu_rdata(gpu_rdata),

        .npu_req(npu_req),
        .npu_we(npu_we),
        .npu_addr(npu_addr),
        .npu_wdata(npu_wdata),
        .npu_ready(npu_ready),
        .npu_rdata(npu_rdata)
    );

endmodule
