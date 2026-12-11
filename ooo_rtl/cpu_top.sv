module cpu_top
import core_pkg::*;
#(
    parameter int AXI_ADDR_WIDTH = DATA_WIDTH,
    parameter int AXI_DATA_WIDTH = DATA_WIDTH,
    parameter int ID_WIDTH   = 4
) (
    // Core domain
    input  logic                        clk_core,
    input  logic                        rst_core,
    output commit_stage_pkt_t           commit_decode_pkt,

    // Cache domain
    input  logic                        clk_cache,
    input  logic                        rst_cache,

    // AXI4 Master - Write Address Channel (AW)
    output logic [ID_WIDTH-1:0]         m_axi_awid,
    output logic [AXI_ADDR_WIDTH-1:0]   m_axi_awaddr,
    output logic [7:0]                  m_axi_awlen,
    output logic [2:0]                  m_axi_awsize,
    output logic [1:0]                  m_axi_awburst,
    output logic                        m_axi_awvalid,
    input  logic                        m_axi_awready,

    // AXI4 Master - Write Data Channel (W)
    output logic [AXI_DATA_WIDTH-1:0]   m_axi_wdata,
    output logic [AXI_DATA_WIDTH/8-1:0] m_axi_wstrb,
    output logic                        m_axi_wlast,
    output logic                        m_axi_wvalid,
    input  logic                        m_axi_wready,

    // AXI4 Master - Write Response Channel (B)
    input  logic [ID_WIDTH-1:0]         m_axi_bid,
    input  logic [1:0]                  m_axi_bresp,
    input  logic                        m_axi_bvalid,
    output logic                        m_axi_bready,

    // AXI4 Master - Read Address Channel (AR)
    output logic [ID_WIDTH-1:0]         m_axi_arid,
    output logic [AXI_ADDR_WIDTH-1:0]   m_axi_araddr,
    output logic [7:0]                  m_axi_arlen,
    output logic [2:0]                  m_axi_arsize,
    output logic [1:0]                  m_axi_arburst,
    output logic                        m_axi_arvalid,
    input  logic                        m_axi_arready,

    // AXI4 Master - Read Data Channel (R)
    input  logic [ID_WIDTH-1:0]         m_axi_rid,
    input  logic [AXI_DATA_WIDTH-1:0]   m_axi_rdata,
    input  logic [1:0]                  m_axi_rresp,
    input  logic                        m_axi_rlast,
    input  logic                        m_axi_rvalid,
    output logic                        m_axi_rready
);

    // Internal AXI4 interface instance
    // (Pass parameters or clk/rst here if your axi4_if declaration requires them)
    axi4_if #(
        .ADDR_WIDTH (AXI_ADDR_WIDTH),
        .DATA_WIDTH (AXI_DATA_WIDTH),
        .ID_WIDTH   (ID_WIDTH)
    ) axi4_bus (.clk(clk_cache));

    // DUT instantiation
    cpu u_cpu (
        .clk_core          (clk_core),
        .rst_core          (rst_core),
        .commit_decode_pkt (commit_decode_pkt),
        .clk_cache         (clk_cache),
        .rst_cache         (rst_cache),
        .axi4_if_master    (axi4_bus.master)
    );

    // Write Address Channel
    assign m_axi_awid      = axi4_bus.awid;
    assign m_axi_awaddr    = axi4_bus.awaddr;
    assign m_axi_awlen     = axi4_bus.awlen;
    assign m_axi_awsize    = axi4_bus.awsize;
    assign m_axi_awburst   = axi4_bus.awburst;
    assign m_axi_awvalid   = axi4_bus.awvalid;
    assign axi4_bus.awready = m_axi_awready;

    // Write Data Channel
    assign m_axi_wdata     = axi4_bus.wdata;
    assign m_axi_wstrb     = axi4_bus.wstrb;
    assign m_axi_wlast     = axi4_bus.wlast;
    assign m_axi_wvalid    = axi4_bus.wvalid;
    assign axi4_bus.wready = m_axi_wready;

    // Write Response Channel
    assign axi4_bus.bid    = m_axi_bid;
    assign axi4_bus.bresp  = m_axi_bresp;
    assign axi4_bus.bvalid = m_axi_bvalid;
    assign m_axi_bready    = axi4_bus.bready;

    // Read Address Channel
    assign m_axi_arid      = axi4_bus.arid;
    assign m_axi_araddr    = axi4_bus.araddr;
    assign m_axi_arlen     = axi4_bus.arlen;
    assign m_axi_arsize    = axi4_bus.arsize;
    assign m_axi_arburst   = axi4_bus.arburst;
    assign m_axi_arvalid   = axi4_bus.arvalid;
    assign axi4_bus.arready = m_axi_arready;

    // Read Data Channel
    assign axi4_bus.rid    = m_axi_rid;
    assign axi4_bus.rdata  = m_axi_rdata;
    assign axi4_bus.rresp  = m_axi_rresp;
    assign axi4_bus.rlast  = m_axi_rlast;
    assign axi4_bus.rvalid = m_axi_rvalid;
    assign m_axi_rready    = axi4_bus.rready;

endmodule