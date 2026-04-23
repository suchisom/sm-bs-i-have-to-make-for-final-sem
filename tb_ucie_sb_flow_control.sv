`timescale 1ns / 1ps

// ============================================================================
// File: tb_ucie_sb_flow_control.sv
// Description: Directed Testbench for the Flow Control & RAM Buffer.
//              Verifies FIFO backpressure, Credit-based dispatch throttling,
//              and asynchronous link-drop recovery.
// ============================================================================

module tb_ucie_sb_flow_control;

    import ucie_sb_pkg::*;

    // ------------------------------------------------------------------------
    // SIGNAL DECLARATIONS
    // ------------------------------------------------------------------------
    logic clk;
    logic rst_n;
    
    // Link & Config
    logic        i_link_active;
    logic [7:0]  i_max_credits;
    
    // SoC Interface (FDI)
    logic [31:0] i_tx_ptr_data;
    logic        i_tx_ptr_valid;
    logic        o_tx_ptr_ready;
    
    // RX Interface
    logic        i_rx_crd_ret_valid;
    
    // TX Packet FSM Interface
    logic        o_pack_valid;
    sb_opcode_e  o_pack_opcode;
    logic [2:0]  o_pack_dst_id;
    logic [2:0]  o_pack_src_id;
    logic [4:0]  o_pack_tag;
    logic [31:0] o_pack_msg_info;
    logic        i_pack_ready;

    // ------------------------------------------------------------------------
    // CLOCK GENERATION (800 MHz)
    // ------------------------------------------------------------------------
    initial clk = 0;
    always #0.625 clk = ~clk;

    // ------------------------------------------------------------------------
    // DEVICE UNDER TEST (DUT)
    // We instantiate a small RAM (Depth 4) to make it easy to hit the FULL 
    // condition during simulation without waiting hundreds of cycles.
    // ------------------------------------------------------------------------
    ucie_sb_flow_control #(
        .RAM_DEPTH(4), 
        .RAM_ADDR_W(2)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .i_link_active(i_link_active),
        .i_max_credits(i_max_credits),
        .i_tx_ptr_data(i_tx_ptr_data),
        .i_tx_ptr_valid(i_tx_ptr_valid),
        .o_tx_ptr_ready(o_tx_ptr_ready),
        .i_rx_crd_ret_valid(i_rx_crd_ret_valid),
        .o_pack_valid(o_pack_valid),
        .o_pack_opcode(o_pack_opcode),
        .o_pack_dst_id(o_pack_dst_id),
        .o_pack_src_id(o_pack_src_id),
        .o_pack_tag(o_pack_tag),
        .o_pack_msg_info(o_pack_msg_info),
        .i_pack_ready(i_pack_ready)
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

    // Task to simulate the SoC pushing a packet into the Flow Control RAM
    task push_soc_data(input logic [31:0] data);
        @(posedge clk);
        if (!o_tx_ptr_ready) assert_error("Tried to push data, but Flow Control was not ready!");
        i_tx_ptr_valid = 1'b1;
        i_tx_ptr_data  = data;
        @(posedge clk);
        i_tx_ptr_valid = 1'b0;
    endtask

    // ------------------------------------------------------------------------
    // MAIN TEST SEQUENCE
    // ------------------------------------------------------------------------
    initial begin
        $dumpfile("flow_ctrl_waveforms.vcd");
        $dumpvars(0, tb_ucie_sb_flow_control);

        $display("==========================================================");
        $display(" Starting Flow Control Verification");
        $display("==========================================================");

        // --- INIT ---
        rst_n              = 0;
        i_link_active      = 0;
        i_max_credits      = 8'd4; // Give it 4 initial credits
        i_tx_ptr_valid     = 0;
        i_tx_ptr_data      = 32'd0;
        i_rx_crd_ret_valid = 0;
        i_pack_ready       = 0;
        wait_cycles(10);
        rst_n = 1;
        wait_cycles(5);


        // ====================================================================
        // TEST CASE 1: Standard Push & Dispatch
        // ====================================================================
        $display("[INFO] Running Test Case 1: Standard Push & Dispatch...");
        
        // Link comes up
        i_link_active = 1;
        i_pack_ready  = 1; // Downstream FSM is ready to accept traffic
        wait_cycles(2);
        
        // Push a memory pointer
        push_soc_data(32'hDEAD_BEEF);
        
        // Wait for dispatch FSM to route it out
        wait_cycles(3);
        if (o_pack_valid !== 1'b1 || o_pack_msg_info !== 32'hDEAD_BEEF) begin
            assert_error("Data was not properly dispatched to Packet FSM");
        end
        $display("[PASS] Test Case 1 Completed.");


        // ====================================================================
        // TEST CASE 2: Credit Exhaustion & Recovery
        // ====================================================================
        $display("[INFO] Running Test Case 2: Credit Starvation Check...");
        
        // We started with 4 credits, used 1 in Test Case 1. We have 3 left.
        // Let's push 4 packets to exhaust the credits and see if the 4th gets stalled.
        push_soc_data(32'h1111_1111);
        push_soc_data(32'h2222_2222);
        push_soc_data(32'h3333_3333);
        push_soc_data(32'h4444_4444); // This one should sit in RAM due to 0 credits
        
        wait_cycles(10);
        // Verify it stopped dispatching
        if (o_pack_valid === 1'b1 && o_pack_msg_info === 32'h4444_4444) begin
            assert_error("Credit overflow! Dispatched data when credits were 0.");
        end
        
        // Return a credit from the remote die
        i_rx_crd_ret_valid = 1;
        wait_cycles(1);
        i_rx_crd_ret_valid = 0;
        
        // Wait for FSM to wake up and dispatch the pending packet
        wait_cycles(5);
        if (o_pack_valid !== 1'b1 || o_pack_msg_info !== 32'h4444_4444) begin
            assert_error("Failed to resume dispatch after credit was restored.");
        end
        $display("[PASS] Test Case 2 Completed.");


        // ====================================================================
        // TEST CASE 3: RAM Buffer Overflow Protection (Backpressure)
        // ====================================================================
        $display("[INFO] Running Test Case 3: RAM Overflow Backpressure...");
        
        // Stall the downstream FSM so data builds up in the RAM
        i_pack_ready = 0; 
        
        // RAM depth is 4. Let's push 4 items.
        // We skip using our push_soc_data task here to manually watch o_tx_ptr_ready drop
        @(posedge clk); i_tx_ptr_valid = 1; i_tx_ptr_data = 32'hAAAA_AAAA;
        @(posedge clk); i_tx_ptr_valid = 1; i_tx_ptr_data = 32'hBBBB_BBBB;
        @(posedge clk); i_tx_ptr_valid = 1; i_tx_ptr_data = 32'hCCCC_CCCC;
        @(posedge clk); i_tx_ptr_valid = 1; i_tx_ptr_data = 32'hDDDD_DDDD;
        @(posedge clk); i_tx_ptr_valid = 0;
        
        // The RAM is exactly full now. The DUT should drop o_tx_ptr_ready to 0.
        wait_cycles(1);
        if (o_tx_ptr_ready !== 1'b0) begin
            assert_error("RAM is full but o_tx_ptr_ready is still High! SoC will overwrite data.");
        end
        
        // Un-stall the FSM to let the RAM drain
        i_pack_ready = 1;
        wait_cycles(10);
        if (o_tx_ptr_ready !== 1'b1) begin
            assert_error("RAM drained but o_tx_ptr_ready did not recover.");
        end
        $display("[PASS] Test Case 3 Completed.");


        // ====================================================================
        // TEST CASE 4: Link Drop (Asynchronous Flush)
        // ====================================================================
        $display("[INFO] Running Test Case 4: Link Drop Safety Flush...");
        
        // Push a packet, but kill the link before it can be processed
        i_pack_ready = 0;
        push_soc_data(32'hBAD0_BAD0);
        
        // The physical connection breaks
        i_link_active = 0;
        wait_cycles(5);
        
        // Re-establish link
        i_link_active = 1;
        i_pack_ready  = 1;
        
        // Monitor for 10 cycles to ensure the old BAD0 data does not transmit
        repeat(10) begin
            @(posedge clk);
            if (o_pack_valid === 1'b1 && o_pack_msg_info === 32'hBAD0_BAD0) begin
                assert_error("Failed to flush RAM on link drop. Transmitted stale data!");
            end
        end
        $display("[PASS] Test Case 4 Completed.");

        // ====================================================================
        // END OF SIMULATION
        // ====================================================================
        wait_cycles(20);
        $display("==========================================================");
        $display(" ALL TESTS PASSED! Flow Control is Silicon-Ready.");
        $display("==========================================================");
        $finish;
    end

endmodule