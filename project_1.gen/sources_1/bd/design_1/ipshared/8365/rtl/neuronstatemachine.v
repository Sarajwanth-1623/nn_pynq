`timescale 1ns/1ps

module neuronstatemachine
#(
    parameter integer num_layer_bits         = 3,
    parameter integer neurons_per_layer_bits = 8,
    parameter integer num_multiplier_bits    = 4,
    parameter integer layer_outputs_bits     = 4,
    parameter integer weights_bits           = 4,
    parameter integer num_multipliers_p      = 1,
    parameter integer outputdata_bits        = 4,
    parameter integer input_index_bits       = 8,
    parameter integer DATA_BITS              = 32,
    parameter integer MAX_NEURONS            = 64,
    parameter integer ACC_WIDTH              = (2*DATA_BITS + 8)
)
(
    input  wire                                      clk,
    input  wire                                      reset,
    input  wire                                      green_signal,

    // legacy ports preserved
    input  wire [num_layer_bits-1:0]                 num_layers,
    input  wire [neurons_per_layer_bits-1:0]         neurons_per_layer,
    input  wire [num_multiplier_bits-1:0]            num_multipliers,
    input  wire [layer_outputs_bits-1:0]             layer_outputs,
    input  wire [weights_bits-1:0]                   weights,
    input  wire [num_multipliers_p-1:0]              multiplier_done,

    // new useful control/data ports
    input  wire [num_layer_bits-1:0]                 layer_idx,
    input  wire [input_index_bits-1:0]               neuron_idx,
    input  wire [neurons_per_layer_bits-1:0]         prev_layer_neurons,
    input  wire signed [(MAX_NEURONS*DATA_BITS)-1:0] prev_layer_vec,
    input  wire signed [(MAX_NEURONS*DATA_BITS)-1:0] weight_vec,
    input  wire signed [DATA_BITS-1:0]               bias_in,

    // activation handshake
    output reg                                       act_valid_in,
    output reg  signed [DATA_BITS-1:0]               act_sum_in,
    input  wire                                      act_valid_out,
    input  wire signed [DATA_BITS-1:0]               act_out,

    // writeback
    output reg                                       write_valid,
    output reg  [input_index_bits-1:0]               write_neuron_idx,
    output reg  signed [DATA_BITS-1:0]               write_data,

    // legacy outputs preserved
    output reg                                       done,
    output reg  [outputdata_bits-1:0]                output_data,
    output reg  [num_multipliers_p-1:0]              multiplier_start,
    output reg                                       stop_signal,
    output reg  [input_index_bits-1:0]               input_base
);

    localparam [3:0] IDLE      = 4'd0;
    localparam [3:0] PASS0     = 4'd1;
    localparam [3:0] CLRACC    = 4'd2;
    localparam [3:0] LOAD      = 4'd3;
    localparam [3:0] STARTMUL  = 4'd4;
    localparam [3:0] WAITMUL   = 4'd5;
    localparam [3:0] ACCUM     = 4'd6;
    localparam [3:0] NEXTSRC   = 4'd7;
    localparam [3:0] FINALIZE  = 4'd8;
    localparam [3:0] WAITACT   = 4'd9;
    localparam [3:0] WRITEBACK = 4'd10;
    localparam [3:0] DONE_S    = 4'd11;

    reg [3:0] state;
    reg [input_index_bits-1:0] src_idx;

    reg                         clear_acc;
    reg                         mul_start_int;
    reg                         acc_enable;
    reg signed [DATA_BITS-1:0]  mac_a;
    reg signed [DATA_BITS-1:0]  mac_b;

    wire                        mul_done_int;
    wire signed [2*DATA_BITS-1:0] product_int;
    wire signed [ACC_WIDTH-1:0]   acc_value_int;

    mac_block #(
        .DATA_WIDTH(DATA_BITS),
        .ACC_WIDTH (ACC_WIDTH)
    ) u_mac (
        .clk      (clk),
        .reset    (reset),
        .clear_acc(clear_acc),
        .mul_start(mul_start_int),
        .acc_enable(acc_enable),
        .a        (mac_a),
        .b        (mac_b),
        .mul_done (mul_done_int),
        .product  (product_int),
        .acc_value(acc_value_int)
    );

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state            <= IDLE;
            src_idx          <= {input_index_bits{1'b0}};
            clear_acc        <= 1'b0;
            mul_start_int    <= 1'b0;
            acc_enable       <= 1'b0;
            mac_a            <= {DATA_BITS{1'b0}};
            mac_b            <= {DATA_BITS{1'b0}};
            act_valid_in     <= 1'b0;
            act_sum_in       <= {DATA_BITS{1'b0}};
            write_valid      <= 1'b0;
            write_neuron_idx <= {input_index_bits{1'b0}};
            write_data       <= {DATA_BITS{1'b0}};
            done             <= 1'b0;
            output_data      <= {outputdata_bits{1'b0}};
            multiplier_start <= {num_multipliers_p{1'b0}};
            stop_signal      <= 1'b0;
            input_base       <= {input_index_bits{1'b0}};
        end else begin
            clear_acc        <= 1'b0;
            mul_start_int    <= 1'b0;
            acc_enable       <= 1'b0;
            act_valid_in     <= 1'b0;
            write_valid      <= 1'b0;
            done             <= 1'b0;
            multiplier_start <= {num_multipliers_p{1'b0}};
            stop_signal      <= 1'b0;

            case (state)
                IDLE: begin
                    src_idx    <= {input_index_bits{1'b0}};
                    input_base <= {input_index_bits{1'b0}};
                    if (green_signal) begin
                        if (layer_idx == {num_layer_bits{1'b0}})
                            state <= PASS0;
                        else
                            state <= CLRACC;
                    end
                end

                // layer 0: direct pass-through, no MAC
                PASS0: begin
                    act_sum_in   <= prev_layer_vec[(neuron_idx*DATA_BITS) +: DATA_BITS];
                    act_valid_in <= 1'b1;
                    state        <= WAITACT;
                end

                CLRACC: begin
                    clear_acc  <= 1'b1;
                    src_idx    <= {input_index_bits{1'b0}};
                    input_base <= {input_index_bits{1'b0}};
                    state      <= LOAD;
                end

                LOAD: begin
                    if (src_idx < prev_layer_neurons) begin
                        mac_a      <= prev_layer_vec[(src_idx*DATA_BITS) +: DATA_BITS];
                        mac_b      <= weight_vec[(src_idx*DATA_BITS) +: DATA_BITS];
                        input_base <= src_idx;
                        state      <= STARTMUL;
                    end else begin
                        state <= FINALIZE;
                    end
                end

                STARTMUL: begin
                    mul_start_int       <= 1'b1;
                    multiplier_start[0] <= 1'b1; // legacy visibility
                    state               <= WAITMUL;
                end

                WAITMUL: begin
                    if (mul_done_int)
                        state <= ACCUM;
                end

                ACCUM: begin
                    acc_enable  <= 1'b1;
                    stop_signal <= 1'b1; // pulse for debug/visibility
                    state       <= NEXTSRC;
                end

                NEXTSRC: begin
                    if (src_idx + 1 < prev_layer_neurons) begin
                        src_idx <= src_idx + {{(input_index_bits-1){1'b0}},1'b1};
                        state   <= LOAD;
                    end else begin
                        state <= FINALIZE;
                    end
                end

                FINALIZE: begin
                    act_sum_in   <= acc_value_int[DATA_BITS-1:0] + bias_in;
                    act_valid_in <= 1'b1;
                    state        <= WAITACT;
                end

                WAITACT: begin
                    if (act_valid_out)
                        state <= WRITEBACK;
                end

                WRITEBACK: begin
                    write_valid      <= 1'b1;
                    write_neuron_idx <= neuron_idx;
                    write_data       <= act_out;
                    output_data      <= act_out[outputdata_bits-1:0];
                    done             <= 1'b1;
                    stop_signal      <= 1'b1;
                    state            <= DONE_S;
                end

                DONE_S: begin
                    state <= IDLE;
                end

                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end

endmodule