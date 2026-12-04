import re,sys
src=open(sys.argv[1],encoding='utf-8').read()
# protótipos das funções de topo
protos=[]
for m in re.finditer(r'^([A-Za-z_][\w\s\*]*?)\s+(\w+)\s*\(([^;{)]*)\)\s*\{', src, re.M):
    ret,name,args=m.group(1).strip(),m.group(2),m.group(3)
    if name in ('if','while','for','switch','ISR') or ret.startswith('#') or 'return' in ret: continue
    args=re.sub(r'\s*=\s*[^,]+','',args)
    protos.append(f"{ret} {name}({args});")
# insere depois dos includes iniciais (antes do primeiro #define PIN_)
i=src.index('#define PIN_START')
out='#include <Arduino.h>\n'+src[:i]+'\n'.join(protos)+'\n'+src[i:]
open(sys.argv[2],'w',encoding='utf-8').write(out)
