// ============================================================================
// File: ucie_sb_packet_packer.sv
// Description: Combinational datapath router with Hardware Parity Generation.
// ============================================================================

module ucie_sb_packet_packer import ucie_sb_pkg::*; (
    input  logic        clk,
    input  logic        rst_n,

    input  sb_opcode_e  i_opcode,
    input  logic [2:0]  i_dst_id,
    input  logic [2:0]  i_src_id,
    input  logic [4:0]  i_tag,
    input  logic [31:0] i_msg_info,
    
    // Payload inputs required to calculate Data Parity (dp)
    input  logic [63:0] i_payload,
    input  logic        i_has_payload,
    input  logic        i_valid,

    output logic [63:0] o_sb_header,
    output logic        o_sb_valid
);

    logic calc_cp;
    logic calc_dp;

    always_comb begin
        // Control Parity: XOR reduction of all control fields
        calc_cp = ^{i_opcode, i_dst_id, i_src_id, i_tag, i_msg_info};
        
        // Data Parity: XOR reduction of payload (forced to 0 if no payload)
        if (i_has_payload) calc_dp = ^i_payload;
        else calc_dp = 1'b0;

        o_sb_header = {
            calc_cp,     // [63]
            calc_dp,     // [62]
            14'd0,       // [61:48] Reserved
            i_opcode,    // [47:43]
            i_dst_id,    // [42:40]
            i_src_id,    // [39:37]
            i_tag,       // [36:32]
            i_msg_info   // [31:0]
        };
        
        o_sb_valid = i_valid;
    end
endmodule