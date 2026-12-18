extends RefCounted
## 库作品以值传递，应用一批作品前先验证完整草稿。
const CountryImport = preload("country_import.gd")
const L = preload("workshop_library.gd")
const S = L.Simulation
const K = S.Genesis
const Views = preload("res://map/view_library.gd")
const Layers = preload("res://map/view_settings.gd")
const Voice = preload("res://game/narrative/voice_pack.gd")
const Narrative = preload("res://game/narrative/narrative_pack.gd")
const Outline = preload("res://map/outline_space.gd")
const G = preload("res://map/tile_generator.gd")
const CATEGORIES = {
	"基础地块库":{"tile":"基础地块"},
	"地图库":{"space":"母图","partition_plan":"母图生成方案","fill":"地块填充方案","complete":"完整地图"},
	"种族库":{"people":"种族"},"国家库":{"nation":"国家"},
	"通用实体库":{"facility":"用地与设施","entity":"自定义实体","activity":"地区活动实体","wonder_def":"实体"},
	"通用特性库":{"trait_pack":"通用特性"},
	"文风库":{"voice":"引语与题记","narrative":"叙事包","pen":"国家译笔","accent":"种族口吻"}}

static func fork_country(d):
	var prior = d.id
	d.id = S.Packs.new_id()
	if d.has("genesis"): K.Pack.rename_holder(d.genesis,"country/"+prior,"country/"+d.id)


static func example(kind,panel):
	var initial = panel.menu.originals.keys()[0]
	match kind:
		"tile": return G.Types.natural()[0]
		"people": return {"name":"新种族","description":"","traits":[]}
		"nation":
			var c = S.Packs.builtin(initial)
			c.id = S.Packs.new_id()
			c.name = "新国家"
			return c
		"voice": return {"schema":2,"name":"新文风","lines":{}}
		"narrative": return Narrative.preset(initial)
		"pen": return {"skill":S.Packs.builtin(initial).get("national_pen","")}
		"accent": return {"skill":accents().keys()[0]}
		"entity","trait_pack":
			var p = K.Pack.blank()
			var m = K.A.define(p.defs,{"name":"魔力","type":"int","base":null})
			var rid = K.A.uuid()
			var tid = K.A.uuid()
			p.rules[rid] = {"name":"积蓄魔力","actions":[{"op":"add","attr":m,"expr":10}]}
			p.traits[tid] = {"name":"魔力","attrs":[m],"rules":[rid]}
			if kind=="entity": p.templates[K.A.uuid()] = {"kind":"entity","name":"新实体","traits":[tid]}
			return p
		"facility": return facilities(S.EntityCatalog.defaults()).front()
		"activity": return S.Packs.Behavior.fireflies()
		"wonder_def":
			var w = S.Wonders.blank()
			w.definitions["world_tree"] = S.Wonders.examples().world_tree
			return w
		"space","partition_plan":
			var data = panel._preset_plan(0)
			return {"key":data.key,"sea":data.sea,"regions":data.regions,"hills":data.hills}
		"fill":
			var recipe = {"version":1,"scope":"全图","types":{},"choices":{},"seed":0,"basis":"count"}
			for tile in G.Types.natural().slice(0,2):
				recipe.types[tile.id] = tile
				recipe.choices[tile.id] = G.defaults(tile)
			return recipe
		"complete":
			var plan = panel.defaults.duplicate(true)
			plan.merge(panel._preset_plan(0),true)
			return L.extract("map",plan,{})
		"labels": return {"labels":true,"places":true,"landmarks":true}
		"relations": return {"edge":"location","opacity":85,"color":"ffc779","enabled":true}
		"metric": return Layers.Metrics.preset("people")
		"view": return Views.presets()["农业观察"]
	return {}

