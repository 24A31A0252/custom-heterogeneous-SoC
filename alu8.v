// =====================================================================
//  8-BIT ALU  -  structural/RTL Verilog (Verilog-2001)
//  Mirrors the blocks of the 3D model:
//    REG A, REG B, LOGIC UNIT, ADDER (8 full adders), SHIFTER,
//    MUX 4:1, ACCUMULATOR, FLAGS (Z,C,N,V), CONTROL
//
//  Opcodes (op[2:0]):
//    000 ADD   acc = A + B
//    001 SUB   acc = A - B
//    010 AND   acc = A & B
//    011 OR    acc = A | B
//    100 XOR   acc = A ^ B
//    101 NOT   acc = ~A
//    110 SHL   acc = A << 1
//    111 SHR   acc = A >> 1
//
//  Usage: 1) load_a=1 with data_in -> REG A   (one clock)
//         2) load_b=1 with data_in -> REG B
//         3) set op, exec=1 -> result stored in ACC and flags updated
//         4) fb_en=1 copies ACC back into REG A (accumulator feedback)
// =====================================================================

// ---------------- 8-bit register (8 D flip-flops) -------------------
module reg8 (
    input  wire       clk,
    input  wire       rst,
    input  wire       en,
    input  wire [7:0] d,
    output reg  [7:0] q
);
    always @(posedge clk or posedge rst) begin
        if (rst)     q <= 8'h00;
        else if (en) q <= d;
    end
endmodule

// ---------------- 1-bit full adder ----------------------------------
module full_adder (
    input  wire a, b, cin,
    output wire sum, cout
);
    wire x1 = a ^ b;
    assign sum  = x1 ^ cin;
    assign cout = (a & b) | (x1 & cin);
endmodule

// ---------------- 8-bit ripple-carry adder / subtractor -------------
// sub = 1 -> computes a - b (b inverted, carry-in = 1)
module adder8 (
    input  wire [7:0] a,
    input  wire [7:0] b,
    input  wire       sub,
    output wire [7:0] sum,
    output wire       cout,      // carry out of bit 7
    output wire       c7         // carry into bit 7 (for overflow)
);
    wire [7:0] bx = b ^ {8{sub}};
    wire [8:0] c;
    assign c[0] = sub;
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : fa
            full_adder u (.a(a[i]), .b(bx[i]), .cin(c[i]),
                          .sum(sum[i]), .cout(c[i+1]));
        end
    endgenerate
    assign cout = c[8];
    assign c7   = c[7];
endmodule

// ---------------- Logic unit (AND / OR / XOR / NOT) -----------------
module logic_unit (
    input  wire [7:0] a,
    input  wire [7:0] b,
    input  wire [1:0] sel,       // 00 AND, 01 OR, 10 XOR, 11 NOT A
    output reg  [7:0] y
);
    always @(*) begin
        case (sel)
            2'b00:   y = a & b;
            2'b01:   y = a | b;
            2'b10:   y = a ^ b;
            default: y = ~a;
        endcase
    end
endmodule

// ---------------- Shifter (logical shift by 1) ----------------------
module shifter (
    input  wire [7:0] a,
    input  wire       dir,       // 0 = left, 1 = right
    output wire [7:0] y,
    output wire       shout      // bit shifted out
);
    assign y     = dir ? {1'b0, a[7:1]} : {a[6:0], 1'b0};
    assign shout = dir ? a[0] : a[7];
endmodule

// ---------------- 4:1 multiplexer, 8 bits wide ----------------------
module mux4 (
    input  wire [7:0] i0, i1, i2, i3,
    input  wire [1:0] sel,
    output reg  [7:0] y
);
    always @(*) begin
        case (sel)
            2'b00:   y = i0;
            2'b01:   y = i1;
            2'b10:   y = i2;
            default: y = i3;
        endcase
    end
endmodule

