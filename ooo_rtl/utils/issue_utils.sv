/*
    Since we dont use tehe valid bits in fetch_packet, look back and see if we 
    can eliminate some fields in prior stages

*/

package issue_pkg;

    import general_pkg::*;
    export general_pkg::*;

    // localparam DATA_WIDTH = 32;
    // localparam IQ_SIZE = 16;
    // localparam ROB_COUNT = 32;
    // localparam PRF_COUNT = 32;
    // localparam INSTR_COMPRESS_WIDTH = 17;
    // localparam MAX_EXEC_CYCLE = 4;
    // localparam IMM_COMPRESS = 20;
    // localparam FUNCT_COMB_WIDTH = 4; // representing funct3 + funct7

    import writeback_pkg::ROB_COUNT;
    import instr_fetch_pkg::MAX_SPEC_EXEC_INSTRS;
    import instr_fetch_pkg::MAX_PC_INSTRS;


    // for now, have combined JAL into ALU type
    // assumes PC += imm is computed earlier
    localparam EX_MEM_TYPE_SIZE = 6;
    typedef enum logic [$clog2(EX_MEM_TYPE_SIZE)-1:0] {NOOP, ALU, MEM, BRANCH, JALR, AUIPC} EX_MEM_TYPE;

    // note: this is different form v1 b/c v1 is made for deocde_stage
    localparam MAX_EXEC_CYCLE_V2 = 2;
    localparam MAX_EXEC_CYCLE_DELAY = MAX_EXEC_CYCLE_V2-1;


    typedef struct packed {
        logic valid;
        EX_MEM_TYPE funct_unit;
        logic [EX_MEM_TYPE_SIZE-1:0] funct_unit_one_hot;
        logic [FUNCT_COMB_WIDTH-1:0] funct_code;
        // logic [INSTR_COMPRESS_WIDTH-1:0] op;
        // logic [$clog2(MAX_EXEC_CYCLE)-1:0] exec_dur; // unsure if we need to output this
        // logic imm_valid;
        // logic [IMM_COMPRESS-1:0] imm_compr;
        logic speculative;
        logic store;
        logic store_data_in;
        // logic dest_valid; // DONT NEED
        logic [$clog2(PRF_COUNT)-1:0] dest_ptr;
        // logic src0_valid; // DONT NEED
        logic [DATA_WIDTH-1:0] src0_data;
        // logic src1_valid; // DONT NEED
        logic [DATA_WIDTH-1:0] src1_data;
        logic [DATA_WIDTH-1:0] mem_offset_or_brnch_imm;
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
        // additional fields
        logic [$clog2(MAX_SPEC_EXEC_INSTRS):0] spec_exec_ptr;
        // logic [$clog2(MAX_PC_INSTRS-1):0] pc_buff_ptr;
        logic [DATA_WIDTH-1:0] pc; // for branch target calculation, and for JALR and AUIPC

        // logic [$clog2(MAX_MEM_INSTRS):0] lsq_ptr;
        logic [$clog2(MAX_INDV_MEM_BUFF_SIZES)-1:0] buffer_ptr;
    } fetch_packet_t;


    typedef struct packed {
        logic wr_en;
        logic [$clog2(PRF_COUNT)-1:0] dest_ptr;
        logic [DATA_WIDTH-1:0] dest_data;
        // added
        logic [$clog2(ROB_COUNT)-1:0] rob_ptr;
    } wb_phys_reg_pkt_t;

    typedef struct packed {
    logic wr_en;
    // logic [$clog2(MAX_PC_INSTR_BUFF)-1:0] wr_ptr;
    logic [$clog2(MAX_PC_INSTRS)-1:0] wr_ptr;
    logic [DATA_WIDTH-1:0] pc_in;
    } pc_buff_instance_pkt_t;


// function automatic logic [$clog2(MAX_EXEC_CYCLE_V2)-1:0] get_exec_stage_delays_v2(
//     input EX_MEM_TYPE funct_unit_type
// );
//     case (funct_unit_type)
//         ALU: return 1;
//         MEM: return 2;
//         BRANCH: return 1;
//         JALR: return 1;
//         AUIPC: return 1;
//         default:
//             return 1; // Default to 1 cycle for unsupported types
//     endcase
// endfunction

function automatic logic [DATA_WIDTH-1:0] format_20b_to_datawidth(
    input logic [19:0] imm_20b,
    input logic [6:0]  opcode
);
    case (opcode)
        // U-Type: LUI, AUIPC
        // 7'b011_0111, 7'b001_0111: begin
        LUI_OP, AUIPC_OP: begin
            return DATA_WIDTH'($signed({imm_20b, 12'b0}));
        end
        // J-Type: JAL
        // 7'b110_1111: begin
        JAL_OP: begin
            return DATA_WIDTH'($signed({imm_20b, 1'b0}));
        end
        // I, S, B, Z Types
        default: begin
            return DATA_WIDTH'($signed(imm_20b));
        end
    endcase
endfunction

function automatic EX_MEM_TYPE get_ex_mem_type(
    input logic [6:0] opcode,
    input instr_valid
);
    if (instr_valid) begin
        case (opcode)
            ALU_OP: return ALU; // R-Type
            ALU_IMM_OP: return ALU; // I-Type ALU
            LOAD_OP: return MEM; // Load
            STORE_OP: return MEM; // Store
            BRANCH_OP: return BRANCH; // Branch
            // 7'b110_1111: return ALU; // JAL
            JAL_OP: return JALR; // JAL
            JALR_OP: return JALR; // JALR
            LUI_OP: return ALU; // LUI
            AUIPC_OP: return AUIPC; // AUIPC
            default: return ALU; // Default to ALU for unsupported opcodes
        endcase
    end else begin
        return NOOP; // If instruction is not valid, treat it as NOOP
    end
endfunction

function automatic logic [EX_MEM_TYPE_SIZE-1:0] get_ex_mem_type_one_hot(
    input logic [6:0] opcode,
    input instr_valid
);
    EX_MEM_TYPE instr_type = get_ex_mem_type(opcode, instr_valid);
    return 1 << instr_type; // Convert enum to one-hot encoding
endfunction

function automatic logic [FUNCT_COMB_WIDTH-1:0] get_funct_comb(
    input logic [INSTR_COMPRESS_WIDTH-1:0] op
);
    logic [6:0] opcode = op[6:0];
    EX_MEM_TYPE instr_type = get_ex_mem_type(opcode, 1'b1);
    assert(FUNCT_COMB_WIDTH == 4);
    if (instr_type == JALR) begin: Jalr
        return {op[3], 3'b000}; // 3rd bit distinguishes between JALR and JAL
    end else if (opcode == LUI_OP) begin: Lui
        return 4'b1111;
    end else begin: Other
        logic [2:0] funct3 = op[9:7];
        logic [6:0] funct7 = op[16:10];
        // if (opcode == 7'b0010011 && funct3 == 3'b000) begin: Addi
        //     return {1'b0, funct3}; // ADDI
        // end else if (opcode == 7'b0010011 && funct3 == 3'b101) begin: Sri
        //     return {funct7[5], funct3};
        // end else if (opcode == 7'b0010011) begin: AluI
        //     return {1'b0, funct3};
        // end else begin: Default
        //     return {funct7[5], funct3};
        // end

        if (opcode == ALU_IMM_OP && funct3 != 3'b101) begin: AluInotSri
            return {1'b0, funct3};
        end else begin: Default
            return {funct7[5], funct3};
        end
    end
endfunction

endpackage
