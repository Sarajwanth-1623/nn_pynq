`timescale 1ns/1ps

module activation_function #(
    parameter integer WIDTH = 16,
    parameter integer FRAC_BITS = 12
)(
    input  wire                         clk,
    input  wire                         rst,
    input  wire                         act_sel,
    input  wire signed [WIDTH-1:0]      sum_in,
    input  wire                         valid_in,
    output reg                          mul_start,
    output reg  signed [WIDTH-1:0]      mul_a,
    output reg  signed [WIDTH-1:0]      mul_b,
    input  wire                         mul_done,
    input  wire signed [2*WIDTH-1:0]    mul_result,
    output reg  signed [WIDTH-1:0]      act_out,
    output reg                          valid_out
);
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            act_out   <= {WIDTH{1'b0}};
            valid_out <= 1'b0;

            // multiplier unused
            mul_start <= 1'b0;
            mul_a     <= {WIDTH{1'b0}};
            mul_b     <= {WIDTH{1'b0}};
        end
        else begin

            // multiplier permanently disabled
            mul_start <= 1'b0;
            mul_a     <= {WIDTH{1'b0}};
            mul_b     <= {WIDTH{1'b0}};

            if (valid_in) begin
                valid_out <= 1'b1;

                // ---------------------------
                // ReLU activation
                // ---------------------------
                if (sum_in[WIDTH-1] == 1'b1)    // negative
                    act_out <= {WIDTH{1'b0}};
                else
                    act_out <= sum_in;

            end
            else begin
                valid_out <= 1'b0;
            end
        end
    end
endmodule