static func issue(kind,d,panel):
	var reason = _definition_problem(kind,d,panel)
	if reason or kind not in ["people","nation","tile","fill","complete"] or not d.has("genesis"): return reason
	var payload = d.genesis
	reason = K.Pack.problem(payload)
	if reason: return reason
	var types = payload.get("tile_types",{})
	if kind=="tile":
		return "地块持有者编号不匹配" if payload.objects or types.keys()!=[d.id] else ""
	if kind=="fill":
		return "填充方案含无关地块" if payload.objects or not d.types.has_all(types.keys()) else ""
	if kind=="complete":
		var shape = d.get("fixed_map",{})
		var sites = _sites(shape)
		for key in payload.objects:
			if not key.begins_with("tile/") or not sites.has(key.trim_prefix("tile/")): return "局部属性引用了不存在的地区"
		if not shape.get("biomes",{}).get("types",{}).has_all(types.keys()): return "定稿中缺少地块"
		return ""
	var hosts = []
	if kind=="people": hosts.append("species/"+L.Species.key(d))
	else:
		hosts.append("country/"+d.id)
		for sid in S.Packs.Residents.profiles(d): hosts.append("species/"+sid)
	if types: return "作品含有无关地块"
	for key in payload.objects:
		if key not in hosts or payload.objects[key].kind!=key.get_slice("/",0): return "作品持有者编号不匹配"
	return ""


static func _definition_problem(kind,d,panel):
	if not d is Dictionary: return "作品应为对象"
	if kind in L.BOUND: return "专题图层与组合只能保存在所属世界"
	if kind=="complete" and d.has("blueprint"):
		if not d.get("fixed_map") is Dictionary: return "制作方案缺少定稿"
		d = d.duplicate()
		d.erase("blueprint")
	if kind=="complete" and d.has("view_layers"): return "完整地图不能带出世界图层"
	if kind=="world": return panel.presets.world_definition_problem(d.duplicate(true))
	if kind=="surface_feature": return preload("res://simulation/tiles/surface_features.gd").portable(d).error
	if kind=="tile": return G.Types.problem(d)
	if kind in ["people","nation","fill","complete"] and d.has("genesis"):
		var err = K.Pack.problem(d.genesis)
		if err: return err
		d = d.duplicate()
		d.erase("genesis")
	match kind:
		"people": return L.WorldSpecies.profile_problem(d)
		"nation":
			var error = CountryImport.label_problem(d)
			if error: return error
			return S.Packs.problem(d,panel.menu.originals.keys())
		"entity","trait_pack","kernel":
			var reason = K.Pack.problem(d)
			if reason: return reason
			for t in d.traits.values():
				if not t.has("style"): continue
				var style = t.style
				if not style is Dictionary or style.get("kind") not in ["pen","voice","accent"]: return "特性文风类型无效"
				var problem = issue(style.kind,style.get("data"),panel)
				if problem: return problem
			if kind!="kernel" and (d.objects or d.get("tile_types",{})): return "独立作品不能携带世界实例"
			if kind=="entity":
				if not d.templates or d.templates.get(d.get("primary",d.templates.keys()[0]),{}).get("kind")!="entity": return "缺少实体定义"
			return ""
		"activity":
			if not S.Packs.Behavior._fields(d,["entity_base"],["activity","deposit","contact","archive","birth","feedback"]): return "地区活动定义无效"
			return S.Packs.Behavior.problem(activity_trial(d))
		"facility": return S.EntityCatalog.problem(d)
		"wonder_def": return S.Wonders.problem(d)
		"voice": return Voice.problem(d)
		"accent": return "" if accents().has(d.get("skill")) else "种族口吻无效"
		"pen":
			if not S.Packs.pen_skills().has(d.get("skill")): return "译笔无效"
			return S.Packs.Design.problem(d.profile) if d.has("profile") else ""
		"narrative": return Narrative.validate(d)
		"complete": return L.problem("map",d,panel)
		"space","partition_plan":
			if d.keys().any(func(k):return k not in ["key","sea","hills","regions","fixed_map","outline"]): return "母图只能携带空间参数"
			if d.has("outline"):
				if d.has("fixed_map") or not Outline.polygon(d.outline): return "轮廓至少需要三个不交叉的点"
				d = d.duplicate()
				d.erase("outline")
			var plan = example("complete",panel)
			plan.merge(d,true)
			if d.has("fixed_map") and (kind!="space" or not d.fixed_map is Dictionary or d.fixed_map.has("biomes")): return "母图不能携带地块"
			return L.problem("map",plan,panel) if d.has_all(["key","sea","hills","regions"]) else "缺少空间参数"
		"fill":
			if d.has("groups") or d.get("basis") not in ["area","count"]: return "填充方案只按面积或地区数量分配"
			return G.problem(d)
	return "未知作品"

