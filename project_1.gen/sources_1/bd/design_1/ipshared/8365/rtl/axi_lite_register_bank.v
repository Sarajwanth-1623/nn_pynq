`timescale 1ns/1ps

module axi_lite_register_bank #(
    parameter integer CFG_REG_NUM    = 8,
    parameter integer SIGVAL_REG_NUM = 16,
    parameter integer WEIGHT_REG_NUM = 512,
    parameter integer BIAS_REG_NUM   = 32,
    parameter integer DATA_WIDTH     = 32,
    parameter integer AXI_ADDR_WIDTH = 32
)(
    input  wire clk,
    input  wire rst,
    input  wire [AXI_ADDR_WIDTH-1:0]  s_axi_awaddr,
    input  wire                       s_axi_awvalid,
    output wire                       s_axi_awready,
    input  wire [DATA_WIDTH-1:0]      s_axi_wdata,
    input  wire [(DATA_WIDTH/8)-1:0]  s_axi_wstrb,
    input  wire                       s_axi_wvalid,
    output wire                       s_axi_wready,
    output reg  [1:0]                 s_axi_bresp,
    output reg                        s_axi_bvalid,
    input  wire                       s_axi_bready,
    input  wire [AXI_ADDR_WIDTH-1:0]  s_axi_araddr,
    input  wire                       s_axi_arvalid,
    output wire                       s_axi_arready,
    output reg  [DATA_WIDTH-1:0]      s_axi_rdata,
    output reg  [1:0]                 s_axi_rresp,
    output reg                        s_axi_rvalid,
    input  wire                       s_axi_rready,

    output wire                       start_calc,
    output wire [14:0]                num_layers,

    output wire [CFG_REG_NUM*DATA_WIDTH-1:0]    cfg_bus,
    output wire [SIGVAL_REG_NUM*DATA_WIDTH-1:0] sigval_bus,
    output wire [WEIGHT_REG_NUM*DATA_WIDTH-1:0] weight_bus,
    output wire [BIAS_REG_NUM*DATA_WIDTH-1:0]   bias_bus
);

    reg [DATA_WIDTH-1:0] cfg_regs    [0:CFG_REG_NUM-1];
    reg [DATA_WIDTH-1:0] sigval_regs [0:SIGVAL_REG_NUM-1];
    reg [DATA_WIDTH-1:0] weight_regs [0:WEIGHT_REG_NUM-1];
    reg [DATA_WIDTH-1:0] bias_regs   [0:BIAS_REG_NUM-1];

    // ---------------------------------------------------------
    // Register-0 definition per updated spec
    // cfg_regs[0][31]    : start bit (software visible)
    // cfg_regs[0][30:16] : number of layers
    // cfg_regs[0][15:0]  : num_neuron_0
    // ---------------------------------------------------------
    assign num_layers = cfg_regs[0][30:16];

    // 5-cycle start pulse generator
    reg        start_calc_q;
    reg [2:0]  start_pulse_cnt;

    assign start_calc = start_calc_q;

    localparam integer TOTAL_WORDS = CFG_REG_NUM + SIGVAL_REG_NUM + WEIGHT_REG_NUM + BIAS_REG_NUM;

    function automatic [15:0] word_addr(input [AXI_ADDR_WIDTH-1:0] byte_addr);
        begin
            word_addr = byte_addr[15:0] >> 2;
        end
    endfunction

    function automatic addr_in_range(input [AXI_ADDR_WIDTH-1:0] byte_addr);
        reg [15:0] wa;
        begin
            wa = word_addr(byte_addr);
            addr_in_range = (wa < TOTAL_WORDS);
        end
    endfunction

    function automatic [DATA_WIDTH-1:0] do_read(input [AXI_ADDR_WIDTH-1:0] byte_addr);
        reg [15:0] wa;
        begin
            wa = word_addr(byte_addr);
            if (wa < CFG_REG_NUM)
                do_read = cfg_regs[wa];
            else if (wa < (CFG_REG_NUM + SIGVAL_REG_NUM))
                do_read = sigval_regs[wa - CFG_REG_NUM];
            else if (wa < (CFG_REG_NUM + SIGVAL_REG_NUM + WEIGHT_REG_NUM))
                do_read = weight_regs[wa - CFG_REG_NUM - SIGVAL_REG_NUM];
            else if (wa < (CFG_REG_NUM + SIGVAL_REG_NUM + WEIGHT_REG_NUM + BIAS_REG_NUM))
                do_read = bias_regs[wa - CFG_REG_NUM - SIGVAL_REG_NUM - WEIGHT_REG_NUM];
            else
                do_read = {DATA_WIDTH{1'b0}};
        end
    endfunction

    task automatic do_write(
        input [AXI_ADDR_WIDTH-1:0]       byte_addr,
        input [DATA_WIDTH-1:0]           wdata,
        input [(DATA_WIDTH/8)-1:0]       wstrb
    );
        reg [15:0] wa;
        reg [DATA_WIDTH-1:0] cur;
        integer b;
        begin
            wa = word_addr(byte_addr);

            if (wa < CFG_REG_NUM)
                cur = cfg_regs[wa];
            else if (wa < (CFG_REG_NUM + SIGVAL_REG_NUM))
                cur = sigval_regs[wa - CFG_REG_NUM];
            else if (wa < (CFG_REG_NUM + SIGVAL_REG_NUM + WEIGHT_REG_NUM))
                cur = weight_regs[wa - CFG_REG_NUM - SIGVAL_REG_NUM];
            else if (wa < (CFG_REG_NUM + SIGVAL_REG_NUM + WEIGHT_REG_NUM + BIAS_REG_NUM))
                cur = bias_regs[wa - CFG_REG_NUM - SIGVAL_REG_NUM - WEIGHT_REG_NUM];
            else
                cur = {DATA_WIDTH{1'b0}};

            for (b = 0; b < (DATA_WIDTH/8); b = b + 1) begin
                if (wstrb[b]) begin
                    cur[8*b +: 8] = wdata[8*b +: 8];
                end
            end

            if (wa < CFG_REG_NUM)
                cfg_regs[wa] <= cur;
            else if (wa < (CFG_REG_NUM + SIGVAL_REG_NUM))
                sigval_regs[wa - CFG_REG_NUM] <= cur;
            else if (wa < (CFG_REG_NUM + SIGVAL_REG_NUM + WEIGHT_REG_NUM))
                weight_regs[wa - CFG_REG_NUM - SIGVAL_REG_NUM] <= cur;
            else if (wa < (CFG_REG_NUM + SIGVAL_REG_NUM + WEIGHT_REG_NUM + BIAS_REG_NUM))
                bias_regs[wa - CFG_REG_NUM - SIGVAL_REG_NUM - WEIGHT_REG_NUM] <= cur;
        end
    endtask

    reg [AXI_ADDR_WIDTH-1:0] awaddr_q;
    reg                      aw_seen;
    reg [DATA_WIDTH-1:0]     wdata_q;
    reg [(DATA_WIDTH/8)-1:0] wstrb_q;
    reg                      w_seen;

    assign s_axi_awready = (!aw_seen) && (!s_axi_bvalid);
    assign s_axi_wready  = (!w_seen)  && (!s_axi_bvalid);
    assign s_axi_arready = (!s_axi_rvalid);

    integer i;
    genvar g;
    generate
        for (g = 0; g < CFG_REG_NUM; g = g + 1) begin : GEN_CFG_BUS
            assign cfg_bus[g*DATA_WIDTH +: DATA_WIDTH] = cfg_regs[g];
        end

        for (g = 0; g < SIGVAL_REG_NUM; g = g + 1) begin : GEN_SIGVAL_BUS
            assign sigval_bus[g*DATA_WIDTH +: DATA_WIDTH] = sigval_regs[g];
        end

        for (g = 0; g < WEIGHT_REG_NUM; g = g + 1) begin : GEN_WEIGHT_BUS
            assign weight_bus[g*DATA_WIDTH +: DATA_WIDTH] = weight_regs[g];
        end

        for (g = 0; g < BIAS_REG_NUM; g = g + 1) begin : GEN_BIAS_BUS
            assign bias_bus[g*DATA_WIDTH +: DATA_WIDTH] = bias_regs[g];
        end
    endgenerate

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            for (i = 0; i < CFG_REG_NUM; i = i + 1)
                cfg_regs[i] <= {DATA_WIDTH{1'b0}};
            for (i = 0; i < SIGVAL_REG_NUM; i = i + 1)
                sigval_regs[i] <= {DATA_WIDTH{1'b0}};
            for (i = 0; i < WEIGHT_REG_NUM; i = i + 1)
                weight_regs[i] <= {DATA_WIDTH{1'b0}};
            for (i = 0; i < BIAS_REG_NUM; i = i + 1)
                bias_regs[i] <= {DATA_WIDTH{1'b0}};

            awaddr_q       <= {AXI_ADDR_WIDTH{1'b0}};
            aw_seen        <= 1'b0;
            wdata_q        <= {DATA_WIDTH{1'b0}};
            wstrb_q        <= {(DATA_WIDTH/8){1'b0}};
            w_seen         <= 1'b0;
            s_axi_bvalid   <= 1'b0;
            s_axi_bresp    <= 2'b00;
            s_axi_rvalid   <= 1'b0;
            s_axi_rdata    <= {DATA_WIDTH{1'b0}};
            s_axi_rresp    <= 2'b00;

            start_calc_q   <= 1'b0;
            start_pulse_cnt<= 3'd0;
        end else begin
            // default pulse countdown behavior
            if (start_pulse_cnt != 3'd0) begin
                start_calc_q <= 1'b1;
                start_pulse_cnt <= start_pulse_cnt - 3'd1;
            end else begin
                start_calc_q <= 1'b0;
            end

            if (s_axi_awready && s_axi_awvalid) begin
                awaddr_q <= s_axi_awaddr;
                aw_seen  <= 1'b1;
            end

            if (s_axi_wready && s_axi_wvalid) begin
                wdata_q <= s_axi_wdata;
                wstrb_q <= s_axi_wstrb;
                w_seen  <= 1'b1;
            end

            if (!s_axi_bvalid && aw_seen && w_seen) begin
                if (addr_in_range(awaddr_q)) begin
                    do_write(awaddr_q, wdata_q, wstrb_q);
                    s_axi_bresp <= 2'b00;

                    // Detect write of cfg_reg0[31] = 1 and start a fresh 5-cycle pulse
                    if ((word_addr(awaddr_q) == 16'd0) &&
                        wstrb_q[3] &&
                        wdata_q[31]) begin
                        start_calc_q    <= 1'b1;
                        start_pulse_cnt <= 3'd4; // current cycle + next 4 cycles = 5 total
                    end
                end else begin
                    s_axi_bresp <= 2'b10;
                end
                s_axi_bvalid <= 1'b1;
                aw_seen      <= 1'b0;
                w_seen       <= 1'b0;
            end

            if (s_axi_bvalid && s_axi_bready) begin
                s_axi_bvalid <= 1'b0;
            end

            if (s_axi_arready && s_axi_arvalid) begin
                if (addr_in_range(s_axi_araddr)) begin
                    s_axi_rdata <= do_read(s_axi_araddr);
                    s_axi_rresp <= 2'b00;
                end else begin
                    s_axi_rdata <= {DATA_WIDTH{1'b0}};
                    s_axi_rresp <= 2'b10;
                end
                s_axi_rvalid <= 1'b1;
            end

            if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid <= 1'b0;
            end
        end
    end

endmodule