`timescale 1ns/1ps

module mac_block #(
    parameter integer DATA_WIDTH = 32,
    parameter integer ACC_WIDTH  = (2*DATA_WIDTH + 8)
)(
    input  wire                         clk,
    input  wire                         reset,

    input  wire                         clear_acc,
    input  wire                         mul_start,
    input  wire                         acc_enable,

    input  wire signed [DATA_WIDTH-1:0] a,
    input  wire signed [DATA_WIDTH-1:0] b,

    output reg                          mul_done,
    output reg  signed [2*DATA_WIDTH-1:0] product,
    output reg  signed [ACC_WIDTH-1:0]  acc_value
);

    function automatic signed [2*DATA_WIDTH-1:0] booth_mult;
        input signed [DATA_WIDTH-1:0] multiplicand;
        input signed [DATA_WIDTH-1:0] multiplier;

        reg signed [2*DATA_WIDTH:0] acc;
        reg signed [2*DATA_WIDTH:0] mcand_ext;
        reg [DATA_WIDTH:0] mult_ext;
        integer j;
    begin
        acc       = {(2*DATA_WIDTH+1){1'b0}};
        mcand_ext = {{(DATA_WIDTH+1){multiplicand[DATA_WIDTH-1]}}, multiplicand};
        mult_ext  = {multiplier, 1'b0};

        for (j = 0; j < DATA_WIDTH; j = j + 1) begin
            case (mult_ext[1:0])
                2'b01: acc = acc + (mcand_ext <<< j);
                2'b10: acc = acc - (mcand_ext <<< j);
                default: acc = acc;
            endcase
            mult_ext = mult_ext >> 1;
        end

        booth_mult = acc[2*DATA_WIDTH-1:0];
    end
    endfunction

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            mul_done  <= 1'b0;
            product   <= {(2*DATA_WIDTH){1'b0}};
            acc_value <= {ACC_WIDTH{1'b0}};
        end else begin
            mul_done <= 1'b0;

            if (clear_acc)
                acc_value <= {ACC_WIDTH{1'b0}};

            if (mul_start) begin
                product  <= booth_mult(a, b);
                mul_done <= 1'b1;
            end

            if (acc_enable)
                acc_value <= acc_value + $signed(product);
        end
    end

endmodule