# 每件用地作品带齐建造条件等引用，定义顺序与原包一致。
static func facilities(pack):
	var result = []
	var rows = pack.get("definitions",[])
	var index = {}
	for row in rows: index[row.id] = row
	for row in rows:
		var required = {}
		var pending = [row.id]
		while pending:
			var key = pending.pop_back()
			if required.has(key): continue
			required[key] = true
			var part = index[key]
			pending.append_array(part.get("overlap",[]))
			for field in ["requires","nearby","excludes"]:
				pending.append_array(part.get("when",{}).get(field,[]))
		var definitions = rows.filter(func(d):return required.has(d.id))
		result.append({"format":S.EntityCatalog.FORMAT,"name":row.name,"definitions":definitions.duplicate(true)})
	return result


static func _merge_facility(plan,d):
	var pack = plan.get("entities",{})
	if not pack:
		plan.entities = d
		return ""
	var existing = {}
	for item in pack.definitions: existing[item.id] = item
	for item in d.definitions:
		if not existing.has(item.id): pack.definitions.append(item)
		elif existing[item.id]!=item: return "用地与设施编号冲突 · "+item.name
	return S.EntityCatalog.problem(pack)


static func activity_trial(d):
	var country = {"id":"trial","name":"试验","stats":{"pop":1,"tech":1,"rule":1,"culture":1}}
	country.entity_rules = S.Packs.Behavior.attach({},d)
	return S.Packs.Behavior.from_country(country)


static func accents():
	var choices = {}
	for key in L.Species.library:
		var item = L.Species.library[key]
		if item.effect=="narrative": choices[key] = item.name
	return choices


static func apply_accent(plan,host,skill):
	for id in plan.get("world_species",{}):
		var profile = plan.world_species[id].profile.duplicate(true)
		if "species/"+L.Species.key(profile)!=host: continue
		var tags = profile.get("组合",{}).get("技能",{})
		for key in accents():
			profile.traits.erase(key)
			tags.erase(key)
		profile.traits.append(skill)
		var result = L.WorldSpecies.put(plan,id,profile)
		if result.has("error"): return result.error
		return ""
	return "请选择已有种族"


static func _sites(frozen):
	var sites = frozen.get("biomes",{}).get("sites",{}).duplicate()
	for row in frozen.get("locations",[]): sites.get_or_add(row[0],"")
	return sites


static func fill_recipe(biomes,program):
	var d = {"version":1,"scope":"全图","types":{},"choices":{},"seed":0,"basis":"count"}
	for id in biomes.types:
		var count = biomes.sites.values().count(id)
		if count==0: continue
		d.types[id] = biomes.types[id].duplicate(true)
		d.choices[id] = G.defaults(biomes.types[id])
		d.choices[id].weight = clampi(roundi(100.0*count/biomes.sites.size()),1,100)
	var attached = K.Pack.extract_map(program,biomes.sites,false)
	if attached.get("tile_types",{}): d.genesis = attached
	return d


static func map_stamp(d):
	return JSON.stringify(K.Pack._json_value([d.key,d.fixed_map,d.get("attributes",{})]),"",true,true).sha256_text()


static func recipe_for(d):
	var b = d.get("blueprint",{})
	if not b is Dictionary or b.get("stamp")!=map_stamp(d) or b.get("key")!=d.key: return {}
	var recipe = b.get("recipe")
	if not recipe is Dictionary or not recipe.has("groups") or G.problem(recipe): return {}
	if recipe.groups.total!=d.regions: return {}
	return recipe.duplicate(true)


