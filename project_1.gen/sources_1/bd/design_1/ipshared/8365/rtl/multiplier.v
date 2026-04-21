`timescale 1ns/1ps

module multiplier #(
    parameter integer DATA_WIDTH      = 16,
    parameter integer NUM_MULTIPLIERS = 16
)(
    input  wire                                             clk,
    input  wire                                             reset,
    input  wire [NUM_MULTIPLIERS-1:0]                       multiplier_start,
    input  wire signed [NUM_MULTIPLIERS*DATA_WIDTH-1:0]     a,
    input  wire signed [NUM_MULTIPLIERS*DATA_WIDTH-1:0]     b,
    output reg  [NUM_MULTIPLIERS-1:0]                       multiplier_done,
    output reg  signed [NUM_MULTIPLIERS*2*DATA_WIDTH-1:0]   product
);

    function automatic signed [2*DATA_WIDTH-1:0] booth_mult;
        input signed [DATA_WIDTH-1:0] multiplicand;
        input signed [DATA_WIDTH-1:0] multiplier;

        reg signed [2*DATA_WIDTH:0] acc;
        reg signed [2*DATA_WIDTH:0] multiplicand_ext;
        reg [DATA_WIDTH:0] multiplier_ext;
        integer j;
    begin
        acc             = {(2*DATA_WIDTH+1){1'b0}};
        multiplicand_ext = {{DATA_WIDTH{multiplicand[DATA_WIDTH-1]}}, multiplicand, 1'b0};
        multiplier_ext  = {multiplier, 1'b0};

        for (j = 0; j < DATA_WIDTH; j = j + 1) begin
            case (multiplier_ext[1:0])
                2'b01: acc = acc + (multiplicand_ext <<< j);
                2'b10: acc = acc - (multiplicand_ext <<< j);
                default: acc = acc;
            endcase
            multiplier_ext = {1'b0, multiplier_ext[DATA_WIDTH:1]};
        end

        booth_mult = acc[2*DATA_WIDTH-1:0];
    end
    endfunction

    integer i;
    reg signed [DATA_WIDTH-1:0] a_lane;
    reg signed [DATA_WIDTH-1:0] b_lane;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            multiplier_done <= {NUM_MULTIPLIERS{1'b0}};
            product         <= {(NUM_MULTIPLIERS*2*DATA_WIDTH){1'b0}};
        end else begin
            multiplier_done <= {NUM_MULTIPLIERS{1'b0}};

            for (i = 0; i < NUM_MULTIPLIERS; i = i + 1) begin
                if (multiplier_start[i] == 1'b1) begin
                    a_lane = a[(i*DATA_WIDTH) +: DATA_WIDTH];
                    b_lane = b[(i*DATA_WIDTH) +: DATA_WIDTH];
                    product[(i*2*DATA_WIDTH) +: (2*DATA_WIDTH)] <= booth_mult(a_lane, b_lane);
                    multiplier_done[i] <= 1'b1;
                end else begin
                    product[(i*2*DATA_WIDTH) +: (2*DATA_WIDTH)] <= product[(i*2*DATA_WIDTH) +: (2*DATA_WIDTH)];
                end
            end
        end
    end

endmodule