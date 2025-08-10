`define DYNHAMO_ROM_WIDTH 41
`define DYNHAMO_ROM_DEPTH 128


module dynhamo_stage import ariane_pkg::*; (
    input   logic               clk_i,
    input   logic               rst_ni,

    /* ID Stage */
    // From
    input   scoreboard_entry_t  id_entry_i,
    input   logic               id_entry_valid_i,
    input   logic               id_entry_is_ctrl_flow_i,
    input   logic               ctrl_flush_i,
    // To
    output  logic               dynhamo_ready_o,

    /* Issue Stage */
    // From
    input   logic               issue_entry_ack_i,
    // To
    output  scoreboard_entry_t  dynhamo_entry_o,
    output  logic               dynhamo_entry_valid_o,
    output  logic               dynhamo_is_ctrl_flow_o
);

    //
    // BLG MODIFICATIONS
    //
    localparam int rom_width     = `DYNHAMO_ROM_WIDTH;
    localparam int rom_depth     = `DYNHAMO_ROM_DEPTH;
    localparam int rom_depth_log = $clog2(rom_depth);


    // MACRO INSTRUCTION INFORMATION
    typedef struct packed {
        logic [riscv::VLEN-1:0]   pc;
        logic [7:0]               op;
        logic [REG_ADDR_SIZE-1:0] rs1;
        logic [REG_ADDR_SIZE-1:0] rs2;
        logic [REG_ADDR_SIZE-1:0] rd;
    } macro_instr_t;
    macro_instr_t macro_instr;

    // FIFO
    typedef struct packed {
        scoreboard_entry_t  instr;
        logic               is_ctrl_flow;
    } fifo_dynhamo_t;
    fifo_dynhamo_t fifo_din, fifo_dout;
    logic fifo_full, fifo_empty, fifo_push, fifo_pop, udecoding, mem_req, mem_rdy;

    //MonitoRISC V2
    // FSM
    localparam [1:0]
        idleState      =  2'b00,
        setUdecState   =  2'b01,
        udecStatev1    =  2'b10,
        udecStatev2    =  2'b11;

     reg   [1:0] currState; // bbbb
     logic [1:0] nextState;

    assign dynhamo_ready_o         = ~(fifo_full | udecoding);
    assign dynhamo_entry_valid_o   = ((~fifo_empty) && ((~udecoding) || (udecoding && mem_rdy)));
    assign dynhamo_entry_o         = fifo_dout.instr;
    assign dynhamo_is_ctrl_flow_o  = fifo_dout.is_ctrl_flow;
    assign fifo_pop             = issue_entry_ack_i;

    // ROM
    reg     [5:0]   rs2_mem, rs1_mem, rd_mem;
    reg     [5:0]   rs2_decoded, rs1_decoded, rd_decoded;
     logic   [rom_depth_log-1:0]  addr, addr_udec_d, addr_udec_q;
    logic   [rom_depth_log-1:0]  addr_reg;
    logic   [rom_width-1:0]  data;

    assign rs2_mem = data[16:11];
    assign rs1_mem = data[22:17];
    assign rd_mem  = data[28:23];

    // ROM
    dynhamo_rom #(
        .WIDTH        ( rom_width                       ),
        .DEPTH        ( rom_depth                       )
    ) dynhamo_rom_i (
        .clk_i        ( clk_i                           ),
        .addr_i       ( addr                            ),
        .req_i        ( mem_req                         ),
        .data_o       ( data                            )
    );

    // FIFO
    fifo_v3 #(
        .FALL_THROUGH ( 1                               ),
        .DEPTH        ( 1                               ),
        .dtype        ( fifo_dynhamo_t                     )
    ) dynhamo_fifo_i (
        .clk_i        ( clk_i                           ),
        .rst_ni       ( rst_ni                          ),
        .flush_i      ( ctrl_flush_i                    ),
        .testmode_i   ( 1'b0                            ),
        .full_o       ( fifo_full                       ),
        .empty_o      ( fifo_empty                      ),
        .usage_o      (                                 ),
        .data_i       ( fifo_din                        ),      // instruction from id
        .push_i       ( fifo_push                       ),      // instruction's valid flag from id
        .data_o       ( fifo_dout                       ),      // instruction to scoreboard
        .pop_i        ( fifo_pop                        )       // from scoreboard and fsm
    );

//***************************************************************************
    //MonitoRISC V2

    localparam TIMER_MAX_WIDTH = 10;
    logic timer_en;
    logic timer_stop;
    logic [TIMER_MAX_WIDTH-1 : 0] timer_cfg;
    logic timer_tick;

    dynhamo_timer #(
        .MAX_WIDTH      ( TIMER_MAX_WIDTH   )
    ) i_dynhamo_timer (
        .clk_i,
        .rst_ni,
        .en_i           ( timer_en          ), // start macro
        .stop_i         ( timer_stop        ), // stop macro
        .frequency_i    ( timer_cfg         ),
        .vld_o          ( timer_tick        )  // start udec
    );
