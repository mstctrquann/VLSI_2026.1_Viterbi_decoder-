module vit_acs_bfly (
    input  wire [2:0] prev_pm_A,
    input  wire [2:0] prev_pm_B,
    input  wire [1:0] bm_top_A,
    input  wire [1:0] bm_top_B,
    output wire [2:0] pm_top,
    output wire [2:0] pm_bot,
    output wire       dec_top,
    output wire       dec_bot
);

    wire [2:0] pm_diff;
    wire       d_lt_m2;
    wire       d_lt_0;
    wire       d_lt_p2;
    assign pm_diff = prev_pm_B - prev_pm_A;

    assign d_lt_m2 = pm_diff[2] && !pm_diff[1];
    assign d_lt_0  = pm_diff[2];
    assign d_lt_p2 = pm_diff[2] || !pm_diff[1];

    assign dec_top = bm_top_A[1] ? d_lt_p2 : (bm_top_B[1] ? d_lt_m2 : d_lt_0);
    assign dec_bot = bm_top_B[1] ? d_lt_p2 : (bm_top_A[1] ? d_lt_m2 : d_lt_0);

    // Each BMU pair has an identical bit 0; share its carry for both branches.
    wire bm_lsb = bm_top_A[0];
    wire a_carry = prev_pm_A[0] & bm_lsb;
    wire b_carry = prev_pm_B[0] & bm_lsb;
    wire a_sum_lsb = prev_pm_A[0] ^ bm_lsb;
    wire b_sum_lsb = prev_pm_B[0] ^ bm_lsb;

    wire [1:0] a_base = prev_pm_A[2:1] + {1'b0, a_carry};
    wire [1:0] b_base = prev_pm_B[2:1] + {1'b0, b_carry};
    wire [1:0] a_inc = a_base + 2'd1;
    wire [1:0] b_inc = b_base + 2'd1;

    wire [1:0] sum_a_t = bm_top_A[1] ? a_inc : a_base;
    wire [1:0] sum_b_t = bm_top_B[1] ? b_inc : b_base;
    wire [1:0] sum_a_b = bm_top_B[1] ? a_inc : a_base;
    wire [1:0] sum_b_b = bm_top_A[1] ? b_inc : b_base;

    assign pm_top = dec_top ? {sum_b_t, b_sum_lsb} : {sum_a_t, a_sum_lsb};
    assign pm_bot = dec_bot ? {sum_b_b, b_sum_lsb} : {sum_a_b, a_sum_lsb};

endmodule
