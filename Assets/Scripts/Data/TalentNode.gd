class_name TalentNode
extends RefCounted

# 天赋节点模型：一条可激活的天赋词条，自带激活等级与属性加成 .
# 同一激活等级的多个节点互为候选，每个档位只能激活其中一个 .

# ID（int 主键，自动分配） .
var Id := 0
# 激活等级：1 / 4 / 7 / 10 / 13 / 16 / 20 / 24 / 28 / 30 .
var Level := 1
# 名称 .
var Name := ""
# 描述 .
var Desc := ""
# 图标 .
var Icon := ""
# 属性加成 .
var Mods: Dictionary = {}
