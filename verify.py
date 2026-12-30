"""Recalculate HW4 timing in cycles and cross-check Vivado and Verilator logs."""
import csv, re, sys
from pathlib import Path
root = Path(__file__).resolve().parent
folder = root / (sys.argv[1] if len(sys.argv)>1 else 'evidence/results')
def rows(name):
    with (folder/name).open(newline='') as f:
        return list(csv.DictReader(f))
for name in ('events.csv','status.txt','timing.csv','uart.csv'):
    if (folder/name).read_text().splitlines() != (root/'local'/name).read_text().splitlines():
        raise ValueError('Different from reference: '+name)
events = [{k:int(v) for k,v in r.items()} for r in rows('events.csv')]
cases = {i:[r for r in events if r['case']==i] for i in range(1,8)}
def require(condition,what):
    if not condition:
        raise ValueError(what)
timing=rows('timing.csv')
require(len(timing)==4,'timing rows')
for i,(p,d) in enumerate(zip([400,600,1200,2400],[180,340,500,800])):
    starts=[r['tick'] for r in cases[1] if r['due'] & (1<<i)]
    ends=[r['tick'] for r in cases[1] if r['done'] & (1<<i)]
    require(starts==list(range(0,14400,p)) and len(starts)==len(ends),'periods')
    rt=[b-a for a,b in zip(starts,ends)]
    result=[len(rt),p,d,min(rt),max(rt),max(rt)-min(rt),d-max(rt)]
    require(result==list(map(int,list(timing[i].values())[1:])) and min(rt)>=0 and max(rt)<=d,'response')
    print(timing[i]['task'],result)
status=(folder/'status.txt').read_text()
irq=list(map(int,re.findall(r'^IRQ case=[27] latency_ns=(\d+)',status,re.M)))
require(status.strip().endswith('PASS HW4') and len(irq)==50 and max(irq)<=3000,'ISR')
require([sum(r['ack'] for r in cases[i]) for i in [2,7]]==[2,48],'ACK')
packets=rows('uart.csv')
require([(r['case'],r['tick']) for r in events if r['done']&8]==[(int(r['case']),int(r['end_tick'])) for r in packets],'TX')
for i,rs in cases.items():
    missed=[(r['tick'],r['expired']) for r in rs if r['expired']]
    print('case',i,'deadline misses',missed)
    if i!=5:
        require(missed=={3:[(800,8)],4:[(180,1),(800,8)]}.get(i,[]),'misses')
require(any(r['tick']==900 and r['flags']&64 for r in cases[5]),'watchdog')
require(any(r['flags']&16 for r in cases[6]),'temperature')
print('PASS',len(events),'events',len(packets),'packets',len(irq),'IRQ',min(irq),max(irq),'ns')
