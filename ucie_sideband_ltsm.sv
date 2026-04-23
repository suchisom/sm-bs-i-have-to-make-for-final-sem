// ============================================================================
// File: ucie_sideband_ltsm.sv
// Description: Link Training State Machine for UCIe Sideband Initialization.
// ============================================================================

module ucie_sideband_ltsm (
    input  logic clk,
    input  logic rst_n,
    
    // Inputs from Physical Layer / RX Unpacker
    input  logic i_phy_power_good,     
    input  logic i_rx_sbinit_detected, 
    
    // Outputs to Physical Layer / Adapter Logic
    output logic o_tx_sbinit_en,       
    output logic o_sideband_active     
);

    // IVERILOG FIX: Import moved safely inside the module body!
    import ucie_sb_pkg::*; 

    // =========================================================================
    // STATE ENCODING
    // =========================================================================
    typedef enum logic [1:0] {
        STATE_RESET     = 2'b00, 
        STATE_SBINIT_TX = 2'b01, 
        STATE_SBINIT_RX = 2'b10, 
        STATE_ACTIVE    = 2'b11  
    } state_t;

    state_t current_state, next_state;

    // =========================================================================
    // 96 UI COUNTER LOGIC
    // =========================================================================
    logic [6:0] ui_counter;
    logic       count_en;
    logic       count_reset;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ui_counter <= 7'd0;
        end else if (count_reset) begin
            ui_counter <= 7'd0;
        end else if (count_en) begin
            ui_counter <= ui_counter + 1'b1;
        end
    end

    // =========================================================================
    // STATE MEMORY (Sequential)
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            current_state <= STATE_RESET;
        end else begin
            current_state <= next_state;
        end
    end

    // =========================================================================
    // NEXT-STATE LOGIC (Combinational)
    // =========================================================================
    always_comb begin
        next_state  = current_state; 
        count_en    = 1'b0;
        count_reset = 1'b0;

        case (current_state)
            STATE_RESET: begin
                if (i_phy_power_good) next_state = STATE_SBINIT_TX;
            end

            STATE_SBINIT_TX: begin
                count_en = 1'b1; 
                if (ui_counter >= 7'd95) begin 
                    next_state  = STATE_SBINIT_RX;
                    count_reset = 1'b1; 
                end
            end

            STATE_SBINIT_RX: begin
                if (i_rx_sbinit_detected) begin
                    next_state = STATE_ACTIVE;
                end else if (!i_phy_power_good) begin
                    next_state = STATE_RESET;
                end
            end

            STATE_ACTIVE: begin
                if (!i_phy_power_good) next_state = STATE_RESET;
            end
            
            default: next_state = STATE_RESET;
        endcase
    end

    // =========================================================================
    // OUTPUT LOGIC (Combinational)
    // =========================================================================
    always_comb begin
        o_tx_sbinit_en    = 1'b0;
        o_sideband_active = 1'b0;

        case (current_state)
            STATE_SBINIT_TX: o_tx_sbinit_en    = 1'b1; 
            STATE_ACTIVE:    o_sideband_active = 1'b1; 
            default: ;
        endcase
    end

endmodule