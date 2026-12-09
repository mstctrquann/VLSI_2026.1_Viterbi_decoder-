module vit_bmu (
    input  wire       clk,
    input  wire       rstn,
    input  wire       fsm_step_en,
    input  wire [1:0] i_data,
    output reg  [1:0] bm_00,
    output reg  [1:0] bm_11,
    output reg  [1:0] bm_01,
    output reg  [1:0] bm_10
);

    wire       r1;
    wire       r0;
    wire [1:0] bm_00_comb;
    wire [1:0] bm_11_comb;
    wire [1:0] bm_01_comb;
    wire [1:0] bm_10_comb;

    assign r1 = i_data[1];
    assign r0 = i_data[0];

    assign bm_00_comb = {1'b0, r1}  + {1'b0, r0};
    assign bm_11_comb = {1'b0, ~r1} + {1'b0, ~r0};
    assign bm_01_comb = {1'b0, r1}  + {1'b0, ~r0};
    assign bm_10_comb = {1'b0, ~r1} + {1'b0, r0};

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            bm_00 <= 2'd0;
            bm_11 <= 2'd0;
            bm_01 <= 2'd0;
            bm_10 <= 2'd0;
        end else if (fsm_step_en) begin
            bm_00 <= bm_00_comb;
            bm_11 <= bm_11_comb;
            bm_01 <= bm_01_comb;
            bm_10 <= bm_10_comb;
        end
    end

endmodule