// ---------------- Control logic (opcode decoder) --------------------
module alu_control (
    input  wire [2:0] op,
    output reg        sub,       // adder in subtract mode
    output reg  [1:0] logic_sel, // logic unit function
    output reg        shift_dir, // shifter direction
    output reg  [1:0] mux_sel    // 00 adder, 01 logic, 10 shifter
);
    always @(*) begin
        sub = 1'b0; logic_sel = 2'b00; shift_dir = 1'b0; mux_sel = 2'b00;
        case (op)
            3'b000: begin mux_sel = 2'b00; sub = 1'b0; end          // ADD
            3'b001: begin mux_sel = 2'b00; sub = 1'b1; end          // SUB
            3'b010: begin mux_sel = 2'b01; logic_sel = 2'b00; end   // AND
            3'b011: begin mux_sel = 2'b01; logic_sel = 2'b01; end   // OR
            3'b100: begin mux_sel = 2'b01; logic_sel = 2'b10; end   // XOR
            3'b101: begin mux_sel = 2'b01; logic_sel = 2'b11; end   // NOT
            3'b110: begin mux_sel = 2'b10; shift_dir = 1'b0; end    // SHL
            3'b111: begin mux_sel = 2'b10; shift_dir = 1'b1; end    // SHR
        endcase
    end
endmodule

// ---------------- Top level: 8-bit ALU ------------------------------
module alu8 (
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] data_in,
    input  wire       load_a,
    input  wire       load_b,
    input  wire [2:0] op,
    input  wire       exec,      // latch result into ACC + flags
    input  wire       fb_en,     // ACC -> REG A feedback
    output wire [7:0] acc,
    output reg        flag_z,    // zero
    output reg        flag_c,    // carry (add) / no-borrow (sub) / shifted-out bit
    output reg        flag_n,    // negative (MSB of result)
    output reg        flag_v     // signed overflow (add/sub)
);
    wire [7:0] a, b;
    wire [7:0] add_y, logic_y, shift_y, result;
    wire       add_cout, add_c7, shout;
    wire       sub, shift_dir;
    wire [1:0] logic_sel, mux_sel;

    // REG A: loads external data, or the accumulator when fb_en = 1
    wire [7:0] a_d  = fb_en ? acc : data_in;
    wire       a_en = load_a | fb_en;
    reg8 reg_a (.clk(clk), .rst(rst), .en(a_en),   .d(a_d),     .q(a));
    reg8 reg_b (.clk(clk), .rst(rst), .en(load_b), .d(data_in), .q(b));

    alu_control ctrl (.op(op), .sub(sub), .logic_sel(logic_sel),
                      .shift_dir(shift_dir), .mux_sel(mux_sel));

    adder8     add0 (.a(a), .b(b), .sub(sub), .sum(add_y),
                     .cout(add_cout), .c7(add_c7));
    logic_unit lu0  (.a(a), .b(b), .sel(logic_sel), .y(logic_y));
    shifter    sh0  (.a(a), .dir(shift_dir), .y(shift_y), .shout(shout));

    mux4 mux0 (.i0(add_y), .i1(logic_y), .i2(shift_y), .i3(8'h00),
               .sel(mux_sel), .y(result));

    // ACCUMULATOR
    reg8 reg_acc (.clk(clk), .rst(rst), .en(exec), .d(result), .q(acc));

    // FLAGS: updated together with the accumulator
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            flag_z <= 1'b0; flag_c <= 1'b0; flag_n <= 1'b0; flag_v <= 1'b0;
        end else if (exec) begin
            flag_z <= (result == 8'h00);
            flag_n <= result[7];
            case (mux_sel)
                2'b00:   begin flag_c <= add_cout; flag_v <= add_cout ^ add_c7; end
                2'b10:   begin flag_c <= shout;    flag_v <= 1'b0; end
                default: begin flag_c <= 1'b0;     flag_v <= 1'b0; end
            endcase
        end
    end
endmodule
