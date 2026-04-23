// ============================================================================
// File: ucie_sb_pkg.sv
// Description: Global Definitions, Structs, and Enums for UCIe Sideband.
//              **UPDATED**: Replaced CRC with spec-compliant Parity fields.
// ============================================================================

package ucie_sb_pkg;

    parameter int SB_FLIT_WIDTH   = 64;
    parameter int DEFAULT_MAX_CREDITS = 16;

    typedef enum logic [4:0] {
        SB_OP_MEM_RD_32   = 5'b00000, 
        SB_OP_MEM_WR_32   = 5'b00001, 
        SB_OP_MEM_RD_64   = 5'b01000, 
        SB_OP_MEM_WR_64   = 5'b01001, 
        SB_OP_CFG_RD_32   = 5'b00100, 
        SB_OP_CFG_WR_32   = 5'b00101, 
        SB_OP_CFG_RD_64   = 5'b01100, 
        SB_OP_CFG_WR_64   = 5'b01101, 
        SB_OP_COMP        = 5'b00010, 
        SB_OP_COMP_D_32   = 5'b01010, 
        SB_OP_COMP_D_64   = 5'b11001, 
        SB_OP_MSG_NODATA  = 5'b00011, 
        SB_OP_MSG_D_32    = 5'b01011, 
        SB_OP_MSG_D_64    = 5'b11011, 
        SB_OP_MGMT_NODATA = 5'b10111, 
        SB_OP_MGMT_DATA   = 5'b11000  
    } sb_opcode_e;

    // The Standard 64-bit Sideband Message Header (Parity Corrected)
    typedef struct packed {
        logic           cp;         // [63] Control Parity (Even parity of Header)
        logic           dp;         // [62] Data Parity (Even parity of Payload)
        logic [13:0]    rsvd;       // [61:48] Reserved
        sb_opcode_e     opcode;     // [47:43] Operation Code
        logic [2:0]     dst_id;     // [42:40] Destination ID
        logic [2:0]     src_id;     // [39:37] Source ID
        logic [4:0]     tag;        // [36:32] Transaction Tag
        logic [31:0]    msg_info;   // [31:0]  Address/Info
    } sb_header_t;

endpackage