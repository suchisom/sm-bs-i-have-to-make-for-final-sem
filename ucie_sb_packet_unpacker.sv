// ============================================================================
// File: ucie_sb_packet_unpacker.sv
// Description: Casts incoming flits and calculates Parity Errors.
//              **CORRECTED**: Uses pure continuous assignments to bypass 
//              iverilog struct sensitivity limitations in procedural blocks.
// ============================================================================
module ucie_sb_packet_unpacker (
    input  logic                          clk,
    input  logic                          rst_n,
    input  logic [63:0]                   i_rx_sb_header,
    input  logic                          i_rx_valid,
    output ucie_sb_pkg::sb_opcode_e       o_rx_opcode,
    output logic [2:0]                    o_rx_dst_id,
    output logic [2:0]                    o_rx_src_id,
    output logic [4:0]                    o_rx_tag,
    output logic [31:0]                   o_rx_msg_info,
    output logic                          o_rx_valid,
    output logic                          o_is_crd_ret,
    output logic                          o_is_sbinit,
    output logic                          o_parity_err 
);
    import ucie_sb_pkg::*;
    
    // 1. Map the raw 64-bit wire directly to our structured format
    wire sb_header_t parsed_header = i_rx_sb_header;

    // 2. Direct wire routing to outputs
    assign o_rx_opcode   = parsed_header.opcode;
    assign o_rx_dst_id   = parsed_header.dst_id;
    assign o_rx_src_id   = parsed_header.src_id;
    assign o_rx_tag      = parsed_header.tag;
    assign o_rx_msg_info = parsed_header.msg_info;
    assign o_rx_valid    = i_rx_valid;

    // 3. Fast-Path Protocol Flags
    assign o_is_crd_ret  = (i_rx_valid && (parsed_header.opcode == SB_OP_COMP));
    
    assign o_is_sbinit   = ((i_rx_sb_header == 64'hAAAA_AAAA_AAAA_AAAA) || 
                            (i_rx_sb_header == 64'h5555_5555_5555_5555));

    // 4. Hardware Parity Check
    // Calculate expected parity from received fields
    wire calculated_cp   = ^{parsed_header.opcode, parsed_header.dst_id, 
                             parsed_header.src_id, parsed_header.tag, parsed_header.msg_info};
                             
    // Assert error if the received parity bit doesn't match our calculation
    assign o_parity_err  = (i_rx_valid && (parsed_header.cp != calculated_cp));

endmodule