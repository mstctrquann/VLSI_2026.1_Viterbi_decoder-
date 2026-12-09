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

    // Select the winning operands before computing the modulo-8 sum.
    wire [2:0] top_pm = dec_top ? prev_pm_B : prev_pm_A;
    wire [2:0] bot_pm = dec_bot ? prev_pm_B : prev_pm_A;
    wire [1:0] top_bm = dec_top ? bm_top_B : bm_top_A;
    wire [1:0] bot_bm = dec_bot ? bm_top_A : bm_top_B;

    assign pm_top = top_pm + {1'b0, top_bm};
    assign pm_bot = bot_pm + {1'b0, bot_bm};

endmodule
