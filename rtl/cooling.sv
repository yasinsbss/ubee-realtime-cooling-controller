`timescale 1ns/1ps
`include "paths.svh"
module cooling(input logic clk, rst_n, emergency,
 input logic [2:0] heat, input logic [1:0] stress,
 output logic pwm, tx, safe);
 wire iv,ir,rv,rr,ie,dv,dw,dr;
 wire [31:0] ia,id,da,wd,pc;
 wire [3:0] strobe;
 logic resp,irq,report_sent;
 logic [31:0] rd;
 wire ready = !resp || dr;
 wire wr = dv && ready && dw && da[31:5]==27'h2000000 && (&strobe);
 wire [4:0] addr=da[4:0];
 uBee_core cpu(.clk_i(clk),.rst_ni(rst_n),
 .imem_req_valid_o(iv),.imem_req_ready_i(ir),.imem_req_addr_o(ia),
 .imem_rsp_valid_i(rv),.imem_rsp_ready_o(rr),.imem_rsp_rdata_i(id),.imem_rsp_err_i(ie),
 .dmem_req_valid_o(dv),.dmem_req_ready_i(ready),.dmem_req_write_o(dw),
 .dmem_req_addr_o(da),.dmem_req_wdata_o(wd),.dmem_req_wstrb_o(strobe),
 .dmem_rsp_valid_i(resp),.dmem_rsp_ready_o(dr),.dmem_rsp_rdata_i(rd),.dmem_rsp_err_i(1'b0),
 .irq_external_i(irq),.irq_timer_i(1'b0),.irq_software_i(1'b0),.trace_pc_o(pc));
 uBee_native_bram #(.WORDS(16384),.BASE_ADDRESS(32'h80000000),.READ_ONLY(1),.INIT_FILE(`ROM_FILE)) rom(
 .clk_i(clk),.rst_ni(rst_n),.req_valid_i(iv),.req_ready_o(ir),.req_addr_i(ia),
 .req_write_i(1'b0),.req_wdata_i(0),.req_wstrb_i(4'b0),
 .rsp_valid_o(rv),.rsp_ready_i(rr),.rsp_rdata_o(id),.rsp_err_o(ie));

 logic active,hot,wd_fault,ext_fault,late_irq;
 logic [31:0] tick;
 logic [3:0] pending,miss;
 logic [7:0] temp,sample_temp,command;
 wire [7:0] duty=safe ? 8'd100 : command;
 wire [7:0] flags={late_irq,wd_fault,ext_fault,hot,miss};
 assign safe = (|flags[7:4]) || (|miss[2:0]);
 logic [6:0] phase;
 assign pwm = {1'b0,phase} < duty;

 // 3 bytes, LSB first, 8N1, 20 clocks per bit
 logic [29:0] frame;
 logic [4:0] divider,bits_left;
 wire busy=bits_left!=0;
 wire send=wr && addr==24 && !busy;
 wire serial_done=bits_left==1 && divider==19;
 assign tx=busy ? frame[0] : 1'b1;
 always_ff @(posedge clk) begin
   if (!rst_n) begin
     bits_left<=0; divider<=0; frame<='1;
   end else if(send) begin
     frame<={1'b1,wd[23:16],2'b01,wd[15:8],2'b01,wd[7:0],1'b0};
     bits_left<=30; divider<=0;
   end else if(busy) begin
     if(divider==19) begin
       divider<=0; bits_left<=bits_left-1; frame<={1'b1,frame[29:1]};
     end else divider<=divider+1;
   end
 end
 always_ff @(posedge clk) begin
   if(!rst_n) begin resp<=0; rd<=0; end
   else if(ready) begin
     resp<=dv;
     case(addr)
       0: rd<={28'b0,pending[3] && !report_sent,pending[2:0]};
       4: rd<={24'b0,temp};
       20: rd<={30'b0,stress};
       24: rd<={16'b0,flags,duty};
       default: rd<=0;
     endcase
   end
 end
 wire start=wr && addr==0;
 wire kick=wr && addr==8;
 wire [3:0] done={serial_done,wr && addr==16,wr && addr==12,kick};
 wire ack=wr && addr==28;
 logic [9:0] watchdog;
 always_ff @(posedge clk) begin
   if(!rst_n) begin
     active<=0; tick<=0; command<=20; sample_temp<=25; hot<=0;
     watchdog<=0; wd_fault<=0; report_sent<=0;
   end else begin
     if(start) active<=1;
     if(active) tick<=tick+1;
     if(done[1]) sample_temp<=wd[7:0];
     if(done[2]) command<=wd[7:0];
     if(send) report_sent<=1;
     if(serial_done) report_sent<=0;
     if(kick) begin watchdog<=0; if(wd[0]) hot<=1; end
     else if(active && !wd_fault) begin
       if(watchdog==899) wd_fault<=1;
       else watchdog<=watchdog+1;
     end
   end
 end
 // Fixed phase release, one outstanding job per channel. Coalesce overruns.
 logic [3:0] due,expired;
 for(genvar g=0;g<4;g=g+1) begin: timers
   localparam logic [11:0] P=(g==0)?400:(g==1)?600:(g==2)?1200:2400;
   localparam logic [11:0] D=(g==0)?180:(g==1)?340:(g==2)?500:800;
   logic [11:0] count;
   assign due[g]=active && count==0;
   assign expired[g]=active && count==D && pending[g] && !done[g];
   always_ff @(posedge clk) begin
     if(!rst_n) begin count<=0; pending[g]<=0; miss[g]<=0; end
     else if(active) begin
       count<=count==P-1 ? 0 : count+1;
       if(due[g]) pending[g]<=1;
       else if(done[g]) pending[g]<=0;
       if(expired[g]) miss[g]<=1;
     end
   end
 end
 // Edge capture and independent protection while the ISR is dispatched
 (* ASYNC_REG="TRUE" *) logic sync1,sync2;
 logic prev;
 logic [6:0] irq_age;
 always_ff @(posedge clk) begin
   if(!rst_n) begin
     sync1<=0; sync2<=0; prev<=0; irq<=0; ext_fault<=0; irq_age<=0; late_irq<=0;
   end else begin
     sync1<=emergency; sync2<=sync1; prev<=sync2;
     if(ack) irq<=0;
     if(irq && !ack && !late_irq) begin
       if(irq_age==56) late_irq<=1;
       else irq_age<=irq_age+1;
     end
     if(sync2 && !prev) begin
       irq<=1; ext_fault<=1;
       if(!irq || ack) irq_age<=0;
     end
   end
 end
 // Accelerated plant. Update at the end of each PWM window.
 logic [6:0] high_count;
 integer next_temp;
 always_comb next_temp=int'(temp)+int'(heat)-(int'(high_count)+int'(pwm))/20;
 always_ff @(posedge clk) begin
   if(!rst_n) begin phase<=0; high_count<=0; temp<=25; end
   else if(active) begin
     if(phase==99) begin
       phase<=0; high_count<=0;
       if(next_temp<25) temp<=25;
       else if(next_temp>125) temp<=125;
       else temp<=next_temp[7:0];
     end else begin phase<=phase+1; if(pwm) high_count<=high_count+1; end
   end
 end
endmodule
