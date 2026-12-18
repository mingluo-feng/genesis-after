extends RefCounted
## 只汇总传入世界的属性。地块提供定义，分布和库存由实际地图决定。
const Library = preload("res://game/world/workshop_library.gd")
const Types = preload("res://simulation/tiles/tile_types.gd")
const Links = preload("res://simulation/tiles/habitat/resource_links.gd")
const Habitat = preload("res://simulation/tiles/habitat/habitat.gd")
var entries = {}
var source_counts = {}
var uses = {}
var issues = []
var issues_by_species = {}
var identifier = RegEx.create_from_string("^"+Links.Formula.IDENT+"$")


func _init(plan):
	var selected = plan.get("generator",{}).get("types",{})
	var tiles = plan.get("world_tiles",{}).merged(selected)
	for id in tiles:
		var tile = tiles[id]
		var source = tile.name+(" · 未分布" if not selected.has(id) else "")
		_initial(tile.attributes,source)
		for layer in tile.get("features",[]):
			_initial(layer.attributes,source+" / "+layer.name)
	# 按首次提供定义的来源计数，同名属性的所有来源仍在明细中列出。
	source_counts["地块与要素"] = entries.size()
	_fields(plan.get("attributes",{}),"地图局部初值")
	source_counts["地图初值"] = entries.size()-source_counts["地块与要素"]
	var before_laws = entries.size()
	var laws = plan.get("tile_laws",{})
	if laws:
		for f in laws.fields:
			if f.name==Types.MARKER: continue
			var key = f.name.trim_prefix(Links.PREFIX)
			# 同名地图存量优先。带图_的法则字段直接决定该库存能否扣减。
			if entries.has(key) and not f.name.begins_with(Links.PREFIX): continue
			var stock = Links.consumable(f,laws.get("outputs",{}))
			_add(key,"地块法则",stock)
			if entries.has(key): entries[key].stock = stock
		if laws.get("outputs",{}).has("树量"):
			for key in ["林冠千分比","草被千分比"]: _add(key,"林草演替 · 当年预报（‰）",false)
		if laws.get("outputs",{}).has("洼地底高"):
			_add("积水深度","内陆洼地 · 当年预报（毫米）",false)
		source_counts["地块法则"] = entries.size()-before_laws
	elif plan.get("native_attributes",true):
		for key in Types.P.ROLES:
			if not entries.has(key): _add(key,"原生地表 · 环境属性",false)
		source_counts["环境属性"] = entries.size()-before_laws
		for key in Types.P.REPORTS:
			if not entries.has(key): _add(key,"原生地表 · 统计指标",false)
		source_counts["统计指标"] = entries.size()-before_laws-source_counts["环境属性"]
	var direct = entries.keys()
	for target in plan.get("resource_links",{}):
		var source = plan.resource_links[target].source
		if not entries.has(target) and source in direct:
			_add(target,"本世界关联 · "+source,entries[source].stock)
	source_counts["属性关联"] = entries.size()-direct.size()
	for item in plan.get("world_species",{}).values():
		_track(item.profile)


func _initial(values,source):
	for key in values:
		_add(key,source+" · 初值 "+Links.number(values[key]),true)


func _track(profile):
	var data = preload("res://simulation/species/composition.gd").environment(profile)
	for key in Habitat.tile_keys(data):
		_use(key.trim_prefix(Habitat.TILE),profile.name,"耐受")
	for key in data.get("minimums",{}).merged(data.get("consumption",{})):
		_use(key,profile.name,"年耗" if data.get("consumption",{}).get(key,0)>0 else "需求")
	var index = 0
	for rule in data.get("responses",[]):
		index += 1
		for c in Habitat.Responses.conditions(rule):
			if not Habitat.Responses.is_species(c): _use(c.field,profile.name,"响应 %d" % index)


func _use(key,title,kind):
	var text = title+" · "+kind
	if text in uses.get_or_add(key,[]): return
	uses[key].append(text)
	var issue = ""
	if not entries.has(key): issue = text+" 缺少「"+key+"」"
	elif kind=="年耗" and not entries[key].stock: issue = text+" 不能消耗只读的「"+key+"」"
	if issue:
		issues.append(issue)
		issues_by_species.get_or_add(title,[]).append(issue)


func first_active_issue(countries):
	if not issues: return ""
	for country in countries.values():
		for profile in Library.Simulation.Packs.Residents.profiles(country).values():
			if issues_by_species.has(profile.name): return issues_by_species[profile.name][0]
	return ""


func source_summary():
	var lines = []
	if source_counts.has("环境属性"):
		lines.append("原生地表　环境属性 %d · 统计指标 %d" % [source_counts["环境属性"],source_counts["统计指标"]])
	var extra = []
	for key in ["地块与要素","地图初值","地块法则","属性关联"]:
		if source_counts.get(key,0): extra.append("%s %d" % [key,source_counts[key]])
	if extra: lines.append(" · ".join(extra))
	return "\n".join(lines) if lines else "暂无世界属性。"


func report():
	var lines = []
	if issues: lines.append("需要检查\n"+"\n".join(issues)+"\n")
	for key in entries:
		var item = entries[key]
		lines.append("%s　·　%s\n%s" % [key,"可消耗" if item.stock else "只读","、".join(item.sources)])
		if uses.has(key): lines.append("使用者　"+"、".join(uses[key]))
		lines.append("")
	return "\n".join(lines)


func _fields(fields,origin):
	if not fields is Dictionary: return
	for key in fields: _add(key,origin,true)


func _add(key,origin,stock):
	if not key is String or key.length()>12 or not identifier.search(key): return
	var item = entries.get_or_add(key,{"sources":[],"stock":false})
	if origin not in item.sources: item.sources.append(origin)
	item.stock = stock or item.stock
