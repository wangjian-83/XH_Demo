# 块3-A：Craft 7 文件字符串键 + 全库引用同步（先 dry-run，再 --apply）
import sys, re, os

APPLY = '--apply' in sys.argv

CRAFT = {
    'synth_picks': 'synthPicks',
    'pre_removed': 'preRemoved',
    'equipment_uid': 'equipmentUid',
    'new_uids': 'newUids',
    'slot_rates': 'slotRates',
    'craft_cube': 'craftCube',
    'quality_min': 'qualityMin',
    'quality_threshold': 'qualityThreshold',
    'quality_spread': 'qualitySpread',
    'quality_bust_penalty': 'qualityBustPenalty',
    'quality_min_chance': 'qualityMinChance',
    'gen_category': 'genCategory',
    'gen_tag': 'genTag',
    'stack_limit': 'stackLimit',
    'synth_table': 'synthTable',
    'craft_busy': 'craftBusy',
    'craft_failed': 'craftFailed',
    'craft_unfinished_recover': 'craftUnfinishedRecover',
    'recipe_missing': 'recipeMissing',
    'material_short': 'materialShort',
    'materials_empty': 'materialsEmpty',
    'blueprint_missing': 'blueprintMissing',
    'blueprint_locked': 'blueprintLocked',
    'workbench_missing': 'workbenchMissing',
    'output_empty': 'outputEmpty',
    'capability_missing': 'capabilityMissing',
    'capability_failed': 'capabilityFailed',
    'world_missing': 'worldMissing',
    'meta_unavailable': 'metaUnavailable',
    'equipment_missing': 'equipmentMissing',
    'landing_missing': 'landingMissing',
    'components_empty': 'componentsEmpty',
    'cube_empty': 'cubeEmpty',
    'bad_pick': 'badPick',
    'slot_empty': 'slotEmpty',
    'item_type_unexpected': 'itemTypeUnexpected',
    'slot_missing': 'slotMissing',
    'slot_invalid': 'slotInvalid',
    'tag_missing': 'tagMissing',
}

# 每个文件允许替换的键（全 quoted 形式）
TARGETS = {
    'Assets/Scripts/Craft/CraftRules.gd': list(CRAFT),
    'Assets/Scripts/Craft/CraftService.gd': list(CRAFT),
    'Assets/Scripts/Craft/LandingBag.gd': list(CRAFT),
    'Assets/Scripts/Craft/LandingCapability.gd': list(CRAFT),
    'Assets/Scripts/Craft/LandingEnchant.gd': list(CRAFT),
    'Assets/Scripts/Craft/LandingMeta.gd': list(CRAFT),
    'Assets/Scripts/Craft/RecipeExecutor.gd': list(CRAFT),
    'Assets/Scripts/UI/views/CraftView.gd': ['craft_failed', 'gen_category', 'quality_spread', 'craft_cube', 'synth_picks', 'pre_removed', 'equipment_uid'],
    'Assets/Scripts/UI/views/CharacterView.gd': ['new_uids'],
    'Assets/Scripts/Meta/MetaService.gd': ['equipment_uid'],
    'Addons/data_editor/data_schema.gd': ['synth_table', 'gen_category', 'gen_tag', 'quality_spread', 'quality_threshold', 'quality_bust_penalty', 'quality_min_chance'],
    'Addons/data_editor/craft_components_editor.gd': ['quality_min'],
    'Addons/data_editor/data_validator.gd': ['quality_min'],
    'tests/_craft_capability_probe.gd': ['workbench_missing'],
    'tests/_enchant_probe.gd': ['blueprint_locked'],
    'tests/_craft_new_item_highlight_probe.gd': ['gen_category', 'gen_tag'],
    'tests/_craft_components_editor_probe.gd': ['quality_min'],
    'tests/_craft_quality_affix_probe.gd': ['quality_threshold', 'quality_bust_penalty', 'craft_cube', 'synth_picks', 'slot_empty', 'item_type_unexpected'],
    'tests/_rune_cube_probe.gd': ['quality_bust_penalty', 'gen_category', 'gen_tag', 'craft_cube', 'synth_picks', 'tag_missing'],
}

# data_validator 里还有 ".quality_min" 路径片段
EXTRA = {
    'Addons/data_editor/data_validator.gd': [('".quality_min"', '".qualityMin"')],
    'Addons/data_editor/data_schema.gd': [
        ('配方级 quality_threshold', '配方级 qualityThreshold'),
        ('landing=capability 时填 furnace / anvil / loom / altar / synth_table',
         'landing=capability 时填 furnace / anvil / loom / altar / synthTable'),
    ],
}

total = 0
for path, keys in TARGETS.items():
    text = open(path, encoding='utf-8').read()
    orig = text
    per = []
    for k in keys:
        old = '"%s"' % k
        new = '"%s"' % CRAFT[k]
        n = text.count(old)
        if n:
            text = text.replace(old, new)
            per.append(f'{k}->{CRAFT[k]} x{n}')
            total += n
    for old, new in EXTRA.get(path, []):
        n = text.count(old)
        if n:
            text = text.replace(old, new)
            per.append(f'{old}->{new} x{n}')
            total += n
    if per:
        print(f'== {path}')
        for p in per:
            print('   ', p)
        if APPLY and text != orig:
            open(path, 'w', encoding='utf-8', newline='').write(text)
print('TOTAL replacements:', total, 'APPLY' if APPLY else 'DRY')
