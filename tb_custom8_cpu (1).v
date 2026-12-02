// =============================================================================
// Self-checking testbench for Custom-8 (8-bit CPU)
// Loads a test program into instruction memory, runs until HLT, then checks
// registers, flags and data memory. Dumps tb_custom8_cpu.vcd for GTKWave.
// =============================================================================
`timescale 1ns/1ps

module tb_custom8_cpu;
    // opcodes (must match custom8_cpu.v)
    localparam [4:0] OP_NOP = 5'h00;
    localparam [4:0] OP_MOV = 5'h01;
    localparam [4:0] OP_LDI = 5'h02;
    localparam [4:0] OP_ADD = 5'h03;
    localparam [4:0] OP_SUB = 5'h04;
    localparam [4:0] OP_AND = 5'h05;
    localparam [4:0] OP_OR = 5'h06;
    localparam [4:0] OP_XOR = 5'h07;
    localparam [4:0] OP_NOT = 5'h08;
    localparam [4:0] OP_INC = 5'h09;
    localparam [4:0] OP_DEC = 5'h0A;
    localparam [4:0] OP_SHL = 5'h0B;
    localparam [4:0] OP_SHR = 5'h0C;
    localparam [4:0] OP_CMP = 5'h0D;
    localparam [4:0] OP_ADDI = 5'h0E;
    localparam [4:0] OP_JMP = 5'h0F;
    localparam [4:0] OP_JZ = 5'h10;
    localparam [4:0] OP_JNZ = 5'h11;
    localparam [4:0] OP_JC = 5'h12;
    localparam [4:0] OP_LD = 5'h13;
    localparam [4:0] OP_ST = 5'h14;
    localparam [4:0] OP_HLT = 5'h1F;
    reg clk = 0, rst = 1;
    wire [7:0] imem_addr, dmem_addr, dmem_wdata;
    wire dmem_we, halted;
    reg  [7:0] imem [0:255];
    reg  [7:0] dmem [0:255];
    wire [7:0] imem_data = imem[imem_addr];
    wire [7:0] dmem_rdata = dmem[dmem_addr];

    custom8_cpu uut (.clk(clk), .rst(rst),
                     .imem_addr(imem_addr), .imem_data(imem_data),
                     .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata),
                     .dmem_rdata(dmem_rdata), .dmem_we(dmem_we), .halted(halted));

    always #5 clk = ~clk;                       // 100 MHz

    always @(posedge clk) if (dmem_we) dmem[dmem_addr] <= dmem_wdata;

    // ---------------- program assembler helpers ----------------
    integer pa, k, errors, checks;
    task emit(input [4:0] op, input [2:0] rd, input [7:0] b1);
        begin imem[pa] = {op, rd}; imem[pa+1] = b1; pa = pa + 2; end
    endtask

    task check8(input [255:0] name, input [7:0] got, input [7:0] exp);
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("FAIL  %-10s got=%02h expected=%02h", name, got, exp);
            end else
                $display("ok    %-10s = %02h", name, got);
        end
    endtask

    // ---------------- test program ----------------
    integer loop_addr;
    initial begin
        for (k = 0; k < 256; k = k + 1) begin imem[k] = 8'h00; dmem[k] = 8'h00; end
        pa = 0; errors = 0; checks = 0;

        // arithmetic + store
        emit(OP_LDI, 3'd0, 8'd10);        // R0 = 10
        emit(OP_LDI, 3'd1, 8'd3);         // R1 = 3
        emit(OP_MOV, 3'd2, 8'd0);         // R2 = R0          (rs = R0)
        emit(OP_ADD, 3'd2, 8'd1);         // R2 = 13
        emit(OP_ST,  3'd2, 8'h10);        // dmem[0x10] = 13
        emit(OP_SUB, 3'd2, 8'd1);         // R2 = 10
        // logic
        emit(OP_LDI, 3'd3, 8'hF0);        // R3 = F0
        emit(OP_LDI, 3'd4, 8'h3C);        // R4 = 3C
        emit(OP_MOV, 3'd5, 8'd3);
        emit(OP_AND, 3'd5, 8'd4);         // R5 = 30
        emit(OP_MOV, 3'd6, 8'd3);
        emit(OP_OR,  3'd6, 8'd4);         // R6 = FC
        emit(OP_MOV, 3'd7, 8'd3);
        emit(OP_XOR, 3'd7, 8'd4);         // R7 = CC
        // loop: sum = 5+4+3+2+1
        emit(OP_LDI, 3'd0, 8'd0);         // R0 = 0 (sum)
        emit(OP_LDI, 3'd1, 8'd5);         // R1 = 5 (counter)
        loop_addr = pa;
        emit(OP_ADD, 3'd0, 8'd1);         // R0 += R1
        emit(OP_DEC, 3'd1, 8'd0);         // R1 -= 1
        emit(OP_JNZ, 3'd0, loop_addr);    // repeat while R1 != 0   -> R0 = 15
        emit(OP_SHL, 3'd0, 8'd0);         // R0 = 30
        emit(OP_LD,  3'd2, 8'h10);        // R2 = dmem[0x10] = 13
        // JZ test (taken, so LDI R5,EE is skipped)
        emit(OP_LDI, 3'd3, 8'd7);
        emit(OP_LDI, 3'd4, 8'd7);
        emit(OP_CMP, 3'd3, 8'd4);         // Z = 1
        emit(OP_JZ,  3'd0, pa + 4);
        emit(OP_LDI, 3'd5, 8'hEE);        // skipped
        // JC test (1 - 2 borrows, so LDI R6,EE is skipped)
        emit(OP_LDI, 3'd6, 8'd1);
        emit(OP_LDI, 3'd7, 8'd2);
        emit(OP_CMP, 3'd6, 8'd7);         // C = 1, N = 1
        emit(OP_JC,  3'd0, pa + 4);
        emit(OP_LDI, 3'd6, 8'hEE);        // skipped
        emit(OP_HLT, 3'd0, 8'd0);
    end

    // ---------------- run + check ----------------
    initial begin
        $dumpfile("tb_custom8_cpu.vcd");
        $dumpvars(0, tb_custom8_cpu);
        repeat (4) @(posedge clk);
        rst = 0;

        fork : run
            begin wait (halted); disable run; end
            begin #20000; $display("FAIL  timeout: CPU never halted"); errors = errors + 1; disable run; end
        join
        repeat (2) @(posedge clk);

        $display("---- final state ----");
        check8("R0 (30)",  uut.u_rf.regs[0], 8'h1E);
        check8("R1 (0)",   uut.u_rf.regs[1], 8'h00);
        check8("R2 (LD)",  uut.u_rf.regs[2], 8'h0D);
        check8("R3",       uut.u_rf.regs[3], 8'h07);
        check8("R4",       uut.u_rf.regs[4], 8'h07);
        check8("R5 (AND)", uut.u_rf.regs[5], 8'h30);   // 0xEE would mean JZ failed
        check8("R6",       uut.u_rf.regs[6], 8'h01);   // 0xEE would mean JC failed
        check8("R7",       uut.u_rf.regs[7], 8'h02);
        check8("dmem[10]", dmem[8'h10],      8'h0D);
        check8("flag C",   {7'b0, uut.flag_c}, 8'h01);
        check8("flag N",   {7'b0, uut.flag_n}, 8'h01);
        check8("flag Z",   {7'b0, uut.flag_z}, 8'h00);

        $display("----------------------");
        if (errors == 0) $display("PASS: %0d/%0d checks passed", checks, checks);
        else             $display("FAIL: %0d of %0d checks failed", errors, checks);
        $finish;
    end

    // execution trace
    always @(posedge clk)
        if (!rst && uut.u_cu.state == 2'd2)
            $display("t=%0t  PC=%02h  op=%02h rd=R%0d b1=%02h", $time, imem_addr - 8'd2, uut.op, uut.rd, uut.ir1);
endmodule
