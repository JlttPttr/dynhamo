//Timer module

module dynhamo_timer import ariane_pkg::*; #(
    parameter int unsigned MAX_WIDTH = 32
)(
    input   logic                       clk_i,
    input   logic                       rst_ni,

    input   logic                       en_i,
    input   logic                       stop_i,
    input   logic   [MAX_WIDTH-1:0]     frequency_i,

    output  logic                       vld_o

);

logic vld_q, vld_d;
logic [MAX_WIDTH-1:0] start, start_q;
logic counting_d, counting_q;
logic restart_d, restart_q;
logic end_counting;
logic [MAX_WIDTH-1:0] frequency_q, frequency_d;
assign end_counting = (start == 8'h00000000) & counting_q;

assign frequency_d = (en_i)? frequency_i : (stop_i)? '0 : frequency_q;

//assign start = '0;
always_comb begin   
    vld_d   = vld_q;
    vld_o   = '0;
    //start   = '0;
    //start_d = start_q;
    counting_d = counting_q;
    restart_d = restart_q;
   
    if(en_i | (restart_q & ~counting_q)) begin
        //start = frequency_q;
        counting_d = 1'b1;
        vld_d = 1'b1;
    end 
    if(end_counting) begin
        vld_o = vld_q;
        vld_d = '0;
        restart_d = 1'b1;
        counting_d ='0;
    end
    if(stop_i) begin
        vld_o = '0;
        restart_d = '0;
        counting_d = '0;
        //start = '0;
    end
end


always_ff @(posedge clk_i or negedge rst_ni) begin : update_regs
    if (!rst_ni) begin
        vld_q       <= '0;
        //start_q     <= '0;
        counting_q  <= '0;
        restart_q   <= '0;
        frequency_q <= '0;
        start       <= '0;

    end else begin
        vld_q       <= vld_d;
        //start_q     <= start_d;
        counting_q  <= counting_d;
        restart_q   <= restart_d;
        frequency_q <= frequency_d;

      if((start != '0) & ~stop_i)begin
        start     <= start - 1'b1;
      end else if(en_i | (restart_q & ~counting_q)) begin
        start <= frequency_d;
      end else if (stop_i) begin
        start <= '0;
      end
    end
  end


endmodule
