`timescale 1ns/1ps
`include "paths.svh"
module tb;
 logic clk=0,rst_n=0,emergency=0;
 logic [2:0] heat=0;
 logic [1:0] stress=0;
 wire pwm,tx,safe;
 cooling d(.*);
 always #25 clk=~clk;
 integer logfd,statfd,uartfd,scenario=0,errors=0,i,j;
 integer released[0:3],jobs[0:3],frames,acks,peak,highs;
 integer bitpos,subclk;
 logic [23:0] expected,decoded;
 logic [7:0] prev_duty;
 logic stable_pwm;
 time edge_time;
 task automatic check(input logic condition,input string msg);
   if(condition!==1'b1) begin
     errors=errors+1;
     if(errors<20) $display("FAIL case=%0d tick=%0d %s",scenario,d.tick,msg);
   end
 endtask
 task automatic boot(input integer n);
   rst_n=0; scenario=n; heat=3; stress=0; emergency=0;
   repeat(8) @(negedge clk);
   rst_n=1;
   wait(d.active===1'b1); @(negedge clk);
 endtask
 task automatic until_tick(input integer n);
   while(d.tick<n) @(negedge clk);
 endtask
 task automatic pulse_irq;
   #((j*7)%23+1); edge_time=$time; emergency=1;
   #180; emergency=0;
   check(safe && pwm,"hardware emergency");
 endtask
 always @(posedge safe) if(rst_n && emergency) begin
   $fdisplay(statfd,"SAFE case=%0d latency_ns=%0d",scenario,$time-edge_time);
 end
 always @(posedge clk) begin
   if(!rst_n) begin
     for(i=0;i<4;i=i+1) begin jobs[i]=0; released[i]=0; end
     frames=0; acks=0; peak=0; highs=0; bitpos=-1; subclk=0;
     prev_duty=20; stable_pwm=1;
   end else if(d.active) begin
     if(int'(d.temp)>peak) peak=int'(d.temp);
     if(safe) check(pwm && d.duty==100,"safe override");
     if(d.phase==0) begin highs=0; stable_pwm=1; prev_duty=d.duty; end
     if(prev_duty!=d.duty) stable_pwm=0;
     if(pwm) highs=highs+1;
     if(d.phase==99 && stable_pwm) check(highs==int'(d.duty),"PWM width");
     if(d.phase==0 || d.due!=0 || d.done!=0 || d.expired!=0 || d.ack || d.send || (d.watchdog==899 && !d.wd_fault) || (d.sync2 && !d.prev))
       $fdisplay(logfd,"%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",scenario,d.tick,d.due,d.done,d.expired,d.temp,d.duty,d.flags,d.irq,d.ack,d.send,heat,d.watchdog);
     for(i=0;i<4;i=i+1) begin
       if(d.due[i]) released[i]=d.tick;
       if(d.done[i]) begin
         jobs[i]=jobs[i]+1;
         check(d.pending[i],"unexpected completion");
         if(scenario==1) check(d.tick-released[i]<=((i==0)?180:(i==1)?340:(i==2)?500:800),"normal deadline");
       end
     end
     if(d.done[2]) check(d.wd==((d.sample_temp<40)?20:(d.sample_temp<55)?40:(d.sample_temp<70)?80:100),"fan policy");
     if(d.ack) begin
       acks=acks+1;
       $display("IRQ case=%0d latency_ns=%0d",scenario,$time-edge_time);
       $fdisplay(statfd,"IRQ case=%0d latency_ns=%0d",scenario,$time-edge_time);
       check(d.wd==32'h8000000b && d.irq && $time-edge_time<=3000,"ISR cause/latency");
     end
     if(d.send) begin
       check(bitpos<0,"overlapping frames");
       expected=d.wd[23:0]; decoded=0; bitpos=0; subclk=0;
       if(scenario==1) check(expected[23:8]=={8'b0,d.duty},"normal status");
       if(scenario==3 && frames==1) check(expected[23:16]==8,"miss telemetry");
       if(scenario==4) check(expected[16] && expected[15:8]==100,"critical telemetry");
       check(expected[7:0]==d.sample_temp,"UART sample");
     end else if(bitpos>=0) begin
       if(subclk==10) begin
         case(bitpos%10)
           0: check(tx===0,"start bit");
           9: check(tx===1,"stop bit");
           default: decoded[(bitpos/10)*8+bitpos%10-1]=tx;
         endcase
       end
       if(subclk==19) begin
         subclk=0;
         if(bitpos==29) begin
           check(decoded===expected && d.serial_done,"serial data");
           frames=frames+1; bitpos=-1;
           $fdisplay(uartfd,"%0d,%0d,%0d,%0d,%0d",scenario,d.tick,decoded[7:0],decoded[15:8],decoded[23:16]);
         end else bitpos=bitpos+1;
       end else subclk=subclk+1;
     end
   end
 end
 initial begin
   logfd=$fopen({`RESULTS,"events.csv"},"w");
   uartfd=$fopen({`RESULTS,"uart.csv"},"w");
   statfd=$fopen({`RESULTS,"status.txt"},"w");
   if(logfd==0 || uartfd==0 || statfd==0) $fatal(1,"output path");
   $fdisplay(logfd,"case,tick,due,done,expired,temp,duty,flags,irq,ack,send,heat,watchdog");
   $fdisplay(uartfd,"case,end_tick,temp,duty,flags");
   j=0; boot(1);
   until_tick(9600); heat=0;
   until_tick(14400);
   check(!safe && d.flags==0 && peak>=55 && d.temp==25,"closed loop");
   check(jobs[0]==36 && jobs[1]==24 && jobs[2]==12 && frames==6,"job counts");
   j=5; boot(2);
   until_tick(2403); pulse_irq();
   until_tick(3599); pulse_irq();
   until_tick(5900); check(acks==2 && d.flags==32,"IRQ recovery");
   boot(3); stress=1;
   until_tick(380); stress=0;
   until_tick(3400); check(d.flags==8 && !safe && frames==2,"UART miss only");
   boot(4); stress=2;
   until_tick(180); check(!safe,"deadline boundary");
   until_tick(181); check(safe && pwm,"late safety action");
   until_tick(380); stress=0;
   until_tick(3400); check(d.miss[0] && safe && !d.wd_fault,"critical deadline");
   boot(5); stress=3;
   until_tick(899); check(!d.wd_fault,"early watchdog");
   until_tick(900); check(d.wd_fault && safe,"watchdog expiry");
   until_tick(1300);
   boot(6); heat=7;
   until_tick(5000); check(d.hot && safe && d.flags==16,"thermal fault");
   boot(7);
   for(j=0;j<48;j=j+1) begin
     until_tick(2+401*j);
     pulse_irq();
   end
   until_tick(19500);
   check(acks==48 && d.flags==32 && frames==8,"IRQ sweep");
   $fclose(logfd); $fclose(uartfd);
   if(errors==0) begin $display("PASS HW4"); $fdisplay(statfd,"PASS HW4"); end
   else begin $display("FAIL errors=%0d",errors); $fdisplay(statfd,"FAIL errors=%0d",errors); end
   $fclose(statfd); $finish;
 end
 initial begin #5000000; $fatal(1,"timeout"); end
endmodule
