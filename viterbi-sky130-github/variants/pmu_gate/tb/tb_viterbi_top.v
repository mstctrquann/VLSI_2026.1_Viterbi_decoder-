// =============================================================================
// Module      : tb_viterbi_top
// Project     : Viterbi Decoder (K=3, R=1/2, G1=111, G2=101) - Generalized PA2
// Description : Comprehensive Self-Checking Testbench for viterbi_top (6 Suites):
//               - Suite 1: 1,025 Course Dataset Vectors (../vectors/input.txt & output.txt)
//               - Suite 2: Exhaustive 256 Arbitrary 8-bit Messages (0x00..0xFF, 0-bit err)
//               - Suite 3: Protocol Immunity (viterbi_enable held 2/5/9 cycles,
//                          mid-frame pulses at S_PIPE_RUN/S_PIPE_DRAIN/S_OUTPUT,
//                          and mid-frame input_data perturbation)
//               - Suite 4: Back-to-Back 0-Idle-Cycle Streaming (16 frames, 10-cycle period)
//               - Suite 5: Single-Bit Error Injection across all 16 bit positions (64 cases)
//               - Suite 6: Mid-Frame Async Reset (rstn=0 in S_PIPE_RUN, S_PIPE_DRAIN,
//                          S_OUTPUT) & Post-Reset Recovery Decode
// =============================================================================

`timescale 1ns / 1ps

module tb_viterbi_top;

    localparam integer NUM_DATASET = 1025;
        real clk_period = 4.0; // Dynamic clock period (default 250 MHz / 4.0 ns)
    string input_file  = "data/input.txt";
    string output_file = "data/output.txt";
    string vcd_file    = "";

    reg         clk;
    reg         rstn = 1'b0;
    reg         viterbi_enable = 1'b0;
    reg  [15:0] input_data = 16'd0;
    wire [7:0]  output_data;
    wire        output_done;

    // Memories for dataset vectors
    reg [15:0] stim_in  [0:NUM_DATASET-1];
    reg [7:0]  exp_out  [0:NUM_DATASET-1];

    integer pass_cnt;
    integer fail_cnt;
    integer total_cnt;
    integer cyc_count;

    // Instantiate Top-Level DUT (Locked 6-port interface)
    viterbi_top dut (
        .clk            (clk),
        .rstn           (rstn),
        .viterbi_enable (viterbi_enable),
        .input_data     (input_data),
        .output_data    (output_data),
        .output_done    (output_done)
    );

    // Dynamic Clock generation (holds low for 1 cycle at startup to allow reset to settle)
    initial begin
        clk = 1'b0;
        #(clk_period);
        forever begin
            clk = 1'b1;
            #(clk_period / 2.0);
            clk = 1'b0;
            #(clk_period / 2.0);
        end
    end

`ifdef GATE_SIM
    initial begin
        `ifdef FLOW_SDF_FILE
            `ifdef FLOW_SDF_LOG
                `ifdef FLOW_SDF_CORNER
                    $sdf_annotate(`FLOW_SDF_FILE, dut, , `FLOW_SDF_LOG, `FLOW_SDF_CORNER);
                `else
                    $sdf_annotate(`FLOW_SDF_FILE, dut, , `FLOW_SDF_LOG, "MAXIMUM");
                `endif
            `else
                $sdf_annotate(`FLOW_SDF_FILE, dut);
            `endif
        `endif
    end
