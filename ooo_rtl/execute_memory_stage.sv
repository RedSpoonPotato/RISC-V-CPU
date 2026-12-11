/*
    for now, will implement a single cycle load and store (will change later)

    // disclaimer: ai generated the ALU module b/c its boiler plate

    note: for all stages, might need to add extra inputs for information required for
        other stages

    note: need ot got back to issue_utils and account for pc_plus_4 in fetch_packet_t

    Need to edit mem stage to account for differetn sizes

    go back to funct_unit_scoreboard uprorerly desifined function, see exec_mem_utils.sv

    did we implement the different mem access sizes (byte, half word, word)

    implement store buffer in order to handle spec execution (need to send exception signal into mem stage, 
    unless store buffer is in wb stage)

    NEW Problem: need to handle load queue receiving data from cache, speicifcally the byte_wr_en

*/

module execute_memory_stage 
import exec_mem_pkg::*;
import decode_pkg::*;
import writeback_pkg::*;
import instr_fetch_pkg::*;
import issue_pkg::*;
(
    input clk,
    input rst,

    input fetch_packet_t fetch_pkt_i,
    // input logic fetch_valid_i, // might not need

    // output to writeback stage
    output ex_mem_stage_pkt_t ex_mem_stage_pkt_o,

    // output to wb stage
    output spec_exec_answr_pkt_t spec_exec_answr_o,

    // for updating pending bits in decode stage
    // output rename_table_and_issue_queue_update_pkt_t rt_iq_update_pkt_o
    input logic exception_i,

    // input logic mem_buff_wr_en_i,
    // output mem_addr_pkt_t mem_addr_pkt_o,
    // input store_buffer_commit_pkt_t store_buffer_commit_pkt_i,

    // not sure if should be Flipfloped
    // input lsq_instantiation_pkt_t lsq_instant_pkt_i,

    // output to wb stage for load instructions only
    // output lq_issue_notif_pkt_t lq_issue_notif_pkt_o,
    output mem_instr_rob_update_pkt_t mem_instr_rob_update_pkt_o,
    output lq_issue_data_pkt_t lq_issue_data_pkt_o,

    input mem_stage_instant_pkt_t mem_stage_instant_pkt_i,
    input sq_data_snoop_pkt_t sq_data_snoop_pkt_i,
    input sq_commit_pkt_t sq_commit_pkt_i,
    cache_if.master cache_master,
    output logic load_e_counter_mismatch_o
);

    fetch_packet_t fetch_pkt_ff;
    // logic exception_ff;
    always_ff @(posedge clk) begin
        fetch_pkt_ff <= fetch_pkt_i;
        // exception_ff <= exception_i;
        // assert (fetch_pkt_ff.valid || fetch_pkt_ff.funct_unit == NOOP) else $fatal("Invalid instruction issued to execute stage");
    end

    assert property (
        @(posedge clk) disable iff (rst || exception_i)
        (fetch_pkt_i.valid || fetch_pkt_i.funct_unit == NOOP)
    ) else $fatal("Invalid instruction issued to execute stage");

    // routing instruction
    ex_mem_scoreboard_data_t ex_mem_scoreboard_data_new, ex_mem_scoreboard_data_o;
    assign ex_mem_scoreboard_data_new = set_ex_mem_scoreboard_data(fetch_pkt_ff);

    funct_unit_scoreboard scoreboard_inst (
        .clk(clk),
        .rst(rst),
        .funct_unit_i(fetch_pkt_ff.funct_unit),
        .sb_data_pkt_i(ex_mem_scoreboard_data_new),
        // .current_funct_unit_output_o(scoreboard_curr_funct_unit_output),
        .sb_data_pkt_o(ex_mem_scoreboard_data_o),
        .exception_i(exception_i)
    );

    // alu, mem, jalr, auipc
    logic [DATA_WIDTH-1:0] result_arry [3:0];

    // alu path (1 cycle)
    logic [DATA_WIDTH-1:0] alu_result;
    logic alu_zero;
    alu_stage alu_stage_inst (
        .en_i(fetch_pkt_ff.funct_unit_one_hot[ALU]),
        .a_i(fetch_pkt_ff.src0_data),
        .b_i(fetch_pkt_ff.src1_data),
        .funct_code_i(fetch_pkt_ff.funct_code),
        .result_o(result_arry[0]),
        .zero_o(alu_zero)
    );
    
    // mem path (atleast 2 cycles: add, then memory access)            
    // mem_stage mem_stage_inst (
    //     .clk(clk),
    //     .rst(rst),
    //     .en_i(fetch_pkt_ff.funct_unit_one_hot[MEM]),
    //     .store_i(fetch_pkt_ff.store),
    //     .pc_i(fetch_pkt_ff.pc),
    //     .lsq_ptr_i(fetch_pkt_ff.lsq_ptr),
    //     .funct_code_i(fetch_pkt_ff.funct_code),
    //     .base_addr_i(fetch_pkt_ff.src0_data),
    //     .offset_i(fetch_pkt_ff.mem_offset_or_brnch_imm), // for now, just using imm_compr as offset, will change later
    //     .store_data_i(fetch_pkt_ff.src1_data), // for store instructions
    //     .data_o(result_arry[1]), // will connect this to writeback stage later
    //     .mem_addr_pkt_o(mem_addr_pkt_o),
    //     .store_buffer_commit_pkt_i(store_buffer_commit_pkt_i),
    //     .exception_i(exception_i),
    //     .lsq_instant_pkt_i(lsq_instant_pkt_i)
    // );

    mem_stage_multi_cycle mem_stage_inst (
        .clk(clk),
        .rst(rst),
        .exception_i(exception_i),
        .mem_stage_instant_pkt_i(mem_stage_instant_pkt_i),
        .lq_sq_data_and_addr_pkt_i(set_lq_sq_data_and_addr_pkt(fetch_pkt_ff, fetch_pkt_ff.funct_unit_one_hot[MEM])),
        .sq_data_snoop_pkt_i(sq_data_snoop_pkt_i),
        .sq_commit_pkt_i(sq_commit_pkt_i),
        .cache_master(cache_master),
        // .lq_load_issue_pkt_o(lq_load_issue_pkt),
        .lq_load_issue_data_pkt_o(lq_issue_data_pkt_o),
        .mem_instr_rob_update_pkt_o(mem_instr_rob_update_pkt_o),
        .load_e_counter_mismatch_o(load_e_counter_mismatch_o)
    );

    // branch path (1 cycle for now): if(rs1 == rs2) PC += imm
    logic [DATA_WIDTH-1:0] brnch_trgt;
    branch_stage branch_stage_inst (
        // .clk(clk),
        // .rst(rst),
        .en_i(fetch_pkt_ff.funct_unit_one_hot[BRANCH]),
        .funct_code_i(fetch_pkt_ff.funct_code),
        .src0_data_i(fetch_pkt_ff.src0_data),
        .src1_data_i(fetch_pkt_ff.src1_data),
        .pc_i(fetch_pkt_ff.pc),
        .imm_i(fetch_pkt_ff.mem_offset_or_brnch_imm),
        .branch_taken_o(spec_exec_answr_o.branch_taken),
        .trgt_o(brnch_trgt)
    );

    // jalr path: rd = PC+4; PC = rs1 + imm
    // also for jal: rd = PC+4; PC = PC + imm
    logic [DATA_WIDTH-1:0] jump_trgt;
    jalr_stage jalr_stage_inst (
        // .clk(clk),
        // .rst(rst),
        .en_i(fetch_pkt_ff.funct_unit_one_hot[JALR]),
        .funct_code_i(fetch_pkt_ff.funct_code),
        .pc_i(fetch_pkt_ff.pc),
        .rs1_data_i(fetch_pkt_ff.src0_data),
        .imm_i(fetch_pkt_ff.src1_data),
        .pc_o(jump_trgt), // will connect this to writeback stage later
        .pc_plus_4_o(result_arry[2])
    );

    // auipc path: rd = PC + (imm << 12)
    // logic [DATA_WIDTH-1:0] auipc_result;
    auipc_stage auipc_stage_inst (
        // .clk(clk),
        // .rst(rst),
        .en_i(fetch_pkt_ff.funct_unit_one_hot[AUIPC]),
        .pc_i(fetch_pkt_ff.pc),
        .imm_i(fetch_pkt_ff.src1_data), // for now, just using imm_compr as imm, will change later
        .result_o(result_arry[3]) // will connect this to writeback stage later
    );

    logic [EX_MEM_TYPE_SIZE-1:0] funct_unit_one_hot_o;
    logic store_o;

    always_comb begin: intermediate_signals
        funct_unit_one_hot_o = ex_mem_scoreboard_data_o.funct_unit_one_hot;
        store_o = ex_mem_scoreboard_data_o.store;
    end

    always_comb begin: setting_ex_mem_stage_pkt_o
        ex_mem_stage_pkt_o.instr_valid = ex_mem_scoreboard_data_o.instr_valid;
        ex_mem_stage_pkt_o.rob_ptr = ex_mem_scoreboard_data_o.rob_ptr;
        ex_mem_stage_pkt_o.dest_valid = ex_mem_scoreboard_data_o.dest_valid;
        if (funct_unit_one_hot_o[ALU]) begin
            ex_mem_stage_pkt_o.dest_data = result_arry[0];
        // end else if (funct_unit_one_hot_o[MEM] && !store_o) begin
        end else if (funct_unit_one_hot_o[MEM]) begin
            ex_mem_stage_pkt_o.dest_data = result_arry[1];
        end else if (funct_unit_one_hot_o[JALR]) begin
            ex_mem_stage_pkt_o.dest_data = result_arry[2];
        end else if (funct_unit_one_hot_o[AUIPC]) begin
            ex_mem_stage_pkt_o.dest_data = result_arry[3];
        end else begin
            ex_mem_stage_pkt_o.dest_data = '{default:'0};
        end
    end
        
    always_comb begin: setting_spec_exec_answr_o
        // spec_exec_answr_o.pc = fetch_pkt_ff.pc;
        spec_exec_answr_o.trgt_en = ex_mem_scoreboard_data_o.instr_valid &&
            (funct_unit_one_hot_o[JALR] || 
            funct_unit_one_hot_o[BRANCH]);
        // spec_exec_answr_o.trgt_en = funct_unit_one_hot_o[JALR] || funct_unit_one_hot_o[BRANCH];
        spec_exec_answr_o.branch_en = funct_unit_one_hot_o[BRANCH];
        if (funct_unit_one_hot_o[BRANCH]) begin
            spec_exec_answr_o.calc_pc = brnch_trgt;
        end else if (funct_unit_one_hot_o[JALR]) begin
            spec_exec_answr_o.calc_pc = jump_trgt;
        end else begin
            spec_exec_answr_o.calc_pc = '{default:'0};
        end
        spec_exec_answr_o.spec_exec_ptr = ex_mem_scoreboard_data_o.spec_exec_ptr;
    end

    // always_comb begin: setting_rt_iq_update_pkt_o
    //     rt_iq_update_pkt_o.wr_en = ex_mem_scoreboard_data_o.dest_valid;
    //     rt_iq_update_pkt_o.prf_ptr = ex_mem_scoreboard_data_o.prf_ptr;
    // end
            
