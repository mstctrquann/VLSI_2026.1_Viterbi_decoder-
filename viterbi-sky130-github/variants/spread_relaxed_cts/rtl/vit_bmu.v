module vit_bmu (
    input  wire       clk,
    input  wire       rstn,
    input  wire       fsm_step_en,
    input  wire [1:0] i_data,
    output wire [1:0] bm_00,
    output wire [1:0] bm_11,
    output wire [1:0] bm_01,
    output wire [1:0] bm_10
);

    reg  [1:0] sym_reg;
    wire       r1;
    wire       r0;
    wire       p_xor;
    wire       p_xnor;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            sym_reg <= 2'd0;
        end else if (fsm_step_en) begin
            sym_reg <= i_data;
        end
    end

    assign r1     = sym_reg[1];
    assign r0     = sym_reg[0];
    assign p_xor  = r1 ^ r0;
    assign p_xnor = ~p_xor;

    assign bm_00 = {r1 & r0,   p_xor};
    assign bm_11 = {~r1 & ~r0, p_xor};
    assign bm_01 = {r1 & ~r0,  p_xnor};
    assign bm_10 = {~r1 & r0,  p_xnor};

endmodule
