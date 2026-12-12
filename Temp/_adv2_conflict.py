import os,re,json,collections
inv=json.load(open('Temp/_adv2_inv.json',encoding='utf-8'))
decl=collections.defaultdict(set)
for root,_,fs in os.walk('Assets'):
    for f in fs:
        if not f.endswith('.gd'): continue
        p=os.path.join(root,f).replace(os.sep,'/')
        try: t=open(p,encoding='utf-8',errors='ignore').read()
        except: continue
        for m in re.finditer(r'^\s*(?:static\s+)?(?:func|var|const|signal)\s+([A-Za-z_]\w*)', t, re.M):
            decl[m.group(1)].add(p)
batch=set(inv.keys())
print('=== batch func/var names also declared in NON-batch files ===')
cnt=0
for p,syms in inv.items():
    for n,info in syms.items():
        if info['kind'] not in ('func','var'): continue
        if n.startswith('_'): continue
        others=decl.get(n,set())-batch-{p}
        if others:
            cnt+=1
            if cnt<=80: print(info['kind'],n,'@',p.split('/')[-1],'| also in:',[o.split('/')[-1] for o in list(others)[:3]])
print('total conflicts:',cnt)
