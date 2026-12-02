`timescale 1ns/1ps

//======================================================
// 1. SHARED SRAM MEMORY
//======================================================
module shared_sram (
    input  wire        clk,
    input  wire        we,
    input  wire [7:0]  addr,
    input  wire [31:0] wdata,
    output wire [31:0] rdata
);

    reg [31:0] mem [0:255];

    assign rdata = mem[addr];

    always @(posedge clk) begin
        if (we)
            mem[addr] <= wdata;
    end

endmodule


//======================================================
// 2. BUS INTERCONNECT
//======================================================
module bus_interconnect (
    input  wire [7:0]  master_addr,
    input  wire [31:0] master_wdata,
    input  wire        master_we,

    output wire [7:0]  memory_addr,
    output wire [31:0] memory_wdata,
    output wire        memory_we,

    input  wire [31:0] memory_rdata,
    output wire [31:0] master_rdata
);

    // Address lane
    assign memory_addr  = master_addr;

    // Data lane
    assign memory_wdata = master_wdata;
    assign master_rdata = memory_rdata;

    // Control lane
    assign memory_we = master_we;

endmodule


//======================================================
// 3. NPU CORE
// MAC ARRAY + RELU + CONTROL SEQUENCER
//======================================================
module npu_core (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        start,
    input  wire [7:0]  input_addr,
    input  wire [7:0]  weight_addr,
    input  wire [7:0]  output_addr,
    input  wire [7:0]  length,

    output reg         busy,
    output reg         done,

    output reg  [7:0]  bus_addr,
    output reg  [31:0] bus_wdata,
    output reg         bus_we,
    input  wire [31:0] bus_rdata
);

    // FSM states
    localparam IDLE     = 3'd0;
    localparam READ_X   = 3'd1;
    localparam READ_W   = 3'd2;
    localparam MAC      = 3'd3;
    localparam RELU     = 3'd4;
    localparam WRITEOUT = 3'd5;

    reg [2:0] state;

    reg [7:0] index;
    reg [7:0] saved_x;
    reg [7:0] saved_w;

    reg signed [31:0] accumulator;
    reg signed [31:0] relu_result;

    // Signed MAC product (16-bit)
    wire signed [15:0] mac_product;
    assign mac_product = $signed(saved_x) * $signed(saved_w);

    always @(*) begin
        bus_addr  = 8'd0;
        bus_wdata = 32'd0;
        bus_we    = 1'b0;

        case (state)
            READ_X: begin
                bus_addr = input_addr + index;
            end

            READ_W: begin
                bus_addr = weight_addr + index;
            end

            WRITEOUT: begin
                bus_addr  = output_addr;
                bus_wdata = relu_result;
                bus_we    = 1'b1;
            end

            default: begin
                bus_addr  = 8'd0;
                bus_wdata = 32'd0;
                bus_we    = 1'b0;
            end
        endcase
    end

    // Control sequencer and MAC array
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= IDLE;
            index       <= 0;
            saved_x     <= 0;
            saved_w     <= 0;
            accumulator <= 0;
            relu_result <= 0;
            busy        <= 0;
            done        <= 0;
        end else begin
            done <= 0;

            case (state)
                IDLE: begin
                    busy <= 0;
                    if (start) begin
                        index       <= 0;
                        accumulator <= 0;
                        busy        <= 1;
                        state       <= READ_X;
                    end
                end

                // Read input data from SRAM
                READ_X: begin
                    saved_x <= bus_rdata[7:0];
                    state   <= READ_W;
                end

                // Read weight from SRAM
                READ_W: begin
                    saved_w <= bus_rdata[7:0];
                    state   <= MAC;
                end

                // Multiply and accumulate
                MAC: begin
                    accumulator <= accumulator +
                        {{16{mac_product[15]}}, mac_product};

                    if (index + 1 >= length) begin
                        state <= RELU;
                    end else begin
                        index <= index + 1'b1;
                        state <= READ_X;
                    end
                end

                // ReLU activation
                RELU: begin
                    if (accumulator > 0)
                        relu_result <= accumulator;
                    else
                        relu_result <= 32'd0;

                    state <= WRITEOUT;
                end

                // Write output into shared SRAM
                WRITEOUT: begin
                    busy  <= 0;
                    done  <= 1;
                    state <= IDLE;
                end

                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end

endmodule


//======================================================
// 4. TOP LEVEL NPU + MEMORY + BUS SUBSYSTEM
//======================================================
module npu_shared_soc (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,

    input  wire [7:0]  input_addr,
    input  wire [7:0]  weight_addr,
    input  wire [7:0]  output_addr,
    input  wire [7:0]  length,

    output wire        busy,
    output wire        done
);

    wire [7:0]  bus_addr;
    wire [31:0] bus_wdata;
    wire [31:0] bus_rdata;
    wire        bus_we;

    wire [7:0]  mem_addr;
    wire [31:0] mem_wdata;
    wire [31:0] mem_rdata;
    wire        mem_we;

    // NPU instance
    npu_core u_npu (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .input_addr(input_addr),
        .weight_addr(weight_addr),
        .output_addr(output_addr),
        .length(length),
        .busy(busy),
        .done(done),
        .bus_addr(bus_addr),
        .bus_wdata(bus_wdata),
        .bus_we(bus_we),
        .bus_rdata(bus_rdata)
    );

    // Bus interconnect instance
    bus_interconnect u_bus (
        .master_addr(bus_addr),
        .master_wdata(bus_wdata),
        .master_we(bus_we),
        .memory_addr(mem_addr),
        .memory_wdata(mem_wdata),
        .memory_we(mem_we),
        .memory_rdata(mem_rdata),
        .master_rdata(bus_rdata)
    );

    // Shared SRAM instance
    shared_sram u_mem (
        .clk(clk),
        .we(mem_we),
        .addr(mem_addr),
        .wdata(mem_wdata),
        .rdata(mem_rdata)
    );

endmodule
