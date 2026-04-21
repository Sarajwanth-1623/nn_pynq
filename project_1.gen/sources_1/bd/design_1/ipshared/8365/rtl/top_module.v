`timescale 1ns/1ps

module top_module #(
    parameter integer NUM_LAYERS      = 4,
    parameter integer MAX_NEURONS     = 64,
    parameter integer DATA_BITS       = 32,
    parameter integer NUM_MULTIPLIERS = 1,
    parameter integer CFG_REG_NUM     = 8,
    parameter integer AXI_ADDR_WIDTH  = 32,
    parameter integer ACC_WIDTH       = (2*DATA_BITS + 8)
)(
    input  wire clk,
    input  wire reset,

    input  wire [AXI_ADDR_WIDTH-1:0]  s_axi_awaddr,
    input  wire                       s_axi_awvalid,
    output wire                       s_axi_awready,

    input  wire [31:0]                s_axi_wdata,
    input  wire [3:0]                 s_axi_wstrb,
    input  wire                       s_axi_wvalid,
    output wire                       s_axi_wready,

    output wire [1:0]                 s_axi_bresp,
    output wire                       s_axi_bvalid,
    input  wire                       s_axi_bready,

    input  wire [AXI_ADDR_WIDTH-1:0]  s_axi_araddr,
    input  wire                       s_axi_arvalid,
    output wire                       s_axi_arready,

    output wire [31:0]                s_axi_rdata,
    output wire [1:0]                 s_axi_rresp,
    output wire                       s_axi_rvalid,
    input  wire                       s_axi_rready,
    
    output wire blink_led
);

wire [CFG_REG_NUM*32-1:0]                              cfg_bus;
wire [MAX_NEURONS*32-1:0]                              sigval_bus;
wire [72*32-1:0]   weight_bus;
wire [(NUM_LAYERS-1)*MAX_NEURONS*32-1:0]               bias_bus;

wire        start_calc;
wire [14:0] num_layers;

axi_lite_register_bank #(
    .CFG_REG_NUM    (CFG_REG_NUM),
    .SIGVAL_REG_NUM (MAX_NEURONS),
    .WEIGHT_REG_NUM (72),
    .BIAS_REG_NUM   ((NUM_LAYERS-1)*MAX_NEURONS),
    .DATA_WIDTH     (32),
    .AXI_ADDR_WIDTH (AXI_ADDR_WIDTH)
) REG_BANK (
    .clk(clk),
    .rst(reset),
    .s_axi_awaddr (s_axi_awaddr),
    .s_axi_awvalid(s_axi_awvalid),
    .s_axi_awready(s_axi_awready),
    .s_axi_wdata  (s_axi_wdata),
    .s_axi_wstrb  (s_axi_wstrb),
    .s_axi_wvalid (s_axi_wvalid),
    .s_axi_wready (s_axi_wready),
    .s_axi_bresp  (s_axi_bresp),
    .s_axi_bvalid (s_axi_bvalid),
    .s_axi_bready (s_axi_bready),
    .s_axi_araddr (s_axi_araddr),
    .s_axi_arvalid(s_axi_arvalid),
    .s_axi_arready(s_axi_arready),
    .s_axi_rdata  (s_axi_rdata),
    .s_axi_rresp  (s_axi_rresp),
    .s_axi_rvalid (s_axi_rvalid),
    .s_axi_rready (s_axi_rready),
    .start_calc   (start_calc),
    .num_layers   (num_layers),
    .cfg_bus      (cfg_bus),
    .sigval_bus   (sigval_bus),
    .weight_bus   (weight_bus),
    .bias_bus     (bias_bus)
);

function automatic [31:0] get_cfg_word;
    input integer idx;
begin
    case (idx)
        0: get_cfg_word = cfg_bus[31:0];
        1: get_cfg_word = cfg_bus[63:32];
        2: get_cfg_word = cfg_bus[95:64];
        3: get_cfg_word = cfg_bus[127:96];
        4: get_cfg_word = cfg_bus[159:128];
        5: get_cfg_word = cfg_bus[191:160];
        6: get_cfg_word = cfg_bus[223:192];
        7: get_cfg_word = cfg_bus[255:224];
        default: get_cfg_word = 32'd0;
    endcase
end
endfunction

function automatic integer get_neuron_count;
    input integer layer_idx;
    reg [31:0] cfg_word;
begin
    cfg_word = get_cfg_word(layer_idx);

    if (layer_idx == 0)
        get_neuron_count = cfg_word[15:0];
    else
        //get_neuron_count = cfg_word[7:0];
        get_neuron_count = cfg_word;  
end
endfunction

function automatic signed [DATA_BITS-1:0] get_weight_val;
    input integer layer_idx;   // network layer index
    input integer neuron_idx;  // destination neuron in current layer
    input integer input_idx;   // source neuron from previous layer

    integer weight_layer_idx;
    integer layer_base;
    integer prev_count;
    integer curr_count;
    integer l;
    integer flat_idx;
begin
   /* // layer 0 is pass-through, so no weights used there
    if (layer_idx == 0) begin
        get_weight_val = {DATA_BITS{1'b0}};
    end else begin
        // convert network layer index to weight-matrix index
        // layer_idx=1 => first weight matrix (layer0->layer1)
        // layer_idx=2 => second weight matrix (layer1->layer2)
        weight_layer_idx = layer_idx - 1;

        layer_base = 0;

        // skip all previous weight matrices
        for (l = 0; l < weight_layer_idx; l = l + 1) begin
            prev_count = get_neuron_count(l);
            curr_count = get_neuron_count(l + 1);
            layer_base = layer_base + (prev_count * curr_count);
        end

        // dimensions of current weight matrix
        prev_count = get_neuron_count(layer_idx - 1);
        curr_count = get_neuron_count(layer_idx);

        // TB write order:
        // for (dst = 0; dst < curr_count; dst++)
        //   for (src = 0; src < prev_count; src++)
        //       write W[src][dst]
        if ((input_idx < prev_count) && (neuron_idx < curr_count)) begin
            flat_idx = layer_base + (neuron_idx * prev_count) + input_idx;
            get_weight_val = weight_bus[(flat_idx*32) +: DATA_BITS];
        end else begin
            get_weight_val = {DATA_BITS{1'b0}};
        end
    end
end
*/
 get_weight_val = 1'b1;
end
endfunction


/*
function automatic signed [DATA_BITS-1:0] get_weight_val;
    input integer layer_idx;   // 0 => weights from layer0 to layer1
    input integer neuron_idx;  // destination neuron index
    input integer input_idx;   // source neuron index

    integer layer_base;
    integer prev_count;
    integer curr_count;
    integer l;
    integer flat_idx;
begin
    layer_base = 0;

    // Skip all weights belonging to earlier layer-to-layer connections
    for (l = 0; l < layer_idx; l = l + 1) begin
        prev_count = get_neuron_count(l);
        curr_count = get_neuron_count(l + 1);
        layer_base = layer_base + (prev_count * curr_count);
    end

    // Current layer connection dimensions
    prev_count = get_neuron_count(layer_idx);
    curr_count = get_neuron_count(layer_idx + 1);

    // TB write order:
    // for (dst = 0; dst < curr_count; dst++)
    //   for (src = 0; src < prev_count; src++)
    //       write W[src][dst]
    //
    // So flat index is:
    //   layer_base + (destination neuron block) + source offset

    if ((input_idx < prev_count) && (neuron_idx < curr_count)) begin
        flat_idx = layer_base + (neuron_idx * prev_count) + input_idx;
        get_weight_val = weight_bus[(flat_idx*32) +: DATA_BITS];
    end else begin
        get_weight_val = {DATA_BITS{1'b0}};
    end
end
endfunction

*/

/* old faulty implementation
// write order: W[layer][src][dst]
function automatic signed [DATA_BITS-1:0] get_weight_val;
    input integer layer_idx;
    input integer neuron_idx;
    input integer input_idx;

    integer layer_base;
    integer prev_count;
    integer curr_count;
    integer l;
    integer flat_idx;
begin
    layer_base = 0;

    for (l = 0; l < layer_idx; l = l + 1) begin
        prev_count = get_neuron_count(l);
        curr_count = get_neuron_count(l + 1);
        layer_base = layer_base + (prev_count * curr_count);
    end

    prev_count = get_neuron_count(layer_idx);
    curr_count = get_neuron_count(layer_idx + 1);

    if ((input_idx < prev_count) && (neuron_idx < curr_count)) begin
        flat_idx = layer_base + (input_idx * curr_count) + neuron_idx;
        get_weight_val = weight_bus[(flat_idx*32) +: DATA_BITS];
    end else begin
        get_weight_val = {DATA_BITS{1'b0}};
    end
end
endfunction
*/

/* 
function automatic signed [DATA_BITS-1:0] get_bias_val;
    input integer layer_idx;
    input integer neuron_idx;

    integer bias_base;
    integer curr_count;
    integer l;
    integer flat_idx;
begin
    bias_base = 0;

    for (l = 0; l < layer_idx; l = l + 1) begin
        curr_count = get_neuron_count(l + 1);
        bias_base = bias_base + curr_count;
    end

    curr_count = get_neuron_count(layer_idx + 1);

    if (neuron_idx < curr_count) begin
        flat_idx = bias_base + neuron_idx;
        get_bias_val = bias_bus[(flat_idx*32) +: DATA_BITS];
    end else begin
        get_bias_val = {DATA_BITS{1'b0}};
    end
end
endfunction
*/


function automatic signed [DATA_BITS-1:0] get_bias_val;
    input integer layer_idx;   // network layer index
    input integer neuron_idx;

    integer bias_layer_idx;
    integer bias_base;
    integer curr_count;
    integer l;
    integer flat_idx;
begin
//LOOP CONDITION DOESNT CONVERGE AFTER 2000 ITERATION
   /* // no bias for input layer pass-through
    if (layer_idx == 0) begin
        get_bias_val = {DATA_BITS{1'b0}};
    end else begin
        // layer_idx=1 => first bias block (hidden layer)
        // layer_idx=2 => second bias block (output layer)
        bias_layer_idx = layer_idx - 1;

        bias_base = 0;

        for (l = 0; l < bias_layer_idx; l = l + 1) begin
            curr_count = get_neuron_count(l + 1);
            bias_base = bias_base + curr_count;
        end

        curr_count = get_neuron_count(layer_idx);

        if (neuron_idx < curr_count) begin
            flat_idx = bias_base + neuron_idx;
            get_bias_val = bias_bus[(flat_idx*32) +: DATA_BITS];
        end else begin
            get_bias_val = {DATA_BITS{1'b0}};
        end
    end
    */
    get_bias_val =1'b0;
end
endfunction

 
reg signed [DATA_BITS-1:0] act_buf0 [0:MAX_NEURONS-1];
reg signed [DATA_BITS-1:0] act_buf1 [0:MAX_NEURONS-1];
reg                        buf_sel;
reg                        start_calc_d;
reg [7:0]                  curr_layer_neurons_q;

wire                       start_calc_rise;
assign start_calc_rise = start_calc & ~start_calc_d;

wire [0:0] tracker_activate_fsm;
wire [2:0] tracker_state;
wire [2:0] tracker_layer_idx;
wire [7:0] tracker_neuron_idx;
wire [7:0] prev_layer_neurons;
wire [7:0] curr_layer_neurons;
wire       tracker_done;
wire [0:0] fsm_done_vec;

neuron_tracker_fsm #(
    .num_act_fun(1)
) tracker (
    .clk               (clk),
    .reset             (reset),
    .start_calc        (start_calc),
    .config_done       (1'b1),
    .all_layers_done   (1'b0),
    .reg_bits          (cfg_bus[255:0]),
    .num_layers        (num_layers[2:0]),
    .fsm_done          (fsm_done_vec),
    .state             (tracker_state),
    .activate_fsm      (tracker_activate_fsm),
    .current_layer_idx (tracker_layer_idx),
    .current_neuron_idx(tracker_neuron_idx),
    .prev_layer_neurons(prev_layer_neurons),
    .curr_layer_neurons(curr_layer_neurons),
    .tracker_done      (tracker_done)
);

// Build full vectors for current neuron
reg signed [(MAX_NEURONS*DATA_BITS)-1:0] prev_layer_vec_r;
reg signed [(MAX_NEURONS*DATA_BITS)-1:0] weight_vec_r;
reg signed [DATA_BITS-1:0]               bias_in_r;

integer vi;
always @(*) begin
    prev_layer_vec_r = {(MAX_NEURONS*DATA_BITS){1'b0}};
    weight_vec_r     = {(MAX_NEURONS*DATA_BITS){1'b0}};
    bias_in_r        = get_bias_val(tracker_layer_idx, tracker_neuron_idx);

    for (vi = 0; vi < MAX_NEURONS; vi = vi + 1) begin
        if (tracker_layer_idx == 3'd0)
            prev_layer_vec_r[(vi*DATA_BITS) +: DATA_BITS] = sigval_bus[(vi*32) +: DATA_BITS];
        else if (buf_sel == 1'b0)
            prev_layer_vec_r[(vi*DATA_BITS) +: DATA_BITS] = act_buf0[vi];
        else
            prev_layer_vec_r[(vi*DATA_BITS) +: DATA_BITS] = act_buf1[vi];

        weight_vec_r[(vi*DATA_BITS) +: DATA_BITS] =
            get_weight_val(tracker_layer_idx, tracker_neuron_idx, vi);
    end
end

wire                          act_valid_in;
wire signed [DATA_BITS-1:0]   act_sum_in;
wire                          act_valid;
wire signed [DATA_BITS-1:0]   act_out;
wire                          write_valid;
wire [7:0]                    write_neuron_idx;
wire signed [DATA_BITS-1:0]   write_data;
wire                          neuron_fsm_done;
wire [3:0]                    neuron_output_dummy;
wire [NUM_MULTIPLIERS-1:0]    neuron_multiplier_start_dummy;
wire                          mac_complete_dummy;
wire [7:0]                    input_base_dummy;

neuronstatemachine #(
    .num_layer_bits         (3),
    .neurons_per_layer_bits (8),
    .num_multiplier_bits    (4),
    .layer_outputs_bits     (4),
    .weights_bits           (4),
    .num_multipliers_p      (NUM_MULTIPLIERS),
    .outputdata_bits        (4),
    .input_index_bits       (8),
    .DATA_BITS              (DATA_BITS),
    .MAX_NEURONS            (MAX_NEURONS),
    .ACC_WIDTH              (ACC_WIDTH)
) neuron_fsm (
    .clk              (clk),
    .reset            (reset),
    .green_signal     (tracker_activate_fsm[0]),
    .num_layers       (num_layers[2:0]),
    .neurons_per_layer(curr_layer_neurons),
    .num_multipliers  (NUM_MULTIPLIERS[3:0]),
    .layer_outputs    (4'b0000),
    .weights          (4'b0000),
    .multiplier_done  ({NUM_MULTIPLIERS{1'b0}}),
    .layer_idx        (tracker_layer_idx),
    .neuron_idx       (tracker_neuron_idx),
    .prev_layer_neurons(prev_layer_neurons),
    .prev_layer_vec   (prev_layer_vec_r),
    .weight_vec       (weight_vec_r),
    .bias_in          (bias_in_r),
    .act_valid_in     (act_valid_in),
    .act_sum_in       (act_sum_in),
    .act_valid_out    (act_valid),
    .act_out          (act_out),
    .write_valid      (write_valid),
    .write_neuron_idx (write_neuron_idx),
    .write_data       (write_data),
    .done             (neuron_fsm_done),
    .output_data      (neuron_output_dummy),
    .multiplier_start (neuron_multiplier_start_dummy),
    .stop_signal      (mac_complete_dummy),
    .input_base       (input_base_dummy)
);

wire                          act_mul_start;
wire signed [DATA_BITS-1:0]   act_mul_a;
wire signed [DATA_BITS-1:0]   act_mul_b;
wire                          act_mul_done;
wire signed [2*DATA_BITS-1:0] act_mul_result;
wire [0:0]                    act_mul_start_bus;
wire [0:0]                    act_mul_done_bus;
wire signed [2*DATA_BITS-1:0] act_mul_result_bus;

assign act_mul_start_bus[0] = act_mul_start;
assign act_mul_done         = act_mul_done_bus[0];
assign act_mul_result       = act_mul_result_bus;

multiplier #(
    .DATA_WIDTH      (DATA_BITS),
    .NUM_MULTIPLIERS (1)
) act_mult (
    .clk             (clk),
    .reset           (reset),
    .multiplier_start(act_mul_start_bus),
    .a               (act_mul_a),
    .b               (act_mul_b),
    .multiplier_done (act_mul_done_bus),
    .product         (act_mul_result_bus)
);

activation_function #(
    .WIDTH(DATA_BITS)
) u_activation (
    .clk       (clk),
    .rst       (reset),
    .act_sel   (cfg_bus[1]),
    .sum_in    (act_sum_in),
    .valid_in  (act_valid_in),
    .mul_start (act_mul_start),
    .mul_a     (act_mul_a),
    .mul_b     (act_mul_b),
    .mul_done  (act_mul_done),
    .mul_result(act_mul_result),
    .act_out   (act_out),
    .valid_out (act_valid)
);

assign fsm_done_vec[0] = neuron_fsm_done;

integer n;
always @(posedge clk or posedge reset) begin
    if (reset) begin
        buf_sel              <= 1'b0;
        start_calc_d         <= 1'b0;
        curr_layer_neurons_q <= 8'd0;
        for (n = 0; n < MAX_NEURONS; n = n + 1) begin
            act_buf0[n] <= {DATA_BITS{1'b0}};
            act_buf1[n] <= {DATA_BITS{1'b0}};
        end
    end else begin
        start_calc_d         <= start_calc;
        curr_layer_neurons_q <= curr_layer_neurons;

        if (start_calc_rise) begin
            buf_sel <= 1'b0;
            for (n = 0; n < MAX_NEURONS; n = n + 1) begin
                act_buf0[n] <= sigval_bus[(n*32) +: DATA_BITS];
                act_buf1[n] <= {DATA_BITS{1'b0}};
            end
        end else begin
            if (write_valid) begin
                if (buf_sel == 1'b0)
                    act_buf1[write_neuron_idx] <= write_data;
                else
                    act_buf0[write_neuron_idx] <= write_data;

                if ((write_neuron_idx == (curr_layer_neurons_q - 8'd1)) &&
                    (tracker_done == 1'b0))
                    buf_sel <= ~buf_sel;
            end
        end
    end
end

wire cond_match;

assign cond_match = (act_buf1[0] == 32'd4) && (act_buf1[1] == 32'd4);
assign blink_led  = cond_match;

endmodule