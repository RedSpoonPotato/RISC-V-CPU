
package exec_mem_pkg;

    import decode_pkg::*;
    import general_pkg::*;
    export general_pkg::*;
    import writeback_pkg::*;
    import issue_pkg::*;
    import instr_fetch_pkg::*;

    // localparam MEM_ENTRY_NUM = 1024;
    localparam MEM_ENTRY_NUM = 65536; // matches spike sim data mem space
    localparam MEM_INDEX_WIDTH = $clog2(MEM_ENTRY_NUM);

    localparam STORE_BUFF_SIZE = 10;


    //  COMEBACK AND DEFINE
    // function automatic logic [$clog2(MAX_EXEC_CYCLE_V2-1)-1:0] get_exec_stage_delays_v2 (
    //     input EX_MEM_TYPE funct_unit_i,
    // );
    //     return MAX_EXEC_CYCLE_V2-1;
    // endfunction

    // function automatic logic [$clog2(MAX_EXEC_CYCLE_DELAY)-1:0] get_exec_stage_delays_v3(
    function automatic logic [$clog2(MAX_EXEC_CYCLE_V2)-1:0] get_exec_stage_delays_v3(
        input EX_MEM_TYPE funct_unit_type,
        input logic store
    );
        case (funct_unit_type)
            ALU: return 0;
            MEM: begin
                if (store) 
                    return 0;
                else // load
                    return 1;
            end
            BRANCH: return 0;
            JALR: return 0;
            AUIPC: return 0;
            default:
                return 0; // Default to 1 cycle for unsupported types
        endcase
    endfunction

    typedef struct packed {
        // ex_mem_stage_pkt_t ex_mem_stage_pkt;
        logic instr_valid;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        logic dest_valid; 
        // USE THIS AT END OF THE STAGE
        // for rename table and issue queue update
        // logic [$clog2(PRF_COUNT)-1:0] prf_ptr;
        // logic [4:0] arf_ptr;
        // for multiplexing output of stage
        logic [EX_MEM_TYPE_SIZE-1:0] funct_unit_one_hot;
        logic store;
        logic [$clog2(MAX_SPEC_EXEC_INSTRS):0] spec_exec_ptr;
    } ex_mem_scoreboard_data_t;

    typedef struct packed {
        // logic valid;
        // logic [DATA_WIDTH-1:0] pc;
        logic trgt_en;
        logic [DATA_WIDTH-1:0] calc_pc;
        logic branch_en;
        logic branch_taken;
        logic [$clog2(MAX_SPEC_EXEC_INSTRS):0] spec_exec_ptr;
    } spec_exec_answr_pkt_t;

    typedef struct packed {
        logic wr_en;
        // logic [(DATA_WIDTH/4)-1:0] vec_wr_en;
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
        logic [2:0] funct_code;
        logic [$clog2(MAX_MEM_INSTRS):0] buff_ptr;
        logic is_store;
        logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] pc;
        // can technically optimize away "store_data" by resuing data_o in mem stage
        logic [DATA_WIDTH-1:0] store_data;
        // logic [1:0] store_width_type;
    } mem_addr_pkt_t;

    typedef struct packed {
        logic valid;
        logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] data;
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
    } store_buffer_entry_t;

    typedef struct packed {
        logic wr_en;
        // logic [(DATA_WIDTH/4)-1:0] vec_wr_en;
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
        logic [2:0] funct_code;
        // logic [$clog2(MAX_MEM_INSTRS):0] buff_ptr;
        logic [$clog2(MAX_MEM_INSTRS):0] lsq_ptr;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        logic is_store;
        logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] pc;
        // can technically optimize away "store_data" by resuing data_o in mem stage
        logic store_data_in;
        logic [DATA_WIDTH-1:0] store_data;
        // logic [1:0] store_width_type;
    } lsq_pkt_t;

    // typedef struct packed {

    // } lq_

    typedef struct packed {
        logic en;
        logic store;
        logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
        logic [$clog2(LSQ_BUFF_SIZE)-1:0] lsq_ptr_2;
    } mem_stage_instant_pkt_t;

    typedef struct packed {
        logic wr_en;
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
        logic [2:0] funct_code;
        logic [$clog2(MAX_LOAD_INSTRS)-1:0] lq_ptr;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        // logic [$clog2(PRF_COUNT)-1:0] prf_ptr;
        logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] pc;
        logic [$clog2(PRF_COUNT)-1:0] dest_ptr;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
        logic [$clog2(LSQ_BUFF_SIZE)-1:0] lsq_ptr_2;
        // logic [$clog2(MAX_MEM_INSTRS)-1:0] lsq_ptr; // should just be able to grba from lsq_ptr
        // signals coming from store_queue
        logic [(DATA_WIDTH/8)-1:0] load_byte_en;
        logic [(DATA_WIDTH/8)-1:0] load_data_avail;
        logic [(DATA_WIDTH/8)-1:0] [$clog2(MAX_LSQ_INSTRS)-1:0] load_data_byte_lsq_arry;
        logic [DATA_WIDTH-1:0] load_data;
        logic load_safe;
    } lq_pkt_t;

    // might be c
    typedef struct packed {
        logic wr_en;
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
        logic [2:0] funct_code;
        logic [$clog2(MAX_STORE_INSTRS)-1:0] sq_ptr;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] pc; // unsure if needed
        logic [$clog2(PRF_COUNT)-1:0] src_ptr;
        // can technically optimize away "store_data" by resuing data_o in mem stage
        logic store_data_in;
        logic [DATA_WIDTH-1:0] store_data;
        // logic [1:0] store_width_type; // do i need this?

        // logic [$clog2(MAX_MEM_INSTRS)-1:0] lsq_ptr;
    } sq_pkt_t;

    typedef struct packed {
        logic [DATA_WIDTH-1:0] load_addr;
        logic [1:0] load_width;
        logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
    } sq_query_t;

    typedef struct packed {
        logic [(DATA_WIDTH/8)-1:0] load_byte_en; // unsure if needed
        logic [(DATA_WIDTH/8)-1:0] load_data_avail;
        logic [(DATA_WIDTH/8)-1:0] [$clog2(MAX_LSQ_INSTRS)-1:0] load_data_byte_lsq_arry;
        logic [DATA_WIDTH-1:0] load_data;
        logic load_safe;
    } lq_query_resp_t;

    typedef struct packed {
        logic en;
        logic store;
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
        logic [2:0] funct_code;
        logic [$clog2(MAX_INDV_MEM_BUFF_SIZES)-1:0] buffer_ptr;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        // logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] imm;
        logic [DATA_WIDTH-1:0] base_addr;
        logic [DATA_WIDTH-1:0] pc; // unsure if needed
        logic [$clog2(PRF_COUNT)-1:0] prf_ptr; // src for store, dst for load
        // load specific signals
        // ...
        // store specific signals
        logic store_data_in;
        logic [DATA_WIDTH-1:0] store_data;
        // logic [1:0] store_width_type; // do i need this?
    } lq_sq_data_and_addr_pkt_t;

    typedef struct packed {
        logic en;
        logic store;
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
        logic [2:0] funct_code;
        logic [$clog2(MAX_INDV_MEM_BUFF_SIZES)-1:0] buffer_ptr;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] pc; // unsure if needed
        logic [$clog2(PRF_COUNT)-1:0] prf_ptr; // src for store, dst for load
        // load specific signals
        // ...
        // store specific signals
        logic store_data_in;
        logic [DATA_WIDTH-1:0] store_data;
        // logic [1:0] store_width_type; // do i need this?
    } lq_sq_pkt_t;


    typedef enum {
        SQ_INVALID, 
        STORE_PENDING, STORE_ADDR_IN, STORE_DATA_IN, 
        STORE_COMMIT
    } sq_state_t;

    typedef enum {
        LQ_INVALID,
        LOAD_PENDING, 
        // LOAD_ADDR_IN, 
        LOAD_UNSAFE,
        LOAD_WAIT_ON_SNOOP,
        LOAD_WAIT_ON_LSQ_ORDER,
        LOAD_FORWARDED,
        LOAD_READY, LOAD_DISPATCHED, LOAD_RECEIVED, 
        LOAD_ISSUED // still neede b/c for stores that are older than it, but lests
    } lq_state_t;


    
    // typedef struct packed {
    //     // logic valid;
    //     lsq_state_t state;
    //     logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
    //     // logic is_store;
    //     // logic [(DATA_WIDTH/4)-1:0] vec_wr_en; // might only be used for debugging at this point
    //     logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
    //     logic [2:0] funct_code;
    //     logic [DATA_WIDTH-1:0] addr;
    //     logic [DATA_WIDTH-1:0] pc; // since we are currently not doing spec laods, dont really need anymore, but will keep just in case
    //     // logic [DATA_WIDTH-1:0] store_data;
    //     logic [$clog2(PRF_COUNT)-1:0] src_ptr;
    //     logic [DATA_WIDTH-1:0] data;
    // // } mem_addr_entry_t;
    // } lsq_entry_t;

    typedef struct packed {
        // logic valid;
        sq_state_t state;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
        logic [2:0] funct_code;
        logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] pc; // since we are currently not doing spec laods, dont really need anymore, but will keep just in case
        logic [$clog2(PRF_COUNT)-1:0] src_ptr;
        logic data_in; // dont really need
        logic [DATA_WIDTH-1:0] data;
        logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(LSQ_BUFF_SIZE)-1:0] lsq_ptr_2;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
    } sq_entry_t;

    typedef struct packed {
        lq_state_t state;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en; // what entries are needed by load
        logic [2:0] funct_code;
        logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] pc; // since we are currently not doing spec laods, dont really need anymore, but will keep just in case
        logic [$clog2(PRF_COUNT)-1:0] dest_ptr;
        logic [DATA_WIDTH-1:0] data;
        logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(LSQ_BUFF_SIZE)-1:0] lsq_ptr_2;
        // added
        // logic [(DATA_WIDTH/8)-1:0] load_byte_en; // might not need this
        logic [(DATA_WIDTH/8)-1:0] load_data_avail;
        logic [(DATA_WIDTH/8)-1:0] [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_src_arry;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
    } lq_entry_t;


    typedef struct packed {
        // logic wr_en; // controlled by exterior logic
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
        // logic [2:0] funct_code;
        // logic [$clog2(MAX_MEM_INSTRS)-1:0] lsq_ptr; // might not need as might need to store this in ROB
        // logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
        logic [DATA_WIDTH-1:0] data;
        logic [DATA_WIDTH-1:0] addr;
        logic [$clog2(LSQ_BUFF_SIZE)-1:0] lsq_ptr_2;
        // logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(MAX_LOAD_INSTRS)-1:0] lq_ptr;
    } lq_load_dispatch_pkt_t;

    typedef struct packed {
        logic wr_en;
        logic [DATA_WIDTH-1:0] data;
        logic [$clog2(MAX_LOAD_INSTRS)-1:0] lq_ptr;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
    } lq_load_resp_pkt_t;

    typedef struct packed {
        logic wr_en;
        // logic [(DATA_WIDTH/8)-1:0] byte_wr_en; 
        // logic [2:0] funct_code;
        // logic [$clog2(MAX_MEM_INSTRS)-1:0] lsq_ptr; // might not need as might need to store this in ROB
        logic [$clog2(PRF_COUNT)-1:0] prf_ptr;
        // logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        logic [DATA_WIDTH-1:0] data;
    } lq_load_issue_pkt_t;

    typedef struct packed {
        logic wr_en;
        // logic [(DATA_WIDTH/8)-1:0] byte_wr_en; 
        // logic [2:0] funct_code;
        // logic [$clog2(MAX_MEM_INSTRS)-1:0] lsq_ptr; // might not need as might need to store this in ROB
        logic [$clog2(PRF_COUNT)-1:0] prf_ptr;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        logic [DATA_WIDTH-1:0] data;
    } lq_load_issue_pkt_internal_t;

    typedef struct packed {
        logic wr_en;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
    // } lq_issue_notif_pkt_t;
    } mem_instr_rob_update_pkt_t;

    typedef struct packed {
        logic wr_en;
        logic [$clog2(PRF_COUNT)-1:0] prf_ptr;
        logic [DATA_WIDTH-1:0] data;
    } lq_issue_data_pkt_t;

    typedef struct packed {
        logic en;
        // logic [$clog2(MAX_STORE_INSTRS)-1:0] ptr;
    } sq_commit_pkt_t;


    typedef struct packed {
        logic wr_en;
        // logic [$clog2(PRF_COUNT)-1:0] dest_ptr;
        logic [$clog2(MAX_MEM_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
        logic [$clog2(LSQ_BUFF_SIZE)-1:0] lsq_ptr_2;
    } lq_instantiation_pkt_t;


    // CHECK THIS PTR
    typedef struct packed {
        logic en;
        logic [$clog2(MAX_LOAD_INSTRS)-1:0] ptr;
    } lq_commit_pkt_t;

    typedef struct packed {
        logic en;
        logic [$clog2(MAX_MEM_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(LSQ_BUFF_SIZE)-1:0] lsq_ptr_2;
        // does cahce need e-counter for stores?
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
    } sq_instantiation_pkt_t; 

    typedef struct packed {
        logic en;
        logic [$clog2(MAX_MEM_INSTRS)-1:0] lsq_ptr;
        logic store;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
        // logic [$clog2(LSQ_BUFF_SIZE)-1:0] lsq_ptr_2;
    } lsq_instantiation_pkt_t;


    typedef struct packed {
        logic en; // conotrlled by logic right outside queue
        logic [2:0] funct_code;
        logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] data;
        logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
        // logic 
        logic [$clog2(LSQ_BUFF_SIZE)-1:0] lsq_ptr_2;
    } sq_dispatch_pkt_t;


    // NOTE: if sq_dispatch_pkt_t is larger, mgiht wantt to remove "en"
    localparam MEM_OP_INFO_WIDTH = ($bits(sq_dispatch_pkt_t) > $bits(lq_load_dispatch_pkt_t)) ?
        ($bits(sq_dispatch_pkt_t) - 2*DATA_WIDTH - 1 - $clog2(LSQ_BUFF_SIZE)) : 
        ($bits(lq_load_dispatch_pkt_t) - 2*DATA_WIDTH - $clog2(LSQ_BUFF_SIZE));

    localparam SQ_DISPATCH_PKT_PAD_WIDTH = MEM_OP_INFO_WIDTH - ($bits(sq_dispatch_pkt_t) - 2*DATA_WIDTH - 1 - $clog2(LSQ_BUFF_SIZE));
    localparam LQ_DISPATCH_PKT_PAD_WIDTH = MEM_OP_INFO_WIDTH - ($bits(lq_load_dispatch_pkt_t) - 2*DATA_WIDTH - $clog2(LSQ_BUFF_SIZE));
    
    localparam MEM_RESP_INFO_WIDTH = $clog2(EXCEPTION_COUNTER_MAX) + $clog2(MAX_LOAD_INSTRS);

    typedef struct packed {
        logic en;
        logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
    } sq_entry_addr_safety_notify_pkt_t;

    typedef struct packed {
        logic en;
        logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
    } sq_entry_data_safety_notify_pkt_t;

    typedef struct packed {
        logic en;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
    } sq_rob_state_update_pkt_t;

    typedef struct packed {
        logic en;
        logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
        logic [DATA_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] data;
        logic [DATA_WIDTH/8-1:0] byte_wr_en;
        logic store_data_in;
    } lq_store_snoop_pkt_t;

    typedef struct packed {
        logic en;
        logic [$clog2(PRF_COUNT)-1:0] src_ptr;
        logic [DATA_WIDTH-1:0] data;
    } sq_data_snoop_pkt_t;

    typedef struct packed {
        // logic en;
        logic store;
        logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
    } lsq_dispatch_cmd_pkt_t;

    typedef struct packed {
        logic valid;
        logic store;
        logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr;
        logic [$clog2(EXCEPTION_COUNTER_MAX)-1:0] e_counter;
    } lsq_buff_pkt_t;

    function automatic logic [(DATA_WIDTH/8)-1:0] get_byte_wr_en(
        logic [2:0] funct_code_i
    );
        logic [(DATA_WIDTH/8)-1:0] byte_wr_en;
        case (funct_code_i)
            3'b000: byte_wr_en = 4'b0001; // byte
            3'b001: byte_wr_en = 4'b0011; // half-word
            3'b010: byte_wr_en = 4'b1111; // word
            3'b100: byte_wr_en = 4'b0001; // byte
            3'b101: byte_wr_en = 4'b0011; // half-word
            default: byte_wr_en = 4'b0000;
        endcase
        return byte_wr_en;
    endfunction

    function automatic lq_sq_data_and_addr_pkt_t set_lq_sq_data_and_addr_pkt(
        input fetch_packet_t fetch_pkt_i, 
        input logic en_i
    );
        lq_sq_data_and_addr_pkt_t lq_sq_data_and_addr_pkt;
        lq_sq_data_and_addr_pkt.en = en_i;
        lq_sq_data_and_addr_pkt.store = fetch_pkt_i.store;
        lq_sq_data_and_addr_pkt.byte_wr_en = get_byte_wr_en(fetch_pkt_i.funct_code);
        lq_sq_data_and_addr_pkt.funct_code = fetch_pkt_i.funct_code;
        // lq_sq_data_and_addr_pkt.buffer_ptr = fetch_pkt_i.lsq_ptr;
        lq_sq_data_and_addr_pkt.buffer_ptr = fetch_pkt_i.buffer_ptr; // chagne name
        lq_sq_data_and_addr_pkt.rob_ptr = fetch_pkt_i.rob_ptr;
        lq_sq_data_and_addr_pkt.base_addr = fetch_pkt_i.src0_data;
        lq_sq_data_and_addr_pkt.imm = fetch_pkt_i.mem_offset_or_brnch_imm;
        lq_sq_data_and_addr_pkt.pc = fetch_pkt_i.pc;
        lq_sq_data_and_addr_pkt.prf_ptr = fetch_pkt_i.dest_ptr;
        lq_sq_data_and_addr_pkt.store_data_in = fetch_pkt_i.store_data_in;
        lq_sq_data_and_addr_pkt.store_data = fetch_pkt_i.src1_data;
        // lq_sq_data_and_addr_pkt.store_width_type = fetch_pkt_i.store_width_type;

        return lq_sq_data_and_addr_pkt;
    endfunction

    function automatic lq_sq_pkt_t set_lq_sq_pkt_and_calc_addr(
        input lq_sq_data_and_addr_pkt_t lq_sq_data_and_addr_pkt_i
    );
        lq_sq_pkt_t lq_sq_pkt;
        lq_sq_pkt.en = lq_sq_data_and_addr_pkt_i.en;
        lq_sq_pkt.store = lq_sq_data_and_addr_pkt_i.store;
        lq_sq_pkt.byte_wr_en = get_byte_wr_en(lq_sq_data_and_addr_pkt_i.funct_code);
        lq_sq_pkt.funct_code = lq_sq_data_and_addr_pkt_i.funct_code;
        lq_sq_pkt.buffer_ptr = lq_sq_data_and_addr_pkt_i.buffer_ptr;
        lq_sq_pkt.rob_ptr = lq_sq_data_and_addr_pkt_i.rob_ptr;
        lq_sq_pkt.addr = lq_sq_data_and_addr_pkt_i.imm + lq_sq_data_and_addr_pkt_i.base_addr;
        lq_sq_pkt.pc = lq_sq_data_and_addr_pkt_i.pc;
        lq_sq_pkt.prf_ptr = lq_sq_data_and_addr_pkt_i.prf_ptr;
        lq_sq_pkt.store_data_in = lq_sq_data_and_addr_pkt_i.store_data_in;
        lq_sq_pkt.store_data = lq_sq_data_and_addr_pkt_i.store_data;
        // lq_sq_pkt.store_width_type = lq_sq_data_and_addr_pkt_i.store_width_type;
        return lq_sq_pkt;
    endfunction


    function automatic lq_pkt_t set_lq_pkt(input lq_sq_pkt_t lq_sq_pkt_i);
        lq_pkt_t lq_pkt;
        lq_pkt.wr_en = lq_sq_pkt_i.en && !lq_sq_pkt_i.store;
        lq_pkt.byte_wr_en = lq_sq_pkt_i.byte_wr_en;
        lq_pkt.funct_code = lq_sq_pkt_i.funct_code;
        lq_pkt.lq_ptr = lq_sq_pkt_i.buffer_ptr;
        lq_pkt.rob_ptr = lq_sq_pkt_i.rob_ptr;
        lq_pkt.addr = lq_sq_pkt_i.addr;
        lq_pkt.pc = lq_sq_pkt_i.pc;
        lq_pkt.dest_ptr = lq_sq_pkt_i.prf_ptr;
        return lq_pkt;
    endfunction

    function automatic sq_pkt_t set_sq_pkt(input lq_sq_pkt_t lq_sq_pkt_i);
        sq_pkt_t sq_pkt;
        sq_pkt.wr_en = lq_sq_pkt_i.en && lq_sq_pkt_i.store;
        sq_pkt.byte_wr_en = lq_sq_pkt_i.byte_wr_en;
        sq_pkt.funct_code = lq_sq_pkt_i.funct_code;
        sq_pkt.sq_ptr = lq_sq_pkt_i.buffer_ptr;
        sq_pkt.rob_ptr = lq_sq_pkt_i.rob_ptr;
        sq_pkt.addr = lq_sq_pkt_i.addr;
        sq_pkt.pc = lq_sq_pkt_i.pc;
        sq_pkt.src_ptr = lq_sq_pkt_i.prf_ptr;
        sq_pkt.store_data_in = lq_sq_pkt_i.store_data_in;
        sq_pkt.store_data = lq_sq_pkt_i.store_data;
        // sq_pkt.store_width_type = lq_sq_pkt_i.store_width_type;
        return sq_pkt;
    endfunction

    function automatic sq_query_t set_sq_query(input lq_sq_pkt_t lq_sq_pkt_i, 
            input logic [$clog2(MAX_LSQ_INSTRS)-1:0] lsq_ptr_i);
        sq_query_t sq_query;
        sq_query.load_addr = lq_sq_pkt_i.addr;
        sq_query.load_width = lq_sq_pkt_i.funct_code[1:0];
        sq_query.lsq_ptr = lsq_ptr_i;
        return sq_query;
    endfunction

    function automatic lsq_instantiation_pkt_t set_lsq_cntrl_instantiation_pkt(input mem_stage_instant_pkt_t mem_stage_instant_pkt_i);
        lsq_instantiation_pkt_t lsq_instantiation_pkt;
        lsq_instantiation_pkt.en = mem_stage_instant_pkt_i.en;
        lsq_instantiation_pkt.lsq_ptr = mem_stage_instant_pkt_i.lsq_ptr;
        lsq_instantiation_pkt.store = mem_stage_instant_pkt_i.store;
        lsq_instantiation_pkt.e_counter = mem_stage_instant_pkt_i.e_counter;
        return lsq_instantiation_pkt;
    endfunction

    // function automatic mem_instr_rob_update_pkt_t set_lq_issue_notif_pkt (
    function automatic mem_instr_rob_update_pkt_t set_mem_instr_rob_update_pkt (
        input lq_load_issue_pkt_internal_t lq_issue_pkt_i,
        input sq_rob_state_update_pkt_t rob_state_update_i
    );
        mem_instr_rob_update_pkt_t mem_instr_rob_update_pkt_o;
        if (lq_issue_pkt_i.wr_en) begin
            mem_instr_rob_update_pkt_o.wr_en = 1'b1;
            mem_instr_rob_update_pkt_o.rob_ptr = lq_issue_pkt_i.rob_ptr;
        end else if (rob_state_update_i.en) begin
            mem_instr_rob_update_pkt_o.wr_en = 1'b1;
            mem_instr_rob_update_pkt_o.rob_ptr = rob_state_update_i.rob_ptr;
        end else begin
            mem_instr_rob_update_pkt_o = '0;
        end
        return mem_instr_rob_update_pkt_o;
    endfunction

    function automatic lq_issue_data_pkt_t set_lq_load_issue_data_pkt_external (
        input lq_load_issue_pkt_internal_t lq_issue_pkt_internal_i
    );
        lq_issue_data_pkt_t lq_load_issue_pkt_external_o;
        lq_load_issue_pkt_external_o.wr_en = lq_issue_pkt_internal_i.wr_en;
        lq_load_issue_pkt_external_o.prf_ptr = lq_issue_pkt_internal_i.prf_ptr;
        lq_load_issue_pkt_external_o.data = lq_issue_pkt_internal_i.data;
        return lq_load_issue_pkt_external_o;
    endfunction

    function automatic lq_issue_data_pkt_t set_lq_issue_data_pkt (
        input lq_load_issue_pkt_t lq_issue_pkt_i
    );
        lq_issue_data_pkt_t lq_issue_data_pkt_o;
        lq_issue_data_pkt_o.wr_en = lq_issue_pkt_i.wr_en;
        lq_issue_data_pkt_o.prf_ptr = lq_issue_pkt_i.prf_ptr;
        lq_issue_data_pkt_o.data = lq_issue_pkt_i.data;
        return lq_issue_data_pkt_o;
    endfunction

    function automatic sq_data_snoop_pkt_t set_sq_data_snoop_pkt (
        input wb_phys_reg_pkt_t wb_phys_reg_pkt_i
    );
        sq_data_snoop_pkt_t sq_data_snoop_pkt_o;
        sq_data_snoop_pkt_o.en = wb_phys_reg_pkt_i.wr_en;
        sq_data_snoop_pkt_o.src_ptr = wb_phys_reg_pkt_i.dest_ptr;
        sq_data_snoop_pkt_o.data = wb_phys_reg_pkt_i.dest_data;
        return sq_data_snoop_pkt_o;
    endfunction

    function automatic logic lsq_is_less_or_equal(
        input [$clog2(MAX_LSQ_INSTRS)-1:0] a_lsq,
        input [$clog2(EXCEPTION_COUNTER_MAX)-1:0] a_e,
        input [$clog2(MAX_LSQ_INSTRS)-1:0] b_lsq,
        input [$clog2(EXCEPTION_COUNTER_MAX)-1:0] b_e
    );
        if (a_e < b_e) begin
            return 1'b0;
        end else if (a_e > b_e) begin
            return 1'b1;
        end else begin
            return a_lsq <= b_lsq;
        end
    endfunction

    function automatic logic [DATA_WIDTH-1:0] funct_code_to_width (
        input [2:0] funct_code
    );
        case (funct_code)
            3'b000: funct_code_to_width = 1;
            3'b001: funct_code_to_width = 1;
            3'b010: funct_code_to_width = 4;
            3'b100: funct_code_to_width = 1;
            3'b101: funct_code_to_width = 2;
            default: funct_code_to_width = 0;
        endcase
    endfunction

    function automatic lq_entry_t lq_set_load_data (
        input lq_entry_t lq_entry_i,
        input lq_store_snoop_pkt_t snoop_pkt_i
    );
        lq_entry_t lq_entry_o;
        logic [DATA_WIDTH-1:0] pos_diff;
        logic [DATA_WIDTH-1:0] neg_diff;
        logic [DATA_WIDTH-1:0] load_width;
        logic [1:0] pos_byte_offset;
        logic [1:0] neg_byte_offset;
        logic [(DATA_WIDTH/8)-1:0] exp1, exp3;
        logic [DATA_WIDTH-1:0] exp2, exp4;

        lq_entry_o = lq_entry_i;
        // align and set data
        // check if load address is within range of store address and width
        load_width = funct_code_to_width(lq_entry_i.funct_code);
        pos_diff = lq_entry_i.addr - snoop_pkt_i.addr;
        neg_diff = snoop_pkt_i.addr - lq_entry_i.addr;
        pos_byte_offset = pos_diff[1:0];
        neg_byte_offset = neg_diff[1:0];
        exp1 = (snoop_pkt_i.byte_wr_en << neg_byte_offset);
        exp2 = snoop_pkt_i.data << (8*neg_byte_offset);
        exp3 = snoop_pkt_i.byte_wr_en >> pos_byte_offset;
        exp4 = snoop_pkt_i.data >> (8*pos_byte_offset);
        if ((snoop_pkt_i.addr >= lq_entry_i.addr)
                ? neg_diff < load_width
                : pos_diff < load_width) begin
            // if (snoop_pkt_i.addr <= lq_entry_i.addr) begin
            // if (lq_entry_i.addr <= snoop_pkt_i.addr) begin
            if (snoop_pkt_i.addr >= lq_entry_i.addr) begin
                // lq_entry_o.load_byte_en = lq_entry_o.load_byte_en | (lq_entry_i.byte_wr_en << neg_byte_offset);
                // lq_entry_o.load_data_avail = lq_entry_o.load_data_avail | (lq_entry_i.byte_wr_en << neg_byte_offset);
                for (int j = 0; j < (DATA_WIDTH/8); j++) begin
                    if (exp1[j] && lq_entry_i.byte_wr_en[j] 
                        && (lq_entry_i.e_counter > snoop_pkt_i.e_counter || lq_entry_i.lsq_ptr > snoop_pkt_i.lsq_ptr && lq_entry_i.e_counter == snoop_pkt_i.e_counter)
                        && (lq_entry_i.lsq_src_arry[j] < snoop_pkt_i.lsq_ptr || lq_entry_i.load_data_avail[j] == 0)
                    ) begin
                        lq_entry_o.data[8*j+:8] = exp2[8*j+:8];
                        // lq_entry_o.load_byte_en[j] = 1'b1;
                        lq_entry_o.load_data_avail[j] = 1'b1;
                        // lq_entry_o.lsq_src_arry[j] = lq_entry_i.lsq_ptr;
                        lq_entry_o.lsq_src_arry[j] = snoop_pkt_i.lsq_ptr;
                    end
                end
            end else begin
                // lq_entry_o.load_byte_en = lq_entry_o.load_byte_en | (snoop_pkt_i.byte_wr_en >> pos_byte_offset);
                // lq_entry_o.load_data_avail = lq_entry_o.load_data_avail | (snoop_pkt_i.byte_wr_en >> pos_byte_offset);
                for (int j = 0; j < (DATA_WIDTH/8); j++) begin
                    if (exp3[j] && lq_entry_i.byte_wr_en[j] 
                        && (lq_entry_i.e_counter > snoop_pkt_i.e_counter || lq_entry_i.lsq_ptr > snoop_pkt_i.lsq_ptr && lq_entry_i.e_counter == snoop_pkt_i.e_counter)
                        && (lq_entry_i.lsq_src_arry[j] < snoop_pkt_i.lsq_ptr || lq_entry_i.load_data_avail[j] == 0)
                    ) begin
                        lq_entry_o.data[8*j+:8] = exp4[8*j+:8];
                        // lq_entry_o.load_byte_en[j] = 1'b1;
                        lq_entry_o.load_data_avail[j] = 1'b1;
                        lq_entry_o.lsq_src_arry[j] = snoop_pkt_i.lsq_ptr;
                    end
                end
            end
        end
        return lq_entry_o;
    endfunction

    function automatic sq_dispatch_pkt_t get_store_data_from_sq_entry (
        input sq_entry_t sq_entry_i
    );
        sq_dispatch_pkt_t sq_dispatch_pkt;
        sq_dispatch_pkt.en = 1'b1;
        sq_dispatch_pkt.funct_code = sq_entry_i.funct_code;
        sq_dispatch_pkt.addr = sq_entry_i.addr;
        sq_dispatch_pkt.data = sq_entry_i.data;
        sq_dispatch_pkt.lsq_ptr = sq_entry_i.lsq_ptr;
        sq_dispatch_pkt.lsq_ptr_2 = sq_entry_i.lsq_ptr_2;
        return sq_dispatch_pkt;
    endfunction

    // CHECK THIS CASE
    function automatic logic [DATA_WIDTH-1:0] sign_extend_load_data (
        input lq_pkt_t lq_entry_i
    );
        logic [DATA_WIDTH-1:0] load_data;
        case (lq_entry_i.funct_code)
            3'b000: load_data = {{(DATA_WIDTH-8){lq_entry_i.load_data[7]}}, lq_entry_i.load_data[7:0]};
            3'b001: load_data = {{(DATA_WIDTH-16){lq_entry_i.load_data[15]}}, lq_entry_i.load_data[15:8]};
            3'b010: load_data = lq_entry_i.load_data;
            3'b100: load_data = {{(DATA_WIDTH-8){1'b0}}, lq_entry_i.load_data[7:0]};
            3'b101: load_data = {{(DATA_WIDTH-16){1'b0}}, lq_entry_i.load_data[15:0]};
            4'b0110: load_data = lq_entry_i.load_data;
            default:
                load_data = '0; // Default to zero for unsupported cases
        endcase
        return load_data;
    endfunction

    // NEED TO DEFINE FOR CACHE
    function automatic lq_load_dispatch_pkt_t set_lq_load_dispatch_pkt (
        input lq_entry_t lq_entry_i,
        input logic [$clog2(MAX_LOAD_INSTRS)-1:0] lq_ptr_i
    );
        lq_load_dispatch_pkt_t lq_load_dispatch_pkt;
        lq_load_dispatch_pkt.e_counter = lq_entry_i.e_counter;
        lq_load_dispatch_pkt.data = lq_entry_i.data;
        lq_load_dispatch_pkt.addr = lq_entry_i.addr;
        lq_load_dispatch_pkt.lsq_ptr_2 = lq_entry_i.lsq_ptr_2;
        lq_load_dispatch_pkt.lq_ptr = lq_ptr_i;
        return lq_load_dispatch_pkt;
    endfunction

    function automatic lq_load_issue_pkt_internal_t set_lq_load_issue_pkt_internal (
        input lq_entry_t lq_entry_i,
        input logic [$clog2(MAX_LOAD_INSTRS)-1:0] lq_ptr_i
    );
        lq_load_issue_pkt_internal_t lq_load_issue_pkt;
        lq_load_issue_pkt.wr_en = 1'b1;
        // lq_load_issue_pkt.byte_wr_en = lq_entry_i.byte_wr_en;
        // lq_load_issue_pkt.funct_code = lq_entry_i.funct_code;
        // lq_load_issue_pkt.lq_ptr = lq_ptr_i;
        lq_load_issue_pkt.prf_ptr = lq_entry_i.dest_ptr;
        lq_load_issue_pkt.rob_ptr = lq_entry_i.rob_ptr;
        lq_load_issue_pkt.data = sign_extend_load_data(lq_entry_i);

        return lq_load_issue_pkt;
    endfunction


    function automatic sq_set_entry_from_pkt (
        input sq_pkt_t sq_pkt_i
    );
        sq_entry_t sq_entry;
        sq_entry.state = sq_pkt_i.store_data_in ? STORE_DATA_IN : STORE_ADDR_IN;
        sq_entry.rob_ptr = sq_pkt_i.rob_ptr;
        sq_entry.byte_wr_en = sq_pkt_i.byte_wr_en;
        sq_entry.funct_code = sq_pkt_i.funct_code;
        sq_entry.addr = sq_pkt_i.addr;
        sq_entry.pc = sq_pkt_i.pc;
        sq_entry.src_ptr = sq_pkt_i.src_ptr;
        sq_entry.data = sq_pkt_i.store_data;
        // can technically optimize away "store_data" by resuing data_o in mem stage
        // sq_entry.store_data_in = sq_pkt_i.store_data_in;
        // sq_entry.store_data = sq_pkt_i.store_data;
        // sq_entry.lsq_ptr = sq_pkt_i.lsq_ptr;

        return sq_entry;
    endfunction
 


    function automatic ex_mem_scoreboard_data_t set_ex_mem_scoreboard_data (
        input fetch_packet_t fetch_pkt_i
    );
        ex_mem_scoreboard_data_t ex_mem_scoreboard_data;
        ex_mem_scoreboard_data.instr_valid = fetch_pkt_i.valid;
        ex_mem_scoreboard_data.rob_ptr = fetch_pkt_i.rob_ptr;
        ex_mem_scoreboard_data.dest_valid = fetch_pkt_i.valid && (
            fetch_pkt_i.funct_unit_one_hot[ALU] || 
            (fetch_pkt_i.funct_unit_one_hot[MEM] && !fetch_pkt_i.store) || // load
            fetch_pkt_i.funct_unit_one_hot[JALR] || 
            fetch_pkt_i.funct_unit_one_hot[AUIPC]);
        // ex_mem_scoreboard_data.prf_ptr = fetch_pkt_i.dest_ptr;
        ex_mem_scoreboard_data.funct_unit_one_hot = fetch_pkt_i.funct_unit_one_hot;
        ex_mem_scoreboard_data.store = fetch_pkt_i.store;
        ex_mem_scoreboard_data.spec_exec_ptr = fetch_pkt_i.spec_exec_ptr;

        return ex_mem_scoreboard_data;
    endfunction

    function automatic logic [(DATA_WIDTH/8)-1:0] store_funct3_to_en_vector (
        input logic [2:0] funct3,
        input logic [1:0] lower_addr_bits
    );
        case (funct3)
            3'b000: return (4'b0001) << lower_addr_bits;
            // 3'b001: return (4'b0011) << lower_addr_bits[1];
            3'b001: return (4'b0011) << (lower_addr_bits[1] * 2); // shift by 2 bits for halfword
            3'b010: return 4'b1111;
            default:
                return 4'b0000;
        endcase
    endfunction

    function automatic logic [DATA_WIDTH-1:0] shift_store_data (
        input logic [2:0] funct3,
        input logic [1:0] lower_addr_bits,
        input logic [DATA_WIDTH-1:0] store_data
    );
        case (funct3)
            3'b000: return store_data << (lower_addr_bits * 8);
            3'b001: return store_data << (lower_addr_bits[1] * 16);
            3'b010: return store_data;
            default:
                return DATA_WIDTH'(0);
        endcase
    endfunction

    function automatic logic [DATA_WIDTH-1:0] reverse_shift_store_data (
        // input logic [2:0] funct3,
        // input logic [1:0] lower_addr_bits,
        input logic [3:0] store_en_vector,
        input logic [DATA_WIDTH-1:0] store_data
    );
        int length = 0;
        int most_sig_one = -1;
        for (int i = 0; i < 4; i++) begin
            if (store_en_vector[i]) begin
                length = length + 1;
                most_sig_one = i;
            end
        end

        if (most_sig_one == -1) begin
            return DATA_WIDTH'(0);
        end

        case (length)
            1: return store_data >> (most_sig_one * 8);
            2: begin 
                if (most_sig_one == 1) begin
                    return store_data;
                end else if (most_sig_one == 3) begin
                    return store_data >> 16;
                end else begin
                    return DATA_WIDTH'(0); // Invalid case, should not happen
                end
            end
            4: return store_data;
            default:
                return DATA_WIDTH'(0);
        endcase
    endfunction

    function automatic logic reverse_shift_store_data_comparison (
        // input logic [2:0] funct3,
        // input logic [1:0] lower_addr_bits,
        input logic [3:0] store_en_vector,
        input logic [DATA_WIDTH-1:0] store_data,
        input logic [DATA_WIDTH-1:0] expected_data
    );
        int length = 0;
        int most_sig_one = -1;
        for (int i = 0; i < 4; i++) begin
            if (store_en_vector[i]) begin
                length = length + 1;
                most_sig_one = i;
            end
        end

        if (most_sig_one == -1) begin
            return 1'b0;
        end

        case (length)
            1: begin 
                return store_data[8*most_sig_one +: 8] == expected_data[7:0];
            end
            2: begin 
                if (most_sig_one == 1) begin
                    return store_data[15:0] == expected_data[15:0];
                end else if (most_sig_one == 3) begin
                    return store_data[31:16] == expected_data[15:0];
                end else begin
                    return 1'b0; // Invalid case, should not happen
                end
            end
            4: return store_data == expected_data;
            default:
                return 1'b0;
        endcase
    endfunction

    function automatic logic [DATA_WIDTH-1:0] process_loaded_data (
        input logic [DATA_WIDTH-1:0] load_data,
        input logic [2:0] funct3,
        input logic [1:0] lower_addr_bits
    );
        logic [DATA_WIDTH-1:0] shifted_data;
        logic [DATA_WIDTH-1:0] result_data;
        shifted_data = load_data >> {lower_addr_bits, 3'b000}; 
        case (funct3)
            3'b000:
                result_data = {{(DATA_WIDTH-8){shifted_data[7]}}, shifted_data[7:0]};
            3'b001:
                result_data = {{(DATA_WIDTH-16){shifted_data[15]}}, shifted_data[15:0]};
            3'b010:
                result_data = shifted_data;
            3'b100:
                result_data = {{(DATA_WIDTH-8){1'b0}}, shifted_data[7:0]};
            3'b101:
                result_data = {{(DATA_WIDTH-16){1'b0}}, shifted_data[15:0]};
            default:
                result_data = '0;
        endcase
        return result_data;
    endfunction

endpackage