static func complete_map(plan,shape,with_recipe=false):
	var data = {}
	for key in L.MAP:
		if key not in ["generator","relief","terrain_edits","fixed_map","view_layers"] and plan.has(key):
			data[key] = plan[key]
	data.fixed_map = shape.frozen.duplicate(true)
	if with_recipe and plan.get("generator",{}).has("groups"):
		data.blueprint = {"key":data.key,"stamp":map_stamp(data),"recipe":plan.generator.duplicate(true)}
	var attached = K.Pack.extract_map(plan.get("genesis",{}),_sites(data.fixed_map))
	if attached.objects or attached.get("tile_types",{}) or attached.defs: data.genesis = attached
	return data


static func owned(value,host,program,plan={}):
	if plan and host.begins_with("country/"): value = CountryImport.describe(value,plan)
	var part = K.Pack.extract(program,host)
	if host.begins_with("country/") and program:
		for sid in S.Packs.Residents.profiles(value):
			var resident = K.Pack.extract(program,"species/"+sid)
			for table in K.Pack.TABLES: part[table].merge(resident[table])
			if resident.objects: part.units = resident.units
	if not part.objects and not part.get("tile_types",{}): return value
	return value.merged({"genesis":part},true)


static func check_targets(plan,panel,map=null):
	var visual_issue = preload("res://map/real_view.gd").check(plan)
	if visual_issue: return visual_issue
	var local = plan.get("local_views",{})
	if not Views.valid_local(local): return "本世界的图层格式无效"
	var rows = local.get("metric",{}).values()
	for combination in local.get("view",{}).values(): rows.append_array(combination.rows)
	var missing = Views.missing_attribute(rows,plan.get("genesis",{}).get("defs",{}))
	if missing: return missing
	var issue_text = Views.missing_attribute(plan.get("view_layers",{}).get("rows",[]),plan.get("genesis",{}).get("defs",{}))
	if issue_text: return issue_text
	if not plan.has("genesis"): return ""
	var p = plan.genesis
	var known = {"world":true}
	for cid in plan.get("bundled",{}): known["country/"+cid] = true
	for row in plan.get("world_species",{}).values(): known["species/"+L.Species.key(row.profile)] = true
	for id in p.objects:
		if p.objects[id].kind in ["entity","relation"]: known[id] = true
	var types = plan.get("world_tiles",{}).merged(plan.get("generator",{}).get("types",{}))
	for group in plan.get("generator",{}).get("groups",{}).get("rows",[]): known["group/"+group.id] = true
	if plan.has("fixed_map"):
		var shape = plan.fixed_map
		for row in shape.locations: known["tile/"+str(row[0])] = true
		for group in shape.get("scale_data",{}).get("groups",[]): known["group/"+group[0]] = true
		types.merge(shape.get("biomes",{}).get("types",{}))
	elif not plan.get("map_pending",false):
		if not map and panel.map_ready: map = panel.sample
		if map:
			for tid in map.land: known["tile/"+tid] = true
			for cell in map.cells.values():
				if cell.has("group_id"): known["group/"+cell.group_id] = true
	for tid in types: known["type/"+tid] = true
	for key in p.objects:
		var h = p.objects[key]
		if h.kind in ["country","species","tile","world"]:
			if not known.has(key) or key.get_slice("/",0)!=h.kind: return "持有者不存在 · "+key
	for rule in p.rules.values():
		var q = rule.get("select",{})
		if q.has("id") and not known.has(q.id): return "找不到指定对象 · "+q.id
	for template in p.templates.values():
		if template.kind!="relation": continue
		for id in [template.from,template.to]:
			if id not in ["self","target"] and not known.has(id): return "关系模板端点不存在 · "+id
	return ""


