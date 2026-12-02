`timescale 1ns/1ps

module tb_npu_shared_soc;

    reg clk;
    reg rst_n;
    reg start;

    reg [7:0] input_addr;
    reg [7:0] weight_addr;
    reg [7:0] output_addr;
    reg [7:0] length;

    wire busy;
    wire done;

    integer errors;

    //================================================
    // TOP LEVEL DUT
    //================================================

    npu_shared_soc dut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .input_addr(input_addr),
        .weight_addr(weight_addr),
        .output_addr(output_addr),
        .length(length),
        .busy(busy),
        .done(done)
    );

    //================================================
    // CLOCK GENERATION
    //================================================

    always #5 clk = ~clk;

    //================================================
    // TEST TASK
    //================================================

    task run_test;
        input [31:0] expected;
        input [8*40-1:0] test_name;

        begin
            @(negedge clk);
            start = 1;

            @(negedge clk);
            start = 0;

            wait(done == 1);
            #1;

            $display("--------------------------------");
            $display("TEST: %0s", test_name);
            $display("OUTPUT: %0d",
                     dut.u_mem.mem[output_addr]);
            $display("EXPECTED: %0d", expected);

            if (dut.u_mem.mem[output_addr] === expected) begin
                $display("RESULT: PASS");
            end
            else begin
                $display("RESULT: FAIL");
                errors = errors + 1;
            end

            @(negedge clk);
        end
    endtask

    //================================================
    // MAIN TEST SEQUENCE
    //================================================

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_npu_shared_soc);

        clk = 0;
        rst_n = 0;
        start = 0;
        errors = 0;

        input_addr  = 8'd10;
        weight_addr = 8'd20;
        output_addr = 8'd30;
        length      = 8'd3;

        // RESET
        #20;
        rst_n = 1;

        //============================================
        // TEST 1: POSITIVE MAC RESULT
        //============================================

        // Inputs: 2, -3, 4
        dut.u_mem.mem[10] = 32'd2;
        dut.u_mem.mem[11] = -32'sd3;
        dut.u_mem.mem[12] = 32'd4;

        // Weights: 3, -5, 2
        dut.u_mem.mem[20] = 32'd3;
        dut.u_mem.mem[21] = -32'sd5;
        dut.u_mem.mem[22] = 32'd2;

        // Expected = 6 + 15 + 8 = 29
        run_test(32'd29, "POSITIVE MAC + RELU");

        //============================================
        // TEST 2: NEGATIVE MAC RESULT
        //============================================

        // Inputs: 2, 3, 4
        dut.u_mem.mem[10] = 32'd2;
        dut.u_mem.mem[11] = 32'd3;
        dut.u_mem.mem[12] = 32'd4;

        // Weights: -3, -5, -2
        dut.u_mem.mem[20] = -32'sd3;
        dut.u_mem.mem[21] = -32'sd5;
        dut.u_mem.mem[22] = -32'sd2;

        // Expected = -6 - 15 - 8 = -29
        // ReLU output = 0
        run_test(32'd0, "NEGATIVE MAC + RELU");

        //============================================
        // FINAL SUMMARY
        //============================================

        $display("");
        $display("================================");
        $display("      NPU SUBSYSTEM SUMMARY");
        $display("================================");

        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("FAILED TESTS = %0d", errors);

        $display("================================");

        $finish;
    end

endmodule
