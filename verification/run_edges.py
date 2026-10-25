from pathlib import Path
import subprocess, json

HERE=Path(__file__).resolve().parent
CPU=HERE.parent/'myCPU'
BIN=Path('C:/iverilog/bin')
BASE=0x1c000000
NOP=0x03400000

def addi(rd,rj,imm): return 0x02800000|((imm&4095)<<10)|(rj<<5)|rd
def lu(rd,imm): return 0x14000000|((imm&0xfffff)<<5)|rd
def csr(rd,num,rj=0): return 0x04000000|(num<<10)|(rj<<5)|rd
def mem(op,rd,rj,off): return op|((off&4095)<<10)|(rj<<5)|rd
def div(rd,rj,rk): return 0x00200000|(rk<<10)|(rj<<5)|rd
def load(rd,value): return [lu(rd,value>>12),0x03800000|((value&4095)<<10)|(rd<<5)|rd]

def setup(): return load(12,BASE+0x400)+[csr(12,12,1)]+load(12,0xabc)+[csr(12,0x30,1)]+load(4,0x123)+load(5,0x1000)
def finish(): return load(23,0x2000)+[mem(0x29800000,0,23,0),0x50000000]
def handler():
    return [csr(20,5),csr(21,6),csr(22,7),csr(24,0x30),addi(26,0,111),addi(27,0,3),div(28,26,27)]+load(23,0x2000)+[mem(0x29800000,28,23,0),0x50000000]

cases=[]
def save(name,program,ecode=-1,pc=0,badv=None,divs=0,irq_mode=3,irq_bit=0,trigger=0,reg10=-1,seed_counter=0):
    rom=[NOP]*1024
    rom[:len(program)]=program
    rom[256:256+len(handler())]=handler()
    path=HERE/'cases'/f'{name}.hex'
    path.parent.mkdir(exist_ok=True)
    path.write_text(''.join(f'{v:08x}\n' for v in rom))
    cases.append(dict(name=name,rom=path.as_posix(),ecode=ecode,pc=f'{pc:08x}',badv=f'{(badv or 0):08x}',check_badv=int(badv is not None),div=divs,irq_mode=irq_mode,irq_bit=irq_bit,trigger=f'{trigger:08x}',reg10=reg10,seed_counter=seed_counter))

for name,inst,code in [('break',0x002a0000,12),('syscall',0x002b0000,11),('ine_zero',0,13),('ine_ones',0xffffffff,13),('ine_counter_reserved',0x00006021,13)]:
    p=setup(); pc=BASE+4*len(p)
    p += [inst,mem(0x29800000,4,5,0),csr(4,0x30,1),div(10,4,4)]
    save(name,p,code,pc,divs=1)
for name,op,offset in [('ld_w_1',0x28800000,1),('ld_w_2',0x28800000,2),('ld_w_3',0x28800000,3),('ld_h_1',0x28400000,1),('ld_hu_3',0x2a400000,3),('st_w_1',0x29800000,1),('st_w_2',0x29800000,2),('st_w_3',0x29800000,3),('st_h_1',0x29400000,1),('st_h_3',0x29400000,3)]:
    p=setup(); pc=BASE+4*len(p)
    p += [mem(op,4,5,offset),mem(0x29800000,4,5,0),csr(4,0x30,1),div(10,4,4)]
    save('ale_'+name,p,9,pc,0x1000+offset,divs=1)
for offset in [1,2,3]:
    target=BASE+0x180+offset
    p=setup()+load(9,target)+[0x4c000000|(9<<5),mem(0x29800000,4,5,0)]
    p += [NOP]*(96-len(p))+[mem(0x29800000,4,5,0),div(10,4,4)]
    save(f'adef_{offset}',p,8,target,target,divs=1)