# 素材库、文件批量导入共用这一步。仅操作本次导入的临时草稿。
static func stage_nations(plan,items,panel):
	var countries = plan.get_or_add("bundled",{})
	for item in items:
		var err = issue("nation",item,panel)
		if err: return err
		if countries.has(item.id): return "国家编号重复 · "+item.name
		if countries.size()>=512: return "世界国家库最多可保存 512 国。"
		if CountryImport.new(plan,[item]).rows: return "请先核对「"+item.name+"」的能力与产业。"
		var c = item.duplicate(true)
		c.erase("import_labels")
		if c.has("genesis"):
			var owners = ["country/"+c.id]
			for sid in S.Packs.Residents.profiles(c): owners.append("species/"+sid)
			err = L.WorldSpecies.References.attach(plan,c.genesis,owners)
			if err: return err
			c.erase("genesis")
		countries[c.id] = c
	var conflict = L.WorldSpecies.collect(plan,countries)
	if conflict: return conflict
	return check_targets(plan,panel)


static func apply(panel,kind,items,host):
	if kind in L.BOUND: return "图层与组合仅限所属世界"
	if kind=="complete" and items.any(func(d):return d is Dictionary and (d.has("view_layers") or d.has("real_view") or d.has("local_views"))):
		return "旧地图附带世界图层，请使用母图或填充方案"
	var plan = panel.frozen_draft().duplicate(true)
	if kind=="nation":
		var problem = stage_nations(plan,items,panel)
		if not problem: panel._fill(plan)
		return problem
	for item in items:
		var d = item.duplicate(true)
		if kind=="complete": d.erase("blueprint")
		var err = issue(kind,d,panel)
		if err: return err
		if kind in ["people","tile","fill","complete"] and d.has("genesis"):
			var payload = d.genesis
			d.erase("genesis")
			if kind=="people":
				err = L.WorldSpecies.References.attach(plan,payload,["species/"+L.Species.key(d)])
				if err: return err
			elif kind=="tile":
				if payload.objects or payload.get("tile_types",{}).keys()!=[d.id]: return "地块持有者编号不匹配"
			elif kind=="fill":
				if payload.objects or not d.types.has_all(payload.get("tile_types",{}).keys()): return "填充方案只能携带所用地块的定义"
			elif kind=="complete":
				var sites = _sites(d.get("fixed_map",{}))
				for key in payload.objects:
					if not key.begins_with("tile/") or not sites.has(key.trim_prefix("tile/")): return "局部属性引用了不存在的地区"
			if kind!="people":
				var joined = K.Pack.merge_pack(plan.get("genesis",K.Pack.blank()),payload)
				if joined.error: return joined.error
				plan.genesis = joined.pack
		match kind:
			"kernel": plan.genesis = d.duplicate(true)
			"entity","trait_pack":
				var merged = K.Pack.merge_pack(plan.get("genesis",K.Pack.blank()),d)
				if merged.error: return merged.error
				var p = merged.pack
				if kind=="trait_pack":
					var h
					if host.begins_with("type/"):
						h = p.get_or_add("tile_types",{}).get_or_add(host.trim_prefix("type/"),{"kind":"tile"})
					else: h = p.objects.get_or_add(host,{"kind":host.get_slice("/",0)})
					for tid in d.get("mounts",d.traits.keys()):
						if tid in h.get("traits",[]): return "该对象已拥有此特性"
						h.get_or_add("traits",[]).append(tid)
				err = K.Pack.problem(p)
				if err: return err
				plan.genesis = p
				if kind=="trait_pack":
					for tid in d.get("mounts",d.traits.keys()):
						var style = d.traits[tid].get("style",{})
						if not style: continue
						if style.kind=="accent":
							err = apply_accent(plan,host,style.data.skill)
							if err: return err
						else:
							var cid = host.trim_prefix("country/")
							if not plan.bundled.has(cid): return "该特性的文风需要国家持有者"
							if style.kind=="voice": plan.bundled[cid].voice = style.data.duplicate(true)
							else: S.Packs.Design.assign(plan.bundled[cid],style.data)
			"accent":
				err = apply_accent(plan,host,d.skill)
				if err: return err
			"people":
				var result = L.WorldSpecies.put(plan,"",d)
				if result.has("error"): return result.error
			"voice","pen":
				var cid = host.trim_prefix("country/")
				if not plan.bundled.has(cid): return "请选择国家"
				if kind=="pen": S.Packs.Design.assign(plan.bundled[cid],d)
				else: plan.bundled[cid].voice = d.duplicate(true)
			"narrative":
				var cid = host.trim_prefix("country/")
				if not plan.bundled.has(cid): return "请选择国家"
				return Narrative.apply(cid,d)
			"surface_feature":
				return "请在基础地块的特性页装配地块特性。"
			"tile":
				if plan.get_or_add("world_tiles",{}).has(d.id): return "地块已存在"
				plan.world_tiles[d.id] = d.duplicate(true)
			"facility":
				err = _merge_facility(plan,d)
				if err: return err
			"activity":
				var cid = host.trim_prefix("country/")
				if not plan.bundled.has(cid): return "请选择地区活动实体所属国家"
				var c = plan.bundled[cid]
				c.entity_rules = S.Packs.Behavior.attach(c.get("entity_rules",{}),d)
				err = S.Packs.problem(c,panel.menu.originals.keys())
				if err: return err
			"wonder_def":
				var w = plan.get_or_add("wonders",S.Wonders.blank())
				for id in d.definitions:
					if w.definitions.has(id): return "实体编号重复"
					w.definitions[id] = d.definitions[id].duplicate(true)
			"fill":
				if panel.map_pending: return "请先选用母图"
				if not panel.map_ready: return "请等待地图生成"
				var layout = G.generate(panel.sample,d)
				if layout.has("error"): return layout.error
				plan.fixed_map = panel.sample.space_copy()
				for field in ["relief","terrain_edits"]: plan.erase(field)
				plan.generator = d.duplicate(true)
			"space","partition_plan","complete":
				if kind=="complete":
					var types = d.get("fixed_map",{}).get("biomes",{}).get("types",{})
					err = panel.WorldTiles.collect(plan.get_or_add("world_tiles",{}),{"types":types})
					if err: return err
				if d.has("outline"):
					d.fixed_map = Outline.generate(d.key,d.outline,int(d.regions))
					if d.fixed_map.has("error"): return d.fixed_map.error
					d.erase("outline")
				for k in ["fixed_map","relief","attributes","generator","terrain_edits","capitals","origins","map_pending"]: plan.erase(k)
				plan.merge(d.duplicate(true),true)
	var conflict = panel.WorldTiles.conflict(plan.get("world_tiles",{}),plan.get("generator",{}))
	if conflict: return conflict
	conflict = L.WorldSpecies.conflict(plan.get("world_species",{}),plan.bundled)
	if conflict: return conflict
	conflict = L.WorldSpecies.collect(plan,plan.bundled)
	if conflict: return conflict
	if plan.has("genesis") or plan.has("view_layers") or plan.has("real_view") or plan.has("world_tiles"):
		var map = null
		if kind in ["space","partition_plan","complete"] and not plan.has("fixed_map"):
			map = panel._build_data(panel._spec(plan,plan.key))
			if map.shape_error: return map.shape_error
		var issue_text = check_targets(plan,panel,map)
		if issue_text: return issue_text
	panel._fill(plan)
	return ""


static func mount(program,host,items):
	var p = program.duplicate(true) if program else K.Pack.blank()
	for incoming in items:
		var joined = K.Pack.merge_pack(p,incoming)
		if joined.error: return joined
		p = joined.pack
		var h
		if host.begins_with("type/"):
			h = p.get_or_add("tile_types",{}).get_or_add(host.trim_prefix("type/"),{"kind":"tile"})
		elif host.begins_with("template/"):
			h = p.templates[host.trim_prefix("template/")]
		else: h = p.objects.get_or_add(host,{"kind":host.get_slice("/",0)})
		for tid in incoming.get("mounts",incoming.traits.keys()):
			if tid in h.get("traits",[]): return {"error":"该对象已拥有此特性"}
			h.get_or_add("traits",[]).append(tid)
	return {"pack":p,"error":K.Pack.problem(p)}
