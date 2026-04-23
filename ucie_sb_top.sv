// ============================================================================
// File: ucie_sb_top.sv
// Description: Top-Level Wrapper for the UCIe Sideband Adapter.
// ============================================================================
module ucie_sb_top (
    input  logic        clk,
    input  logic        rst_n,

    // FDI: Interface to SoC
    input  logic        i_app_tx_valid,
    input  logic [31:0] i_app_tx_addr,
    input  logic [63:0] i_app_tx_data,
    output logic        o_app_tx_ready,
    
    // RDI: Interface to Physical Layer
    input  logic        i_phy_power_good,
    output logic        o_phy_tx_sbinit_en,
    output logic [63:0] o_phy_tx_data,
    output logic        o_phy_tx_valid,
    
    input  logic [63:0] i_phy_rx_data,
    input  logic        i_phy_rx_valid,
    
    // Status
    output logic        o_parity_err
);

    import ucie_sb_pkg::*;

    logic w_link_active;
    logic w_rx_sbinit_detected;
    logic w_rx_crd_ret_valid;
    
    logic        w_pack_valid;
    logic        w_pack_ready;
    sb_opcode_e  w_pack_opcode;
    logic [2:0]  w_pack_dst_id;
    logic [2:0]  w_pack_src_id;
    logic [4:0]  w_pack_tag;
    logic [31:0] w_pack_msg_info;
    
    logic [7:0]  w_remote_credits;
    logic        w_mission_mode_en;

    // NEW WIRES: Linking Unpacker to Management Unit
    logic        w_unpacker_valid;
    sb_opcode_e  w_unpacker_opcode;
    logic [31:0] w_unpacker_msg_info;

    ucie_sideband_ltsm u_ltsm (
        .clk(clk), .rst_n(rst_n),
        .i_phy_power_good(i_phy_power_good), 
        .i_rx_sbinit_detected(w_rx_sbinit_detected),
        .o_tx_sbinit_en(o_phy_tx_sbinit_en), 
        .o_sideband_active(w_link_active)
    );

    ucie_sb_mgmt_unit u_mgmt (
        .clk(clk), .rst_n(rst_n), .i_link_active(w_link_active),
        
        // FIXED: Wires are now connected to the Unpacker
        .i_rx_valid(w_unpacker_valid), 
        .i_rx_opcode(w_unpacker_opcode), 
        .i_rx_msg_info(w_unpacker_msg_info), 
        .i_rx_payload(i_phy_rx_data), // Bypass to raw PHY data for payload extraction
        
        .o_tx_req_valid(), .o_tx_req_opcode(), .o_tx_req_tag(),
        .o_tx_req_msg_info(), .o_tx_req_payload(), .i_tx_req_ready(1'b1),
        .o_agreed_speed(), .o_remote_credits(w_remote_credits),
        .o_mission_mode_en(w_mission_mode_en)
    );

    ucie_sb_flow_control u_flow_ctrl (
        .clk(clk), .rst_n(rst_n), .i_link_active(w_mission_mode_en),
        .i_max_credits(w_remote_credits),
        .i_tx_ptr_data(i_app_tx_addr), .i_tx_ptr_valid(i_app_tx_valid), .o_tx_ptr_ready(o_app_tx_ready),
        .i_rx_crd_ret_valid(w_rx_crd_ret_valid),
        .o_pack_valid(w_pack_valid), .o_pack_opcode(w_pack_opcode),
        .o_pack_dst_id(w_pack_dst_id), .o_pack_src_id(w_pack_src_id),
        .o_pack_tag(w_pack_tag), .o_pack_msg_info(w_pack_msg_info),
        .i_pack_ready(w_pack_ready)
    );

    ucie_sb_tx_packet_fsm u_tx_fsm (
        .clk(clk), .rst_n(rst_n),
        .i_req_valid(w_pack_valid), .i_req_opcode(w_pack_opcode),
        .i_req_dst_id(w_pack_dst_id), .i_req_src_id(w_pack_src_id),
        .i_req_tag(w_pack_tag), .i_req_msg_info(w_pack_msg_info),
        .i_req_payload(i_app_tx_data), .o_req_ready(w_pack_ready),
        .o_phy_data(o_phy_tx_data), .o_phy_valid(o_phy_tx_valid)
    );

    ucie_sb_packet_unpacker u_unpacker (
        .clk(clk), .rst_n(rst_n),
        .i_rx_sb_header(i_phy_rx_data), .i_rx_valid(i_phy_rx_valid),
        
        // FIXED: Pushing outputs to the Management Unit
        .o_rx_opcode(w_unpacker_opcode), 
        .o_rx_dst_id(), .o_rx_src_id(), .o_rx_tag(), 
        .o_rx_msg_info(w_unpacker_msg_info), 
        .o_rx_valid(w_unpacker_valid),
        
        .o_is_crd_ret(w_rx_crd_ret_valid), .o_is_sbinit(w_rx_sbinit_detected),
        .o_parity_err(o_parity_err) 
    );
endmodule