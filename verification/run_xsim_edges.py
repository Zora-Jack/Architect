from pathlib import Path
import json, subprocess, sys

HERE=Path(__file__).resolve().parent
BIN=Path(sys.argv[1]) if len(sys.argv)>1 else Path('D:/2025.1/Vivado/bin')
SIM=HERE.parent/'soc_verify/soc_bram/run_vivado/project/loongson.sim/sim_1/behav/xsim'
LOG=HERE/'real_ip_logs'
LOG.mkdir(exist_ok=True)
libs=['xil_defaultlib','blk_mem_gen_v8_4_11','xbip_utils_v3_0_14','mult_gen_v12_0_23','axi_utils_v2_0_10','xbip_pipe_v3_0_10','xbip_dsp48_wrapper_v3_0_7','floating_point_v7_0_25','div_gen_v5_1_24','unisims_ver','unimacro_ver','secureip','xpm']

def run(tool,args,log):
    result=subprocess.run(['cmd.exe','/d','/c',str(BIN/(tool+'.bat')),*map(str,args)],cwd=SIM,capture_output=True,text=True,errors='replace')
    text=result.stdout+result.stderr
    (LOG/log).write_text(text,encoding='utf-8')
    if result.returncode: raise RuntimeError(text[-6000:])
    return text

batch=LOG/'run.tcl';batch.write_text('run all\nexit\n')
cases=json.loads((HERE/'edge_cases.json').read_text())

def suite(mode,selected,defines):
    run('xvlog',['--sv',*defines,'--work','xil_defaultlib',HERE/'tb_cpu_edges.sv','-log',LOG/(mode+'_compile_tool.log')],mode+'_compile.log')
    snapshot='cpu_'+mode+'_real'
    run('xelab',['--incr','--debug','typical','--relax','--mt','2',*[item for lib in libs for item in ['-L',lib]],'--snapshot',snapshot,'xil_defaultlib.tb_cpu_edges','xil_defaultlib.glbl','-log',LOG/(mode+'_elaborate_tool.log')],mode+'_elaborate.log')
    passed=[]
    for original in selected:
        case=dict(original)
        case['rom']=(HERE/'cases'/(case['name']+'.hex')).as_posix()
        name=mode+'_'+case['name']
        args=[snapshot,'-tclbatch',batch,'-log',LOG/(name+'_tool.log')]
        for key,value in case.items(): args+=['-testplusarg',f'{key}={value}']
        options=LOG/(name+'.options')
        options.write_text('\n'.join('"'+str(arg).replace('\\','/')+'"' for arg in args)+'\n')
        text=run('xsim',['-f',options],name+'.log')
        lines=[s for s in text.splitlines() if 'CPU PASS:' in s]
        if len(lines)!=1 or 'Fatal:' in text or 'CPU FAIL' in text: raise RuntimeError(text[-6000:])
        print(mode+': '+lines[0],flush=True);passed.append(case['name'])
    return {'passed':len(passed),'total':len(selected),'cases':passed}

core=suite('core',cases,[])
wrapper=suite('wrapper',[case for case in cases if case['irq_mode']==3],['-d','TEST_LEGACY_WRAPPER'])
(HERE/'real_ip_edges.json').write_text(json.dumps({**core,'wrapper':wrapper,'simulator':'Vivado XSim 2025.1','ip':'actual Xilinx mul_ip and div_ip'},indent=2))
print(f"REAL IP CPU EDGE PASS: {core['passed']}/{core['total']}; WRAPPER: {wrapper['passed']}/{wrapper['total']}",flush=True)
