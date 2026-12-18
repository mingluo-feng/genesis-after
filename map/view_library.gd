extends RefCounted
## 视图组合随世界保存。指标保存完整副本。
const Metrics = preload("res://map/map_metrics.gd")
const Settings = preload("res://map/view_settings.gd")


static func defaults():
	return Settings.defaults()


static func presets():
	var natural = defaults()
	natural.merge({"mask":false,"strength":55.})
	natural.entities = false
	natural.labels = false
	var farm = Metrics.preset("fields")
	farm.opacity = 50
	var roads = Metrics.preset("road")
	roads.opacity = 55
	roads.low = "ebf4ff"
	roads.high = "183378"
	var theme = natural.merged({"landmarks":false},true)
	var countries = theme.merged({"labels":true,"visibility":{"borders":75}},true)
	return {"自然景观":natural,"政治地图":natural.merged({"mask":true,"entities":true,"labels":true},true),
		"国家人口":countries.merged({"rows":[Metrics.preset("nation/pop")]},true),
		"国家存粮":countries.merged({"rows":[Metrics.preset("nation/food")]},true),
		"实体分布":theme.merged({"subject":{"target":"auto","mode":"distribution"}}),
		"实体活动":theme.merged({"subject":{"target":"auto","mode":"activity"}}),
		"遗留物分布":theme.merged({"subject":{"target":"country","mode":"deposits"}}),
		"地图实体分布":theme.merged({"subject":{"target":"wonder","mode":"distribution"}}),
		"地表要素密度":theme.merged({"rows":[Metrics.preset("feature_density")]},true),
		"洼地水深":theme.merged({"rows":[Metrics.preset("depth")]},true),
		"林冠变化":theme.merged({"rows":[Metrics.preset("canopy")]},true),
		"农业观察":natural.merged({"rows":[Metrics.preset("water"),farm]},true),
		"人口与道路":natural.merged({"rows":[Metrics.preset("people"),roads],"mask":true,"strength":0.},true),
		"源石覆盖":natural.merged({"rows":[Metrics.preset("feature/originium").merged({"curve":"highlight"})],"landmarks":false},true),
		"地表要素":natural.merged({"landmarks":false,"visibility":{"textures":25,"features":100,
			"rivers":0,"fields":0,"pools":0,"settlements":0,"activity":0}},true),
		"水文观察":natural.merged({"rows":[Metrics.preset("pool")],"visibility":{"rivers":100}},true)}


static func valid(data):
	if not data is Dictionary: return false
	if not data.get("mask") is bool: return false
	var strength = data.get("strength")
	if typeof(strength) not in [TYPE_FLOAT,TYPE_INT] or not (strength>=0 and strength<=100): return false
	var settings = data.duplicate()
	for key in ["mask","strength"]: settings.erase(key)
	return Settings.valid(settings)


static func missing_attribute(rows,defs):
	for row in rows:
		if not row is Dictionary or not row.get("source") is String or not row.source.begins_with("attr/"): continue
		var key = row.source.trim_prefix("attr/")
		if not defs.has(key) or defs[key].type not in ["int","real"]: return "图层缺少数值属性 · "+key
	return ""


static func valid_local(items):
	if not items is Dictionary or items.size()>2: return false
	for kind in items:
		if kind not in ["view","metric"] or not items[kind] is Dictionary or items[kind].size()>32: return false
		for title in items[kind]:
			if not title is String or not title.strip_edges() or title.length()>24: return false
			var d = items[kind][title]
			if not (valid(d) if kind=="view" else Metrics.valid(d)): return false
	return true

static func signature(data):
	# JSON 中 1 和 1.0 表示同一强度。
	return JSON.stringify(JSON.parse_string(JSON.stringify(data)))
