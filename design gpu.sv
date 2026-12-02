//============================================================
// duo_core_gpu.v
// Educational Duo-Core GPU: PPU + 2 SIMD cores + shared regs
// + memory controller + external RAM interfaces.
//============================================================
`timescale 1ns/1ps

//------------------------------------------------------------
// 8-lane SIMD ALU
// op: 0=ADD 1=SUB 2=AND 3=OR 4=XOR 5=MUL
//------------------------------------------------------------
module simd_alu #(
    parameter DATA_W = 32,
    parameter LANES  = 8
)(
    input  wire [2:0]                    op,
    input  wire [DATA_W*LANES-1:0]       a,
    input  wire [DATA_W*LANES-1:0]       b,
    output reg  [DATA_W*LANES-1:0]       y
);

    integer i;

    always @* begin
        for (i = 0; i < LANES; i = i + 1) begin
            case (op)
                3'd0: y[i*DATA_W +: DATA_W] =
                    a[i*DATA_W +: DATA_W] + b[i*DATA_W +: DATA_W];
                3'd1: y[i*DATA_W +: DATA_W] =
                    a[i*DATA_W +: DATA_W] - b[i*DATA_W +: DATA_W];
                3'd2: y[i*DATA_W +: DATA_W] =
                    a[i*DATA_W +: DATA_W] & b[i*DATA_W +: DATA_W];
                3'd3: y[i*DATA_W +: DATA_W] =
                    a[i*DATA_W +: DATA_W] | b[i*DATA_W +: DATA_W];
                3'd4: y[i*DATA_W +: DATA_W] =
                    a[i*DATA_W +: DATA_W] ^ b[i*DATA_W +: DATA_W];
                3'd5: y[i*DATA_W +: DATA_W] =
                    a[i*DATA_W +: DATA_W] * b[i*DATA_W +: DATA_W];
                default: y[i*DATA_W +: DATA_W] = {DATA_W{1'b0}};
            endcase
        end
    end

endmodule


//------------------------------------------------------------
// One GPU compute core.
// Task format:
//   [31:29] operation
//   [28:23] source vector 1 address
//   [22:17] source vector 2 address
//   [16:11] destination vector address
//   [10:3]  vector count
//   [2:0]   reserved
//------------------------------------------------------------
module gpu_core #(
    parameter DATA_W    = 32,
    parameter LANES     = 8,
    parameter VEC_W     = DATA_W*LANES,
    parameter SB_ADDR_W = 6
)(
    input  wire                  clk,
    input  wire                  rst_n,

    input  wire                  start,
    input  wire [31:0]           task_in,
    output reg                   busy,
    output reg                   done,

    output reg                   rd_req,
    output reg [SB_ADDR_W-1:0]   rd_addr,
    input  wire                  rd_grant,
    input  wire [VEC_W-1:0]      rd_data,

    output reg                   wr_req,
    output reg [SB_ADDR_W-1:0]   wr_addr,
    output reg [VEC_W-1:0]       wr_data,
    input  wire                  wr_grant
);

    localparam S_IDLE = 3'd0,
               S_FA   = 3'd1,
               S_FB   = 3'd2,
               S_EXE  = 3'd3,
               S_ST   = 3'd4;

    reg [2:0]           state;
    reg [2:0]           op;
    reg [SB_ADDR_W-1:0] src1, src2, dst;
    reg [7:0]           len, cnt;

    reg  [VEC_W-1:0]    va, vb;
    wire [VEC_W-1:0]    vr;

    simd_alu #(
        .DATA_W(DATA_W),
        .LANES (LANES)
    ) u_simd_alu (
        .op(op),
        .a (va),
        .b (vb),
        .y (vr)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state   <= S_IDLE;
            busy    <= 1'b0;
            done    <= 1'b0;
            rd_req  <= 1'b0;
            wr_req  <= 1'b0;
            cnt     <= 8'd0;
        end
        else begin
            done <= 1'b0;

            case (state)

                S_IDLE: begin
                    if (start) begin
                        op      <= task_in[31:29];
                        src1    <= task_in[28:23];
                        src2    <= task_in[22:17];
                        dst     <= task_in[16:11];
                        len     <= (task_in[10:3] == 8'd0) ?
                                   8'd1 : task_in[10:3];
                        cnt     <= 8'd0;
                        busy    <= 1'b1;

                        rd_req  <= 1'b1;
                        rd_addr <= task_in[28:23];
                        state   <= S_FA;
                    end
                end

                S_FA: begin
                    rd_req  <= 1'b1;
                    rd_addr <= src1 + cnt[SB_ADDR_W-1:0];

                    if (rd_grant) begin
                        va      <= rd_data;
                        rd_req  <= 1'b0;
                        rd_addr <= src2 + cnt[SB_ADDR_W-1:0];
                        state   <= S_FB;
                    end
                end

                S_FB: begin
                    rd_req  <= 1'b1;
                    rd_addr <= src2 + cnt[SB_ADDR_W-1:0];

                    if (rd_grant) begin
                        vb     <= rd_data;
                        rd_req <= 1'b0;
                        state  <= S_EXE;
                    end
                end

                S_EXE: begin
                    wr_req  <= 1'b1;
                    wr_addr <= dst + cnt[SB_ADDR_W-1:0];
                    wr_data <= vr;
                    state   <= S_ST;
                end

                S_ST: begin
                    wr_req  <= 1'b1;
                    wr_addr <= dst + cnt[SB_ADDR_W-1:0];
                    wr_data <= vr;

                    if (wr_grant) begin
                        wr_req <= 1'b0;

                        if (cnt == len - 8'd1) begin
                            done  <= 1'b1;
                            busy  <= 1'b0;
                            state <= S_IDLE;
                        end
                        else begin
                            cnt     <= cnt + 8'd1;
                            rd_req  <= 1'b1;
                            rd_addr <= src1 + cnt[SB_ADDR_W-1:0] + 6'd1;
                            state   <= S_FA;
                        end
                    end
                end

                default: state <= S_IDLE;

            endcase
        end
    end

endmodule


//------------------------------------------------------------
// Parallel Processing Unit.
// Dispatches each task to the least-loaded free core.
//------------------------------------------------------------
module ppu #(
    parameter DEPTH = 16
)(
    input  wire        clk,
    input  wire        rst_n,

    input  wire        in_valid,
    input  wire [31:0] in_task,
    output wire        in_ready,

    input  wire        c1_busy,
    input  wire        c2_busy,

    output reg         c1_start,
    output reg [31:0]  c1_task,

    output reg         c2_start,
    output reg [31:0]  c2_task
);

    reg [31:0] q [0:DEPTH-1];
    reg [3:0]  wp, rp;
    reg [4:0]  count;
    reg        sel;

    assign in_ready = (count < DEPTH);

    wire fifo_wr = in_valid && in_ready;

    wire can_disp = (count != 5'd0) && (!c1_busy || !c2_busy);

    wire disp_c1 = can_disp && !c1_busy && (c2_busy || !sel);
    wire disp_c2 = can_disp && !c2_busy && (c1_busy ||  sel);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wp       <= 4'd0;
            rp       <= 4'd0;
            count    <= 5'd0;
            sel      <= 1'b0;
            c1_start <= 1'b0;
            c2_start <= 1'b0;
        end
        else begin
            c1_start <= 1'b0;
            c2_start <= 1'b0;

            if (fifo_wr) begin
                q[wp] <= in_task;
                wp    <= (wp == DEPTH-1) ? 4'd0 : wp + 4'd1;
            end

            if (can_disp) begin
                if (disp_c1) begin
                    c1_start <= 1'b1;
                    c1_task  <= q[rp];
                end
                else begin
                    c2_start <= 1'b1;
                    c2_task  <= q[rp];
                end

                rp  <= (rp == DEPTH-1) ? 4'd0 : rp + 4'd1;
                sel <= ~sel;
            end

            case ({fifo_wr, can_disp})
                2'b10:   count <= count + 5'd1;
                2'b01:   count <= count - 5'd1;
                default: count <= count;
            endcase
        end
    end

endmodule


//------------------------------------------------------------
// Shared register bank: 64 x 256-bit.
// Two read ports and one arbitrated write port.
// Core 1 and the memory controller share read port A.
// Core 2 uses read port B.
// Core 1, Core 2, and the memory controller share the write
// port through round-robin arbitration.
//------------------------------------------------------------
module shared_reg_bank #(
    parameter VEC_W     = 256,
    parameter SB_ADDR_W = 6,
    parameter SB_DEPTH  = 64
)(
    input  wire                 clk,
    input  wire                 rst_n,

    input  wire                 rd_a_c1_req,
    input  wire [SB_ADDR_W-1:0] rd_a_c1_addr,
    output wire                 rd_a_c1_grant,
    output wire [VEC_W-1:0]     rd_a_c1_data,

    input  wire                 rd_a_mc_req,
    input  wire [SB_ADDR_W-1:0] rd_a_mc_addr,
    output wire                 rd_a_mc_grant,
    output wire [VEC_W-1:0]     rd_a_mc_data,

    input  wire                 rd_b_req,
    input  wire [SB_ADDR_W-1:0] rd_b_addr,
    output wire                 rd_b_grant,
    output wire [VEC_W-1:0]     rd_b_data,

    input  wire                 wr_c1_req,
    input  wire [SB_ADDR_W-1:0] wr_c1_addr,
    input  wire [VEC_W-1:0]     wr_c1_data,
    output reg                  wr_c1_grant,

    input  wire                 wr_c2_req,
    input  wire [SB_ADDR_W-1:0] wr_c2_addr,
    input  wire [VEC_W-1:0]     wr_c2_data,
    output reg                  wr_c2_grant,

    input  wire                 wr_mc_req,
    input  wire [SB_ADDR_W-1:0] wr_mc_addr,
    input  wire [VEC_W-1:0]     wr_mc_data,
    output reg                  wr_mc_grant,

    input  wire                 tb_wr_en,
    input  wire [SB_ADDR_W-1:0] tb_wr_addr,
    input  wire [VEC_W-1:0]     tb_wr_data,

    input  wire [SB_ADDR_W-1:0] tb_rd_addr,
    output wire [VEC_W-1:0]     tb_rd_data
);

    reg [VEC_W-1:0] mem [0:SB_DEPTH-1];
    reg [1:0]       rr;

    assign rd_a_c1_data = mem[rd_a_c1_addr];
    assign rd_a_mc_data = mem[rd_a_mc_addr];
    assign rd_b_data    = mem[rd_b_addr];
    assign tb_rd_data   = mem[tb_rd_addr];

    assign rd_a_mc_grant = rd_a_mc_req;
    assign rd_a_c1_grant = rd_a_c1_req && !rd_a_mc_req;
    assign rd_b_grant    = rd_b_req;

    always @* begin
        wr_c1_grant = 1'b0;
        wr_c2_grant = 1'b0;
        wr_mc_grant = 1'b0;

        case (rr)
            2'd0: begin
                if (wr_c1_req)      wr_c1_grant = 1'b1;
                else if (wr_c2_req) wr_c2_grant = 1'b1;
                else if (wr_mc_req) wr_mc_grant = 1'b1;
            end
            2'd1: begin
                if (wr_c2_req)      wr_c2_grant = 1'b1;
                else if (wr_mc_req) wr_mc_grant = 1'b1;
                else if (wr_c1_req) wr_c1_grant = 1'b1;
            end
            default: begin
                if (wr_mc_req)      wr_mc_grant = 1'b1;
                else if (wr_c1_req) wr_c1_grant = 1'b1;
                else if (wr_c2_req) wr_c2_grant = 1'b1;
            end
        endcase
    end

    wire wr_port_en = wr_c1_grant | wr_c2_grant | wr_mc_grant;

    wire [SB_ADDR_W-1:0] wr_port_addr =
        wr_c1_grant ? wr_c1_addr :
        wr_c2_grant ? wr_c2_addr : wr_mc_addr;

    wire [VEC_W-1:0] wr_port_data =
        wr_c1_grant ? wr_c1_data :
        wr_c2_grant ? wr_c2_data : wr_mc_data;

    wire [1:0] rr_next =
        wr_c1_grant ? 2'd1 :
        wr_c2_grant ? 2'd2 : 2'd0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rr <= 2'd0;
        else if (wr_port_en)
            rr <= rr_next;
    end

    always @(posedge clk) begin
        if (tb_wr_en)
            mem[tb_wr_addr] <= tb_wr_data;
        else if (wr_port_en)
            mem[wr_port_addr] <= wr_port_data;
    end

endmodule


//------------------------------------------------------------
// Memory controller.
// Accepts read/write commands, queues up to 8 requests,
// and transfers one 256-bit vector as an 8-beat burst.
//------------------------------------------------------------
module memory_controller #(
    parameter DATA_W     = 32,
    parameter LANES      = 8,
    parameter VEC_W      = 256,
    parameter SB_ADDR_W  = 6,
    parameter EXT_ADDR_W = 16,
    parameter Q_DEPTH    = 8
)(
    input  wire                  clk,
    input  wire                  rst_n,

    input  wire                  cmd_valid,
    input  wire                  cmd_write,
    input  wire                  cmd_chip,
    input  wire [EXT_ADDR_W-1:0] cmd_addr,
    input  wire [SB_ADDR_W-1:0]  cmd_sb_addr,
    output wire                  cmd_ready,

    output reg                   cmd_done,
    output reg                   rd_valid,
    output wire [VEC_W-1:0]      rd_data,

    output reg                   sb_rd_req,
    output reg [SB_ADDR_W-1:0]   sb_rd_addr,
    input  wire                  sb_rd_grant,
    input  wire [VEC_W-1:0]      sb_rd_data,

    output reg                   sb_wr_req,
    output reg [SB_ADDR_W-1:0]   sb_wr_addr,
    output reg [VEC_W-1:0]       sb_wr_data,
    input  wire                  sb_wr_grant,

    output wire                  ram1_en,
    output wire                  ram1_we,
    output wire [EXT_ADDR_W-1:0] ram1_addr,
    output wire [DATA_W-1:0]     ram1_wdata,
    input  wire [DATA_W-1:0]     ram1_rdata,

    output wire                  ram2_en,
    output wire                  ram2_we,
    output wire [EXT_ADDR_W-1:0] ram2_addr,
    output wire [DATA_W-1:0]     ram2_wdata,
    input  wire [DATA_W-1:0]     ram2_rdata
);

    localparam S_IDLE  = 3'd0,
               S_RD_SB = 3'd1,
               S_WRB   = 3'd2,
               S_RDB   = 3'd3,
               S_TAIL  = 3'd4,
               S_SBWR  = 3'd5;

    reg [23:0] q [0:Q_DEPTH-1];
    reg [3:0]  wp, rp, count;

    reg [2:0]            st;
    reg                  cur_write, cur_chip;
    reg [EXT_ADDR_W-1:0] cur_ext;
    reg [SB_ADDR_W-1:0]  cur_sb;
    reg [VEC_W-1:0]      cur_wdata, acc;
    reg [2:0]            beat;

    reg                  ram_en, ram_we;
    reg [EXT_ADDR_W-1:0] ram_addr;
    reg [DATA_W-1:0]     ram_wdata;

    assign cmd_ready = (count < Q_DEPTH);
    assign rd_data   = acc;

    assign ram1_en    = ram_en & ~cur_chip;
    assign ram1_we    = ram_we & ~cur_chip;
    assign ram1_addr  = ram_addr;
    assign ram1_wdata = ram_wdata;

    assign ram2_en    = ram_en &  cur_chip;
    assign ram2_we    = ram_we &  cur_chip;
    assign ram2_addr  = ram_addr;
    assign ram2_wdata = ram_wdata;

    wire [DATA_W-1:0] ram_rdata =
        cur_chip ? ram2_rdata : ram1_rdata;

    wire fifo_wr = cmd_valid && cmd_ready;
    wire fifo_rd = (st == S_IDLE) && (count != 4'd0);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wp        <= 4'd0;
            rp        <= 4'd0;
            count     <= 4'd0;
            st        <= S_IDLE;
            cmd_done  <= 1'b0;
            rd_valid  <= 1'b0;
            sb_rd_req <= 1'b0;
            sb_wr_req <= 1'b0;
            ram_en    <= 1'b0;
            ram_we    <= 1'b0;
            beat      <= 3'd0;
        end
        else begin
            cmd_done  <= 1'b0;
            rd_valid  <= 1'b0;
            sb_rd_req <= 1'b0;
            sb_wr_req <= 1'b0;
            ram_en    <= 1'b0;
            ram_we    <= 1'b0;

            if (fifo_wr) begin
                q[wp] <= {cmd_write, cmd_chip, cmd_addr, cmd_sb_addr};
                wp    <= (wp == Q_DEPTH-1) ? 4'd0 : wp + 4'd1;
            end

            if (fifo_rd) begin
                {cur_write, cur_chip, cur_ext, cur_sb} <= q[rp];
                rp   <= (rp == Q_DEPTH-1) ? 4'd0 : rp + 4'd1;
                beat <= 3'd0;

                if (q[rp][23]) begin
                    sb_rd_req  <= 1'b1;
                    sb_rd_addr <= q[rp][5:0];
                    st         <= S_RD_SB;
                end
                else begin
                    ram_en   <= 1'b1;
                    ram_addr <= q[rp][21:6];
                    st       <= S_RDB;
                end
            end

            case (st)

                S_RD_SB: begin
                    sb_rd_req  <= 1'b1;
                    sb_rd_addr <= cur_sb;

                    if (sb_rd_grant) begin
                        cur_wdata <= sb_rd_data;
                        beat      <= 3'd0;
                        st        <= S_WRB;
                    end
                end

                S_WRB: begin
                    ram_en    <= 1'b1;
                    ram_we    <= 1'b1;
                    ram_addr  <= cur_ext + {13'b0, beat};
                    ram_wdata <= cur_wdata[beat*DATA_W +: DATA_W];

                    if (beat == 3'd7) begin
                        cmd_done <= 1'b1;
                        st       <= S_IDLE;
                    end
                    else begin
                        beat <= beat + 3'd1;
                    end
                end

                S_RDB: begin
                    ram_en   <= 1'b1;
                    ram_addr <= cur_ext + {13'b0, beat};

                    if (beat != 3'd0)
                        acc[(beat-3'd1)*DATA_W +: DATA_W] <= ram_rdata;

                    if (beat == 3'd7)
                        st <= S_TAIL;
                    else
                        beat <= beat + 3'd1;
                end

                S_TAIL: begin
                    acc[VEC_W-1:VEC_W-DATA_W] <= ram_rdata;

                    sb_wr_req  <= 1'b1;
                    sb_wr_addr <= cur_sb;
                    sb_wr_data <= {ram_rdata, acc[VEC_W-DATA_W-1:0]};

                    st <= S_SBWR;
                end

                S_SBWR: begin
                    sb_wr_req  <= 1'b1;
                    sb_wr_addr <= cur_sb;

                    if (sb_wr_grant) begin
                        sb_wr_req <= 1'b0;
                        rd_valid  <= 1'b1;
                        cmd_done  <= 1'b1;
                        st        <= S_IDLE;
                    end
                end

                default: st <= S_IDLE;

            endcase

            case ({fifo_wr, fifo_rd})
                2'b10:   count <= count + 4'd1;
                2'b01:   count <= count - 4'd1;
                default: count <= count;
            endcase
        end
    end

endmodule


//------------------------------------------------------------
// Top level
//------------------------------------------------------------
module duo_core_gpu #(
    parameter DATA_W       = 32,
    parameter LANES        = 8,
    parameter VEC_W        = DATA_W*LANES,
    parameter SB_ADDR_W    = 6,
    parameter SB_DEPTH     = 64,
    parameter TASK_Q_DEPTH = 16,
    parameter MC_Q_DEPTH   = 8,
    parameter EXT_ADDR_W   = 16
)(
    input  wire                  clk,
    input  wire                  rst_n,

    input  wire                  task_valid,
    input  wire [31:0]           task_in,
    output wire                  task_ready,

    output wire                  core1_done,
    output wire                  core2_done,

    input  wire                  mc_cmd_valid,
    input  wire                  mc_cmd_write,
    input  wire                  mc_cmd_chip,
    input  wire [EXT_ADDR_W-1:0] mc_cmd_addr,
    input  wire [SB_ADDR_W-1:0]  mc_cmd_sb_addr,
    output wire                  mc_cmd_ready,
    output wire                  mc_done,
    output wire                  mc_rd_valid,
    output wire [VEC_W-1:0]      mc_rd_data,

    output wire                  ram1_en,
    output wire                  ram1_we,
    output wire [EXT_ADDR_W-1:0] ram1_addr,
    output wire [DATA_W-1:0]     ram1_wdata,
    input  wire [DATA_W-1:0]     ram1_rdata,

    output wire                  ram2_en,
    output wire                  ram2_we,
    output wire [EXT_ADDR_W-1:0] ram2_addr,
    output wire [DATA_W-1:0]     ram2_wdata,
    input  wire [DATA_W-1:0]     ram2_rdata,

    input  wire                  tb_wr_en,
    input  wire [SB_ADDR_W-1:0]  tb_wr_addr,
    input  wire [VEC_W-1:0]      tb_wr_data,

    input  wire [SB_ADDR_W-1:0]  tb_rd_addr,
    output wire [VEC_W-1:0]      tb_rd_data
);

    wire        core1_start, core2_start;
    wire [31:0] core1_task, core2_task;
    wire        core1_busy, core2_busy;
    wire        core1_done_i, core2_done_i;

    wire                   c1_rd_req, c2_rd_req, mc_sb_rd_req;
    wire [SB_ADDR_W-1:0]   c1_rd_addr, c2_rd_addr, mc_sb_rd_addr;
    wire                   c1_rd_grant, c2_rd_grant, mc_sb_rd_grant;
    wire [VEC_W-1:0]       c1_rd_data, c2_rd_data, mc_sb_rd_data;

    wire                   c1_wr_req, c2_wr_req, mc_sb_wr_req;
    wire [SB_ADDR_W-1:0]   c1_wr_addr, c2_wr_addr, mc_sb_wr_addr;
    wire [VEC_W-1:0]       c1_wr_data, c2_wr_data, mc_sb_wr_data;
    wire                   c1_wr_grant, c2_wr_grant, mc_wr_grant;

    ppu #(
        .DEPTH(TASK_Q_DEPTH)
    ) u_ppu (
        .clk      (clk),
        .rst_n    (rst_n),
        .in_valid (task_valid),
        .in_task  (task_in),
        .in_ready (task_ready),
        .c1_busy  (core1_busy),
        .c2_busy  (core2_busy),
        .c1_start (core1_start),
        .c1_task  (core1_task),
        .c2_start (core2_start),
        .c2_task  (core2_task)
    );

    gpu_core #(
        .DATA_W   (DATA_W),
        .LANES    (LANES),
        .VEC_W    (VEC_W),
        .SB_ADDR_W(SB_ADDR_W)
    ) u_core1 (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (core1_start),
        .task_in  (core1_task),
        .busy     (core1_busy),
        .done     (core1_done_i),
        .rd_req   (c1_rd_req),
        .rd_addr  (c1_rd_addr),
        .rd_grant (c1_rd_grant),
        .rd_data  (c1_rd_data),
        .wr_req   (c1_wr_req),
        .wr_addr  (c1_wr_addr),
        .wr_data  (c1_wr_data),
        .wr_grant (c1_wr_grant)
    );

    gpu_core #(
        .DATA_W   (DATA_W),
        .LANES    (LANES),
        .VEC_W    (VEC_W),
        .SB_ADDR_W(SB_ADDR_W)
    ) u_core2 (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (core2_start),
        .task_in  (core2_task),
        .busy     (core2_busy),
        .done     (core2_done_i),
        .rd_req   (c2_rd_req),
        .rd_addr  (c2_rd_addr),
        .rd_grant (c2_rd_grant),
        .rd_data  (c2_rd_data),
        .wr_req   (c2_wr_req),
        .wr_addr  (c2_wr_addr),
        .wr_data  (c2_wr_data),
        .wr_grant (c2_wr_grant)
    );

    shared_reg_bank #(
        .VEC_W    (VEC_W),
        .SB_ADDR_W(SB_ADDR_W),
        .SB_DEPTH (SB_DEPTH)
    ) u_shared_reg_bank (
        .clk           (clk),
        .rst_n         (rst_n),
        .rd_a_c1_req   (c1_rd_req),
        .rd_a_c1_addr  (c1_rd_addr),
        .rd_a_c1_grant (c1_rd_grant),
        .rd_a_c1_data  (c1_rd_data),
        .rd_a_mc_req   (mc_sb_rd_req),
        .rd_a_mc_addr  (mc_sb_rd_addr),
        .rd_a_mc_grant (mc_sb_rd_grant),
        .rd_a_mc_data  (mc_sb_rd_data),
        .rd_b_req      (c2_rd_req),
        .rd_b_addr     (c2_rd_addr),
        .rd_b_grant    (c2_rd_grant),
        .rd_b_data     (c2_rd_data),
        .wr_c1_req     (c1_wr_req),
        .wr_c1_addr    (c1_wr_addr),
        .wr_c1_data    (c1_wr_data),
        .wr_c1_grant   (c1_wr_grant),
        .wr_c2_req     (c2_wr_req),
        .wr_c2_addr    (c2_wr_addr),
        .wr_c2_data    (c2_wr_data),
        .wr_c2_grant   (c2_wr_grant),
        .wr_mc_req     (mc_sb_wr_req),
        .wr_mc_addr    (mc_sb_wr_addr),
        .wr_mc_data    (mc_sb_wr_data),
        .wr_mc_grant   (mc_wr_grant),
        .tb_wr_en      (tb_wr_en),
        .tb_wr_addr    (tb_wr_addr),
        .tb_wr_data    (tb_wr_data),
        .tb_rd_addr    (tb_rd_addr),
        .tb_rd_data    (tb_rd_data)
    );

    memory_controller #(
        .DATA_W    (DATA_W),
        .LANES     (LANES),
        .VEC_W     (VEC_W),
        .SB_ADDR_W (SB_ADDR_W),
        .EXT_ADDR_W(EXT_ADDR_W),
        .Q_DEPTH   (MC_Q_DEPTH)
    ) u_memory_controller (
        .clk         (clk),
        .rst_n       (rst_n),
        .cmd_valid   (mc_cmd_valid),
        .cmd_write   (mc_cmd_write),
        .cmd_chip    (mc_cmd_chip),
        .cmd_addr    (mc_cmd_addr),
        .cmd_sb_addr (mc_cmd_sb_addr),
        .cmd_ready   (mc_cmd_ready),
        .cmd_done    (mc_done),
        .rd_valid    (mc_rd_valid),
        .rd_data     (mc_rd_data),
        .sb_rd_req   (mc_sb_rd_req),
        .sb_rd_addr  (mc_sb_rd_addr),
        .sb_rd_grant (mc_sb_rd_grant),
        .sb_rd_data  (mc_sb_rd_data),
        .sb_wr_req   (mc_sb_wr_req),
        .sb_wr_addr  (mc_sb_wr_addr),
        .sb_wr_data  (mc_sb_wr_data),
        .sb_wr_grant (mc_wr_grant),
        .ram1_en     (ram1_en),
        .ram1_we     (ram1_we),
        .ram1_addr   (ram1_addr),
        .ram1_wdata  (ram1_wdata),
        .ram1_rdata  (ram1_rdata),
        .ram2_en     (ram2_en),
        .ram2_we     (ram2_we),
        .ram2_addr   (ram2_addr),
        .ram2_wdata  (ram2_wdata),
        .ram2_rdata  (ram2_rdata)
    );

    assign core1_done = core1_done_i;
    assign core2_done = core2_done_i;

endmodule