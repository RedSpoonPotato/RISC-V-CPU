
module core 
import core_pkg::*;
(
    // core
    input clk_core,
    input rst,
    // input instr_fetch_ctrl_pkt_t instr_fetch_ctrl_pkt_i
    // for getting proper synth results without moudles getting optmized away
    output commit_stage_pkt_t commit_decode_pkt,

    // cache
    input clk_cache

);

    core core_inst(
        .clk_core(clk_core),
        .rst(rst),
        .commit_decode_pkt(commit_decode_pkt),
    );

    


endmodule   