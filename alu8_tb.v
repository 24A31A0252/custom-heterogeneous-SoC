// Self-checking testbench for alu8.v
// Run:  iverilog -o alu_tb alu8.v alu8_tb.v && vvp alu_tb
// View: gtkwave alu8.vcd
`timescale 1ns/1ps
module alu8_tb;
    reg        clk = 0, rst = 1;
    reg  [7:0] data_in = 0;
    reg        load_a = 0, load_b = 0, exec = 0, fb_en = 0;
    reg  [2:0] op = 0;
    wire [7:0] acc;
    wire       z, c, n, v;
    integer    errors = 0;

    alu8 dut (.clk(clk), .rst(rst), .data_in(data_in), .load_a(load_a),
              .load_b(load_b), .op(op), .exec(exec), .fb_en(fb_en),
              .acc(acc), .flag_z(z), .flag_c(c), .flag_n(n), .flag_v(v));

    always #5 clk = ~clk;

    // load A and B, run one operation, check result and flags
    task run;
        input [7:0] a_val, b_val;
        input [2:0] opcode;
        input [7:0] exp_acc;
        input       exp_z, exp_c, exp_n, exp_v;
        begin
            data_in = a_val; load_a = 1; @(posedge clk); #1; load_a = 0;
            data_in = b_val; load_b = 1; @(posedge clk); #1; load_b = 0;
            op = opcode;     exec = 1;   @(posedge clk); #1; exec = 0;
            if (acc !== exp_acc || z !== exp_z || c !== exp_c || n !== exp_n || v !== exp_v) begin
                errors = errors + 1;
                $display("FAIL op=%b A=%0d B=%0d -> acc=%0d ZCNV=%b%b%b%b (expected %0d %b%b%b%b)",
                         opcode, a_val, b_val, acc, z, c, n, v,
                         exp_acc, exp_z, exp_c, exp_n, exp_v);
            end else
                $display("PASS op=%b A=%3d B=%3d -> acc=%3d (0x%h)  Z=%b C=%b N=%b V=%b",
                         opcode, a_val, b_val, acc, acc, z, c, n, v);
        end
    endtask

    initial begin
        $dumpfile("alu8.vcd");
        $dumpvars(0, alu8_tb);
        repeat (2) @(posedge clk);
        rst = 0;

        //   A    B   op     acc   Z C N V
        run(8'd10,  8'd20,  3'b000, 8'd30,  0,0,0,0);   // ADD
        run(8'd200, 8'd100, 3'b000, 8'd44,  0,1,0,0);   // ADD with carry out (300-256)
        run(8'd127, 8'd1,   3'b000, 8'd128, 0,0,1,1);   // ADD signed overflow
        run(8'd255, 8'd1,   3'b000, 8'd0,   1,1,0,0);   // ADD wraps to zero
        run(8'd50,  8'd20,  3'b001, 8'd30,  0,1,0,0);   // SUB (C=1 means no borrow)
        run(8'd20,  8'd50,  3'b001, 8'd226, 0,0,1,0);   // SUB negative result
        run(8'd7,   8'd7,   3'b001, 8'd0,   1,1,0,0);   // SUB equal -> zero
        run(8'hF0,  8'h3C,  3'b010, 8'h30,  0,0,0,0);   // AND
        run(8'hF0,  8'h0F,  3'b011, 8'hFF,  0,0,1,0);   // OR
        run(8'hAA,  8'hFF,  3'b100, 8'h55,  0,0,0,0);   // XOR
        run(8'hA5,  8'h00,  3'b101, 8'h5A,  0,0,0,0);   // NOT A
        run(8'h81,  8'h00,  3'b110, 8'h02,  0,1,0,0);   // SHL (MSB shifted into C)
        run(8'h03,  8'h00,  3'b111, 8'h01,  0,1,0,0);   // SHR (LSB shifted into C)

        // accumulator feedback: ACC -> A, then ADD 5 repeatedly
        run(8'd10, 8'd5, 3'b000, 8'd15, 0,0,0,0);
        fb_en = 1; @(posedge clk); #1; fb_en = 0;        // A <= ACC (15)
        op = 3'b000; exec = 1; @(posedge clk); #1; exec = 0;
        if (acc !== 8'd20) begin errors = errors + 1; $display("FAIL feedback: acc=%0d (expected 20)", acc); end
        else $display("PASS feedback: 15 + 5 = %0d", acc);

        if (errors == 0) $display("\nALL TESTS PASSED");
        else             $display("\n%0d TEST(S) FAILED", errors);
        $finish;
    end
endmodule
