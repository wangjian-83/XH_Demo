import sys, re
sys.path.insert(0,'Temp')
import _cmt_tool as t
p='Assets/Scripts/Adventure/MapGenJob.gd'
lo=int(sys.argv[1]); hi=int(sys.argv[2])
lines=open(p,encoding='utf-8').read().splitlines()
miss=[(ln,s) for ln,s in t.missing_decls(p) if lo<=ln<=hi]
print('--- MISSING DECLS', len(miss))
for ln,s in miss: print(f'M{ln}: {s}')
runs=[(a,b) for a,b in t.long_runs(p) if a<=hi and a+b-1>=lo]
print('--- LONG RUNS overlapping', len(runs))
for a,b in runs: print(f'RUN {a}..{a+b-1} len={b}')
print('--- PLACEHOLDERS in range')
ph=[]
for i,l in enumerate(lines):
    ln=i+1
    if not (lo<=ln<=hi): continue
    s=l.strip()
    if s.startswith('#'):
        body=s.lstrip('#').strip()
        if body.endswith(' .') or body.startswith('---'):
            ph.append((ln,s))
for ln,s in ph: print(f'P{ln}: {s}')
print('--- TOOL FAIL in range')
for i,l in enumerate(lines):
    ln=i+1
    if not (lo<=ln<=hi): continue
    s=l.strip()
    if s.startswith('#'):
        try: t.check_comment(s)
        except Exception: print(f'B{ln}: {s}')
print('--- NONASCII PUNCT in range')
for i,l in enumerate(lines):
    ln=i+1
    if not (lo<=ln<=hi): continue
    s=l.strip()
    if s.startswith('#') and any(ord(ch)>127 and not (0x4e00<=ord(ch)<=0x9fff) and not (0x3400<=ord(ch)<=0x4dbf) for ch in s):
        print(f'U{ln}: {s}')
