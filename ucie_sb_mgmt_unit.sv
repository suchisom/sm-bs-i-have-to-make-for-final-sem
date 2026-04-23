module ucie_sb_mgmt_unit (
    input  logic                          clk,
    input  logic                          rst_n,
    input  logic                          i_link_active,
    input  logic                          i_rx_valid,
    input  ucie_sb_pkg::sb_opcode_e       i_rx_opcode, 
    input  logic [31:0]                   i_rx_msg_info,
    input  logic [63:0]                   i_rx_payload,
    output logic                          o_tx_req_valid,
    output ucie_sb_pkg::sb_opcode_e       o_tx_req_opcode, 
    output logic [4:0]                    o_tx_req_tag,
    output logic [31:0]                   o_tx_req_msg_info,
    output logic [63:0]                   o_tx_req_payload,
    input  logic                          i_tx_req_ready,
    output logic [7:0]                    o_agreed_speed,      
    output logic [7:0]                    o_remote_credits,    
    output logic                          o_mission_mode_en    
);
    import ucie_sb_pkg::*; 

    parameter logic [7:0] LOCAL_MAX_SPEED   = 8'd32; 
    parameter logic [7:0] LOCAL_MAX_CREDITS = 8'd16;

    logic [7:0] remote_credits_reg;
    logic       handshake_done;

    // Simplified Sticky Latch
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n || !i_link_active) begin
            handshake_done     <= 1'b0;
            remote_credits_reg <= 8'd0;
        end else if (i_rx_valid && i_rx_opcode == SB_OP_COMP_D_32) begin
            handshake_done     <= 1'b1;
            remote_credits_reg <= i_rx_payload[7:0];
        end
    end

    // Direct Assignments
    assign o_tx_req_valid    = i_link_active && !handshake_done;
    assign o_tx_req_opcode   = SB_OP_CFG_RD_32;
    assign o_tx_req_tag      = 5'd0;
    assign o_tx_req_msg_info = 32'h0000_1000;
    assign o_tx_req_payload  = {48'd0, LOCAL_MAX_SPEED, LOCAL_MAX_CREDITS};

    assign o_mission_mode_en = handshake_done;
    assign o_remote_credits  = handshake_done ? remote_credits_reg : 8'd0;
    assign o_agreed_speed    = LOCAL_MAX_SPEED;

endmodule