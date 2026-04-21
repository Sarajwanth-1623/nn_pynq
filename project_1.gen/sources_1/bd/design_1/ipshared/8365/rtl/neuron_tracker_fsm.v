`timescale 1ns/1ps

module neuron_tracker_fsm
#(
    parameter integer num_act_fun = 1
)
(
    input  wire                         clk,
    input  wire                         reset,
    input  wire                         start_calc,
    input  wire                         config_done,
    input  wire                         all_layers_done,
    input  wire [255:0]                 reg_bits,
    input  wire [2:0]                   num_layers,
    input  wire [num_act_fun-1:0]       fsm_done,
    output reg  [2:0]                   state,
    output reg  [num_act_fun-1:0]       activate_fsm,
    output reg  [2:0]                   current_layer_idx,
    output reg  [7:0]                   current_neuron_idx,
    output reg  [7:0]                   prev_layer_neurons,
    output reg  [7:0]                   curr_layer_neurons,
    output reg                          tracker_done
);

localparam [2:0] IDLE          = 3'b000;
localparam [2:0] CONFIGURE     = 3'b001;
localparam [2:0] ITERATE_START = 3'b010;
localparam [2:0] ITERATE_STOP  = 3'b011;
localparam [2:0] DONE          = 3'b100;

reg [2:0] next_state;
reg [2:0] next_layer_idx;
reg [7:0] next_neuron_idx;
reg [7:0] next_prev_layer_neurons;
reg [7:0] next_curr_layer_neurons;
reg       next_tracker_done;
reg [num_act_fun-1:0] next_activate_fsm;

wire fsms_done;
assign fsms_done = |(fsm_done & activate_fsm);

function automatic [31:0] get_cfg_word;
    input [255:0] cfg;
    input integer idx;
begin
    case (idx)
        0: get_cfg_word = cfg[31:0];
        1: get_cfg_word = cfg[63:32];
        2: get_cfg_word = cfg[95:64];
        3: get_cfg_word = cfg[127:96];
        4: get_cfg_word = cfg[159:128];
        5: get_cfg_word = cfg[191:160];
        6: get_cfg_word = cfg[223:192];
        7: get_cfg_word = cfg[255:224];
        default: get_cfg_word = 32'd0;
    endcase
end
endfunction

function automatic [7:0] get_neuron_count;
    input integer idx;
    reg [31:0] cfg_word;
begin
    cfg_word = get_cfg_word(reg_bits, idx);
    if (idx == 0)
        get_neuron_count = cfg_word[15:0];
    else
        get_neuron_count = cfg_word[7:0];
end
endfunction

always @(posedge clk or posedge reset) begin
    if (reset) begin
        state              <= IDLE;
        activate_fsm       <= {num_act_fun{1'b0}};
        current_layer_idx  <= 3'd0;
        current_neuron_idx <= 8'd0;
        prev_layer_neurons <= 8'd0;
        curr_layer_neurons <= 8'd0;
        tracker_done       <= 1'b0;
    end else begin
        state              <= next_state;
        activate_fsm       <= next_activate_fsm;
        current_layer_idx  <= next_layer_idx;
        current_neuron_idx <= next_neuron_idx;
        prev_layer_neurons <= next_prev_layer_neurons;
        curr_layer_neurons <= next_curr_layer_neurons;
        tracker_done       <= next_tracker_done;
    end
end

always @(*) begin
    next_prev_layer_neurons = 8'd0;
    next_curr_layer_neurons = 8'd0;

    if (current_layer_idx == 0) begin
        next_prev_layer_neurons = 8'd0;
        next_curr_layer_neurons = get_neuron_count(0);
    end else if (current_layer_idx < num_layers) begin
        next_prev_layer_neurons = get_neuron_count(current_layer_idx - 1);
        next_curr_layer_neurons = get_neuron_count(current_layer_idx);
    end
end

always @(*) begin
    next_state        = state;
    next_activate_fsm = {num_act_fun{1'b0}};
    next_layer_idx    = current_layer_idx;
    next_neuron_idx   = current_neuron_idx;
    next_tracker_done = tracker_done;

    case (state)
        IDLE: begin
            next_tracker_done = 1'b0;
            if (start_calc)
                next_state = CONFIGURE;
        end

        CONFIGURE: begin
            if (config_done) begin
                next_layer_idx    = 3'd0;
                next_neuron_idx   = 8'd0;
                next_state        = ITERATE_START;
            end
        end

        ITERATE_START: begin
            if ((num_layers > 3'd0) && (curr_layer_neurons != 8'd0)) begin
                next_activate_fsm[0] = 1'b1;
                next_state           = ITERATE_STOP;
            end else begin
                next_tracker_done = 1'b1;
                next_state        = DONE;
            end
        end

        ITERATE_STOP: begin
            next_activate_fsm[0] = 1'b1;

            if (all_layers_done) begin
                next_tracker_done = 1'b1;
                next_state        = DONE;
            end else if (fsms_done) begin
                if ((current_neuron_idx + 8'd1) < curr_layer_neurons) begin
                    next_neuron_idx = current_neuron_idx + 8'd1;
                    next_state      = ITERATE_START;
                end else if ((current_layer_idx + 3'd1) < num_layers) begin
                    next_layer_idx  = current_layer_idx + 3'd1;
                    next_neuron_idx = 8'd0;
                    next_state      = ITERATE_START;
                end else begin
                    next_tracker_done = 1'b1;
                    next_state        = DONE;
                end
            end
        end

        DONE: begin
            next_tracker_done = 1'b1;
            if (!start_calc)
                next_state = IDLE;
        end

        default: begin
            next_state = IDLE;
        end
    endcase
end

endmodule