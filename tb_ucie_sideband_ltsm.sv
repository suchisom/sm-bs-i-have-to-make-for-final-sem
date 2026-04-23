`timescale 1ns / 1ps

// ============================================================================
// File: tb_ucie_sideband_ltsm.sv
// Description: Directed Testbench for the UCIe Sideband LTSM.
//              Verifies the 96 UI analog wake-up sequence and power-drop 
//              safety aborts.
// ============================================================================

module tb_ucie_sideband_ltsm;

    // ------------------------------------------------------------------------
    // SIGNAL DECLARATIONS
    // ------------------------------------------------------------------------
    logic clk;
    logic rst_n;
    logic i_phy_power_good;
    logic i_rx_sbinit_detected;
    
    logic o_tx_sbinit_en;
    logic o_sideband_active;

    // ------------------------------------------------------------------------
    // CLOCK GENERATION (800 MHz = 1.25ns period)
    // ------------------------------------------------------------------------
    // Note: timescale is 1ns/1ps. 0.625ns half-period = 800MHz.
    initial clk = 0;
    always #0.625 clk = ~clk;

    // ------------------------------------------------------------------------
    // DEVICE UNDER TEST (DUT)
    // ------------------------------------------------------------------------
    ucie_sideband_ltsm dut (
        .clk                    (clk),
        .rst_n                  (rst_n),
        .i_phy_power_good       (i_phy_power_good),
        .i_rx_sbinit_detected   (i_rx_sbinit_detected),
        .o_tx_sbinit_en         (o_tx_sbinit_en),
        .o_sideband_active      (o_sideband_active)
    );

    // ------------------------------------------------------------------------
    // HELPER TASKS
    // ------------------------------------------------------------------------
    task wait_cycles(int cycles);
        repeat(cycles) @(posedge clk);
    endtask

    task assert_error(string msg);
        $error("[FAILED] %s", msg);
        $finish;
    endtask

    // ------------------------------------------------------------------------
    // MAIN TEST SEQUENCE
    // ------------------------------------------------------------------------
    initial begin
        // Waveform dumping for GTKWave/Verdi
        $dumpfile("ltsm_waveforms.vcd");
        $dumpvars(0, tb_ucie_sideband_ltsm);

        $display("==========================================================");
        $display(" Starting UCIe Sideband LTSM Verification");
        $display("==========================================================");

        // --- INIT ---
        rst_n = 0;
        i_phy_power_good = 0;
        i_rx_sbinit_detected = 0;
        wait_cycles(10);
        rst_n = 1;
        wait_cycles(5);

        // ====================================================================
        // TEST CASE 1: The Golden Path (Perfect Handshake)
        // ====================================================================
        $display("[INFO] Running Test Case 1: The Golden Path...");
        
        // 1. Assert Power Good
        i_phy_power_good = 1;
        wait_cycles(1);
        
        // 2. Verify TX En goes high to blast the 1010 pattern
        if (o_tx_sbinit_en !== 1'b1) assert_error("TX En did not assert on Power Good");
        
        // 3. Wait exactly 95 cycles (FSM takes 1 cycle to transition = 96 UI total)
        wait_cycles(95);
        if (o_tx_sbinit_en !== 1'b1) assert_error("TX En dropped too early (< 96 UI)");
        
        wait_cycles(2);
        if (o_tx_sbinit_en !== 1'b0) assert_error("TX En stayed high too long (> 96 UI)");
        
        // 4. Simulate remote die responding
        wait_cycles(10);
        i_rx_sbinit_detected = 1;
        wait_cycles(1);
        i_rx_sbinit_detected = 0; // It's just a pulse from the unpacker
        
        // 5. Verify Link Active
        wait_cycles(1);
        if (o_sideband_active !== 1'b1) assert_error("Link Active failed to assert");
        $display("[PASS] Test Case 1 Completed Successfully.");


        // ====================================================================
        // TEST CASE 2: Power Drop Safety Abort
        // ====================================================================
        $display("[INFO] Running Test Case 2: Power Drop Safety Abort...");
        
        // 1. Simulate an analog brown-out on the PHY
        wait_cycles(20);
        i_phy_power_good = 0;
        wait_cycles(2);
        
        // 2. Verify the digital logic is instantly locked down
        if (o_sideband_active !== 1'b0) assert_error("Link Active did not drop when power failed");
        $display("[PASS] Test Case 2 Completed Successfully.");


        // ====================================================================
        // TEST CASE 3: Interrupted TX Sequence (Brown-out during boot)
        // ====================================================================
        $display("[INFO] Running Test Case 3: Interrupted TX Boot Sequence...");
        
        // 1. Power comes back online
        wait_cycles(10);
        i_phy_power_good = 1;
        wait_cycles(2);
        if (o_tx_sbinit_en !== 1'b1) assert_error("Failed to restart TX boot sequence");
        
        // 2. Let it count to 50 UI, then kill the power
        wait_cycles(50);
        i_phy_power_good = 0;
        wait_cycles(2);
        
        // 3. Verify it aborted the TX blast
        if (o_tx_sbinit_en !== 1'b0) assert_error("TX En did not abort during brown-out");
        $display("[PASS] Test Case 3 Completed Successfully.");

        // ====================================================================
        // END OF SIMULATION
        // ====================================================================
        wait_cycles(20);
        $display("==========================================================");
        $display(" ALL TESTS PASSED! LTSM is Silicon-Ready.");
        $display("==========================================================");
        $finish;
    end

endmodule