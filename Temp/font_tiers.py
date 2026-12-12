# -*- coding: utf-8 -*-
"""实测各字符集档位的字体体积（brotli = 打包实际口径）。"""
import os
import glob
import brotli
from fontTools import subset

SRC = 'tools/fonts/ZcoolQingkeFull.ttf'
TMP = os.environ['TEMP']

# 工程实际用字
proj = set()
for g in (glob.glob('Assets/**/*.gd', recursive=True)
          + glob.glob('Assets/**/*.tscn', recursive=True)
          + glob.glob('Assets/**/*.tres', recursive=True)
          + glob.glob('Assets/**/*.json', recursive=True)
          + glob.glob('Assets/**/*.cfg', recursive=True)):
    try:
        proj |= set(open(g, encoding='utf-8', errors='ignore').read())
    except OSError:
        continue
proj = {c for c in proj if 0x4E00 <= ord(c) <= 0x9FFF}

gb2312 = set()
for hi in range(0xB0, 0xF8):
    for lo in range(0xA1, 0xFF):
        try:
            gb2312.add(bytes([hi, lo]).decode('gb2312'))
        except UnicodeDecodeError:
            continue

# GBK 补充区里的常见姓名用字（GB2312 之外的、真实姓名高频）
NAME_CHARS = (
    '玥喆垚堃昇晞濛燚犇珺琀瑀璘璟祎赟骉龑'
    '淼鑫浛汭沄泽涵瀚淼灏焯炜炜烨煜熠炅煊焓熙煦晗晟昊昀昕晞曦曜'
    '瑜璟璐璇瑗琨珩琦琪瑶瑾瑄珺珩珂珂琤琬琰琛琚瑁'
    '凡帆芃芃芊芮苒苪若苡茉茜莀莘菡葳蓁蔚'
    '钰铠铎锴铮铄钥钿鑫'
    '翀翊翕翾'
    '玢玦玳珉琍玥琚'
    '犇骉羴鱻'
    '祎祾禛祺禧'
    '粲綝缇缈'
    '愔惢懋'
    '穹竑竑'
    '笙筠篪'
    '荃荩荪'
    '芷芸苇苡芯芙芩'
    '黍黎'
    '馥馨'
    '淇滢溥溆滟澜'
)

EXTRA_SYM = ('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
             '，。、；：？！“”‘’（）【】《》〈〉「」『』—…～/+×-%　'
             '§²·Σκπ←↑→↓↔⇒∈√∪∫≈≠≤≥▸▾')

opts = subset.Options()
opts.layout_features = ['*']
opts.name_IDs = ['*']
opts.name_legacy = True
opts.notdef_outline = True
opts.recommended_glyphs = True
opts.drop_tables += ['DSIG']


def build(label, st):
    txt = ''.join(sorted(st)) + EXTRA_SYM
    font = subset.load_font(SRC, opts)
    sub = subset.Subsetter(options=opts)
    sub.populate(text=txt)
    sub.subset(font)
    out = os.path.join(TMP, 't_%s.ttf' % label)
    font.save(out)
    font.close()
    raw = os.path.getsize(out)
    br = len(brotli.compress(open(out, 'rb').read(), quality=11))
    print('%-22s 汉字%5d  原始%5.2fMB  brotli%5.2fMB' % (label, len(st), raw / 1048576, br / 1048576))
    return br


base_pack = 19272910  # 当前 pub_plus 实测字节（含旧字体 0.43MB brotli）
old_font_br = int(0.43 * 1048576)

print('=== 各档位（brotli 打包口径）===')
tiers = [
    ('工程用字', proj),
    ('工程+GB2312', proj | gb2312),
    ('工程+GB2312+姓名', proj | gb2312 | set(NAME_CHARS)),
]
for label, st in tiers:
    br = build(label.replace('+', '_'), st)
    est = base_pack - old_font_br + br
    print('    -> 预计包体 %.2fMB  %s  (余 %.2fMB)' % (
        est / 1048576, 'OK' if est <= 20 * 1048576 else '超限',
        (20 * 1048576 - est) / 1048576))
