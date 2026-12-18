extends RefCounted
## 只保存玩家指定的显示强度。没有指定的图层随观察模式切换，不向历史帧写入。
const FEATURE = "feature/"
const GROUPS = {
	"地貌与地表":["textures","rivers","vegetation","fields","pools","features"],
	"聚落与实体":["settlements","activity"],
}
# 名称、年度地表强度、专题图强度。原始地貌不读取年度数据。
const SPEC = {
	"textures":["地块纹理",100,0],
	"rivers":["河流",94,0],
	"vegetation":["年度植被与湿度",100,0],
	"fields":["田地",80,0],
	"pools":["积水",90,0],
	"features":["地表要素",0,0],
	"settlements":["聚落与遗迹",100,0],
	"borders":["国界",85,0],
	"capitals":["首都与故都",100,0],
	"activity":["国家活动与遗留物",65,0],
	"other_wonders":["实体 · 副层",100,100],
}
const ANNUAL = ["vegetation","fields","pools","settlements"]
const Water = preload("water_style.gd")
var water = {}
var overrides = {}
var mode = 0
var political = false
var entities = true
var subject = {}
var relations = []
var stack = ""
var lettering = {}
var linked_features = {}


static func valid(data):
	if not data is Dictionary: return false
	for key in data:
		if not key is String: return false
		if not SPEC.has(key):
			if not key.begins_with(FEATURE) or not preload("res://simulation/tiles/surface_features.gd")._valid_id(key.trim_prefix(FEATURE)): return false
		var n = data[key]
		if typeof(n) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(n) or n!=floorf(n) or n<0 or n>100: return false
		if key in ["capitals","other_wonders"] and n not in [0,100]: return false
	return true


func configure(data):
	water = data.get("water",{}).duplicate()
	overrides = data.get("visibility",{}).duplicate()
	mode = 1 if data.original else (2 if data.rows else 0)
	political = data.get("mask",political)
	entities = data.entities
	relations = data.get("relations",[]).duplicate(true)
	stack = data.get("stack","")
	lettering = data.get("lettering",{}).duplicate()
	subject = data.get("subject",{}).duplicate()


func level(key):
	if subject and key in ["activity","other_wonders"]: return 0
	if key in ANNUAL and mode==1: return 0
	if overrides.has(key): return int(overrides[key])
	if mode==0 and not subject and linked_features and not overrides.has("features"):
		if key=="features": return 100
		if key.begins_with(FEATURE): return 100 if linked_features.has(key.trim_prefix(FEATURE)) else 0
	if key=="other_wonders": return 100 if entities else 0
	if key in ["borders","capitals"] and not political: return 0
	if key.begins_with(FEATURE): return 100
	return SPEC[key][2 if mode>=2 or subject else 1]


func alpha(key):
	return level(key)*.01


func change(key,value):
	if value<0: overrides.erase(key)
	else: overrides[key] = int(value)


static func manual_level(key):
	if key=="features": return 70
	return SPEC[key][1] if SPEC.has(key) else 100


func toggle(key,on):
	change(key,manual_level(key) if on else 0)


func set_entities(on,mixed):
	# 兼容只有一个奇观开关的旧视图。首次分开切换时保留另一组的选择。
	if mixed and not overrides.has("other_wonders") and on!=entities:
		change("other_wonders",level("other_wonders"))
	entities = on