for bit in range(8):
    p=setup()+load(12,1<<(bit+2))+[csr(12,4,1),addi(12,0,4),csr(12,0,1)]
    pc=BASE+len(p)*4
    p += [mem(0x29800000,4,5,0),div(10,4,4)]
    save(f'hwi_{bit}',p,0,pc,divs=1,irq_mode=0,irq_bit=bit)
    p=setup()+load(12,1<<((bit+1)%8+2))+[csr(12,4,1),addi(12,0,4),csr(12,0,1)]+finish()
    save(f'hwi_{bit}_masked',p,irq_mode=0,irq_bit=bit)
for bit in range(2):
    p=setup()+[addi(12,0,1<<bit),csr(12,4,1),addi(12,0,1<<bit),csr(12,5,1),addi(12,0,4),csr(12,0,1)]
    pc=BASE+len(p)*4
    save(f'swi_{bit}',p+[mem(0x29800000,4,5,0),div(10,4,4)],0,pc,divs=1)
p=setup()+[addi(12,0,4),csr(12,4,1),addi(12,0,4),csr(12,0,1),addi(8,0,1000),addi(9,0,7),div(10,8,9)]
pc=BASE+len(p)*4
save('irq_during_div',p+[mem(0x29800000,4,5,0),div(10,4,4)],0,pc,divs=2,irq_mode=1,reg10=142)
p=setup()+[addi(12,0,4),csr(12,4,1),addi(12,0,4),csr(12,0,1)]+[NOP]*4+[addi(12,0,0)]
trigger=BASE+len(p)*4
p += [csr(12,0,1)]+[NOP]*8+finish()
save('disable_ie_with_arriving_irq',p,irq_mode=2,trigger=trigger)
p=[0x00006006,0x00100000|(6<<5)|7]+[NOP]*20+[0x00006408,0x00006009,0x0000640a]+finish()
save('counter_rollover_forward',p,seed_counter=1)

def run(cmd):
    r=subprocess.run([str(s) for s in cmd],cwd=HERE,capture_output=True,text=True)
    if r.returncode: raise RuntimeError(r.stdout+r.stderr)
    return r.stdout+r.stderr

run([BIN/'iverilog.exe','-g2012','-s','tb_cpu_edges','-o','edges.vvp',HERE/'tb_cpu_edges.sv',HERE/'ip_models.v',*CPU.glob('*.v')])
out=[]
for case in cases:
    result=run([BIN/'vvp.exe','edges.vvp',*[f'+{k}={v}' for k,v in case.items()]])
    if 'CPU PASS:' not in result: raise RuntimeError(result)
    print(result.splitlines()[0]); out.append(result)
(HERE/'cpu_edges.log').write_text(''.join(out))
(HERE/'edge_cases.json').write_text(json.dumps(cases,indent=2))
print(f'CPU EDGE PASS: {len(cases)}/{len(cases)} cases')

# 原接口封装运行同一组无需外部硬件中断的指令序列。
wrapper_cases=[case for case in cases if case['irq_mode']==3]
run([BIN/'iverilog.exe','-g2012','-DTEST_LEGACY_WRAPPER','-s','tb_cpu_edges','-o','wrapper_edges.vvp',HERE/'tb_cpu_edges.sv',HERE/'ip_models.v',*CPU.glob('*.v')])
wrapper_out=[]
for case in wrapper_cases:
    result=run([BIN/'vvp.exe','wrapper_edges.vvp',*[f'+{k}={v}' for k,v in case.items()]])
    if 'CPU PASS:' not in result: raise RuntimeError(result)
    wrapper_out.append(result)
(HERE/'cpu_wrapper_edges.log').write_text(''.join(wrapper_out))
(HERE/'wrapper_edges.json').write_text(json.dumps({'passed':len(wrapper_cases),'total':len(wrapper_cases),'cases':[c['name'] for c in wrapper_cases]},indent=2))
print(f'WRAPPER EDGE PASS: {len(wrapper_cases)}/{len(wrapper_cases)} cases')
