// =============================================================================
// Custom-8 : 8-bit CPU  (VLSI project)
// Blocks match the 3D die visualization:
//   1. register_file   - 8 x 8-bit GPRs (R0..R7), 2 read ports, 1 write port
//   2. alu             - arithmetic + logic sections, flags Z / C / N
//   3. control_unit    - instruction decoder + FSM (FETCH0 / FETCH1 / EXECUTE)
//   4. program_counter - 8-bit PC with increment and load (jump)
//   5. custom8_cpu     - instruction fetch / decode / execute datapath (top)
//
// Instruction format: every instruction is 2 bytes
//   byte0 = { op[4:0], rd[2:0] }
//   byte1 = rs[2:0] (register ops)  |  imm8 (LDI, ADDI)  |  addr8 (JMP/Jcc/LD/ST)
//
// External memories (instruction / data) are outside the core; see the testbench.
// =============================================================================
`timescale 1ns/1ps

// ---- opcodes and ALU operations ----
`define OP_NOP  5'h00
`define OP_MOV  5'h01   // rd = rs
`define OP_LDI  5'h02   // rd = imm
`define OP_ADD  5'h03   // rd = rd + rs
`define OP_SUB  5'h04   // rd = rd - rs
`define OP_AND  5'h05
`define OP_OR   5'h06
`define OP_XOR  5'h07
`define OP_NOT  5'h08   // rd = ~rd
`define OP_INC  5'h09
`define OP_DEC  5'h0A
`define OP_SHL  5'h0B
`define OP_SHR  5'h0C
`define OP_CMP  5'h0D   // flags = rd - rs, no write
`define OP_ADDI 5'h0E   // rd = rd + imm
`define OP_JMP  5'h0F   // pc = addr
`define OP_JZ   5'h10   // if Z
`define OP_JNZ  5'h11   // if !Z
`define OP_JC   5'h12   // if C (borrow after SUB/CMP)
`define OP_LD   5'h13   // rd = dmem[addr]
`define OP_ST   5'h14   // dmem[addr] = rd
`define OP_HLT  5'h1F
`define ALU_ADD  4'd0
`define ALU_SUB  4'd1
`define ALU_AND  4'd2
`define ALU_OR   4'd3
`define ALU_XOR  4'd4
`define ALU_NOT  4'd5
`define ALU_INC  4'd6
`define ALU_DEC  4'd7
`define ALU_SHL  4'd8
`define ALU_SHR  4'd9
`define ALU_PASS 4'd10  // result = B


// ---------------------------------------------------------------------------
// 1. Register file: R0..R7, asynchronous read, synchronous write
// ---------------------------------------------------------------------------
module register_file (
    input        clk,
    input        rst,
    input        we,
    input  [2:0] waddr,
    input  [7:0] wdata,
    input  [2:0] raddr_a,
    output [7:0] rdata_a,
    input  [2:0] raddr_b,
    output [7:0] rdata_b
);
    reg [7:0] regs [0:7];
    integer i;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            for (i = 0; i < 8; i = i + 1) regs[i] <= 8'h00;
        end else if (we) begin
            regs[waddr] <= wdata;
        end
    end
    assign rdata_a = regs[raddr_a];
    assign rdata_b = regs[raddr_b];
endmodule

