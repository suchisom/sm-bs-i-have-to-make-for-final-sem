`timescale 1ns / 1ps

// ============================================================================
// File: tb_ucie_sb_mgmt_unit.sv
// Description: Directed Testbench for the Sideband Management Unit.
//              Verifies deadlock-proof capability exchange, simultaneous 
//              wake-up handling, and speed/credit resolution math.
// ============================================================================

module tb_ucie_sb_mgmt_unit;

    import ucie_sb_pkg::*;

    // ------------------------------------------------------------------------
    // SIGNAL DECLARATIONS
    // ------------------------------------------------------------------------
    logic clk;
    logic rst_n;
    logic i_link_active;

    // RX Interface (From Unpacker)
    logic        i_rx_valid;
    sb_opcode_e  i_rx_opcode;
    logic [31:0] i_rx_msg_info;
    logic [63:0] i_rx_payload;

    // TX Interface (To TX FSM)
    logic        o_tx_req_valid;
    sb_opcode_e  o_tx_req_opcode;
    logic [4:0]  o_tx_req_tag;
    logic [31:0] o_tx_req_msg_info;
    logic [63:0] o_tx_req_payload;
    logic        i_tx_req_ready;

    // Configuration Outputs
    logic [7:0]  o_agreed_speed;
    logic [7:0]  o_remote_credits;
    logic        o_mission_mode_en;

    // Local Capabilities (Hardcoded for simulation testing)
    localparam logic [7:0] SIM_LOCAL_SPEED   = 8'd32; // 32 GT/s
    localparam logic [7:0] SIM_LOCAL_CREDITS = 8'd16; // 16 Credits
    localparam logic [31:0] ADAPTER_CAP_REG_ADDR = 32'h0000_1000;

    // ------------------------------------------------------------------------
    // CLOCK GENERATION (800 MHz)
    // ------------------------------------------------------------------------
    initial clk = 0;
    always #0.625 clk = ~clk;

    // ------------------------------------------------------------------------
    // DEVICE UNDER TEST (DUT)
    // ------------------------------------------------------------------------
    ucie_sb_mgmt_unit #(
        .LOCAL_MAX_SPEED   (SIM_LOCAL_SPEED),
        .LOCAL_MAX_CREDITS (SIM_LOCAL_CREDITS)
    ) dut (
        .clk               (clk),
        .rst_n             (rst_n),
        .i_link_active     (i_link_active),
        .i_rx_valid        (i_rx_valid),
        .i_rx_opcode       (i_rx_opcode),
        .i_rx_msg_info     (i_rx_msg_info),
        .i_rx_payload      (i_rx_payload),
        .o_tx_req_valid    (o_tx_req_valid),
        .o_tx_req_opcode   (o_tx_req_opcode),
        .o_tx_req_tag      (o_tx_req_tag),
        .o_tx_req_msg_info (o_tx_req_msg_info),
        .o_tx_req_payload  (o_tx_req_payload),
        .i_tx_req_ready    (i_tx_req_ready),
        .o_agreed_speed    (o_agreed_speed),
        .o_remote_credits  (o_remote_credits),
        .o_mission_mode_en (o_mission_mode_en)
    );

    // ------------------------------------------------------------------------
    // BFM TASKS (Bus Functional Models)
    // ------------------------------------------------------------------------
    task wait_cycles(int cycles);
        repeat(cycles) @(posedge clk);
    endtask

    task assert_error(string msg);
        $error("[FAILED] %s", msg);
        $finish;
    endtask

    // Simulates the remote die sending a packet over the RX wire
    task remote_send_packet(input sb_opcode_e op, input logic [31:0] info, input logic [63:0] payload);
        @(posedge clk);
        i_rx_valid    <= 1'b1;
        i_rx_opcode   <= op;
        i_rx_msg_info <= info;
        i_rx_payload  <= payload;
        @(posedge clk);
        i_rx_valid    <= 1'b0;
    endtask

    // Resets the bus to a quiet state
    task quiet_rx_bus();
        i_rx_valid    <= 1'b0;
        i_rx_opcode   <= SB_OP_MSG_NODATA;
        i_rx_msg_info <= 32'd0;
        i_rx_payload  <= 64'd0;
    endtask

    // ------------------------------------------------------------------------
    // MAIN TEST SEQUENCE
    // ------------------------------------------------------------------------
    initial begin
        $dumpfile("mgmt_unit_waveforms.vcd");
        $dumpvars(0, tb_ucie_sb_mgmt_unit);

        $display("==========================================================");
        $display(" Starting Management Unit Verification");
        $display("==========================================================");

        // --- INIT ---
        rst_n          <= 0;
        i_link_active  <= 0;
        i_tx_req_ready <= 1; // Assume TX FSM is always ready for this test
        quiet_rx_bus();
        
        wait_cycles(10);
        rst_n <= 1;
        wait_cycles(5);

        // ====================================================================
        // TEST CASE 1: Sequential Handshake (Remote die is slower)
        // ====================================================================
        $display("[INFO] Running Test Case 1: Sequential Capability Exchange...");
        
        i_link_active <= 1;
        
        // 1. Check if DUT asks for remote caps
        wait_cycles(2);
        if (o_tx_req_valid !== 1'b1 || o_tx_req_opcode !== SB_OP_CFG_RD_32) begin
            assert_error("DUT did not initiate Configuration Read upon Link Active.");
        end
        
        // 2. Remote die responds with its caps (Remote is SLOWER: 16 GT/s, 8 Credits)
        wait_cycles(5);
        remote_send_packet(SB_OP_COMP_D_32, 32'd0, {48'd0, 8'd16, 8'd8});
        
        // 3. Remote die asks for our caps
        wait_cycles(2);
        remote_send_packet(SB_OP_CFG_RD_32, ADAPTER_CAP_REG_ADDR, 64'd0);
        
        // 4. Check if DUT sends its caps
        wait_cycles(3);
        if (o_tx_req_valid !== 1'b1 || o_tx_req_opcode !== SB_OP_COMP_D_32) begin
            assert_error("DUT did not respond with its capabilities.");
        end
        
        // 5. Verify Mission Mode and Math Resolution
        wait_cycles(3);
        if (o_mission_mode_en !== 1'b1) assert_error("Failed to enter Mission Mode.");
        if (o_agreed_speed !== 8'd16) assert_error("Speed resolution failed! Expected 16.");
        if (o_remote_credits !== 8'd8) assert_error("Credit resolution failed! Expected 8.");
        
        $display("[PASS] Test Case 1 Completed.");

        // ====================================================================
        // TEST CASE 2: The Deadlock Collision (Simultaneous Wake-up)
        // ====================================================================
        $display("[INFO] Running Test Case 2: Simultaneous Wake-up Collision...");
        
        // Reset the Link
        i_link_active <= 0;
        wait_cycles(5);
        i_link_active <= 1;
        
        // As soon as the link goes active, we stall our TX FSM so our requests get stuck
        i_tx_req_ready <= 0; 
        
        // Meanwhile, the remote die is incredibly fast and blasts both its request
        // AND its capabilities at us before we can even get a word out.
        // Remote is FASTER: 64 GT/s, 32 Credits
        wait_cycles(1);
        remote_send_packet(SB_OP_CFG_RD_32, ADAPTER_CAP_REG_ADDR, 64'd0);
        wait_cycles(1);
        remote_send_packet(SB_OP_COMP_D_32, 32'd0, {48'd0, 8'd64, 8'd32});
        
        // At this point, the background event-catchers should have logged everything.
        // Now, we un-stall the TX FSM and see if it can figure out what to do.
        wait_cycles(5);
        i_tx_req_ready <= 1;
        
        // DUT should immediately send its request
        wait_cycles(1);
        if (o_tx_req_valid !== 1'b1 || o_tx_req_opcode !== SB_OP_CFG_RD_32) begin
            assert_error("DUT did not send initial request after stall.");
        end
        
        // DUT should immediately skip waiting for responses (since it already got them) 
        // and instantly jump to sending its capabilities.
        wait_cycles(2);
        if (o_tx_req_valid !== 1'b1 || o_tx_req_opcode !== SB_OP_COMP_D_32) begin
            assert_error("DUT deadlocked! Failed to send capabilities from the HUB state.");
        end
        
        // Verify Mission Mode and Math Resolution
        wait_cycles(3);
        if (o_mission_mode_en !== 1'b1) assert_error("Failed to enter Mission Mode after collision.");
        
        // Since Local is 32 GT/s and Remote is 64 GT/s, agreed speed MUST be 32 (Min function)
        if (o_agreed_speed !== SIM_LOCAL_SPEED) assert_error("Speed resolution failed! Expected 32.");
        // We always adopt the remote die's credit limit
        if (o_remote_credits !== 8'd32) assert_error("Credit resolution failed! Expected 32.");
        
        $display("[PASS] Test Case 2 Completed.");

        // ====================================================================
        // END OF SIMULATION
        // ====================================================================
        wait_cycles(10);
        $display("==========================================================");
        $display(" ALL TESTS PASSED! Management Unit is Silicon-Ready.");
        $display("==========================================================");
        $finish;
    end

endmodule