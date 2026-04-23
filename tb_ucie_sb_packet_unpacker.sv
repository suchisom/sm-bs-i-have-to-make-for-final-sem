`timescale 1ns / 1ps

module tb_ucie_sb_packet_unpacker;
    import ucie_sb_pkg::*;

    // Inputs
    logic        clk, rst_n;
    logic [63:0] i_rx_sb_header;
    logic        i_rx_valid;

    // Outputs
    sb_opcode_e  o_rx_opcode;
    logic [2:0]  o_rx_dst_id, o_rx_src_id;
    logic [4:0]  o_rx_tag;
    logic [31:0] o_rx_msg_info;
    logic        o_rx_valid, o_is_crd_ret, o_is_sbinit, o_parity_err;

    // DUT
    ucie_sb_packet_unpacker dut (.*);

    initial begin
        $display("--- Testing Packet Unpacker (Parity Check) ---");
        
        // TC1: SBINIT Pattern Detection
        i_rx_valid = 0; i_rx_sb_header = 64'hAAAA_AAAA_AAAA_AAAA;
        #5;
        if (o_is_sbinit !== 1'b1) $error("[FAIL] SBINIT AAAA pattern not detected");
        
        // TC2: Credit Return Detection
        // Opcode 00010 (0x02) at bits [47:43] -> 00010_000... -> 0x10...
        i_rx_valid = 1; i_rx_sb_header = 64'h0000_1000_0000_0000; 
        #5;
        if (o_is_crd_ret !== 1'b1) $error("[FAIL] Credit Return not detected");

        // TC3: Parity Error Injection
        // We inject a bad 'cp' bit at bit 63.
        i_rx_sb_header = {1'b1 /*Bad CP*/, 15'd0, 5'b00000, 3'd0, 3'd0, 5'd0, 32'd0};
        #5;
        if (o_parity_err !== 1'b1) $error("[FAIL] Parity error failed to trigger");

        $display("--- Unpacker Tests Complete ---");
        $finish;
    end
endmodule