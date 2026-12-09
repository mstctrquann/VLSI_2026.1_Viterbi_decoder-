module vit_acsu (
    input  wire [1:0] bm_00,
    input  wire [1:0] bm_11,
    input  wire [1:0] bm_01,
    input  wire [1:0] bm_10,
    input  wire [3:0] pm_prev_s0,
    input  wire [3:0] pm_prev_s1,
    input  wire [3:0] pm_prev_s2,
    input  wire [3:0] pm_prev_s3,
    output wire [3:0] pm_s0,
    output wire [3:0] pm_s1,
    output wire [3:0] pm_s2,
    output wire [3:0] pm_s3,
    output wire       dec_s0,
    output wire       dec_s1,
    output wire       dec_s2,
    output wire       dec_s3
);

    vit_acs_bfly u_bfly01 (
        .prev_pm_A (pm_prev_s0),
        .prev_pm_B (pm_prev_s1),
        .bm_top_A  (bm_00),
        .bm_top_B  (bm_11),
        .pm_top    (pm_s0),
        .pm_bot    (pm_s2),
        .dec_top   (dec_s0),
        .dec_bot   (dec_s2)
    );

    vit_acs_bfly u_bfly23 (
        .prev_pm_A (pm_prev_s2),
        .prev_pm_B (pm_prev_s3),
        .bm_top_A  (bm_10),
        .bm_top_B  (bm_01),
        .pm_top    (pm_s1),
        .pm_bot    (pm_s3),
        .dec_top   (dec_s1),
        .dec_bot   (dec_s3)
    );

endmodule
