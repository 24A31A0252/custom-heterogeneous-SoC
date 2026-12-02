`timescale 1ns/1ps

module testbench;

    logic clk = 0;
    logic rst_n = 0;

    logic [7:0] cpu_a, cpu_b;
    logic [2:0] cpu_op;
    logic [7:0] cpu_result;

    logic [7:0] gpu_a, gpu_b;
    logic [7:0] gpu_result;

    logic [7:0] npu_a, npu_b;
    logic [15:0] npu_result;

    logic cpu_req, cpu_we;
    logic [3:0] cpu_addr;
    logic [7:0] cpu_wdata;
    logic cpu_ready;
    logic [7:0] cpu_rdata;

    logic gpu_req, gpu_we;
    logic [3:0] gpu_addr;
    logic [7:0] gpu_wdata;
    logic gpu_ready;
    logic [7:0] gpu_rdata;

    logic npu_req, npu_we;
    logic [3:0] npu_addr;
    logic [7:0] npu_wdata;
    logic npu_ready;
    logic [7:0] npu_rdata;

    custom_soc DUT (
        .clk(clk),
        .rst_n(rst_n),

        .cpu_a(cpu_a),
        .cpu_b(cpu_b),
        .cpu_op(cpu_op),
        .cpu_result(cpu_result),

        .gpu_a(gpu_a),
        .gpu_b(gpu_b),
        .gpu_result(gpu_result),

        .npu_a(npu_a),
        .npu_b(npu_b),
        .npu_result(npu_result),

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

    always #5 clk = ~clk;

    initial begin
        $dumpfile("soc.vcd");
        $dumpvars(0, testbench);

        $display("Starting SoC testbench...");

        cpu_a = 10;
        cpu_b = 5;
        cpu_op = 3'b000;

        gpu_a = 4;
        gpu_b = 3;

        npu_a = 6;
        npu_b = 7;

        cpu_req = 0;
        cpu_we = 0;
        cpu_addr = 0;
        cpu_wdata = 0;

        gpu_req = 0;
        gpu_we = 0;
        gpu_addr = 0;
        gpu_wdata = 0;

        npu_req = 0;
        npu_we = 0;
        npu_addr = 0;
        npu_wdata = 0;

        #10 rst_n = 1;

        #10;

        $display("CPU ALU result = %0d", cpu_result);
        $display("GPU result     = %0d", gpu_result);
        $display("NPU result     = %0d", npu_result);

        if (cpu_result !== 15)
            $display("CPU ALU TEST FAILED");
        else
            $display("CPU ALU TEST PASSED");

        if (gpu_result !== 16)
            $display("GPU TEST FAILED");
        else
            $display("GPU TEST PASSED");

        if (npu_result !== 42)
            $display("NPU TEST FAILED");
        else
            $display("NPU TEST PASSED");

        $display("SoC simulation completed.");

        #10;
        $finish;
    end

endmodule
