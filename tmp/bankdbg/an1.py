import sys, math
from PIL import Image, ImageDraw
path = sys.argv[1]
cam = None
tris = []
for ln in open(path):
    p = ln.split()
    if not p: continue
    if p[0] == 'CAM':
        cam = (float(p[1]), float(p[2]), float(p[3])); continue
    key = int(p[1]); v = list(map(float, p[2:]))
    pts = [(v[0], v[1]), (v[6], v[7]), (v[12], v[13])]
    taus = (v[2], v[8], v[14]); uvs = [(v[3], v[4]), (v[9], v[10]), (v[15], v[16])]; sh = (v[5], v[11], v[17])
    tris.append((key, pts, taus, uvs, sh))
print('tris', len(tris), 'cam', cam)
cx, cy, zm = cam
def w2i(p): return ((p[0]-cx)*zm+640, (p[1]-cy)*zm+360)
def i2w(p): return (cx+(p[0]-640)/zm, cy+(p[1]-360)/zm)
def inside(p, a, b, c):
    def s(a,b,p): return (b[0]-a[0])*(p[1]-a[1])-(b[1]-a[1])*(p[0]-a[0])
    d1,d2,d3 = s(a,b,p), s(b,c,p), s(c,a,p)
    neg = (d1<0) or (d2<0) or (d3<0); pos = (d1>0) or (d2>0) or (d3>0)
    return not (neg and pos)
# rasterize
im = Image.new('RGB', (1280,720), (0,0,0)); d = ImageDraw.Draw(im)
for key, pts, taus, uvs, sh in tris:
    ip = [w2i(p) for p in pts]
    t = sum(taus)/3
    col = (int(60+180*t), int(80+40*t), int(200-150*t))
    d.polygon(ip, fill=col, outline=None)
im.save('Modules/TerrainRelief/shots/_bank_rast.png')
for q in [(459,410), (441,440), (425,470), (455,410), (462,410)]:
    w = i2w(q)
    hits = [t for t in tris if inside(w, *t[1])]
    print('img', q, 'world', w, 'hits', len(hits))
    for t in hits:
        print('   key', t[0], 'tau', t[2], 'sh', t[4], 'pts', [tuple(round(c,1) for c in p) for p in t[1]], 'uvs', [tuple(round(c,2) for c in u) for u in t[3]])
