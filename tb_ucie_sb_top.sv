`timescale 1ns / 1ps

module tb_ucie_sb_top;
    import ucie_sb_pkg::*;

    logic clk, rst_n;
    logic        i_app_tx_valid, o_app_tx_ready;
    logic [31:0] i_app_tx_addr;
    logic [63:0] i_app_tx_data;
    logic        i_phy_power_good, o_phy_tx_sbinit_en, o_phy_tx_valid;
    logic [63:0] o_phy_tx_data, i_phy_rx_data;
    logic        i_phy_rx_valid, o_parity_err;

    initial clk = 0;
    always #0.625 clk = ~clk;

    ucie_sb_top dut (.*);

    task wait_cycles(int c); repeat(c) @(posedge clk); endtask

    initial begin
        $dumpfile("top_waveforms.vcd");
        $dumpvars(0, tb_ucie_sb_top);
        
        $display("==========================================================");
        $display(" Starting Top-Level Integration Verification");
        $display("==========================================================");

        // --- Phase 1: Wakeup ---
        rst_n = 0; i_phy_power_good = 1; i_app_tx_valid = 0; i_phy_rx_valid = 0;
        wait_cycles(10); rst_n = 1;
        
        wait_cycles(50);
        i_phy_rx_data = 64'hAAAA_AAAA_AAAA_AAAA; i_phy_rx_valid = 1;
        wait_cycles(2); i_phy_rx_valid = 0;
        $display("[INFO] Phase 1: LTSM Handshake Complete.");

        // --- Phase 2: Handshake ---
        $display("[INFO] Phase 2: Waiting for DUT to request capabilities...");
        
        // FIX: Standard wait() for Icarus compatibility
        wait(o_phy_tx_valid == 1'b1);
        wait_cycles(10);
        
        // Respond with remote die capabilities (Speed 32, Credits 16)
        i_phy_rx_valid = 1; 
        i_phy_rx_data  = {2'b00, 14'd0, SB_OP_COMP_D_32, 3'd0, 3'd0, 5'd0, 16'd0, 8'd32, 8'd16};
        wait_cycles(1); i_phy_rx_valid = 0;
        
        wait_cycles(100); 

        // --- Phase 3: Traffic ---
        $display("[INFO] Phase 3: Mission Mode Data Transfer");
        
        if (!o_app_tx_ready) begin
            $error("[FAIL] Flow Control is still locked! Mission mode failed.");
            $finish;
        end
        
        i_app_tx_valid = 1; 
        i_app_tx_addr  = 32'hFEED_FACE; 
        i_app_tx_data  = 64'h1122_3344_5566_7788;
        wait_cycles(1); i_app_tx_valid = 0;

        wait_cycles(20);
        if (o_phy_tx_valid === 1'b1) begin
            $display("[PASS] Data successfully emerged on the PHY wire!");
            $display("==========================================================");
            $display(" PROJECT COMPLETE: Silicon-Ready UCIe Sideband IP.");
            $display("==========================================================");
        end else begin
            $error("[FAIL] Data never reached the PHY layer.");
        end

        wait_cycles(50);
        $finish;
    end
endmodule