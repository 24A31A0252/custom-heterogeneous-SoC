//============================================================
// tb_duo_core_gpu.v
// Self-checking testbench for duo_core_gpu.v
//============================================================
`timescale 1ns/1ps

module tb_duo_core_gpu;

    reg         clk = 1'b0;
    reg         rst_n = 1'b0;

    reg         task_valid = 1'b0;
    reg [31:0]  task_in = 32'h0;
    wire        task_ready;

    wire        core1_done;
    wire        core2_done;

    reg         mc_cmd_valid = 1'b0;
    reg         mc_cmd_write = 1'b0;
    reg         mc_cmd_chip = 1'b0;
    reg [15:0]  mc_cmd_addr = 16'h0;
    reg [5:0]   mc_cmd_sb_addr = 6'h0;
    wire        mc_cmd_ready;
    wire        mc_done;
    wire        mc_rd_valid;
    wire [255:0] mc_rd_data;

    wire        ram1_en, ram1_we;
    wire [15:0] ram1_addr;
    wire [31:0] ram1_wdata;
    reg  [31:0] ram1_rdata = 32'h0;

    wire        ram2_en, ram2_we;
    wire [15:0] ram2_addr;
    wire [31:0] ram2_wdata;
    reg  [31:0] ram2_rdata = 32'h0;

    reg         tb_wr_en = 1'b0;
    reg [5:0]   tb_wr_addr = 6'h0;
    reg [255:0] tb_wr_data = 256'h0;

    reg [5:0]   tb_rd_addr = 6'h0;
    wire [255:0] tb_rd_data;

    integer errors = 0;

    duo_core_gpu dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .task_valid    (task_valid),
        .task_in       (task_in),
        .task_ready    (task_ready),
        .core1_done    (core1_done),
        .core2_done    (core2_done),
        .mc_cmd_valid  (mc_cmd_valid),
        .mc_cmd_write  (mc_cmd_write),
        .mc_cmd_chip   (mc_cmd_chip),
        .mc_cmd_addr   (mc_cmd_addr),
        .mc_cmd_sb_addr(mc_cmd_sb_addr),
        .mc_cmd_ready  (mc_cmd_ready),
        .mc_done       (mc_done),
        .mc_rd_valid   (mc_rd_valid),
        .mc_rd_data    (mc_rd_data),
        .ram1_en       (ram1_en),
        .ram1_we       (ram1_we),
        .ram1_addr     (ram1_addr),
        .ram1_wdata    (ram1_wdata),
        .ram1_rdata    (ram1_rdata),
        .ram2_en       (ram2_en),
        .ram2_we       (ram2_we),
        .ram2_addr     (ram2_addr),
        .ram2_wdata    (ram2_wdata),
        .ram2_rdata    (ram2_rdata),
        .tb_wr_en      (tb_wr_en),
        .tb_wr_addr    (tb_wr_addr),
        .tb_wr_data    (tb_wr_data),
        .tb_rd_addr    (tb_rd_addr),
        .tb_rd_data    (tb_rd_data)
    );

    //--------------------------------------------------------
    // Behavioral external RAM models
    //--------------------------------------------------------
    reg [31:0] mem1 [0:65535];
    reg [31:0] mem2 [0:65535];

    always @(posedge clk) begin
        if (ram1_en) begin
            if (ram1_we)
                mem1[ram1_addr] <= ram1_wdata;
            ram1_rdata <= mem1[ram1_addr];
        end
    end

    always @(posedge clk) begin
        if (ram2_en) begin
            if (ram2_we)
                mem2[ram2_addr] <= ram2_wdata;
            ram2_rdata <= mem2[ram2_addr];
        end
    end

    always #5 clk = ~clk;

    //--------------------------------------------------------
    // Test-vector constants
    // Lane 0 is the least-significant 32-bit word.
    //--------------------------------------------------------
    localparam [255:0] VEC_A =
        256'h00000008_00000007_00000006_00000005_00000004_00000003_00000002_00000001;

    localparam [255:0] VEC_B =
        256'h00000080_00000070_00000060_00000050_00000040_00000030_00000020_00000010;

    localparam [255:0] VEC_ADD =
        256'h00000088_00000077_00000066_00000055_00000044_00000033_00000022_00000011;

    localparam [255:0] VEC_SUB =
        256'hFFFFFF88_FFFFFF97_FFFFFFA6_FFFFFFB5_FFFFFFC4_FFFFFFD3_FFFFFFE2_FFFFFFF1;

    localparam [255:0] VEC_AND =
        256'h00000080_00000000_00000000_00000000_00000000_00000000_00000000_00000000;

    localparam [255:0] VEC_OR =
        256'h00000088_00000077_00000066_00000055_00000044_00000033_00000022_00000011;

    localparam [255:0] VEC_XOR =
        256'h00000088_00000077_00000066_00000055_00000044_00000033_00000022_00000011;

    localparam [255:0] VEC_MUL =
        256'h00000400_00000310_00000240_00000190_00000100_00000090_00000040_00000010;

    //--------------------------------------------------------
    // Helper tasks
    //--------------------------------------------------------
    task tb_write_vec;
        input [5:0]   addr;
        input [255:0] data;
        begin
            @(posedge clk);
            tb_wr_en   <= 1'b1;
            tb_wr_addr <= addr;
            tb_wr_data <= data;
            @(posedge clk);
            tb_wr_en   <= 1'b0;
        end
    endtask

    task push_task;
        input [31:0] t;
        begin
            @(posedge clk);
            while (!task_ready)
                @(posedge clk);

            task_valid <= 1'b1;
            task_in    <= t;

            @(posedge clk);
            task_valid <= 1'b0;
        end
    endtask

    task wait_any_core_done;
        begin
            @(posedge core1_done or posedge core2_done);
        end
    endtask

    task mc_write_vec;
        input        chip;
        input [15:0] ext_addr;
        input [5:0]  sb_addr;
        begin
            @(posedge clk);
            mc_cmd_valid   <= 1'b1;
            mc_cmd_write   <= 1'b1;
            mc_cmd_chip    <= chip;
            mc_cmd_addr    <= ext_addr;
            mc_cmd_sb_addr <= sb_addr;

            while (!mc_cmd_ready)
                @(posedge clk);

            @(posedge clk);
            mc_cmd_valid <= 1'b0;

            @(posedge mc_done);
        end
    endtask

    task mc_read_vec;
        input        chip;
        input [15:0] ext_addr;
        input [5:0]  sb_addr;
        begin
            @(posedge clk);
            mc_cmd_valid   <= 1'b1;
            mc_cmd_write   <= 1'b0;
            mc_cmd_chip    <= chip;
            mc_cmd_addr    <= ext_addr;
            mc_cmd_sb_addr <= sb_addr;

            while (!mc_cmd_ready)
                @(posedge clk);

            @(posedge clk);
            mc_cmd_valid <= 1'b0;

            @(posedge mc_rd_valid);
        end
    endtask

    task check_vec;
        input [5:0]   addr;
        input [255:0] expected;
        input [255:0] name;
        begin
            tb_rd_addr = addr;
            #1;

            if (tb_rd_data !== expected) begin
                $display("FAIL %0s: shared[%0d]=%h, expected=%h",
                         name, addr, tb_rd_data, expected);
                errors = errors + 1;
            end
            else begin
                $display("PASS %0s", name);
            end
        end
    endtask

    //--------------------------------------------------------
    // Main test sequence
    //--------------------------------------------------------
    initial begin
        $dumpfile("duo_core_gpu.vcd");
        $dumpvars(0, tb_duo_core_gpu);

        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        // Load operands directly into the shared register bank.
        tb_write_vec(6'd0, VEC_A);
        tb_write_vec(6'd1, VEC_B);

        // Single-core vector ADD: shared[2] = shared[0] + shared[1]
        push_task({3'd0, 6'd0, 6'd1, 6'd2, 8'd1, 3'b000});
        wait_any_core_done;
        check_vec(6'd2, VEC_ADD, "ADD_test");

        // Single-core vector SUB: shared[3] = shared[0] - shared[1]
        push_task({3'd1, 6'd0, 6'd1, 6'd3, 8'd1, 3'b000});
        wait_any_core_done;
        check_vec(6'd3, VEC_SUB, "SUB_test");

        // Single-core vector AND: shared[7] = shared[0] & shared[1]
        push_task({3'd2, 6'd0, 6'd1, 6'd7, 8'd1, 3'b000});
        wait_any_core_done;
        check_vec(6'd7, VEC_AND, "AND_test");

        // Single-core vector OR: shared[8] = shared[0] | shared[1]
        push_task({3'd3, 6'd0, 6'd1, 6'd8, 8'd1, 3'b000});
        wait_any_core_done;
        check_vec(6'd8, VEC_OR, "OR_test");

        // Single-core vector XOR: shared[9] = shared[0] ^ shared[1]
        push_task({3'd4, 6'd0, 6'd1, 6'd9, 8'd1, 3'b000});
        wait_any_core_done;
        check_vec(6'd9, VEC_XOR, "XOR_test");

        // Write shared[2] to external RAM 1, then read it back
        // into shared[4].
        mc_write_vec(1'b0, 16'h0100, 6'd2);
        mc_read_vec(1'b0, 16'h0100, 6'd4);
        check_vec(6'd4, VEC_ADD, "RAM_roundtrip_test");

        if (mem1[16'h0100] !== 32'h00000011) begin
            $display("FAIL RAM_word0: got=%h expected=00000011",
                     mem1[16'h0100]);
            errors = errors + 1;
        end
        else begin
            $display("PASS RAM_word0");
        end

        // Dispatch two independent tasks; they should use both cores.
        push_task({3'd0, 6'd0, 6'd1, 6'd5, 8'd1, 3'b000});
        push_task({3'd5, 6'd0, 6'd1, 6'd6, 8'd1, 3'b000});

        fork
            @(posedge core1_done);
            @(posedge core2_done);
        join

        check_vec(6'd5, VEC_ADD, "parallel_ADD_test");
        check_vec(6'd6, VEC_MUL, "parallel_MUL_test");

        if (errors == 0)
            $display("ALL GPU TESTS PASSED!");
        else
            $display("GPU TESTS FAILED: %0d error(s)", errors);

        $finish;
    end

endmodule