endmodule

module funct_unit_scoreboard
import decode_pkg::*;
import exec_mem_pkg::*;
import issue_pkg::*;
(
    input clk,
    input rst,
    // new entry
    input EX_MEM_TYPE funct_unit_i,
    // input ex_mem_stage_pkt_t ex_mem_stage_pkt_i,
    input ex_mem_scoreboard_data_t sb_data_pkt_i,
    // outputting to iq
    // 1 extra: 1 for reg fetch stage
    // output EX_MEM_TYPE current_funct_unit_output_o,
    output ex_mem_scoreboard_data_t sb_data_pkt_o,
    // stalling or clearing
    input exception_i // same functionality as rst
);
    EX_MEM_TYPE exec_stage_slots_int [MAX_EXEC_CYCLE_DELAY-1:0];
    ex_mem_scoreboard_data_t ex_mem_scoreboard_data_slots [MAX_EXEC_CYCLE_DELAY-1:0];

    // COME BACK TO THIS FUNCTION AND SIZING, NOT PROPERLY SET YET
    logic [$clog2(MAX_EXEC_CYCLE_V2)-1:0] new_op_delay;
    
    assign new_op_delay = get_exec_stage_delays_v3(
        funct_unit_i, 
        sb_data_pkt_i.store
        );

    always_ff @(posedge clk) begin
        if (rst || exception_i) begin
            exec_stage_slots_int <= '{default: NOOP};
            ex_mem_scoreboard_data_slots <= '{default: '0};
        end else begin
            for (int i = MAX_EXEC_CYCLE_DELAY-1; i >= 0; i--) begin
                if (i == MAX_EXEC_CYCLE_DELAY-1) begin
                    exec_stage_slots_int[i] <= NOOP;
                    ex_mem_scoreboard_data_slots[i] <= '{default:'0};
                end else begin
                    exec_stage_slots_int[i] <= exec_stage_slots_int[i+1];
                    ex_mem_scoreboard_data_slots[i] <= ex_mem_scoreboard_data_slots[i+1];
                end
            end
            if (funct_unit_i != NOOP && new_op_delay > 0) begin // not for ALU which has delay of 1 (new_op_delay == 0)
                // should actually be get_exe_stage_delays.. minus 1
                exec_stage_slots_int[new_op_delay-1] <= funct_unit_i;
                ex_mem_scoreboard_data_slots[new_op_delay-1] <= sb_data_pkt_i;
            end
        end
    end

    always_comb begin
        if (exception_i) begin
            // current_funct_unit_output_o = NOOP;
            sb_data_pkt_o = '{default: '0};
        end else if (new_op_delay == 0 && funct_unit_i != NOOP) begin: Forwarding
            // current_funct_unit_output_o = funct_unit_i;
            sb_data_pkt_o = sb_data_pkt_i;
            // assert(exec_stage_slots_int[0] == NOOP) else $fatal("Scoreboard error: new instruction issued to occupied exec stage slot");
        end else begin
            // current_funct_unit_output_o = exec_stage_slots_int[0];
            sb_data_pkt_o = ex_mem_scoreboard_data_slots[0];
        end
    end

    assert property (
        @(posedge clk)
        disable iff (rst || exception_i)
        (new_op_delay == 0 && funct_unit_i != NOOP)
        |-> (exec_stage_slots_int[0] == NOOP)
    ) else $fatal("Scoreboard error: new instruction issued to occupied exec stage slot");

endmodule


module auipc_stage
import decode_pkg::*;
import general_pkg::DATA_WIDTH;
(
    input logic en_i,
    input logic [DATA_WIDTH-1:0] pc_i,
    input logic [DATA_WIDTH-1:0] imm_i,
    output logic [DATA_WIDTH-1:0] result_o
);
    logic [DATA_WIDTH-1:0] pc;
    logic [DATA_WIDTH-1:0] imm;

    always_comb begin
        if (en_i) begin
            pc = pc_i;
            imm = imm_i;
        end else begin
            pc = '{default:'0};
            imm = '{default:'0};
        end
    end

    assign result_o = pc + imm;
endmodule

module jalr_stage
import decode_pkg::*;
import issue_pkg::*;
(
    input logic en_i,
    input logic [DATA_WIDTH-1:0] pc_i,
    input logic [FUNCT_COMB_WIDTH-1:0] funct_code_i,
    input logic [DATA_WIDTH-1:0] rs1_data_i,
    input logic [DATA_WIDTH-1:0] imm_i,
    output logic [DATA_WIDTH-1:0] pc_o,
    output logic [DATA_WIDTH-1:0] pc_plus_4_o
);

    logic [DATA_WIDTH-1:0] pc;
    logic [DATA_WIDTH-1:0] rs1_data;
    logic [DATA_WIDTH-1:0] imm;
    // logic [FUNCT_COMB_WIDTH-1:0] funct_code;
    logic jump_type; // 0: jalr, 1: jal

    always_comb begin
        if (en_i) begin
            pc = pc_i;
            rs1_data = rs1_data_i;
            imm = imm_i;
            jump_type = funct_code_i[3];
        end else begin
            pc = '{default:'0};
            rs1_data = '{default:'0};
            imm = '{default:'0};
            jump_type = 1'b0;
        end
    end

    always_comb begin
        if (jump_type == 1'b1) begin: Jal
            // pc_o = rs1_data + imm;
            pc_o = pc + imm;
        end else begin: Jalr
            pc_o = rs1_data + imm;
        end
        pc_plus_4_o = pc + 4;
    end
endmodule

module branch_unit
import decode_pkg::*;
import issue_pkg::*;
(
    input logic [2:0] funct_code_i,
    input logic [DATA_WIDTH-1:0] src0_data_i,
    input logic [DATA_WIDTH-1:0] src1_data_i,
    output logic branch_taken_o
);
    localparam BEQ  = 3'b000;
    localparam BNE  = 3'b001;
    localparam BLT  = 3'b100;
    localparam BGE  = 3'b101;
    localparam BLTU = 3'b110;
    localparam BGEU = 3'b111;

    always_comb begin
        case (funct_code_i)
            BEQ:  branch_taken_o = (src0_data_i == src1_data_i);
            BNE:  branch_taken_o = (src0_data_i != src1_data_i);
            BLT:  branch_taken_o = ($signed(src0_data_i) < $signed(src1_data_i));
            BGE:  branch_taken_o = ($signed(src0_data_i) >= $signed(src1_data_i));
            BLTU: branch_taken_o = (src0_data_i < src1_data_i);
            BGEU: branch_taken_o = (src0_data_i >= src1_data_i);
            default: branch_taken_o = 0;
        endcase
    end
endmodule

// branch: doing comparison, trgt address is done in decode stage, or even in IF 2nd stage
module branch_stage
import decode_pkg::*;
import issue_pkg::*;
(
    input logic en_i,
    input logic [FUNCT_COMB_WIDTH-1:0] funct_code_i,
    input logic [DATA_WIDTH-1:0] src0_data_i,
    input logic [DATA_WIDTH-1:0] src1_data_i,
    input logic [DATA_WIDTH-1:0] pc_i,
    input logic [DATA_WIDTH-1:0] imm_i,
    output logic branch_taken_o,
    output logic [DATA_WIDTH-1:0] trgt_o
);

    logic [DATA_WIDTH-1:0] src0_data, src1_data, imm, pc;
    logic [2:0] funct_code;

    branch_unit branch_unit_inst (
        .funct_code_i(funct_code),
        .src0_data_i(src0_data),
        .src1_data_i(src1_data),
        .branch_taken_o(branch_taken_o)
    );

    assign trgt_o = pc + imm;

    always_comb begin
        if (en_i) begin
            src0_data = src0_data_i;
            src1_data = src1_data_i;
            funct_code = funct_code_i[2:0];
            imm = imm_i;
            pc = pc_i;
        end else begin
            src0_data = 0;
            src1_data = 0;
            funct_code = 0;
            imm = 0;
            pc = 0;            
        end
    end

endmodule

// NOTE: MAKE SURE, load_width_i is set to 1,2,4 
module store_buffer
import writeback_pkg::*;
import exec_mem_pkg::*;
import instr_fetch_pkg::*;
import general_pkg::*;
(
    input clk,
    input rst,
    // other
    output logic                        full_o,
    // committing
    input logic                         store_commit_en_i,
    input logic [DATA_WIDTH-1:0]        store_addr_i,
    input logic [DATA_WIDTH-1:0]        store_data_i,
    input logic [(DATA_WIDTH/8)-1:0]    store_byte_wr_en_i,
    // checking store's for load operations in lsq
    input logic [DATA_WIDTH-1:0]        load_addr_i,
    input logic [1:0]                   load_width_i,
    output logic [(DATA_WIDTH/8)-1:0]   load_byte_en_o,
    output logic [DATA_WIDTH-1:0]       load_data_o
    // storing to cache
    // ...
);
    store_buffer_entry_t store_buff [0:STORE_BUFF_SIZE-1];
    logic [$clog2(STORE_BUFF_SIZE):0] head_ptr;
    logic [$clog2(STORE_BUFF_SIZE):0] tail_ptr;
    logic [$clog2(STORE_BUFF_SIZE)-1:0] head_ptr_lower;
    logic [$clog2(STORE_BUFF_SIZE)-1:0] tail_ptr_lower;
    assign head_ptr_lower = head_ptr[$clog2(STORE_BUFF_SIZE)-1:0];
    assign tail_ptr_lower = tail_ptr[$clog2(STORE_BUFF_SIZE)-1:0];

    assign full_o = 
        tail_ptr_lower == head_ptr_lower
         && tail_ptr[$clog2(STORE_BUFF_SIZE)] != head_ptr[$clog2(STORE_BUFF_SIZE)];

    always_ff @(posedge clk) begin
        if (rst) begin
            store_buff <= '{default:'0};
            head_ptr <= '{default:'0};
            tail_ptr <= '{default:'0};
        end else begin
            if (store_commit_en_i) begin
                store_buff.valid <= 1'b1;
                store_buff.addr <= store_addr_i;
                store_buff.data <= store_data_i;
                store_buff.byte_wr_en <= store_byte_wr_en_i;
            end
        end
    end

    logic [DATA_WIDTH-1:0] pos_diff, neg_diff;
    logic [1:0] pos_byte_offset, neg_byte_offset;
    always_comb begin
    logic [(DATA_WIDTH/8)-1:0] exp1, exp3;
    logic [DATA_WIDTH-1:0] exp2, exp4;
        load_byte_en_o = '0;
        load_data_o = '0;
        for (int i = STORE_BUFF_SIZE-1; i >= 0; i--) begin
            pos_diff = load_addr_i - store_buff[i].addr;
            neg_diff = store_buff[i].addr - load_addr_i;
            pos_byte_offset = pos_diff[1:0];
            neg_byte_offset = neg_diff[1:0];
            if (store_buff[i].valid && (store_buff[i].addr >= load_addr_i
                    ? neg_diff < load_width_i
                    : pos_diff < load_width_i)) begin: WithinRange
                if (load_addr_i <= store_buff[i].addr) begin
                    load_byte_en_o = load_byte_en_o | (store_buff[i].byte_wr_en << neg_byte_offset);
                    for (int j = 0; j < (DATA_WIDTH/8); j++) begin
                        exp1 = store_buff[i].byte_wr_en << neg_byte_offset;
                        exp2 = store_buff[i].data << (8*neg_byte_offset);
                        if (exp1[j]) begin
                            load_data_o[8*j+:8] = exp2[8*j+:8];
                        end
                    end
                end else begin
                    load_byte_en_o = load_byte_en_o | (store_buff[i].byte_wr_en >> pos_byte_offset);
                    for (int j = 0; j < (DATA_WIDTH/8); j++) begin
                        exp3 = store_buff[i].byte_wr_en >> pos_byte_offset;
                        exp4 = store_buff[i].data >> (8*pos_byte_offset);
                        if (exp3[j]) begin
                            load_data_o[8*j+:8] = exp4[8*j+:8];
                        end
                    end
                end
            end
        end
    end

