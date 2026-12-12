import sys

APPLY = '--apply' in sys.argv

REPL = {
    'Assets/Scripts/Craft/CraftRules.gd': [
        ('扣材料与产出落点在 recipe_executor 子类里', '扣材料与产出落点在 RecipeExecutor 子类里'),
        ('门类清单以数据表 craft_doors.json 为准', '门类清单以数据表 craftDoors.json 为准'),
        ('# merge_key/category/slot/equip_type/material_type/rune_type/final/name/tag，',
         '# mergeKey/category/slot/equipType/materialType/runeType/final/name/tag，'),
        ('threshold 缺省用配方级 quality_threshold', 'threshold 缺省用配方级 qualityThreshold'),
        ('品质要求（quality_min）', '品质要求（qualityMin）'),
        ('最小值 − quality_spread', '最小值 − qualitySpread'),
        ('下限 = 平均值 − quality_spread', '下限 = 平均值 − qualitySpread'),
        ('积分 vs quality_threshold；其余门只用 success_chance', '积分 vs qualityThreshold；其余门只用 successChance'),
        ('其余门用 success_chance（缺省 1.0 必成）', '其余门用 successChance（缺省 1.0 必成）'),
    ],
    'Assets/Scripts/Craft/LandingBag.gd': [
        ('词条池（affix_pool）', '词条池（affixPool）'),
    ],
    'Assets/Scripts/Craft/RecipeExecutor.gd': [
        ('子类只覆盖 settle()（产出落点）', '子类只覆盖 Settle()（产出落点）'),
        ('（context.synth_picks）', '（context.synthPicks）'),
        ('（pre_removed）：校验没过', '（preRemoved）：校验没过'),
        ('（pre_removed），这里不再重复扣料', '（preRemoved），这里不再重复扣料'),
        ('其余门仍旧固定 success_chance', '其余门仍旧固定 successChance'),
        ('投入物品按 fail_penalty 随机删掉', '投入物品按 failPenalty 随机删掉'),
    ],
}

n = 0
for path, pairs in REPL.items():
    text = open(path, encoding='utf-8').read()
    for old, new in pairs:
        c = text.count(old)
        if c:
            text = text.replace(old, new)
            n += c
            print(f'{path}: {old!r} -> {new!r} x{c}')
        else:
            print(f'MISS {path}: {old!r}')
    if APPLY:
        open(path, 'w', encoding='utf-8', newline='').write(text)
print('total', n, 'APPLY' if APPLY else 'DRY')