// ---------------------------------------------------------------------------
// 2. ALU: arithmetic (ADD/SUB/INC/DEC/SHL/SHR) and logic (AND/OR/XOR/NOT)
//    c = carry out for ADD/INC, borrow for SUB/DEC/CMP, shifted-out bit for SHL/SHR
// ---------------------------------------------------------------------------
module alu (
    input  [7:0] a,
    input  [7:0] b,
    input  [3:0] op,
    output [7:0] y,
    output       c,
    output       z,
    output       n
);
    reg [8:0] t;
    always @(*) begin
        case (op)
            `ALU_ADD:  t = {1'b0, a} + {1'b0, b};
            `ALU_SUB:  t = {1'b0, a} - {1'b0, b};
            `ALU_AND:  t = {1'b0, a & b};
            `ALU_OR:   t = {1'b0, a | b};
            `ALU_XOR:  t = {1'b0, a ^ b};
            `ALU_NOT:  t = {1'b0, ~a};
            `ALU_INC:  t = {1'b0, a} + 9'd1;
            `ALU_DEC:  t = {1'b0, a} - 9'd1;
            `ALU_SHL:  t = {a, 1'b0};
            `ALU_SHR:  t = {a[0], 1'b0, a[7:1]};
            `ALU_PASS: t = {1'b0, b};
            default:   t = {1'b0, a};
        endcase
    end
    assign y = t[7:0];
    assign c = t[8];
    assign z = (t[7:0] == 8'h00);
    assign n = t[7];
endmodule

// ---------------------------------------------------------------------------
// 4. Program counter: increment or load a jump target
// ---------------------------------------------------------------------------
module program_counter (
    input        clk,
    input        rst,
    input        inc,
    input        load,
    input  [7:0] load_val,
    output reg [7:0] pc
);
    always @(posedge clk or posedge rst) begin
        if (rst)        pc <= 8'h00;
        else if (load)  pc <= load_val;
        else if (inc)   pc <= pc + 8'd1;
    end
endmodule

// ---------------------------------------------------------------------------
// 3. Control unit: FSM + instruction decoder
//    F0: fetch byte0 (ir0), F1: fetch byte1 (ir1), EX: execute, HALT: stop
// ---------------------------------------------------------------------------
module control_unit (
    input            clk,
    input            rst,
    input      [4:0] op,
    input            flag_z,
    input            flag_c,
    output reg       ir0_ld,
    output reg       ir1_ld,
    output reg       pc_inc,
    output reg       pc_load,
    output reg       rf_we,
    output reg       flags_we,
    output reg       dmem_we,
    output reg       src_imm,
    output reg       wb_mem,
    output reg [3:0] alu_op,
    output           halted
);
    localparam S_F0 = 2'd0, S_F1 = 2'd1, S_EX = 2'd2, S_HALT = 2'd3;
    reg [1:0] state;
    assign halted = (state == S_HALT);

    always @(posedge clk or posedge rst) begin
        if (rst) state <= S_F0;
        else case (state)
            S_F0:    state <= S_F1;
            S_F1:    state <= S_EX;
            S_EX:    state <= (op == `OP_HLT) ? S_HALT : S_F0;
            default: state <= S_HALT;
        endcase
    end

    // control signal generation (decoder)
    always @(*) begin
        ir0_ld = 0; ir1_ld = 0; pc_inc = 0; pc_load = 0; rf_we = 0;
        flags_we = 0; dmem_we = 0; src_imm = 0; wb_mem = 0; alu_op = `ALU_PASS;
        case (state)
            S_F0: begin ir0_ld = 1; pc_inc = 1; end
            S_F1: begin ir1_ld = 1; pc_inc = 1; end
            S_EX: case (op)
                `OP_MOV:  begin alu_op = `ALU_PASS; rf_we = 1; end
                `OP_LDI:  begin alu_op = `ALU_PASS; src_imm = 1; rf_we = 1; end
                `OP_ADD:  begin alu_op = `ALU_ADD;  rf_we = 1; flags_we = 1; end
                `OP_ADDI: begin alu_op = `ALU_ADD;  src_imm = 1; rf_we = 1; flags_we = 1; end
                `OP_SUB:  begin alu_op = `ALU_SUB;  rf_we = 1; flags_we = 1; end
                `OP_AND:  begin alu_op = `ALU_AND;  rf_we = 1; flags_we = 1; end
                `OP_OR:   begin alu_op = `ALU_OR;   rf_we = 1; flags_we = 1; end
                `OP_XOR:  begin alu_op = `ALU_XOR;  rf_we = 1; flags_we = 1; end
                `OP_NOT:  begin alu_op = `ALU_NOT;  rf_we = 1; flags_we = 1; end
                `OP_INC:  begin alu_op = `ALU_INC;  rf_we = 1; flags_we = 1; end
                `OP_DEC:  begin alu_op = `ALU_DEC;  rf_we = 1; flags_we = 1; end
                `OP_SHL:  begin alu_op = `ALU_SHL;  rf_we = 1; flags_we = 1; end
                `OP_SHR:  begin alu_op = `ALU_SHR;  rf_we = 1; flags_we = 1; end
                `OP_CMP:  begin alu_op = `ALU_SUB;  flags_we = 1; end
                `OP_JMP:  pc_load = 1;
                `OP_JZ:   pc_load = flag_z;
                `OP_JNZ:  pc_load = ~flag_z;
                `OP_JC:   pc_load = flag_c;
                `OP_LD:   begin wb_mem = 1; rf_we = 1; end
                `OP_ST:   dmem_we = 1;
                default:  ;   // NOP, HLT, undefined
            endcase
            default: ;
        endcase
    end
endmodule

// ---------------------------------------------------------------------------
// 5. Top level: instruction fetch / decode / execute datapath
// ---------------------------------------------------------------------------
module custom8_cpu (
    input        clk,
    input        rst,
    // instruction memory interface (ADDR[7:0] out, INSTR[7:0] in)
    output [7:0] imem_addr,
    input  [7:0] imem_data,
    // data memory interface (DATA[7:0] I/O split into read / write)
    output [7:0] dmem_addr,
    output [7:0] dmem_wdata,
    input  [7:0] dmem_rdata,
    output       dmem_we,
    output       halted
);
    wire [7:0] pc;
    reg  [7:0] ir0, ir1;
    wire [4:0] op = ir0[7:3];
    wire [2:0] rd = ir0[2:0];
    wire [2:0] rs = ir1[2:0];

    wire ir0_ld, ir1_ld, pc_inc, pc_load, rf_we, flags_we, src_imm, wb_mem;
    wire [3:0] alu_op;
    wire [7:0] ra, rb, alu_y, wb_data;
    wire alu_c, alu_z, alu_n;
    reg  flag_z, flag_c, flag_n;

    program_counter u_pc (.clk(clk), .rst(rst), .inc(pc_inc), .load(pc_load),
                          .load_val(ir1), .pc(pc));
    assign imem_addr = pc;

    // instruction registers (fetch stage)
    always @(posedge clk or posedge rst) begin
        if (rst) begin ir0 <= 8'h00; ir1 <= 8'h00; end
        else begin
            if (ir0_ld) ir0 <= imem_data;
            if (ir1_ld) ir1 <= imem_data;
        end
    end

    control_unit u_cu (.clk(clk), .rst(rst), .op(op), .flag_z(flag_z), .flag_c(flag_c),
                       .ir0_ld(ir0_ld), .ir1_ld(ir1_ld), .pc_inc(pc_inc), .pc_load(pc_load),
                       .rf_we(rf_we), .flags_we(flags_we), .dmem_we(dmem_we),
                       .src_imm(src_imm), .wb_mem(wb_mem), .alu_op(alu_op), .halted(halted));

    register_file u_rf (.clk(clk), .rst(rst), .we(rf_we), .waddr(rd), .wdata(wb_data),
                        .raddr_a(rd), .rdata_a(ra), .raddr_b(rs), .rdata_b(rb));

    alu u_alu (.a(ra), .b(src_imm ? ir1 : rb), .op(alu_op),
               .y(alu_y), .c(alu_c), .z(alu_z), .n(alu_n));

    assign wb_data    = wb_mem ? dmem_rdata : alu_y;
    assign dmem_addr  = ir1;
    assign dmem_wdata = ra;

    // status flags
    always @(posedge clk or posedge rst) begin
        if (rst) begin flag_z <= 0; flag_c <= 0; flag_n <= 0; end
        else if (flags_we) begin flag_z <= alu_z; flag_c <= alu_c; flag_n <= alu_n; end
    end
endmodule
