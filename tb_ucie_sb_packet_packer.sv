`timescale 1ns / 1ps

module tb_ucie_sb_packet_packer;
    import ucie_sb_pkg::*;

    // Inputs
    logic        clk, rst_n;
    sb_opcode_e  i_opcode;
    logic [2:0]  i_dst_id, i_src_id;
    logic [4:0]  i_tag;
    logic [31:0] i_msg_info;
    logic [63:0] i_payload;
    logic        i_has_payload, i_valid;

    // Outputs
    logic [63:0] o_sb_header;
    logic        o_sb_valid;

    // DUT
    ucie_sb_packet_packer dut (.*);

    initial begin
        $display("--- Testing Packet Packer (Parity Gen) ---");
        
        // TC1: No Payload (Memory Read)
        i_opcode = SB_OP_MEM_RD_32; i_dst_id = 3'd1; i_src_id = 3'd2;
        i_tag = 5'h0A; i_msg_info = 32'hDEADBEEF;
        i_has_payload = 0; i_payload = 64'hFFFF_FFFF_FFFF_FFFF; i_valid = 1;
        #5;
        
        // Expected CP: XOR of {00000, 001, 010, 01010, 11011110101011011011111011101111}
        // Expected DP: 0 (since has_payload is 0)
        if (o_sb_header[62] !== 1'b0) $error("[FAIL] DP should be 0 when no payload");
        if (o_sb_valid !== 1'b1) $error("[FAIL] Valid pass-through failed");
        
        // TC2: With Payload (Memory Write)
        i_opcode = SB_OP_MEM_WR_32; i_has_payload = 1; i_payload = 64'h0000_0000_0000_0001;
        #5;
        
        // DP should be 1 (XOR of 63 zeros and one 1)
        if (o_sb_header[62] !== 1'b1) $error("[FAIL] DP calculation failed");
        
        $display("--- Packer Tests Complete ---");
        $finish;
    end
endmodule