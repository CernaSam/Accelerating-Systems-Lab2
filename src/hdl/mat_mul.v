`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// mat_mul.v
//
// Uppsala University
// Yuan Yao <yuan.yao@it.uu.se>
// For the course 1DT109 Accelerating System with Programmable Logic Components
//
//////////////////////////////////////////////////////////////////////////////////


module mat_mul #
    (
        parameter integer DIM_LOG = 4,     /* matrix dimension in log2; e.g. A[8][8] has the DIM of 8, DIM_LOG of 3, and SIZE of 64; change this as desired;
                                              you will need to set this parameter in the testbench and the ARM software in the SDK. */
        parameter integer DIM = 2**DIM_LOG,
        parameter integer SIZE = DIM*DIM,
        parameter integer SIZE_LOG = 2*DIM_LOG,
        parameter integer DATA_WIDTH = 32
    )
    (
        // Clock and Reset shared with the AXI-Lite Slave Port
        input wire  s00_axi_aclk,
        input wire  s00_axi_aresetn,
        
        // AXI-Stream Slave
        output wire  s00_axis_tready,
        input  wire  [DATA_WIDTH-1 : 0] s00_axis_tdata,
        input  wire  s00_axis_tlast,
        input  wire  s00_axis_tvalid,
        
        // AXI-Stream Master
        output wire  m00_axis_tvalid,
        output wire  [DATA_WIDTH-1 : 0] m00_axis_tdata,
        output wire  [(DATA_WIDTH/8)-1 : 0] m00_axis_tstrb,
        output wire  m00_axis_tlast,
        input  wire  m00_axis_tready,
        
        // Matrix-select and Start signals coming from the AXI-Lite Slave Port
        input wire sel,
        input wire start
    );
    
    wire en_A, en_B, en_R;
    wire rw_A, rw_B, rw_R; 
    wire [SIZE_LOG-1 : 0] addr_A, addr_B, addr_R;
    wire [DATA_WIDTH-1 : 0] data_A, data_B, data_R; // out from BRAM A, B  // into BRAM R
    wire mac_clear; // clear MAC
    
    assign m00_axis_tstrb = {DATA_WIDTH/8{1'b1}};
    wire s00_axis_aclk_unused = s00_axi_aclk;
    wire s00_axis_aresetn_unused = s00_axi_aresetn;
    
    AGU #( .DIM_LOG ( DIM_LOG ) ) inst_agu (
        .s00_axi_aclk    ( s00_axi_aclk ),
        .s00_axi_aresetn ( s00_axi_aresetn ),
        .s00_axis_tready ( s00_axis_tready ),
        .s00_axis_tlast  ( s00_axis_tlast ),
        .s00_axis_tvalid ( s00_axis_tvalid ),
        .m00_axis_tvalid ( m00_axis_tvalid ),
        .m00_axis_tlast  ( m00_axis_tlast ),
        .m00_axis_tready ( m00_axis_tready ),
        .sel             ( sel ),
        .start           ( start ),
        .en_A            ( en_A ),
        .en_B            ( en_B ),
        .en_R            ( en_R ),
        .rw_A            ( rw_A ),
        .rw_B            ( rw_B ),
        .rw_R            ( rw_R ),
        .addr_A          ( addr_A ),
        .addr_B          ( addr_B ),
        .addr_R          ( addr_R ),
        .mac_clear       ( mac_clear )
    );
    
    bram inst_bramA (
        .s00_axi_aclk    ( s00_axi_aclk ),
        .s00_axi_aresetn ( s00_axi_aresetn ),
        .en              ( en_A ),
        .rw              ( rw_A ),
        .addr            ( addr_A ),
        .data_in         ( s00_axis_tdata ),
        .data_out        ( data_A )
    );
    bram inst_bramB (
        .s00_axi_aclk    ( s00_axi_aclk ),
        .s00_axi_aresetn ( s00_axi_aresetn ),
        .en              ( en_B ),
        .rw              ( rw_B ),
        .addr            ( addr_B ),
        .data_in         ( s00_axis_tdata ),
        .data_out        ( data_B )
    );
    bram inst_bramR (
        .s00_axi_aclk    ( s00_axi_aclk ),
        .s00_axi_aresetn ( s00_axi_aresetn ),
        .en              ( en_R ),
        .rw              ( rw_R ),
        .addr            ( addr_R ),
        .data_in         ( data_R ),
        .data_out        ( m00_axis_tdata )
    );
    
    MAC inst_mac (
        .s00_axi_aclk    ( s00_axi_aclk ),
        .s00_axi_aresetn ( s00_axi_aresetn ),
        .clear           ( mac_clear ),
        .data_A          ( data_A ),
        .data_B          ( data_B ),
        .data_R          ( data_R )
    );

endmodule

module bram #
(
    parameter integer DIM_LOG = 4,
    parameter integer DIM = 2**DIM_LOG,
    parameter integer SIZE = DIM*DIM,
    parameter integer SIZE_LOG = 2*DIM_LOG,
    parameter integer DATA_WIDTH = 32
)
(
    input wire s00_axi_aclk,
    input wire s00_axi_aresetn,  
    input wire en,
    input wire rw,
    input wire [SIZE_LOG-1 : 0] addr,
    input wire [DATA_WIDTH-1 : 0] data_in,
    output reg [DATA_WIDTH-1 : 0] data_out
);

    reg [DATA_WIDTH-1 : 0] storage [0 : SIZE-1];
    
    always @ ( posedge s00_axi_aclk ) begin
        if ( en ) begin
            if ( rw ) storage[addr] <= data_in;
            data_out <= storage[addr];
        end
    end

endmodule

module MAC #
(
    parameter integer DIM_LOG = 4,
    parameter integer DIM = 2**DIM_LOG,
    parameter integer SIZE = DIM*DIM,
    parameter integer SIZE_LOG = 2*DIM_LOG,
    parameter integer DATA_WIDTH = 32
)
(
    input wire s00_axi_aclk,
    input wire s00_axi_aresetn,
    input wire clear,
    input wire [DATA_WIDTH-1 : 0] data_A,
    input wire [DATA_WIDTH-1 : 0] data_B,
    output reg [DATA_WIDTH-1 : 0] data_R // changed from wire to reg
);
    reg [DATA_WIDTH-1 : 0] store;

    always @ ( posedge s00_axi_aclk ) begin
        if ( ! s00_axi_aresetn ) begin
            store <= 0;
            data_R <= 0;
        end else begin
            if ( clear ) begin
                data_R <= store + ( data_A * data_B );
                store <= 0;
            end else begin
                store <= store + ( data_A * data_B );
                data_R <= store + ( data_A * data_B );
            end
        end
    end
    
endmodule

module AGU #
(
    parameter integer DIM_LOG = 4,
    parameter integer DIM = 2**DIM_LOG,
    parameter integer SIZE = DIM*DIM,
    parameter integer SIZE_LOG = 2*DIM_LOG,
    parameter integer DATA_WIDTH = 32
)
(
    input wire  s00_axi_aclk,
    input wire  s00_axi_aresetn,
    
    // AXI-Stream Slave
    output reg  s00_axis_tready,
    input wire  s00_axis_tlast,
    input wire  s00_axis_tvalid,
        
    // AXI-Stream Master
    output reg  m00_axis_tvalid,
    output reg  m00_axis_tlast,
    input wire  m00_axis_tready,
    
    input wire sel,
    input wire start,
    
    output reg en_A,
    output reg en_B,
    output reg en_R,
    output reg rw_A,
    output reg rw_B,
    output reg rw_R,
    output reg [SIZE_LOG-1 : 0] addr_A,
    output reg [SIZE_LOG-1 : 0] addr_B,
    output reg [SIZE_LOG-1 : 0] addr_R,
    
    // sending clear signals to MAC module
    output reg mac_clear
);

    reg [2:0] state;
    parameter
        S_IDLE = 0,
        S_LOAD_A = 1,
        S_LOAD_B = 2,
        S_CALCULATE = 3,
        S_OUTPUT = 4;
    reg [DIM_LOG-1 : 0] row, col, tmp;
    reg first, last;
    
    always @(posedge s00_axi_aclk) begin
    if ( ! s00_axi_aresetn ) begin
        s00_axis_tready <= 0;
        m00_axis_tvalid <= 0;
        m00_axis_tlast  <= 0;
        en_A <= 0; en_B <= 0; en_R <= 0;
        rw_A <= 0; rw_B <= 0; rw_R <= 0;
        addr_A <= 0; addr_B <= 0; addr_R <= 0;
        row <= 0; col <= 0; tmp <= 0;
        first <= 1; last <= 0;
        mac_clear <= 1;
        state <= S_IDLE;
    end else begin
        case (state)
            S_IDLE: begin
                // Default values each cycle
                s00_axis_tready <= 0;
                m00_axis_tvalid <= 0;
                m00_axis_tlast  <= 0;
                en_A <= 0; en_B <= 0; en_R <= 0;
                rw_A <= 0; rw_B <= 0; rw_R <= 0;
                addr_A <= 0; addr_B <= 0; addr_R <= 0;
                row <= 0; col <= 0; tmp <= 0;
                first <= 1; last <= 0;
                mac_clear <= 1;
                
                if      ( s00_axis_tvalid && sel == 0 ) state <= S_LOAD_A;
                else if ( s00_axis_tvalid && sel == 1 ) state <= S_LOAD_B;
                else if ( start )                       state <= S_CALCULATE;
                else if ( m00_axis_tready )             state <= S_OUTPUT;
            end

            S_LOAD_A: begin // ======================================== STATE A LOGIC
                s00_axis_tready <= 1;
                en_A <= 1;
                rw_A <= 1;
                if ( first ) first <= 0;
                else begin
                    if ( s00_axis_tvalid )  addr_A <= addr_A + 1;
                    if ( addr_A == SIZE-1 ) state <= S_IDLE;
                end
            end

            S_LOAD_B: begin // ======================================== STATE B LOGIC
                s00_axis_tready <= 1;
                en_B <= 1;
                rw_B <= 1;
                if ( first ) first <= 0;
                else begin
                    if (s00_axis_tvalid) addr_B <= addr_B + 1;
                    if (addr_B == SIZE-1) state <= S_IDLE;
                end
            end

            S_CALCULATE: begin // ================================= CALCULATION LOGIC
                en_A <= 1; en_B <= 1; en_R <= 1;
                rw_R <= 1;
                if ( first ) first <= 0;
                else begin
                    if ( last ) begin
                        state <= S_IDLE;
                    end else begin
                        if ( tmp == { DIM_LOG{1'b1} } ) begin
                            if ( col == { DIM_LOG{1'b1} } ) begin
                                if ( row == { DIM_LOG{1'b1} } ) begin // bottom right
                                    last <= 1;
                                end else begin  // finished counting cell at the end of the row
                                    addr_A <= ( ( row + 1 ) * DIM );
                                    addr_B <= 0;
                                    col <= 0;
                                    row <= row + 1;
                                end
                            end else begin  // finished counting cell in the row
                                addr_A <= row * DIM;
                                addr_B <= col + 1;
                                col <= col + 1;
                            end // finished counting any cell
                            tmp <= 0;
                            mac_clear <= 1;
                        end else begin  // in the process of calculating a cell
                            if ( tmp == 1 ) begin
                                addr_R <= ( row * DIM ) + col; // one cycle after reset
                            end
                            mac_clear <= 0;
                            addr_A <= ( row * DIM ) + ( tmp + 1 );
                            addr_B <= ( (tmp + 1) * DIM ) + col;
                            tmp <= tmp + 1;
                        end
                    end
                end
            end

            S_OUTPUT: begin // ====================================== OUTPUTING LOGIC
                en_R <= 1;
                if ( first ) first <= 0;
                else begin
                    if (addr_R == SIZE-1) begin
                        m00_axis_tlast <= 1;
                        state <= S_IDLE;
                    end else if (m00_axis_tready) begin
                        addr_R <= addr_R + 1;
                        m00_axis_tvalid <= 1;
                    end
                end
            end
        endcase
    end
    end
endmodule