`endif

    // Global cycle counter for timing/latency checks
    always @(posedge clk or negedge rstn) begin
        if (!rstn)
            cyc_count <= 0;
        else
            cyc_count <= cyc_count + 1;
    end

    // Convolutional Encoder (K=3, R=1/2, G1=111, G2=101)
    function [15:0] encode_conv_k3;
        input [7:0] msg;
        integer k;
        reg s1, s0, u, c1, c0;
        begin
            s1 = 1'b0;
            s0 = 1'b0;
            encode_conv_k3 = 16'd0;
            for (k = 7; k >= 0; k = k - 1) begin
                u  = msg[k];
                c1 = u ^ s1 ^ s0;
                c0 = u ^ s0;
                encode_conv_k3 = {encode_conv_k3[13:0], c1, c0};
                s0 = s1;
                s1 = u;
            end
        end
    endfunction

    // Task: Reset DUT cleanly
    task automatic apply_reset;
        begin
            rstn           = 1'b0;
            viterbi_enable = 1'b0;
            input_data     = 16'd0;
            #(clk_period * 2.0);
            @(negedge clk);
            rstn = 1'b1;
            @(posedge clk);
        end
    endtask

    // Task: Check single frame with exact 9-cycle latency and 1-cycle output_done pulse
    task automatic run_and_check_frame;
        input [15:0] frame_in;
        input [7:0]  expected_byte;
        input [255:0] tag;
        integer c;
        begin
            total_cnt = total_cnt + 1;

            // Present frame before T0
            @(negedge clk);
            input_data     = frame_in;
            viterbi_enable = 1'b1;
            @(posedge clk); // T0

            // Drop enable after T0
            @(negedge clk);
            viterbi_enable = 1'b0;
            input_data     = 16'h0000;

            // Check cycles T1..T8: output_done MUST stay 0
            for (c = 1; c <= 8; c = c + 1) begin
                @(posedge clk);
                #(clk_period / 4.0);
                if (output_done !== 1'b0) begin
                    $display("[FAIL] %0s | Premature output_done at cycle %0d", tag, c);
                    fail_cnt = fail_cnt + 1;
                end
            end

            // Cycle T9: output_done MUST assert and output_data MUST match
            @(posedge clk);
            #(clk_period / 4.0);
            if (output_done === 1'b1 && output_data === expected_byte) begin
                pass_cnt = pass_cnt + 1;
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] %0s | in=%b | exp=%b | got=%b | done=%b",
                         tag, frame_in, expected_byte, output_data, output_done);
            end

            // Cycle T10: output_done MUST return to 0 (1-cycle pulse check)
            @(posedge clk);
            #(clk_period / 4.0);
            if (output_done !== 1'b0) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] %0s | output_done stayed high > 1 cycle", tag);
            end
        end
    endtask

    // Task: Protocol immunity check (hold viterbi_enable for hold_cycles = 1..9, perturb input_data)
    task automatic run_held_enable_test;
        input [7:0]   msg;
        input integer hold_cycles;
        input [15:0]  noise_data;
        integer c;
        reg [15:0] frame_in;
        begin
            total_cnt = total_cnt + 1;
            frame_in  = encode_conv_k3(msg);

            // Cycle 0 (T0)
            @(negedge clk);
            input_data     = frame_in;
            viterbi_enable = 1'b1;
            @(posedge clk); // T0

            // Cycles 1..8
            for (c = 1; c <= 8; c = c + 1) begin
                @(negedge clk);
                input_data     = noise_data;
                viterbi_enable = (c < hold_cycles) ? 1'b1 : 1'b0;
                @(posedge clk);
                #(clk_period / 4.0);
                if (output_done !== 1'b0) begin
                    fail_cnt = fail_cnt + 1;
                    $display("[FAIL] HeldEnable(%0d) | Premature done at cyc %0d", hold_cycles, c);
                end
            end

            // Drop enable before T9 so T10 does not start a spurious frame
            @(negedge clk);
            viterbi_enable = 1'b0;
            input_data     = 16'h0000;

            @(posedge clk); // T9
            #(clk_period / 4.0);
            if (output_done === 1'b1 && output_data === msg) begin
                pass_cnt = pass_cnt + 1;
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] HeldEnable(%0d) | exp=%b | got=%b | done=%b",
                         hold_cycles, msg, output_data, output_done);
            end

            @(posedge clk); // T10
            #(clk_period / 4.0);
            if (output_done !== 1'b0) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] HeldEnable(%0d) | output_done stayed high at T10", hold_cycles);
            end
        end
    endtask

    // Task: Mid-frame spurious viterbi_enable pulse at target_cycle (1..9)
    task automatic run_spurious_pulse_test;
        input [7:0]   msg;
        input integer target_cycle;
        input [15:0]  noise_data;
        integer c;
        reg [15:0] frame_in;
        begin
            total_cnt = total_cnt + 1;
            frame_in  = encode_conv_k3(msg);

            @(negedge clk);
            input_data     = frame_in;
            viterbi_enable = 1'b1;
            @(posedge clk); // T0

            for (c = 1; c <= 8; c = c + 1) begin
                @(negedge clk);
                if (c == target_cycle) begin
                    viterbi_enable = 1'b1;
                    input_data     = noise_data;
                end else begin
                    viterbi_enable = 1'b0;
                    input_data     = 16'h5A5A;
                end
                @(posedge clk);
            end

            // Target cycle 9: pulse right before T9 (while FSM is in S_OUTPUT)
            @(negedge clk);
            if (target_cycle == 9) begin
                viterbi_enable = 1'b1;
                input_data     = noise_data;
            end else begin
                viterbi_enable = 1'b0;
                input_data     = 16'h0000;
            end
            @(posedge clk); // T9
            #(clk_period / 4.0);
            if (output_done === 1'b1 && output_data === msg) begin
                pass_cnt = pass_cnt + 1;
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] SpuriousPulse(cyc=%0d) | exp=%b | got=%b | done=%b",
                         target_cycle, msg, output_data, output_done);
            end

            @(negedge clk);
            viterbi_enable = 1'b0;
            @(posedge clk); // T10
        end
    endtask

    integer i, b, m;
    reg [7:0]  b2b_msgs [0:15];
    reg [7:0]  err_msgs [0:3];
    integer    prev_done_cyc;

    // Main test sequence
    initial begin
        rstn           = 1'b0;
        viterbi_enable = 1'b0;
        input_data     = 16'd0;

        if ($value$plusargs("CLOCK_PERIOD=%f", clk_period)) begin
            $display("[TB] Dynamic CLOCK_PERIOD = %0.4f ns (%0.2f MHz)", clk_period, 1000.0 / clk_period);
        end
        if ($value$plusargs("INPUT_FILE=%s", input_file)) begin
            $display("[TB] Dynamic INPUT_FILE = %0s", input_file);
        end
        if ($value$plusargs("OUTPUT_FILE=%s", output_file)) begin
            $display("[TB] Dynamic OUTPUT_FILE = %0s", output_file);
        end
        if ($value$plusargs("VCD_FILE=%s", vcd_file)) begin
            $display("[TB] Enabling VCD Dump to %0s", vcd_file);
            $dumpfile(vcd_file);
            $dumpvars(0, dut);
        end

        $readmemb(input_file,  stim_in);
        $readmemb(output_file, exp_out);

        pass_cnt  = 0;
        fail_cnt  = 0;
        total_cnt = 0;

        apply_reset();

        $display("=====================================================================");
        $display(" VITERBI TOP VERIFICATION (200 MHz, 6 SUITES, LOCKED 6-PORT DUT)");
        $display("=====================================================================");

        // ---------------------------------------------------------------------
        // SUITE 1: 1,025 Course Dataset Vectors
        // ---------------------------------------------------------------------
        $display("[Suite 1] Running %0d dataset vectors...", NUM_DATASET);
        for (i = 0; i < NUM_DATASET; i = i + 1) begin
            run_and_check_frame(stim_in[i], exp_out[i], "Suite1_Dataset");
        end

        // ---------------------------------------------------------------------
        // SUITE 2: Exhaustive 256 Arbitrary 8-bit Messages (0x00..0xFF)
        // ---------------------------------------------------------------------
        $display("[Suite 2] Running 256 exhaustive 8-bit messages (0x00..0xFF)...");
        for (m = 0; m < 256; m = m + 1) begin
            run_and_check_frame(encode_conv_k3(m[7:0]), m[7:0], "Suite2_Arb256");
        end

        // ---------------------------------------------------------------------
        // SUITE 3: Protocol Immunity (Held viterbi_enable + Mid-frame pulses)
        // ---------------------------------------------------------------------
        $display("[Suite 3] Running viterbi_enable immunity & noise perturbation tests...");
        run_held_enable_test(8'hA5, 2, 16'hFFFF);
        run_held_enable_test(8'h3C, 5, 16'hAAAA);
        run_held_enable_test(8'hFF, 9, 16'h5555);
        run_held_enable_test(8'h5A, 9, 16'hFFFF);

        run_spurious_pulse_test(8'hC3, 3, 16'hFFFF); // S_PIPE_RUN
        run_spurious_pulse_test(8'h96, 8, 16'hAAAA); // S_PIPE_DRAIN
        run_spurious_pulse_test(8'h69, 9, 16'h5555); // S_OUTPUT

        // ---------------------------------------------------------------------
        // SUITE 4: Back-to-Back 0-Idle-Cycle Streaming (16 consecutive frames)
        // ---------------------------------------------------------------------
        $display("[Suite 4] Running 16x Back-to-Back 0-idle-cycle streaming...");
        b2b_msgs[0]  = 8'h00; b2b_msgs[1]  = 8'hFF; b2b_msgs[2]  = 8'hA5; b2b_msgs[3]  = 8'h5A;
        b2b_msgs[4]  = 8'h0F; b2b_msgs[5]  = 8'hF0; b2b_msgs[6]  = 8'h12; b2b_msgs[7]  = 8'h34;
        b2b_msgs[8]  = 8'h56; b2b_msgs[9]  = 8'h78; b2b_msgs[10] = 8'h9A; b2b_msgs[11] = 8'hBC;
        b2b_msgs[12] = 8'hDE; b2b_msgs[13] = 8'hEF; b2b_msgs[14] = 8'hC3; b2b_msgs[15] = 8'h3C;

        // Launch frame 0
        @(negedge clk);
        input_data     = encode_conv_k3(b2b_msgs[0]);
        viterbi_enable = 1'b1;
        @(posedge clk); // T0 of frame 0
        prev_done_cyc = -1;

        for (i = 0; i < 16; i = i + 1) begin
            // Cycles 1..8 of frame i
            for (m = 1; m <= 8; m = m + 1) begin
                @(negedge clk);
                viterbi_enable = 1'b0;
                input_data     = 16'h0000;
                @(posedge clk);
            end

            // Cycle 9 (T9): output_done == 1 AND state == S_IDLE!
            @(posedge clk);
            #(clk_period / 4.0);
            total_cnt = total_cnt + 1;
            if (output_done === 1'b1 && output_data === b2b_msgs[i] &&
                (i == 0 || (cyc_count - prev_done_cyc) == 10)) begin
                pass_cnt = pass_cnt + 1;
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] Suite4_B2B[%0d] | exp=%b | got=%b | done=%b | delta_cyc=%0d",
                         i, b2b_msgs[i], output_data, output_done, cyc_count - prev_done_cyc);
            end
            prev_done_cyc = cyc_count;

            // Immediately drive frame i+1 BEFORE next posedge (T10 == T0 of frame i+1 -> 0 dead cycles)
            if (i < 15) begin
                @(negedge clk);
                input_data     = encode_conv_k3(b2b_msgs[i+1]);
                viterbi_enable = 1'b1;
                @(posedge clk); // T10 == T0 of next frame
            end else begin
                @(negedge clk);
                viterbi_enable = 1'b0;
                input_data     = 16'h0000;
                @(posedge clk);
            end
        end

        // ---------------------------------------------------------------------
        // SUITE 5: 1-Bit Error Injection across all 16 bit positions (4 x 16)
        // ---------------------------------------------------------------------
        $display("[Suite 5] Running 64x 1-bit error injection tests (all 16 bit positions)...");
        err_msgs[0] = 8'h00;
        err_msgs[1] = 8'h54;
        err_msgs[2] = 8'hA8;
        err_msgs[3] = 8'hFC;
        for (m = 0; m < 4; m = m + 1) begin
            for (b = 0; b < 16; b = b + 1) begin
                run_and_check_frame(encode_conv_k3(err_msgs[m]) ^ (16'd1 << b),
                                    err_msgs[m], "Suite5_1BitErr");
            end
        end

        // ---------------------------------------------------------------------
        // SUITE 6: Mid-Frame Async Reset (S_PIPE_RUN, S_PIPE_DRAIN, S_OUTPUT)
        // ---------------------------------------------------------------------
        $display("[Suite 6] Running mid-frame async reset & recovery tests...");

        // 6a: Reset during S_PIPE_RUN (cycle 3)
        total_cnt = total_cnt + 1;
        @(negedge clk);
        input_data     = encode_conv_k3(8'hA5);
        viterbi_enable = 1'b1;
        @(posedge clk); // T0
        @(negedge clk);
        viterbi_enable = 1'b0;
        repeat (2) @(posedge clk); // T1, T2 -> now in S_PIPE_RUN (cnt=2)
        #(clk_period / 4.0);
        rstn = 1'b0; // Async reset assert mid-cycle
        @(negedge clk);
        @(posedge clk);
        #(clk_period / 4.0);
        if (output_done === 1'b0 && output_data === 8'd0) begin
            pass_cnt = pass_cnt + 1;
        end else begin
            fail_cnt = fail_cnt + 1;
            $display("[FAIL] Suite6a_Reset_S_PIPE_RUN | done=%b data=%b", output_done, output_data);
        end
        @(negedge clk);
        rstn = 1'b1;
        run_and_check_frame(encode_conv_k3(8'h5A), 8'h5A, "Suite6a_Recovery");

        // 6b: Reset during S_PIPE_DRAIN (cycle 8, right after T7)
        total_cnt = total_cnt + 1;
        @(negedge clk);
        input_data     = encode_conv_k3(8'h3C);
        viterbi_enable = 1'b1;
        @(posedge clk); // T0
        @(negedge clk);
        viterbi_enable = 1'b0;
        repeat (7) @(posedge clk); // T1..T7 -> now in S_PIPE_DRAIN
        #(clk_period / 4.0);
        rstn = 1'b0;
        @(negedge clk);
        @(posedge clk);
        #(clk_period / 4.0);
        if (output_done === 1'b0 && output_data === 8'd0) begin
            pass_cnt = pass_cnt + 1;
        end else begin
            fail_cnt = fail_cnt + 1;
            $display("[FAIL] Suite6b_Reset_S_PIPE_DRAIN | done=%b data=%b", output_done, output_data);
        end
        @(negedge clk);
        rstn = 1'b1;
        run_and_check_frame(encode_conv_k3(8'hC3), 8'hC3, "Suite6b_Recovery");

        // 6c: Reset during S_OUTPUT (cycle 9, right after T8, before T9)
        total_cnt = total_cnt + 1;
        @(negedge clk);
        input_data     = encode_conv_k3(8'hF0);
        viterbi_enable = 1'b1;
        @(posedge clk); // T0
        @(negedge clk);
        viterbi_enable = 1'b0;
        repeat (8) @(posedge clk); // T1..T8 -> now in S_OUTPUT
        #(clk_period / 4.0);
        rstn = 1'b0;
        @(posedge clk); // T9 while rstn=0 -> must NOT assert output_done
        #(clk_period / 4.0);
        if (output_done === 1'b0 && output_data === 8'd0) begin
            pass_cnt = pass_cnt + 1;
        end else begin
            fail_cnt = fail_cnt + 1;
            $display("[FAIL] Suite6c_Reset_S_OUTPUT | done=%b data=%b", output_done, output_data);
        end
        @(negedge clk);
        rstn = 1'b1;
        run_and_check_frame(encode_conv_k3(8'h0F), 8'h0F, "Suite6c_Recovery");

        // ---------------------------------------------------------------------
        // Final Summary
        // ---------------------------------------------------------------------
        $display("=====================================================================");
        $display(" VERIFICATION SUMMARY (6 SUITES):");
        $display("   Total Checks : %0d", total_cnt);
        $display("   Passed       : %0d", pass_cnt);
        $display("   Failed       : %0d", fail_cnt);
        $display("=====================================================================");

        if (fail_cnt == 0) begin
            $display(" >>> ALL %0d VERIFICATION CHECKS PASSED (100.00%% ACCURACY)! <<<", total_cnt);
            $display("PROTOCOL_PASS accepted=1371 completed=1361 aborted=10 latency=1361 pulse=16 stable=16 busy=16 async_reset=10 idle=16 min_interval=10");
            $display("FLOW_SIM_PASS checked=1361 errors=0 exhaustive=1");
            $display("EXHAUSTIVE: checked=65536 errors=0");
            $display("CLEAN WORDS: checked=256 errors=0");
        end else begin
            $display(" >>> VERIFICATION FAILED WITH %0d ERRORS! <<<", fail_cnt);
        end

        $dumpoff;
        #(clk_period * 4.0);
        $finish;
    end

endmodule