//***************************************************************************


    // FSM SEQUENTIAL PROCESS
    always @(posedge clk_i, negedge rst_ni)
    begin
        if(~rst_ni) begin
            currState   <= idleState;
        end else begin
            // BLG for monitoring (end)
            if(ctrl_flush_i == 1'b0) begin
                currState <= nextState;
            end else begin
                currState <= idleState;
            end
        end
    end


    // FSM SEQUENTIAL PROCESS
    always @(posedge clk_i, negedge rst_ni)
    begin
        if(~rst_ni) begin
            macro_instr <= '0;
        end else begin
            if ((currState == idleState)) begin
                macro_instr.pc      <= id_entry_i.pc;
                macro_instr.op      <= id_entry_i.op;
                macro_instr.rs1     <= id_entry_i.rs1;
                macro_instr.rs2     <= id_entry_i.rs2;
                macro_instr.rd      <= id_entry_i.rd;
            end
        end
    end

    // FSM SEQUENTIAL PROCESS
    always @(posedge clk_i, negedge rst_ni)
    begin
        if(~rst_ni) begin
            addr_reg      <= '0;
            addr_udec_q   <= '0;
        end else begin
            addr_udec_q   <=  addr_udec_d;
            // BLG for monitoring (start)
//            if (currState == idleState) begin
//                if (nextState == udecStatev1) begin
//                    $display("%0t - FSM(clk) : micro-decoding sequence starts", $time);
//                    $display("      - ififo instr. %b [%d]- imm = %2d - pc = %X", id_entry_i.op, id_entry_valid_i, id_entry_i.result[11:5], id_entry_i.pc);
//                end
//            end
//            if (currState == udecStatev1) begin
//                if (nextState == idleState) begin
//                    $display("%0t - FSM(clk) : micro-decoding sequence ends", $time);
//                    $display("      - ififo instr. %b [%d] - imm = %2d - pc = %X", id_entry_i.op, id_entry_valid_i, id_entry_i.result[11:5], id_entry_i.pc);
//                end
//            end

            if (currState == idleState) begin
                addr_reg <= addr;
            end else if(~fifo_full) begin // si u-dec et fifo full alors on bloc le compteur
                addr_reg <= addr;
            end
        end
    end

`timescale 1ns/1ns

    // FSM STATE COMPUTATION
    always @*
    begin
        nextState = currState;
        timer_stop = '0;
        timer_cfg = '0;
        timer_en = '0;
        unique case(currState)
            idleState: begin
                timer_stop = 1'b0;
                timer_en = 1'b0;
                if(id_entry_valid_i && (~fifo_full)) begin
                    if(id_entry_i.op == ariane_pkg::START_STOP_DEMO ) begin
//                      $display("%0t - DEC(cmb) nextState is udecStatev1 *** %b [%d] - imm = %2d - pc = %X", $time, id_entry_i.op, id_entry_valid_i, id_entry_i.result[11:5], id_entry_i.pc);
                        nextState = setUdecState;
                    end else if(id_entry_i.op == ariane_pkg::I_DEMO1 ) begin
//                      $display("%0t - DEC(cmb) nextState is udecStatev1 *** %b [%d] - imm = %2d - pc = %X", $time, id_entry_i.op, id_entry_valid_i, id_entry_i.result[11:5], id_entry_i.pc);
                        nextState = setUdecState;
                    end else if(id_entry_i.op == ariane_pkg::I_DEMO2 ) begin
//                      $display("%0t - DEC(cmb) nextState is udecStatev1 *** %b [%d] - imm = %2d - pc = %X", $time, id_entry_i.op, id_entry_valid_i, id_entry_i.result[11:5], id_entry_i.pc);
                        nextState = setUdecState;
                    end else if(id_entry_i.op == ariane_pkg::S_DEMO1 ) begin
//                      $display("%0t - DEC(cmb) nextState is udecStatev1 *** %b [%d] - imm = %2d - pc = %X", $time, id_entry_i.op, id_entry_valid_i, id_entry_i.result[11:5], id_entry_i.pc);
                        nextState = setUdecState;
                    end else if(timer_tick)begin
                        nextState = udecStatev1;
                    end else begin
                        nextState = idleState;
                    end
                end else if(timer_tick & !(id_entry_i.op == ariane_pkg::START_STOP_DEMO )& !(id_entry_i.op == ariane_pkg::I_DEMO1)& !(id_entry_i.op == ariane_pkg::I_DEMO2 )& !(id_entry_i.op == ariane_pkg::S_DEMO1 )) begin
                    nextState = udecStatev1;
                end else begin
                    nextState = idleState;
                end
            end

            setUdecState: begin
                if(~fifo_full) begin
                    if(macro_instr.op == ariane_pkg::START_STOP_DEMO) begin
                        if((macro_instr.rs1 == 1'b0) & (macro_instr.rs2 == 1'b0)) begin
                            timer_stop = 1'b1;
                            timer_cfg = 1'b0;
                            nextState = idleState;
                        end else begin
                            timer_en = 1'b1;
                            timer_cfg = {macro_instr.rs1[4:0], macro_instr.rs2[4:0]};
                            nextState = idleState;
                        end
                    end else if(macro_instr.op == ariane_pkg::I_DEMO1) begin
                        timer_stop = 1'b1;
                        timer_cfg = 1'b0;
                        nextState = udecStatev1;
                    end else if (macro_instr.op == ariane_pkg::I_DEMO2) begin
                        timer_stop = 1'b1;
                        timer_cfg = 1'b0;
                        nextState = udecStatev2;
                    end else if(macro_instr.op == ariane_pkg::S_DEMO1) begin
                        timer_stop = 1'b1;
                        timer_cfg = 1'b0;
                        nextState = udecStatev1;
                    end
                end else begin
                    nextState = currState;
                    end
            end


            udecStatev1: begin
                if (~fifo_full) begin
                    if (data[0]) begin
//                        $display("%0t - nextState is udecStatev1", $time);
                        nextState = udecStatev1;
                    end else begin
//                        $display("%0t - nextState is idleState", $time);
                        nextState = idleState;
                    end
                end else begin
                    nextState = currState;
                end
            end
            udecStatev2: begin
                if (~fifo_full) begin
                    if (data[0]) begin
                        nextState = udecStatev2;
                    end else begin
                        nextState = idleState;
                    end
                end else begin
                    nextState = currState;
                end
            end
            default: begin
                nextState = currState;
            end
        endcase
    end

    //
    // FSM OUTPUT
    //
    always @*
    begin
        fifo_din.instr          = '0;
        fifo_din.is_ctrl_flow   = '0;
        fifo_push               = '0;
        udecoding               = '0;
        mem_req                 = '0;
        addr                    = addr_reg;
        addr_udec_d             = addr_udec_q;

        unique case(currState)

            idleState: begin // STATE THAT WAIT FOR A MACRO-INSTRUCTION

                fifo_din.instr          = id_entry_i;
                fifo_din.is_ctrl_flow   = id_entry_is_ctrl_flow_i;
                addr                    = '0;
                udecoding               = '0;
                mem_req                 = '0;

                if(id_entry_valid_i) begin
                    if (id_entry_i.op == ariane_pkg::START_STOP_DEMO) begin
                        fifo_push       = 1'b0;
                        addr_udec_d       = id_entry_i.result[6:0];
                        //mem_req         = 1'b1;
                        // $display("Executing macro-instr 2 - [%b]\n", id_entry_i.use_imm, id_entry_i.result); //id_entry_i.result
                        //$display("rs1 mem %d ",rs1_mem );
                    end else if (id_entry_i.op == ariane_pkg::I_DEMO1) begin
                        fifo_push       = 1'b0;
                        addr            = id_entry_i.result[6:0];
                        //mem_req         = 1'b1;
                        // $display("Executing macro-instr 1 - [%d] [%b]", id_entry_i.result[11:5], id_entry_i.result[11:5]); // id_entry_i.result
                    end else if (id_entry_i.op == ariane_pkg::I_DEMO2) begin
                        fifo_push       = 1'b0;
                        addr            = id_entry_i.result[6:0];
                        //mem_req         = 1'b1;
                        // $display("Executing macro-instr 2 - [%b]\n", id_entry_i.use_imm, id_entry_i.result[11:5]); //id_entry_i.result
                    end else if (id_entry_i.op == ariane_pkg::S_DEMO1) begin
                        fifo_push       = 1'b0;
                        addr            = id_entry_i.result[6:0];
                        //mem_req         = 1'b1;
                        // $display("Executing macro-instr 2 - [%b]\n", id_entry_i.use_imm, id_entry_i.result); //id_entry_i.result
                        //$display("rs1 mem %d ",rs1_mem );
                    end else begin
                        fifo_push       = (~fifo_full & ~ctrl_flush_i) ;
                    end
                end
                if(timer_tick) begin
                    addr            = addr_udec_q;
                    mem_req         = 1'b1;
                end
            end

            //default: begin   // THE STATES THAT PRODUCES THE U-INSTRUCTION SEQUENCE
            udecStatev1: begin
                if(~fifo_full) begin
//                    $display("%0t - fifo is not full - addr = [%2d]  - executing [%b]", $time, addr, data);
                    addr                    = addr_reg + 1;
                end else begin
//                    $display("%0t - fifo is ___ full - addr = [%2d]  - executing [%b]", $time, addr, data);
                    addr                    = addr_reg;
                end
                fifo_din.instr.pc           = macro_instr.pc;
                fifo_din.instr.fu           = fu_t'(data[40:37]);
                fifo_din.instr.op           = fu_op'(data[36:29]);
                fifo_din.instr.rs1          = rs1_decoded;
                fifo_din.instr.rs2          = rs2_decoded;
                fifo_din.instr.rd           = rd_decoded;

                if(fu_t'(data[40:37]) == CSR) begin
                    fifo_din.instr.result   = {{riscv::XLEN-13{'0}}, data[13:1]};
                end else begin
                    fifo_din.instr.result   = {{riscv::XLEN-10{ data[10] }}, data[10:1]};
//                    $display(" - data [%b] => [%b]\n", data[10:1], fifo_din.instr.result);
                end

                if (data[10:1]) begin                      // si imm != 0
                    fifo_din.instr.use_imm  = 1'b1;
                end else if (data[40:37] == 4'b0001) begin // load
                    fifo_din.instr.use_imm  = 1'b0;
                end else if (data[40:37] == 4'b0010) begin // store
                    fifo_din.instr.use_imm  = 1'b0;
                end else begin                             // sinon
                    fifo_din.instr.use_imm  = 1'b0;
                end
                fifo_din.instr.use_pc       = '0;
                fifo_push                   = ~fifo_full & mem_rdy;
                udecoding                   = 1'b1;
                mem_req                     = 1'b1;
                end
            udecStatev2: begin
                if(~fifo_full) begin
//                    $display("%0t - fifo is not full - addr = [%2d]  - executing [%b]", $time, addr, data);
                    addr                    = addr_reg + 1;
                end else begin
//                    $display("%0t - fifo is ___ full - addr = [%2d]  - executing [%b]", $time, addr, data);
                    addr                    = addr_reg;
                end
                fifo_din.instr.pc           = macro_instr.pc;
                fifo_din.instr.fu           = fu_t'(data[40:37]);
                fifo_din.instr.op           = fu_op'(data[36:29]);
                fifo_din.instr.rs1          = rs1_decoded;
                fifo_din.instr.rs2          = rs2_decoded;
                fifo_din.instr.rd           = rd_decoded;

                if(fu_t'(data[40:37]) == CSR) begin
                    fifo_din.instr.result   = {{riscv::XLEN-13{'0}}, data[13:1]};
                end else begin
                    fifo_din.instr.result   = {{riscv::XLEN-10{ data[10] }}, data[10:1]};
//                    $display(" - data [%b] => [%b]\n", data[10:1], fifo_din.instr.result);
                end

                if (data[10:1]) begin                      // si imm != 0
                    fifo_din.instr.use_imm  = 1'b1;
                end else if (data[40:37] == 4'b0001) begin // load
                    fifo_din.instr.use_imm  = 1'b0;
                end else if (data[40:37] == 4'b0010) begin // store
                    fifo_din.instr.use_imm  = 1'b0;
                end else begin                             // sinon
                    fifo_din.instr.use_imm  = 1'b0;
                end
                fifo_din.instr.use_pc       = '0;
                fifo_push                   = ~fifo_full & mem_rdy;
                udecoding                   = 1'b1;
                mem_req                     = 1'b1;
            end
            default: begin // STATE THAT SET UDEC

                //fifo_din.instr          = id_entry_i;
                //fifo_din.is_ctrl_flow   = id_entry_is_ctrl_flow_i;
                addr                    = addr_reg;
                udecoding               = '1;
                mem_req                 = '1;

                if(id_entry_valid_i) begin
                    if (id_entry_i.op == ariane_pkg::START_STOP_DEMO) begin
                        fifo_push       = 1'b0;
                        addr_udec_d       = id_entry_i.result[6:0];
                        //mem_req         = 1'b1;
                        // $display("Executing macro-instr 2 - [%b]\n", id_entry_i.use_imm, id_entry_i.result); //id_entry_i.result
                        //$display("rs1 mem %d ",rs1_mem );

                    end else begin
                        fifo_push       = (~fifo_full & mem_rdy) ;
                    end
                end
            end

        endcase
    end

    // REGS DECODER
    always @*
    begin
        if( rs1_mem[5] == 1 ) begin
            unique case(rs1_mem[2:0])
                3'b101:        rs1_decoded = macro_instr.rd;    // RD
                3'b110:        rs1_decoded = macro_instr.rs1;   // RS1
                3'b111:        rs1_decoded = macro_instr.rs2;   // RS2
                default:       rs1_decoded = rs1_mem;
            endcase
        end else begin
            rs1_decoded = rs1_mem;
        end

        if( rs2_mem[5] == 1 ) begin
            unique case(rs2_mem[2:0])
                3'b101:        rs2_decoded = macro_instr.rd;    // RD
                3'b110:        rs2_decoded = macro_instr.rs1;   // RS1
                3'b111:        rs2_decoded = macro_instr.rs2;   // RS2
                default:       rs2_decoded = rs2_mem;
            endcase
        end else begin
            rs2_decoded = rs2_mem;
        end

        if( rd_mem[5] == 1 ) begin
            unique case(rd_mem[2:0])
//                3'b000:        rd_decoded = 6'b100000;         // T2
                // 3'b001:        rd_decoded = 6'b100001;         // T3
                // 3'b010:        rd_decoded = 6'b100010;         // T4
                // 3'b011:        rd_decoded = 6'b100011;         // T5
                // 3'b100:        rd_decoded = 6'b100011;         // T5
                3'b101:        rd_decoded = macro_instr.rd;    // RD
                3'b110:        rd_decoded = macro_instr.rs1;   // RS1
                3'b111:        rd_decoded = macro_instr.rs2;   // RS2
                default:       rd_decoded = rd_mem;
            endcase
        end else begin
            rd_decoded = rd_mem;
        end
    end

    always @*
    begin
        mem_rdy = '0;
        if(data != '0) begin
            mem_rdy = 1'b1;
        end
    end
endmodule