endmodule

module load_queue
import writeback_pkg::*;
import exec_mem_pkg::*;
import instr_fetch_pkg::*;
import general_pkg::*;
(
    input clk,
    input rst,
    input logic exception_i,
    // updating state
    // input ex_mem_stage_pkt_t ex_mem_stage_pkt_i,
    // input spec_exec_answr_pkt_t spec_exec_answr_i,
    // input mem_addr_pkt_t mem_addr_pkt_i,
    input lq_pkt_t issue_pkt_i,
    input logic [$clog2(MAX_LOAD_INSTRS)-1:0] lq_query_ptr_i, // sepereate from issue_pkt_i.lq_ptr just for warning removal
    output logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr_incom_reply_o,
    // state
    output full_o,
    // instantiation
    // input spec_exec_buffer_instance_pkt_t spec_exec_buffer_instance_pkt_i,
    // input logic mem_buff_instance_wr_en_i,
    input lq_instantiation_pkt_t lq_instant_pkt_i,
    // comitting
    // input logic commit_en_i,
    // input logic store_commit_en_i,
    // input logic mem_commit_en_i,

    // input lq_commit_pkt_t lq_commit_pkt_i, // dont actually think i need

    // output shift_reg_pkt_t spec_exec_answr_pkt_o,
    // combinational output
    // output logic load_addr_conflict_o,
    // output logic [DATA_WIDTH-1:0] pc_o,

    // load dispatching to cache
    output lq_load_dispatch_pkt_t lq_load_dispatch_pkt_o,
    // output logic lq_dispatch_ready_o,
    // output logic [$clog2(MAX_MEM_INSTRS)-1:0] lq_lowest_lsq_ready_ptr_o,
    // output logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] lq_lowest_e_counter_o,
    // input logic lq_dispatch_cmd_i,
    input lsq_dispatch_cmd_pkt_t lsq_dispatch_cmd_pkt_i,
    input logic dispatch_avail_i,
    
    // load recieving from cache
    input lq_load_resp_pkt_t lq_load_resp_pkt_i,
    output logic load_e_counter_mismatch_o,

    // output lq_load_issue_pkt_t lq_load_issue_pkt_o,
    output lq_load_issue_pkt_internal_t lq_load_issue_pkt_internal_o,

    // state updating args
    // input logic store_dispatch_en_i,
    // input logic [$clog2(MAX_MEM_INSTRS)-1:0] store_dispatch_lsq_ptr_i,

    input lq_store_snoop_pkt_t lq_store_snoop_pkt_i,

    input sq_entry_addr_safety_notify_pkt_t addr_safety_i,
    input sq_entry_data_safety_notify_pkt_t data_safety_i
);

    // mem_addr_entry_t lsq [0:MAX_MEM_INSTRS-1];
    lq_entry_t lq [0:MAX_LOAD_INSTRS-1];
    logic [$clog2(MAX_LOAD_INSTRS)-1:0] head_ptr;
    logic [$clog2(MAX_LOAD_INSTRS)-1:0] tail_ptr;
    logic [$clog2(MAX_LOAD_INSTRS)-1:0] next_head_ptr;
    // logic [$clog2(MAX_LOAD_INSTRS)-1:0] head_ptr_lower;
    // logic [$clog2(MAX_LOAD_INSTRS)-1:0] tail_ptr_lower;
    // assign head_ptr_lower = head_ptr[$clog2(MAX_MEM_INSTRS)-1:0];
    // assign tail_ptr_lower = tail_ptr[$clog2(MAX_MEM_INSTRS)-1:0];

    // assign full_o = 
    //     tail_ptr_lower == head_ptr_lower
    //      && tail_ptr[$clog2(MAX_MEM_INSTRS)] != head_ptr[$clog2(MAX_MEM_INSTRS)];
    assign full_o = lq[tail_ptr].state != LQ_INVALID;

    // logic empty;
    // assign empty = tail_ptr == head_ptr;

    logic [MAX_LOAD_INSTRS-1:0] valid_arry, next_valid_arry, next_masked_valid_arry, mask_arry, ready_arry, masked_ready_arry, wait_on_lsq_order_arry;
    logic [$clog2(MAX_LOAD_INSTRS)-1:0] select_ptr;
    logic [MAX_LOAD_INSTRS-1:0] data_in_arry, masked_data_in_arry;
    logic [MAX_LOAD_INSTRS-1:0] masked_wait_on_lsq_order_arry, inv_masked_wait_on_lsq_order_arry;
    logic [MAX_LOAD_INSTRS-1:0] inv_masked_ready_arry;
    // common signals
    always_comb begin
        mask_arry = {MAX_LOAD_INSTRS{1'b1}} << head_ptr;
        for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
            valid_arry[i] = lq[i].state != LQ_INVALID;
            ready_arry[i] = lq[i].state == LOAD_READY;
            data_in_arry[i] = lq[i].state == LOAD_RECEIVED || lq[i].state == LOAD_FORWARDED;
            wait_on_lsq_order_arry[i] = lq[i].state == LOAD_WAIT_ON_LSQ_ORDER;
        end
        masked_ready_arry = mask_arry & ready_arry;
        inv_masked_ready_arry = ~mask_arry & ready_arry;
        masked_wait_on_lsq_order_arry = mask_arry & wait_on_lsq_order_arry;
        inv_masked_wait_on_lsq_order_arry = ~mask_arry & wait_on_lsq_order_arry;
        masked_data_in_arry = mask_arry & data_in_arry;
    end


    // WAIT, Need to dispatch "load_wait_on_load" instr before others IF its ready


    // dispatching loads to cache
    logic [$clog2(MAX_LOAD_INSTRS)-1:0] dispatch_ptr; // debugging signal
    logic [$clog2(MAX_LSQ_INSTRS)-1:0] lq_lowest_lsq_avil_ptr;
    logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] lq_lowest_e_counter;
    always_comb begin

        lq_load_dispatch_pkt_o = '{default:'0};
        // lq_dispatch_ready = 1'b0;
        // lq_lowest_e_counter_o = '0;
        // lq_lowest_lsq_ready_ptr_o = '0;
        dispatch_ptr = '0;
        lq_lowest_lsq_avil_ptr = '0;
        lq_lowest_e_counter = '0;

    // if (!exception_i) begin // possibly add extra conditions here!

        // Determine the lowest LSQ pointer and exception counter for loads waiting on LSQ order
        if (|masked_wait_on_lsq_order_arry) begin
            for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
                if (masked_wait_on_lsq_order_arry[i]) begin
                    lq_lowest_lsq_avil_ptr = lq[i].lsq_ptr;
                    lq_lowest_e_counter = lq[i].e_counter;
                    dispatch_ptr = i;
                    break;
                end
            end
        end else if (|inv_masked_wait_on_lsq_order_arry) begin
            for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
                if (inv_masked_wait_on_lsq_order_arry[i]) begin
                    lq_lowest_lsq_avil_ptr = lq[i].lsq_ptr;
                    lq_lowest_e_counter = lq[i].e_counter;
                    dispatch_ptr = i;
                    break;
                end
            end
        end
        // If store is not disptaching and no load is ready on LSQ order, and a ready load is available, select it for dispatch
        if (dispatch_avail_i) begin
            if (|masked_ready_arry) begin
                for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
                    if (masked_ready_arry[i]) begin
                        dispatch_ptr = i;
                        break;
                    end
                end
            end else if (|inv_masked_ready_arry) begin
                for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
                    if (inv_masked_ready_arry[i]) begin
                        dispatch_ptr = i;
                        break;
                    end
                end
            end
        end
        // dispatch load
        if (!lsq_dispatch_cmd_pkt_i.store && (|masked_wait_on_lsq_order_arry || |inv_masked_wait_on_lsq_order_arry)) begin
            if (lsq_is_less_or_equal(lq_lowest_lsq_avil_ptr, lq_lowest_e_counter, lsq_dispatch_cmd_pkt_i.lsq_ptr, lsq_dispatch_cmd_pkt_i.e_counter)) begin
                lq_load_dispatch_pkt_o = set_lq_load_dispatch_pkt(lq[dispatch_ptr], dispatch_ptr);
            end
        end else if (dispatch_avail_i && (|masked_ready_arry || |inv_masked_ready_arry)) begin
            lq_load_dispatch_pkt_o = set_lq_load_dispatch_pkt(lq[dispatch_ptr], dispatch_ptr);
        end
    end



    // issueing load to wb stage
    logic issue_en;
    logic [$clog2(MAX_LOAD_INSTRS)-1:0] issue_ptr;
    always_comb begin
        issue_en = 0;
        issue_ptr = '0;
        lq_load_issue_pkt_internal_o = '{default:'0};
        if (!exception_i) begin // possibly add extra conditions here!
            if (|masked_data_in_arry) begin
                for (int i = MAX_LOAD_INSTRS-1; i >= 0; i--) begin
                    if (masked_data_in_arry[i]) begin
                        issue_en = 1;
                        issue_ptr = i;
                        lq_load_issue_pkt_internal_o = set_lq_load_issue_pkt_internal(lq[i], i);
                    end
                end
            end else if (|ready_arry) begin
                for (int i = MAX_LOAD_INSTRS-1; i >= 0; i--) begin
                    if (ready_arry[i]) begin
                        issue_en = 1;
                        issue_ptr = i;
                        lq_load_issue_pkt_internal_o = set_lq_load_issue_pkt_internal(lq[i], i);
                    end
                end
            end
        end
    end

    // determine next head_ptr
    always_comb begin
        // determine next valid state of array
        next_valid_arry = valid_arry;
        if (issue_en) begin // UPDATE THIS TO BE WHEN A ENTRY IS LEAVING, I.E. ITS BEING ISSUED
            next_valid_arry[issue_ptr] = 1'b0; // Entry is leaving
        end
        if (lq_instant_pkt_i.wr_en && !full_o) begin
            next_valid_arry[tail_ptr] = 1'b1;      // Entry is arriving
        end
        // compute next head position
        next_masked_valid_arry = mask_arry & next_valid_arry;
        next_head_ptr = head_ptr;
        if (|next_masked_valid_arry) begin // why do this?
            for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
                if (next_masked_valid_arry[i]) begin
                    next_head_ptr = i;
                    break;
                end
            end
        end else if (|next_valid_arry) begin
            for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
                if (next_valid_arry[i]) begin
                    next_head_ptr = i;
                    break;
                end
            end
        end
    end

    // masking for dispatching and issuing loads
    logic [MAX_LOAD_INSTRS-1:0] overflow_ready_mask_arry;
    logic [MAX_LOAD_INSTRS-1:0] issue_arry, masked_issue_arry, overflow_issue_mask_arry;
    logic found_issue_entry;
    always_comb begin
        for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
            issue_arry[i] = lq[i].state == LOAD_RECEIVED || lq[i].state == LOAD_FORWARDED;
        end

        overflow_ready_mask_arry = ~mask_arry & ready_arry;

        masked_issue_arry = mask_arry & issue_arry;
        overflow_issue_mask_arry = ~mask_arry & issue_arry;
        found_issue_entry = 0;
        for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
            if (masked_issue_arry[i] || overflow_issue_mask_arry[i]) begin
                found_issue_entry = 1;
                break;
            end
        end

    end

    // assert property (
    //     @(posedge clk) disable iff (rst || exception_i)
    //     (!(issue_pkt_i.wr_en && issue_pkt_i.is_store) || lsq[issue_pkt_i.lsq_ptr[$clog2(MAX_MEM_INSTRS)-1:0]].state == STORE_PENDING)
    // );

    // assert property (
    //     @(posedge clk) disable iff (rst || exception_i)
    //     (!(issue_pkt_i.wr_en && !issue_pkt_i.is_store) || lsq[issue_pkt_i.lsq_ptr[$clog2(MAX_MEM_INSTRS)-1:0]].state == LOAD_PENDING)
    // );

    // assert property (
    //     @(posedge clk) disable iff (rst || exception_i)
    //     (!(commit_stage_pkt_i.wr_en && commit_stage_pkt_i.store) || lsq[commit_stage_pkt_i.lsq_counter].state == STORE_DATA_IN)
    // );

    // assign lsq_ptr_incom_reply_o = lq[issue_pkt_i.lq_ptr].lsq_ptr;
    assign lsq_ptr_incom_reply_o = lq[lq_query_ptr_i].lsq_ptr;

    assign load_e_counter_mismatch_o = (lq_load_resp_pkt_i.wr_en && lq[lq_load_resp_pkt_i.lq_ptr].e_counter != lq_load_resp_pkt_i.e_counter);

    // buffer management
    always_ff @(posedge clk) begin
        if (rst || exception_i) begin
            lq <= '{default: '{state: LQ_INVALID, default:'0}};
            head_ptr <= '{default:'0};
            tail_ptr <= '{default:'0};
        end else begin
            // instantiation
            if (lq_instant_pkt_i.wr_en && !full_o) begin
                lq[tail_ptr].state <= LOAD_PENDING;
                lq[tail_ptr].lsq_ptr <= lq_instant_pkt_i.lsq_ptr;
                lq[tail_ptr].e_counter <= lq_instant_pkt_i.e_counter;
                lq[tail_ptr].lsq_ptr_2 <= lq_instant_pkt_i.lsq_ptr_2;
                tail_ptr <= tail_ptr + 1;
            end
            head_ptr <= next_head_ptr; // is this PROPER?
            // incoming issue
            if (issue_pkt_i.wr_en) begin
                if (!issue_pkt_i.load_safe) begin
                    // stall and check until its safe, then make a decision
                    lq[issue_pkt_i.lq_ptr].state <= LOAD_UNSAFE;
                end else if (issue_pkt_i.byte_wr_en == issue_pkt_i.load_data_avail) begin
                    // grab data
                    lq[issue_pkt_i.lq_ptr].state <= LOAD_FORWARDED;
                end else if (issue_pkt_i.byte_wr_en == issue_pkt_i.load_byte_en) begin
                    // stall, data will eventually come, so snoop
                    lq[issue_pkt_i.lq_ptr].state <= LOAD_WAIT_ON_SNOOP;
                end else if (!(|issue_pkt_i.load_byte_en)) begin
                    // no overlap, so state = READY (to dispatch to cache)
                    lq[issue_pkt_i.lq_ptr].state <= LOAD_READY;
                end else begin
                    // there is partial overlap, so must wait until all stores have been dispatched that have ...
                    // lsq pointer less than current load, then set to READY
                    lq[issue_pkt_i.lq_ptr].state <= LOAD_WAIT_ON_LSQ_ORDER;
                end

                lq[issue_pkt_i.lq_ptr].rob_ptr          <= issue_pkt_i.rob_ptr;
                lq[issue_pkt_i.lq_ptr].byte_wr_en       <= issue_pkt_i.byte_wr_en;
                lq[issue_pkt_i.lq_ptr].funct_code       <= issue_pkt_i.funct_code;
                lq[issue_pkt_i.lq_ptr].addr             <= issue_pkt_i.addr;
                lq[issue_pkt_i.lq_ptr].pc               <= issue_pkt_i.pc;
                lq[issue_pkt_i.lq_ptr].dest_ptr         <= issue_pkt_i.dest_ptr;
                lq[issue_pkt_i.lq_ptr].data             <= issue_pkt_i.load_data;
                // lq[issue_pkt_i.lq_ptr].lsq_ptr          <= issue_pkt_i.lsq_ptr;
                // lq[issue_pkt_i.lq_ptr].load_byte_en     <= issue_pkt_i.load_byte_en;
                lq[issue_pkt_i.lq_ptr].load_data_avail  <= issue_pkt_i.load_data_avail;
                lq[issue_pkt_i.lq_ptr].lsq_src_arry     <= issue_pkt_i.load_data_byte_lsq_arry;
            end

            // commtting
            // UPDATE THIS TO BE WHEN A ENTRY IS LEAVING, I.E. ITS BEING ISSUED
            if (issue_en) begin
                lq[issue_ptr].state <= LQ_INVALID;
            end

            // cache response
            if (lq_load_resp_pkt_i.wr_en && !load_e_counter_mismatch_o) begin
                lq[lq_load_resp_pkt_i.lq_ptr].data <= lq_load_resp_pkt_i.data;
            end

            // CHECK THESE
            // ALSO need to add forwarding
            // state transitions
            for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
                if (lq[i].state == LOAD_UNSAFE) begin
                    // update data and load_data_avail
                    if (lq_store_snoop_pkt_i.en && lq_store_snoop_pkt_i.store_data_in) begin
                        // forwarding?
                        lq[i] <= lq_set_load_data(lq[i], lq_store_snoop_pkt_i);
                    end
                    // if (data_safety_i.en && data_safety_i.lsq_ptr > lq[i].lsq_ptr && lq[i].load_data_avail == lq[i].load_byte_en) begin
                    if (data_safety_i.en && (data_safety_i.e_counter > lq[i].e_counter || data_safety_i.lsq_ptr > lq[i].lsq_ptr && data_safety_i.e_counter == lq[i].e_counter) 
                            && lq[i].load_data_avail == lq[i].byte_wr_en) begin
                        lq[i].state <= LOAD_FORWARDED;
                    end else if (data_safety_i.en && (data_safety_i.e_counter > lq[i].e_counter || data_safety_i.lsq_ptr > lq[i].lsq_ptr && data_safety_i.e_counter == lq[i].e_counter) 
                            && lq[i].load_data_avail == '0) begin
                        lq[i].state <= LOAD_READY;
                    end else if (data_safety_i.en && (data_safety_i.e_counter > lq[i].e_counter || data_safety_i.lsq_ptr > lq[i].lsq_ptr && data_safety_i.e_counter == lq[i].e_counter)) begin
                        lq[i].state <= LOAD_WAIT_ON_LSQ_ORDER;
                    end
                end

                if (lq[i].state == LOAD_WAIT_ON_SNOOP) begin
                    if (lq_store_snoop_pkt_i.en && lq_store_snoop_pkt_i.store_data_in) begin
                        // forwarding?
                        lq[i] <= lq_set_load_data(lq[i], lq_store_snoop_pkt_i);
                    end
                    if (data_safety_i.en && (data_safety_i.e_counter > lq[i].e_counter || data_safety_i.lsq_ptr > lq[i].lsq_ptr && data_safety_i.e_counter == lq[i].e_counter)) begin
                        lq[i].state <= LOAD_FORWARDED;
                    end
                end

                // if (lq[i].state == LOAD_WAIT_ON_LSQ_ORDER) begin
                //     if () begin
                //         lq[i].state <= LOAD_FORWARDED;
                //     end
                // end

            end

            // for dispatching
            if (|lq_load_dispatch_pkt_o.byte_wr_en) begin
                lq[dispatch_ptr].state <= LOAD_DISPATCHED;
            end

            // // issue load that contains data
            // for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
            //     if (masked_issue_arry[i]) begin
                    
            //     end
            // end
            // if (!|masked_issue_arry) begin
            //     for (int i = 0; i < MAX_LOAD_INSTRS; i++) begin
            //         if (overflow_issue_mask_arry[i]) begin
            //             // issue
            //         end
            //     end
            // end
        end
    end

endmodule

// NEED TO have outside a lsq pointer and be able to check stores that come only BEORE a given load

// NEED TO ENSURE LSQ POINTER IS LARGE, so that does it does not overflow

// NEED TO ACCOUNT FOR FORWARDING CASES 

module store_queue
import decode_pkg::*;
import general_pkg::*;
import issue_pkg::*;
import exec_mem_pkg::*;
import writeback_pkg::*;
(
    input clk,
    input rst,
    input exception_i,
    // other
    output logic full_o,
    // checking store addresses for load operations in lq
    input sq_query_t sq_query_i,
    output lq_query_resp_t lq_query_resp_o,
    // instantiation
    input sq_instantiation_pkt_t sq_instant_pkt_i,
    // address computation, and possibly store data
    input sq_pkt_t sq_pkt_i,
    // store data
    input sq_data_snoop_pkt_t sq_data_snoop_pkt_i,
    // commiting
    input sq_commit_pkt_t sq_commit_pkt_i,
    // storing to cache
    output sq_dispatch_pkt_t sq_dispatch_pkt_o,
    output logic sq_dispatch_ready_o,
    // output logic [$clog2(MAX_MEM_INSTRS)-1:0] sq_lowest_lsq_ready_ptr_o,
    input logic sq_dispatch_cmd_i,
    // safety signals for entries
    output sq_entry_addr_safety_notify_pkt_t addr_safety_o,
    output sq_entry_data_safety_notify_pkt_t data_safety_o,
    // rob state update
    output sq_rob_state_update_pkt_t rob_state_update_o

    // to load queue
    // output logic sq_snoop_en_o,
    // output logic [$clog2(MAX_MEM_INSTRS)-1:0] sq_snoop_lsq_ptr_o,
);

    sq_entry_t sq [0:MAX_STORE_INSTRS-1];
    logic [$clog2(MAX_STORE_INSTRS):0] head_ptr, tail_ptr;
    logic [$clog2(MAX_STORE_INSTRS)-1:0] head_ptr_lower, tail_ptr_lower;
    assign head_ptr_lower = head_ptr[$clog2(MAX_STORE_INSTRS)-1:0];
    assign tail_ptr_lower = tail_ptr[$clog2(MAX_STORE_INSTRS)-1:0];
    
    assign full_o = 
        tail_ptr_lower == head_ptr_lower
         && tail_ptr[$clog2(MAX_STORE_INSTRS)] != head_ptr[$clog2(MAX_STORE_INSTRS)];
    
    logic empty;
    assign empty = head_ptr == tail_ptr;

    // might need to change this
    always_comb begin
        if (sq[tail_ptr_lower].state == STORE_COMMIT) begin
            sq_dispatch_pkt_o = get_store_data_from_sq_entry(sq[tail_ptr_lower]);
        end else begin
            sq_dispatch_pkt_o = '{default:'0};
        end
    end

    // WHAT ABOUT SITUATIONS WHERE STORE VLAUE IS NOT IN YET?

    // NEED TO ACCOUNT FOR EMPTY, EXCEPTION, and also ADDR vs DATA cases

    // GO OVER ALL PROPER STATE TRANSSITIOSNS AND MAKE SURE YOU GOT THEM ALL

    // checking store addresses for load operations in lq
    // logic commit_tail_ptr_diff_sign;
    logic tail_ptr_diff_sign;
    logic [$clog2(MAX_STORE_INSTRS)-1:0] committed_ptr_tail;
    logic contain_commits, commit_wrap_around;
    logic [MAX_STORE_INSTRS-1:0] non_empty_arry, masked_non_empty_arry;
    logic [MAX_STORE_INSTRS-1:0] mask_arry, valid_arry, masked_valid_arry;
    logic [MAX_STORE_INSTRS-1:0] overflow_mask_arry, overflow_valid_masked_arry;

    // CAREFULL how you use this
    logic overflow_condition;
    // logic [$clog2]
    logic [DATA_WIDTH-1:0] pos_diff, neg_diff;
    logic [1:0] pos_byte_offset, neg_byte_offset;
    // intermediate signals
    logic [(DATA_WIDTH/8)-1:0]  exp1, exp2;
    logic [DATA_WIDTH-1:0]      exp3, exp4;
    always_comb begin
        // tail_ptr_diff_sign = sq_query_i.lsq_ptr > sq[tail_ptr_lower].lsq_ptr; // wrong
        tail_ptr_diff_sign = '0;
        committed_ptr_tail = '0;
        contain_commits = '0;
        commit_wrap_around = '0;
        non_empty_arry = '{default: '0};
        masked_non_empty_arry = '{default: '0};
        mask_arry = '{default: '0};
        valid_arry = '{default: '0};
        masked_valid_arry = '{default: '0};
        overflow_mask_arry = '{default: '0};
        overflow_valid_masked_arry = '{default: '0};
        overflow_condition = '0;
        pos_diff = '0;
        neg_diff = '0;
        pos_byte_offset = '0;
        neg_byte_offset = '0;
        exp1 = '0;
        exp2 = '0;
        exp3 = '0;
        exp4 = '0;

        mask_arry = {MAX_STORE_INSTRS{1'b1}} << tail_ptr_lower;
        overflow_mask_arry = {MAX_STORE_INSTRS{1'b1}} >> (MAX_STORE_INSTRS - head_ptr_lower);

        for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
            non_empty_arry[i] = sq[i].state != SQ_INVALID;
        end
        masked_non_empty_arry = mask_arry & non_empty_arry;
        contain_commits = 1'b0;
        commit_wrap_around = 1'b0;
        for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
            if (masked_non_empty_arry[i]) begin
                if (contain_commits && sq[i].state != STORE_COMMIT) begin
                    break;
                end
                if (sq[i].state == STORE_COMMIT) begin
                    committed_ptr_tail = i;
                    contain_commits = 1'b1;
                end
            end
        end
        if (contain_commits && committed_ptr_tail == MAX_STORE_INSTRS-1) begin // keep looking
            commit_wrap_around = 1'b1;
            for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
                // if (non_empty_arry[i]) begin
                if (overflow_mask_arry[i]) begin
                    if (contain_commits && sq[i].state != STORE_COMMIT) begin
                        break;
                    end
                    if (sq[i].state == STORE_COMMIT) begin
                        committed_ptr_tail = i;
                    end
                end
            end
        end

        tail_ptr_diff_sign = sq_query_i.lsq_ptr > sq[committed_ptr_tail + 1].lsq_ptr;

        for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
            valid_arry[i] = sq[i].state != SQ_INVALID && (tail_ptr_diff_sign == (sq_query_i.lsq_ptr > sq[i].lsq_ptr)) || (sq[i].state == STORE_COMMIT);
        end
        masked_valid_arry = mask_arry & valid_arry;
        overflow_valid_masked_arry = overflow_mask_arry & valid_arry;

        // overflow_condition = (head_ptr_lower < tail_ptr_lower) && valid_arry[MAX_STORE_INSTRS-1];
        overflow_condition = valid_arry[MAX_STORE_INSTRS-1];
        if (|masked_valid_arry && !empty && !exception_i) begin
            lq_query_resp_o.load_byte_en = '0;
            lq_query_resp_o.load_data = '0;
            lq_query_resp_o.load_data_avail = '0;
            for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
                if (masked_valid_arry[i]) begin
                    // check if load address is within range of store address and width
                    pos_diff = sq_query_i.load_addr - sq[i].addr;
                    neg_diff = sq[i].addr - sq_query_i.load_addr;
                    pos_byte_offset = pos_diff[1:0];
                    neg_byte_offset = neg_diff[1:0];
                    if (sq[i].state == STORE_ADDR_IN && (sq[i].addr >= sq_query_i.load_addr
                            ? neg_diff < sq_query_i.load_width
                            : pos_diff < sq_query_i.load_width)) begin: WithinRange
                        if (sq_query_i.load_addr <= sq[i].addr) begin
                            lq_query_resp_o.load_byte_en = lq_query_resp_o.load_byte_en | (sq[i].byte_wr_en << neg_byte_offset);
                            if (sq[i].state == STORE_DATA_IN) begin
                                lq_query_resp_o.load_data_avail = lq_query_resp_o.load_data_avail | (sq[i].byte_wr_en << neg_byte_offset);
                            end
                            exp1 = (sq[i].byte_wr_en << neg_byte_offset);
                            exp3 = (sq[i].data << (8*neg_byte_offset)); 
                            for (int j = 0; j < (DATA_WIDTH/8); j++) begin
                                if (exp1[j]) begin
                                    lq_query_resp_o.load_data[8*j+:8] = exp3[8*j+:8];
                                    lq_query_resp_o.load_data_byte_lsq_arry[j] = sq[i].lsq_ptr;
                                end
                            end
                        end else begin
                            lq_query_resp_o.load_byte_en = lq_query_resp_o.load_byte_en | (sq[i].byte_wr_en >> pos_byte_offset);
                            if (sq[i].state == STORE_DATA_IN) begin
                                lq_query_resp_o.load_data_avail = lq_query_resp_o.load_data_avail | (sq[i].byte_wr_en >> pos_byte_offset);
                            end
                            exp2 = (sq[i].byte_wr_en >> pos_byte_offset);
                            exp4 = (sq[i].data >> (8*pos_byte_offset));
                            for (int j = 0; j < (DATA_WIDTH/8); j++) begin
                                if (exp2[j]) begin
                                    lq_query_resp_o.load_data[8*j+:8] = exp4[8*j+:8];
                                    lq_query_resp_o.load_data_byte_lsq_arry[j] = sq[i].lsq_ptr;
                                end
                            end
                        end
                    end
                end
            end
            if (overflow_condition) begin
                for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
                    if (overflow_valid_masked_arry[i]) begin
                        // check if load address is within range of store address and width
                        pos_diff = sq_query_i.load_addr - sq[i].addr;
                        neg_diff = sq[i].addr - sq_query_i.load_addr;
                        pos_byte_offset = pos_diff[1:0];
                        neg_byte_offset = neg_diff[1:0];
                        if (sq[i].state == STORE_ADDR_IN && (sq[i].addr >= sq_query_i.load_addr
                                ? neg_diff < sq_query_i.load_width
                                : pos_diff < sq_query_i.load_width)) begin: WithinRangeOverflow
                            if (sq_query_i.load_addr <= sq[i].addr) begin
                                lq_query_resp_o.load_byte_en = lq_query_resp_o.load_byte_en | (sq[i].byte_wr_en << neg_byte_offset);
                                if (sq[i].state == STORE_DATA_IN) begin
                                    lq_query_resp_o.load_data_avail = lq_query_resp_o.load_data_avail | (sq[i].byte_wr_en << neg_byte_offset);
                                end
                                exp1 = sq[i].byte_wr_en << neg_byte_offset; 
                                exp3 = sq[i].data << (8*neg_byte_offset); 
                                for (int j = 0; j < (DATA_WIDTH/8); j++) begin
                                    if (exp1[j]) begin
                                        lq_query_resp_o.load_data[8*j+:8] = exp3[8*j+:8];
                                        lq_query_resp_o.load_data_byte_lsq_arry[j] = sq[i].lsq_ptr;
                                    end
                                end
                            end else begin
                                lq_query_resp_o.load_byte_en = lq_query_resp_o.load_byte_en | (sq[i].byte_wr_en >> pos_byte_offset);
                                if (sq[i].state == STORE_DATA_IN) begin
                                    lq_query_resp_o.load_data_avail = lq_query_resp_o.load_data_avail | (sq[i].byte_wr_en >> pos_byte_offset);
                                end
                                exp2 = sq[i].byte_wr_en >> pos_byte_offset;
                                exp4 = sq[i].data >> (8*pos_byte_offset);
                                for (int j = 0; j < (DATA_WIDTH/8); j++) begin
                                    if (exp2[j]) begin
                                        lq_query_resp_o.load_data[8*j+:8] = exp4[8*j+:8];
                                        lq_query_resp_o.load_data_byte_lsq_arry[j] = sq[i].lsq_ptr;
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end else begin
            lq_query_resp_o.load_byte_en = '0;
            lq_query_resp_o.load_data = '0;
            lq_query_resp_o.load_data_avail = '0;
        end
    end


    /*
    THIS IS WRONG
    We should only check sq entries whose lsq is older than the load in question.
    Make an array for that
    */
    logic [MAX_STORE_INSTRS-1:0] sq_older_than_load_arry;
    always_comb begin
        for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
            sq_older_than_load_arry[i] = (sq[i].lsq_ptr < sq_query_i.lsq_ptr);
        end
    end

    always_comb begin
        if (!empty && !exception_i) begin
            lq_query_resp_o.load_safe = 1'b1;
            for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
                if (sq_older_than_load_arry[i] && sq[i].state == STORE_PENDING) begin
                    lq_query_resp_o.load_safe = 1'b0;
                end
            end
        end else begin
            lq_query_resp_o.load_safe = 1'b0;
        end
    end

    logic [MAX_STORE_INSTRS-1:0] lq_store_snoop_addr_arry, lq_store_snoop_addr_arry_ff, lq_store_snoop_addr_arry_pos_change;
    logic [MAX_STORE_INSTRS-1:0] lq_store_snoop_data_arry, lq_store_snoop_data_arry_ff, lq_store_snoop_data_arry_pos_change;
    // load snooping
    always_comb begin
        lq_store_snoop_addr_arry = '0;
        lq_store_snoop_data_arry = '0;
        for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
            if (mask_arry[i]) begin
                if (i == tail_ptr_lower) begin
                    lq_store_snoop_addr_arry[i] = sq[i].state > STORE_PENDING;
                    lq_store_snoop_data_arry[i] = sq[i].state > STORE_ADDR_IN;
                end else if (i > tail_ptr_lower && i != 0) begin
                    lq_store_snoop_addr_arry[i] = lq_store_snoop_addr_arry[i-1] && (sq[i].state > STORE_PENDING);
                    lq_store_snoop_data_arry[i] = lq_store_snoop_data_arry[i-1] && (sq[i].state > STORE_ADDR_IN);
                end
            end
        end
        for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
            if (overflow_mask_arry[i]) begin
                if (i == 0) begin
                    lq_store_snoop_addr_arry[i] = lq_store_snoop_addr_arry[MAX_STORE_INSTRS-1] && (sq[i].state > STORE_PENDING);
                    lq_store_snoop_data_arry[i] = lq_store_snoop_data_arry[MAX_STORE_INSTRS-1] && (sq[i].state > STORE_ADDR_IN);
                end else begin
                    lq_store_snoop_addr_arry[i] = lq_store_snoop_addr_arry[i-1] && (sq[i].state > STORE_PENDING);
                    lq_store_snoop_data_arry[i] = lq_store_snoop_data_arry[i-1] && (sq[i].state > STORE_ADDR_IN);
                end
            end
        end
    end

    // logic found_addr_change, found_data_change;
    always_comb begin
        for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
            lq_store_snoop_addr_arry_pos_change[i] = lq_store_snoop_addr_arry[i] && !lq_store_snoop_addr_arry_ff[i];
            lq_store_snoop_data_arry_pos_change[i] = lq_store_snoop_data_arry[i] && !lq_store_snoop_data_arry_ff[i];
        end

        // addr positive change detection
        // found_addr_change = 1'b0;
        addr_safety_o.en = 1'b0;
        addr_safety_o.lsq_ptr = '0;
        for (int i = MAX_STORE_INSTRS-1; i >= 0; i--) begin
            if (lq_store_snoop_addr_arry_pos_change[i] && overflow_mask_arry[i]) begin
                addr_safety_o.en = 1'b1;
                addr_safety_o.lsq_ptr = sq[i].lsq_ptr;
                break;
            end
        end
        if (!addr_safety_o.en) begin
            for (int i = MAX_STORE_INSTRS-1; i >= 0; i--) begin
                if (lq_store_snoop_addr_arry_pos_change[i] && mask_arry[i]) begin
                    addr_safety_o.en = 1'b1;
                    addr_safety_o.lsq_ptr = sq[i].lsq_ptr;
                    break;
                end
            end
        end
        // data positive change detection
        data_safety_o = '{default: '0};
        rob_state_update_o = '{default: '0};
        for (int i = MAX_STORE_INSTRS-1; i >= 0; i--) begin
            if (lq_store_snoop_data_arry_pos_change[i] && overflow_mask_arry[i]) begin
                data_safety_o.en = 1'b1;
                data_safety_o.lsq_ptr = sq[i].lsq_ptr;
                data_safety_o.e_counter = sq[i].e_counter;
                rob_state_update_o.en = 1'b1;
                rob_state_update_o.rob_ptr = sq[i].rob_ptr;
                break;
            end
        end
        if (!data_safety_o.en) begin
            for (int i = MAX_STORE_INSTRS-1; i >= 0; i--) begin
                if (lq_store_snoop_data_arry_pos_change[i] && mask_arry[i]) begin
                    data_safety_o.en = 1'b1;
                    data_safety_o.lsq_ptr = sq[i].lsq_ptr;
                    data_safety_o.e_counter = sq[i].e_counter;
                    rob_state_update_o.en = 1'b1;
                    rob_state_update_o.rob_ptr = sq[i].rob_ptr;
                    break;
                end
            end
        end
    end

    always_ff @(posedge clk) begin
        if (rst || exception_i) begin
            lq_store_snoop_addr_arry_ff <= '0;
            lq_store_snoop_data_arry_ff <= '0;
        end else begin
            lq_store_snoop_addr_arry_ff <= lq_store_snoop_addr_arry;
            lq_store_snoop_data_arry_ff <= lq_store_snoop_data_arry;
        end
    end


    // reorder buffer management
    always_ff @(posedge clk) begin
        if (rst || exception_i) begin
            // reorder_buffer <= '{default: rob_entry_t'('0)};
            sq <= '{default: '{state: SQ_INVALID, default:'0}};
            // head_ptr <= '{default:'0};
            head_ptr <= contain_commits ? (committed_ptr_tail + 1) : '0;
            // tail_ptr <= '{default:'0};
            tail_ptr <= contain_commits ? tail_ptr : '0;
        end else begin
            // instantiation
            if (sq_instant_pkt_i.en && !full_o) begin
                sq[head_ptr_lower].state <= STORE_PENDING;
                sq[head_ptr_lower].lsq_ptr <= sq_instant_pkt_i.lsq_ptr;
                sq[head_ptr_lower].lsq_ptr_2 <= sq_instant_pkt_i.lsq_ptr_2;
                sq[head_ptr_lower].e_counter <= sq_instant_pkt_i.e_counter;
                head_ptr <= head_ptr + 1;
            end
            // updating state
            if (sq_pkt_i.wr_en) begin
                sq[sq_pkt_i.sq_ptr] <= sq_set_entry_from_pkt(sq_pkt_i);
            end
            // data incoming (what about forwarding)
            if (sq_data_snoop_pkt_i.en) begin
                for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
                    if (sq[i].state == STORE_ADDR_IN && sq[i].src_ptr == sq_data_snoop_pkt_i.src_ptr) begin
                        sq[i].state <= STORE_DATA_IN;
                        sq[i].data <= sq_data_snoop_pkt_i.data;
                    end
                end
            end
        end 
        // committing (UNSURE ABOUT TIMING OF THIS, when exception happens)
        if (sq_commit_pkt_i.en) begin
            sq[committed_ptr_tail + 1].state <= STORE_COMMIT;
        end
    end

    always_ff @(posedge clk) begin
        if (!rst) begin
            if (sq_dispatch_cmd_i && sq[tail_ptr_lower].state == STORE_COMMIT) begin
                sq[tail_ptr_lower].state <= SQ_INVALID;
                tail_ptr <= tail_ptr + 1;
            end
        end
    end

    // data snoop alerts to load queue
    // always_comb begin
    //     sq_snoop_en_o = 1'b0;
    //     sq_snoop_lsq_ptr_o = '0;
    //     for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
    //         if (sq[i].state == STORE_ADDR_IN && sq[i].src_ptr == sq_data_snoop_pkt_i.src_ptr && mask_arry[i]) begin
    //             sq_snoop_en_o = 1'b1;
    //             sq_snoop_lsq_ptr_o = sq[i].lsq_ptr;
    //         end
    //     end
    //     if (sq[MAX_STORE_INSTRS-1].state == STORE_ADDR_IN) begin
    //         for (int i = 0; i < MAX_STORE_INSTRS; i++) begin
    //             if (sq[i].state == STORE_ADDR_IN && sq[i].src_ptr == sq_data_snoop_pkt_i.src_ptr && overflow_mask_arry[i]) begin
    //                 sq_snoop_en_o = 1'b1;
    //                 sq_snoop_lsq_ptr_o = sq[i].lsq_ptr;
    //             end
    //         end
    //     end
    // end

    always_comb begin
        sq_dispatch_ready_o = sq[tail_ptr_lower].state == STORE_COMMIT;
        // sq_lowest_lsq_ready_ptr_o = sq[tail_ptr_lower].lsq_ptr;
    end

endmodule

module lsq_controller
import decode_pkg::*;
import general_pkg::*;
import issue_pkg::*;
import exec_mem_pkg::*;
import writeback_pkg::*;
(
    input logic clk,
    input logic rst,
    input lsq_instantiation_pkt_t lsq_instantiation_pkt_i,
    input lq_load_dispatch_pkt_t load_dispatch_pkt_i,
    input sq_dispatch_pkt_t sq_dispatch_pkt_i,
    output lsq_dispatch_cmd_pkt_t lsq_dispatch_cmd_pkt_o,
    output logic full_o
);

    logic [$clog2(LSQ_BUFF_SIZE)-1:0] head_ptr, tail_ptr, count;
    logic empty;
    assign full_o = count == LSQ_BUFF_SIZE-1;
    assign empty = count == 0;
    
    lsq_buff_pkt_t lsq_cmd_buff [LSQ_BUFF_SIZE];
    always_ff @(posedge clk) begin
        if (rst) begin
            lsq_cmd_buff = '{default:'0};
            tail_ptr <= '0;
            count <= '0;
        end else begin
            if (lsq_instantiation_pkt_i.en && !full_o) begin
                lsq_cmd_buff[tail_ptr].valid <= 1'b1;
                lsq_cmd_buff[tail_ptr].store <= lsq_instantiation_pkt_i.store;
                lsq_cmd_buff[tail_ptr].lsq_ptr <= lsq_instantiation_pkt_i.lsq_ptr;
                lsq_cmd_buff[tail_ptr].e_counter <= lsq_instantiation_pkt_i.e_counter;
                tail_ptr <= tail_ptr + 1'b1;
                count <= count + 1'b1;
            end
            if (|load_dispatch_pkt_i.byte_wr_en) begin
                lsq_cmd_buff[load_dispatch_pkt_i.lsq_ptr_2].valid <= 1'b0;
                count <= count - 1'b1;
            end
            if (sq_dispatch_pkt_i.en) begin
                lsq_cmd_buff[sq_dispatch_pkt_i.lsq_ptr_2].valid <= 1'b0;
                count <= count - 1'b1;  
            end
        end
    end

    // pointer should simply find next valid entry
    logic [LSQ_BUFF_SIZE-1:0] mask, inv_mask;
    logic found;
    always_comb begin
        mask = {LSQ_BUFF_SIZE{1'b1}} << (LSQ_BUFF_SIZE - 1 - tail_ptr);
        inv_mask = ~mask;
        head_ptr = tail_ptr;
        found = 1'b0;
        if (!full_o) begin
            for (int i = 0; i < LSQ_BUFF_SIZE; i++) begin
                if (lsq_cmd_buff[i].valid && inv_mask[i]) begin
                    head_ptr = i;
                    found = 1'b1;
                    break;
                end
            end
            if (!found) begin
                for (int i = 0; i < LSQ_BUFF_SIZE; i++) begin
                    if (lsq_cmd_buff[i].valid && mask[i]) begin
                        head_ptr = i;
                        found = 1'b1;
                        break;
                    end
                end
            end
        end
    end

    // output of cmd module
    always_comb begin
        lsq_dispatch_cmd_pkt_o = '0;
        if (!empty) begin
            // lsq_dispatch_cmd_pkt_o.valid = 1'b1;
            lsq_dispatch_cmd_pkt_o.store = lsq_cmd_buff[head_ptr].store;
            lsq_dispatch_cmd_pkt_o.lsq_ptr = lsq_cmd_buff[head_ptr].lsq_ptr;
            lsq_dispatch_cmd_pkt_o.e_counter = lsq_cmd_buff[head_ptr].e_counter;
        end
    end
    

endmodule

module mem_stage_multi_cycle
import decode_pkg::*;
import general_pkg::*;
import issue_pkg::*;
import exec_mem_pkg::*;
import writeback_pkg::*;
(
    input logic clk,
    input logic rst,
    input logic exception_i,
    // mem_op instantiation
    input mem_stage_instant_pkt_t mem_stage_instant_pkt_i,
    // entry state data
    // input lq_sq_pkt_t lq_sq_pkt_i,
    input lq_sq_data_and_addr_pkt_t lq_sq_data_and_addr_pkt_i,
    // store data snooping
    input sq_data_snoop_pkt_t sq_data_snoop_pkt_i,
    // store committing update
    input sq_commit_pkt_t sq_commit_pkt_i,
    // dispatching mem ops (to cache)
    // recieving mem loads (from cache)
    cache_if.master cache_master,
    // issuing mem ops
    output lq_issue_data_pkt_t lq_load_issue_data_pkt_o,
    output mem_instr_rob_update_pkt_t mem_instr_rob_update_pkt_o,
    // other
    output logic load_e_counter_mismatch_o
);

    lq_sq_pkt_t lq_sq_pkt_ff;
    always_ff @(posedge clk or posedge rst) begin
        if (rst || exception_i) begin
            lq_sq_pkt_ff <= '0;
        end else begin
            lq_sq_pkt_ff <= set_lq_sq_pkt_and_calc_addr(lq_sq_data_and_addr_pkt_i);
        end
    end

    // load queue signals
    lq_pkt_t lq_pkt;
    logic [$clog2(MAX_LOAD_INSTRS)-1:0] lq_query_ptr;
    logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr_reply;
    lq_query_resp_t lq_query_resp;
    logic lq_full;
    lq_instantiation_pkt_t lq_instant_pkt;
    lq_load_dispatch_pkt_t lq_load_dispatch_pkt;
    logic lq_dispatch_ready;
    logic [$clog2(MAX_LOAD_INSTRS)-1:0] lq_lowest_lsq_ready_ptr;
    logic lq_dispatch_cmd;
    lq_load_resp_pkt_t lq_load_resp_pkt; // need to connect
    // lq_load_issue_pkt_t lq_load_issue_pkt;
    lq_store_snoop_pkt_t lq_store_snoop_pkt;
    sq_entry_addr_safety_notify_pkt_t lq_addr_safety;
    sq_entry_data_safety_notify_pkt_t lq_data_safety;
    // lq_load_issue_pkt_t lq_load_issue_pkt;
    lq_load_issue_pkt_internal_t lq_load_issue_pkt_internal;
    always_comb begin
        lq_pkt                          = set_lq_pkt(lq_sq_pkt_ff);
        lq_pkt.load_byte_en             = lq_query_resp.load_byte_en;
        lq_pkt.load_data_avail          = lq_query_resp.load_data_avail;
        lq_pkt.load_data_byte_lsq_arry  = lq_query_resp.load_data_byte_lsq_arry;
        lq_pkt.load_data                = lq_query_resp.load_data;
        lq_pkt.load_safe                = lq_query_resp.load_safe;
        lq_instant_pkt.wr_en = mem_stage_instant_pkt_i.en && !mem_stage_instant_pkt_i.store;
        lq_instant_pkt.lsq_ptr = mem_stage_instant_pkt_i.lsq_ptr;
        lq_instant_pkt.e_counter = mem_stage_instant_pkt_i.e_counter;
        lq_instant_pkt.lsq_ptr_2 = mem_stage_instant_pkt_i.lsq_ptr_2;
        lq_query_ptr = lq_sq_pkt_ff.buffer_ptr;
    end
    load_queue load_queue_inst(
        .clk(clk),
        .rst(rst),
        .exception_i(exception_i),
        .issue_pkt_i(lq_pkt),
        .lq_query_ptr_i(lq_query_ptr),
        .lsq_ptr_incom_reply_o(lsq_ptr_reply),
        .full_o(lq_full),
        .lq_instant_pkt_i(lq_instant_pkt),
        .lq_load_dispatch_pkt_o(lq_load_dispatch_pkt),
        // .lq_dispatch_ready_o(lq_dispatch_ready),
        // .lq_lowest_lsq_ready_ptr_o(lq_lowest_lsq_ready_ptr),
        // .lq_dispatch_cmd_i(lq_dispatch_cmd),
        .lsq_dispatch_cmd_pkt_i(lsq_cntrl_dispatch_cmd_pkt),
        .dispatch_avail_i(lsq_dispatch_avail),
        .lq_load_resp_pkt_i(lq_load_resp_pkt),
        .load_e_counter_mismatch_o(load_e_counter_mismatch_o),
        // .lq_load_issue_pkt_o(lq_load_issue_pkt_o),
        .lq_load_issue_pkt_internal_o(lq_load_issue_pkt_internal),
        .lq_store_snoop_pkt_i(lq_store_snoop_pkt),
        .addr_safety_i(lq_addr_safety),
        .data_safety_i(lq_data_safety)
    );

    sq_query_t sq_query;
    sq_instantiation_pkt_t sq_instant_pkt;
    sq_pkt_t sq_pkt;
    sq_dispatch_pkt_t sq_dispatch_pkt;
    logic sq_dispatch_ready;
    logic [$clog2(MAX_MEM_INSTRS)-1:0] sq_lowest_lsq_ready_ptr;
    logic sq_dispatch_cmd;
    sq_rob_state_update_pkt_t rob_state_update;
    always_comb begin
        sq_query = set_sq_query(lq_sq_pkt_ff, lsq_ptr_reply);
        sq_pkt = set_sq_pkt(lq_sq_pkt_ff);
        sq_instant_pkt.en = mem_stage_instant_pkt_i.en && mem_stage_instant_pkt_i.store;
        sq_instant_pkt.lsq_ptr = mem_stage_instant_pkt_i.lsq_ptr;
        sq_instant_pkt.lsq_ptr_2 = mem_stage_instant_pkt_i.lsq_ptr_2;
        sq_instant_pkt.e_counter = mem_stage_instant_pkt_i.e_counter;
        sq_dispatch_cmd = lsq_cntrl_dispatch_cmd_pkt.store;
    end
    store_queue store_queue_inst(
        .clk(clk),
        .rst(rst),
        .exception_i(exception_i),
        .sq_query_i(sq_query),
        .lq_query_resp_o(lq_query_resp),
        .sq_instant_pkt_i(sq_instant_pkt),
        .sq_pkt_i(sq_pkt),
        .sq_data_snoop_pkt_i(sq_data_snoop_pkt_i),
        .sq_commit_pkt_i(sq_commit_pkt_i),
        .sq_dispatch_pkt_o(sq_dispatch_pkt),
        // .sq_dispatch_en_o(sq_dispatch_ready),
        // .sq_lowest_lsq_ready_ptr_o(sq_lowest_lsq_ready_ptr),
        .sq_dispatch_ready_o(sq_dispatch_ready),
        .sq_dispatch_cmd_i(sq_dispatch_cmd),
        .addr_safety_o(lq_addr_safety),
        .data_safety_o(lq_data_safety),
        .rob_state_update_o(rob_state_update)
    );

    always_comb begin
        mem_instr_rob_update_pkt_o = set_mem_instr_rob_update_pkt(lq_load_issue_pkt_internal, rob_state_update);
        lq_load_issue_data_pkt_o = set_lq_load_issue_data_pkt_external(lq_load_issue_pkt_internal);
    end

    lsq_instantiation_pkt_t lsq_instantiation_pkt;
    lsq_dispatch_cmd_pkt_t lsq_cntrl_dispatch_cmd_pkt;
    logic lsq_dispatch_avail;
    logic lsq_cntrl_full;
    always_comb begin
        lsq_instantiation_pkt = set_lsq_cntrl_instantiation_pkt(mem_stage_instant_pkt_i);
        lsq_dispatch_avail = !(sq_dispatch_ready && lsq_cntrl_dispatch_cmd_pkt.store);
    end
    lsq_controller lsq_controller_inst(
        .clk(clk),
        .rst(rst),
        .lsq_instantiation_pkt_i(lsq_instantiation_pkt),
        .load_dispatch_pkt_i(lq_load_dispatch_pkt),
        .sq_dispatch_pkt_i(sq_dispatch_pkt),
        .lsq_dispatch_cmd_pkt_o(lsq_cntrl_dispatch_cmd_pkt),
        .full_o(lsq_cntrl_full)
    );


    logic dispatch_en, dispatch_store, dispatch_load;
    assign dispatch_load = |(lq_load_dispatch_pkt.byte_wr_en);
    // assign dispatch_en = (sq_dispatch_ready || lq_dispatch_ready) && cache_master.req_ready;
    assign dispatch_en = (sq_dispatch_ready && lsq_cntrl_dispatch_cmd_pkt.store) || dispatch_load;
    assign dispatch_store = sq_dispatch_ready && lsq_cntrl_dispatch_cmd_pkt.store;
    always_comb begin
        cache_master.wr_en = '0;
        cache_master.addr = '0;
        cache_master.wr_data = '0;
        cache_master.req_valid = '0;
        cache_master.resp_ready = 1'b1;
        cache_master.mem_op_info = '0;
        if (dispatch_en) begin
            cache_master.req_valid = 1'b1;
            if (dispatch_store) begin
                cache_master.wr_en = 1'b1;
                cache_master.addr = sq_dispatch_pkt.addr;
                cache_master.wr_data = sq_dispatch_pkt.data;
                cache_master.mem_op_info = {{SQ_DISPATCH_PKT_PAD_WIDTH{1'b0}}, sq_dispatch_pkt.funct_code, sq_dispatch_pkt.lsq_ptr};
            end else begin
                cache_master.addr = lq_load_dispatch_pkt.addr;
                cache_master.wr_data = lq_load_dispatch_pkt.data;
                cache_master.mem_op_info = {{LQ_DISPATCH_PKT_PAD_WIDTH{1'b0}}, lq_load_dispatch_pkt.byte_wr_en, 
                                            lq_load_dispatch_pkt.e_counter, lq_load_dispatch_pkt.lq_ptr};
            end
        end

        lq_load_resp_pkt.wr_en = cache_master.resp_valid;
        lq_load_resp_pkt.e_counter = cache_master.mem_resp_info[$clog2(MAX_LOAD_INSTRS) +: $clog2(EXCEPTION_COUNTER_MAX)];
        lq_load_resp_pkt.lq_ptr = cache_master.mem_resp_info[$clog2(MAX_LOAD_INSTRS)-1:0];
        lq_load_resp_pkt.data = cache_master.rd_data;
    end
     

endmodule

// for now doing a simple memory, 2 cycles
// module mem_stage 
// import decode_pkg::*;
// import general_pkg::*;
// import issue_pkg::*;
// import exec_mem_pkg::*;
// import writeback_pkg::*;
// (
//     input clk,
//     input rst,
//     input logic en_i,
//     input logic store_i,
//     input logic [DATA_WIDTH-1:0] pc_i,
//     input logic [$clog2(MAX_MEM_INSTRS):0] lsq_ptr_i,
//     input logic [FUNCT_COMB_WIDTH-1:0] funct_code_i,
//     input logic [DATA_WIDTH-1:0] base_addr_i,
//     input logic [DATA_WIDTH-1:0] offset_i,
//     input logic [DATA_WIDTH-1:0] store_data_i,
//     output logic [DATA_WIDTH-1:0] data_o,
//     output mem_addr_pkt_t mem_addr_pkt_o,
//     input store_buffer_commit_pkt_t store_buffer_commit_pkt_i,
//     input logic exception_i,
//     input lsq_instantiation_pkt_t lsq_instant_pkt_i // SEND TO LSQ
// );

//     logic [DATA_WIDTH-1:0] base_addr, offset, store_data, addr, pc, loaded_data;
//     // for loading
//     logic [FUNCT_COMB_WIDTH-1:0] funct_code_ff;
//     logic load_ff;
//     logic [1:0] lower_addr_bits_ff;

//     assign addr = base_addr + offset;

//     always_comb begin
//         if (en_i) begin
//             base_addr = base_addr_i;
//             offset = offset_i;
//             store_data = store_data_i;
//             pc = pc_i;
//         end else begin
//             base_addr = '{default:'0};
//             offset = '{default:'0};
//             store_data = '{default:'0};
//             pc = '{default:'0};
//         end
//     end

//     always_comb begin
//         if (exception_i || !en_i) begin
//             mem_addr_pkt_o = '{default:'0};
//         end else begin
//             mem_addr_pkt_o.wr_en = en_i;
//             // mem_addr_pkt_o.vec_wr_en = store_funct3_to_en_vector(funct_code_i[2:0], addr[1:0]);
//             mem_addr_pkt_o.byte_wr_en = funct_code_i[1:0];
//             mem_addr_pkt_o.buff_ptr = lsq_ptr_i;
//             mem_addr_pkt_o.is_store = store_i;
//             mem_addr_pkt_o.addr = addr;
//             mem_addr_pkt_o.pc = pc;
//             // mem_addr_pkt_o.store_data = shift_store_data(funct_code_i[2:0], addr[1:0], store_data);
//             mem_addr_pkt_o.store_data = store_data;
//             mem_addr_pkt_o.store_width_type = funct_code_i[1:0];
//         end
//     end    

//     logic [DATA_WIDTH-1:0] rd_addr_adj;
//     logic [DATA_WIDTH-1:0] wr_addr_adj;
//     `ifdef DEBUG
//         assign rd_addr_adj = addr - DATA_ADDR_OFFSET;
//         assign wr_addr_adj = store_buffer_commit_pkt_i.addr - DATA_ADDR_OFFSET;
//     `else
//         assign rd_addr_adj = addr;
//         assign wr_addr_adj = store_buffer_commit_pkt_i.addr;
//     `endif

//     sram_sync_read_dual_port_vari_width_write #(
//     .ADDR_WIDTH(MEM_INDEX_WIDTH),
//     .DATA_WIDTH(DATA_WIDTH)
//     ) data_memory (
//         .clk(clk),
//         // .we(en_i && store_i),
//         .vec_wr_en(store_buffer_commit_pkt_i.vec_wr_en),
//         .rd_addr(rd_addr_adj[MEM_INDEX_WIDTH-1+2:2]),
//         .wr_addr(wr_addr_adj[MEM_INDEX_WIDTH-1+2:2]),
//         // .rd_addr(addr[MEM_INDEX_WIDTH-1+2:2]),
//         // .wr_addr(store_buffer_commit_pkt_i.addr[MEM_INDEX_WIDTH-1+2:2]),
//         .din(store_buffer_commit_pkt_i.data),
//         .dout(loaded_data)
//     );

//     always_ff @(posedge clk) begin
//         if (rst) begin
//             funct_code_ff <= '0;
//             load_ff <= '0;
//             lower_addr_bits_ff <= '0;
//         end else begin
//             funct_code_ff <= funct_code_i;
//             load_ff <= !store_i;
//             lower_addr_bits_ff <= addr[1:0];
//         end
//     end

//     always_comb begin
//         data_o = process_loaded_data(
//             loaded_data,
//             funct_code_ff[2:0],
//             lower_addr_bits_ff
//         );
//     end
// endmodule

module alu 
import general_pkg::*;
(
    input  [DATA_WIDTH-1:0] a_i,
    input  [DATA_WIDTH-1:0] b_i,
    input  [3:0]  alu_cntrl_i,
    output logic [DATA_WIDTH-1:0] result_o,
    output logic zero_o
);
    // RV32I opcodes
    localparam ADD  = 4'b0000;
    localparam SUB  = 4'b1000;
    localparam XOR  = 4'b0100;
    localparam OR   = 4'b0110;
    localparam AND  = 4'b0111;
    localparam SLL  = 4'b0001;
    localparam SRL  = 4'b0101;
    localparam SRA  = 4'b1101;
    localparam SLT  = 4'b0010;
    localparam SLTU = 4'b0011;
    // Does not match {funct7[5], funct3};
    localparam LUI  = 4'b1111;

    always_comb begin
        case (alu_cntrl_i)
            // RV32I
            ADD:  result_o = a_i + b_i;
            SUB:  result_o = a_i - b_i;
            AND:  result_o = a_i & b_i;
            OR:   result_o = a_i | b_i;
            XOR:  result_o = a_i ^ b_i;
            SLL:  result_o = a_i << b_i[4:0];
            SRL:  result_o = a_i >> b_i[4:0];
            SRA:  result_o = $signed(a_i) >>> b_i[4:0];
            SLT:  result_o = ($signed(a_i) < $signed(b_i)) ? 1 : 0;
            SLTU: result_o = (a_i < b_i) ? 1 : 0;
            LUI:  result_o = b_i;

            // will add rest of rv32m instructions later
            // default:  result_o = 3'b010;
            default: result_o = 'x;
        endcase
    end
    // The Zero flag is asserted if the result_o is all zeros.
    assign zero_o = (result_o == 0);

endmodule

module alu_stage 
import issue_pkg::*;
import general_pkg::*;
(
    input  en_i,
    input  [DATA_WIDTH-1:0] a_i,
    input  [DATA_WIDTH-1:0] b_i,
    input logic [FUNCT_COMB_WIDTH-1:0] funct_code_i,
    output logic [DATA_WIDTH-1:0] result_o,
    output logic zero_o
);

    logic [DATA_WIDTH-1:0] a, b;
    logic [FUNCT_COMB_WIDTH-1:0] alu_cntrl;

    alu alu_inst (
        .a_i(a),
        .b_i(b),
        .alu_cntrl_i(alu_cntrl), // going to assume, but unsure if we truncate
        .result_o(result_o),
        .zero_o(zero_o)
    );

    // always_ff @(posedge clk) begin
    //     if (rst || !en_i) begin
    //         a <= 0;
    //         b <= 0;
    //         alu_cntrl <= 0;
    //     end else begin
    //         a <= a_i;
    //         b <= b_i;
    //         alu_cntrl <= funct_code_i;
    //     end
    // end
    always_comb begin
        if (en_i) begin
            a = a_i;
            b = b_i;
            alu_cntrl = funct_code_i;
        end else begin
            a = 0;
            b = 0;
            alu_cntrl = 0;
        end
    end

endmodule


