
module cpu
import core_pkg::*;
(
    // core domain
    input clk_core,
    input rst_core,
    // input instr_fetch_ctrl_pkt_t instr_fetch_ctrl_pkt_i
    // for getting proper synth results without moudles getting optmized away
    output commit_stage_pkt_t commit_decode_pkt,
    // cache domain
    input clk_cache,
    input rst_cache,
    axi4_if.master axi4_if_master
);

    cache_if cache_if_core(.clk(clk_core));
    cache_if cache_if_cache(.clk(clk_cache));

    core core_inst(
        .clk(clk_core),
        .rst(rst_core),
        .commit_decode_pkt(commit_decode_pkt),
        .cache_master(cache_if_core.master)
    );

    req_comm req_comm_inst(
        .t_clk(clk_core),
        .r_clk(clk_cache),
        .t_rst(rst_core),
        .r_rst(rst_cache),
        .slave(cache_if_core.slave),
        .master(cache_if_cache.master)
    );

    resp_comm resp_comm_inst(
        .t_clk(clk_cache),
        .r_clk(clk_core),
        .t_rst(rst_cache),
        .r_rst(rst_core),
        .slave(cache_if_core.slave),
        // .slave(cache_if_cache.slave),
        // .master(cache_if_core.master)
        .master(cache_if_cache.master)
    );

    cache cache_inst(
        .clk(clk_cache), 
        .rst(rst_cache), 
        .cpu_if(cache_if_cache.slave),
        .axi_if(axi4_if_master)
    );

endmodule   