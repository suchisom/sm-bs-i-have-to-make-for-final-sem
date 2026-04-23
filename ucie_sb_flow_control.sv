// ============================================================================
// File: ucie_sb_flow_control.sv
// Description: Credit Management and Circular RAM Buffer.
// ============================================================================
module ucie_sb_flow_control #(
    parameter int RAM_DEPTH   = 16, 
    parameter int RAM_ADDR_W  = 4
)(
    input  logic                          clk,
    input  logic                          rst_n,
    input  logic                          i_link_active,
    input  logic [7:0]                    i_max_credits, // <--- THE MISSING PORT
    input  logic [31:0]                   i_tx_ptr_data,
    input  logic                          i_tx_ptr_valid,
    output logic                          o_tx_ptr_ready,
    input  logic                          i_rx_crd_ret_valid,
    output logic                          o_pack_valid,
    output ucie_sb_pkg::sb_opcode_e       o_pack_opcode,
    output logic [2:0]                    o_pack_dst_id,
    output logic [2:0]                    o_pack_src_id,
    output logic [4:0]                    o_pack_tag,
    output logic [31:0]                   o_pack_msg_info,
    input  logic                          i_pack_ready
);

    // IVERILOG FIX: Safely inside the module
    import ucie_sb_pkg::*;

    logic [31:0] pointer_ram [0:RAM_DEPTH-1];
    logic [RAM_ADDR_W:0] write_ptr; 
    logic [RAM_ADDR_W:0] read_ptr;
    
    logic fifo_full, fifo_empty, fifo_write_en, fifo_read_en;
    
    assign fifo_full  = (write_ptr[RAM_ADDR_W] != read_ptr[RAM_ADDR_W]) && 
                        (write_ptr[RAM_ADDR_W-1:0] == read_ptr[RAM_ADDR_W-1:0]);
    assign fifo_empty = (write_ptr == read_ptr);
    assign o_tx_ptr_ready = i_link_active && !fifo_full;
    assign fifo_write_en  = i_tx_ptr_valid && o_tx_ptr_ready;

    always_ff @(posedge clk) begin
        if (fifo_write_en) pointer_ram[write_ptr[RAM_ADDR_W-1:0]] <= i_tx_ptr_data;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n || !i_link_active) begin
            write_ptr <= '0;
            read_ptr  <= '0;
        end else begin
            if (fifo_write_en) write_ptr <= write_ptr + 1'b1;
            if (fifo_read_en)  read_ptr  <= read_ptr + 1'b1;
        end
    end

    logic [31:0] ram_read_data;
    assign ram_read_data = pointer_ram[read_ptr[RAM_ADDR_W-1:0]];

    logic [7:0] tx_credits; 
    logic       credit_available;
    assign credit_available = (tx_credits > 0);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) tx_credits <= 8'd16; // Safe default
        else if (!i_link_active) tx_credits <= i_max_credits;
        else begin
            case ({i_rx_crd_ret_valid, fifo_read_en})
                2'b10: tx_credits <= tx_credits + 1'b1; 
                2'b01: tx_credits <= tx_credits - 1'b1; 
                default: tx_credits <= tx_credits;      
            endcase
        end
    end

    typedef enum logic [1:0] {
        DISPATCH_IDLE = 2'b00,
        DISPATCH_SEND = 2'b01,
        DISPATCH_WAIT = 2'b10
    } dispatch_state_e;

    dispatch_state_e current_state, next_state;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n || !i_link_active) current_state <= DISPATCH_IDLE;
        else current_state <= next_state;
    end

    always_comb begin
        next_state      = current_state;
        fifo_read_en    = 1'b0;
        o_pack_valid    = 1'b0;
        o_pack_opcode   = SB_OP_MEM_WR_32; 
        o_pack_dst_id   = 3'b000; 
        o_pack_src_id   = 3'b000; 
        o_pack_tag      = 5'b00000;
        o_pack_msg_info = 32'h0000_0000;

        case (current_state)
            DISPATCH_IDLE: begin
                if (!fifo_empty && credit_available && i_pack_ready) next_state = DISPATCH_SEND;
            end
            DISPATCH_SEND: begin
                o_pack_valid    = 1'b1;
                o_pack_msg_info = ram_read_data;   
                fifo_read_en    = 1'b1; 
                next_state      = DISPATCH_WAIT;
            end
            DISPATCH_WAIT: begin
                if (i_pack_ready) next_state = DISPATCH_IDLE;
            end
            default: next_state = DISPATCH_IDLE;
        endcase
    end
endmodule