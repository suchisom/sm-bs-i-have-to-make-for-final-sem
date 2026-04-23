// ============================================================================
// File: ucie_sb_tx_packet_fsm.sv
// Description: Zero-dead-cycle Back-to-Back Multiplexer with Pipeline Capture.
// ============================================================================
module ucie_sb_tx_packet_fsm (
    input  logic                          clk,
    input  logic                          rst_n,
    input  logic                          i_req_valid,
    input  ucie_sb_pkg::sb_opcode_e       i_req_opcode,    
    input  logic [2:0]                    i_req_dst_id,
    input  logic [2:0]                    i_req_src_id,
    input  logic [4:0]                    i_req_tag,
    input  logic [31:0]                   i_req_msg_info,
    input  logic [63:0]                   i_req_payload,   
    output logic                          o_req_ready,     
    output logic [63:0]                   o_phy_data,
    output logic                          o_phy_valid
);
    import ucie_sb_pkg::*; 

    logic [63:0] generated_header_comb;
    logic        packer_valid_comb;
    logic        has_payload_comb;

    always_comb begin
        case (i_req_opcode)
            SB_OP_MEM_WR_32, SB_OP_CFG_WR_32, SB_OP_MEM_WR_64, 
            SB_OP_COMP_D_32, SB_OP_MSG_D_32, SB_OP_CFG_WR_64, 
            SB_OP_MGMT_DATA, SB_OP_COMP_D_64, SB_OP_MSG_D_64: 
                has_payload_comb = 1'b1;
            default: has_payload_comb = 1'b0; 
        endcase
    end

    ucie_sb_packet_packer u_packer (
        .clk           (clk),
        .rst_n         (rst_n),
        .i_opcode      (i_req_opcode),
        .i_dst_id      (i_req_dst_id),
        .i_src_id      (i_req_src_id),
        .i_tag         (i_req_tag),
        .i_msg_info    (i_req_msg_info),
        .i_payload     (i_req_payload),
        .i_has_payload (has_payload_comb),
        .i_valid       (i_req_valid), 
        .o_sb_header   (generated_header_comb),
        .o_sb_valid    (packer_valid_comb)
    );

    logic [63:0] latched_header;
    logic [63:0] latched_payload;
    logic        latched_has_payload;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            latched_header      <= 64'd0;
            latched_payload     <= 64'd0;
            latched_has_payload <= 1'b0;
        end else if (i_req_valid && o_req_ready) begin
            latched_header      <= generated_header_comb;
            latched_payload     <= i_req_payload;
            latched_has_payload <= has_payload_comb;
        end
    end

    typedef enum logic [1:0] {
        STATE_IDLE      = 2'b00,
        STATE_SEND_HDR  = 2'b01,
        STATE_SEND_DATA = 2'b10
    } tx_state_e;

    tx_state_e current_state, next_state;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) current_state <= STATE_IDLE;
        else current_state <= next_state;
    end

    always_comb begin
        next_state = current_state; 
        case (current_state)
            STATE_IDLE: if (i_req_valid) next_state = STATE_SEND_HDR;
            STATE_SEND_HDR: begin
                if (latched_has_payload) next_state = STATE_SEND_DATA;
                else if (i_req_valid) next_state = STATE_SEND_HDR;
                else next_state = STATE_IDLE;
            end
            STATE_SEND_DATA: begin
                if (i_req_valid) next_state = STATE_SEND_HDR;
                else next_state = STATE_IDLE;
            end
            default: next_state = STATE_IDLE;
        endcase
    end

    always_comb begin
        o_req_ready = 1'b0;
        o_phy_valid = 1'b0;
        o_phy_data  = 64'd0;
        case (current_state)
            STATE_IDLE: o_req_ready = 1'b1; 
            STATE_SEND_HDR: begin
                o_phy_valid = 1'b1;
                o_phy_data  = latched_header; 
                if (!latched_has_payload) o_req_ready = 1'b1; 
            end
            STATE_SEND_DATA: begin
                o_phy_valid = 1'b1;
                o_phy_data  = latched_payload; 
                o_req_ready = 1'b1; 
            end
        endcase
    end
endmodule