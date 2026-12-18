extends RefCounted
## 可移植的开局。只读取数据，重建并核对开局后才允许替换草稿。
const Library = preload("res://game/world/workshop_library.gd")
const Sim = Library.Simulation
const FORMAT = "genesis-world-3"
const MAX_BYTES = 128 * 1024 * 1024
const VERSIONS = {"rules":Sim.REGIONAL,"surface":Sim.SurfaceCycle.VERSION,
	"nutrition":Sim.Regional.Nutrition.VERSION,"map":Sim.RegionWorld.FORMAT}


static func capture(panel,plan):
	var roster = panel.participants(plan)
	# 完整国家库随世界流转，只有 roster 中的国家参与开局校验和模拟。
	var data = Library.extract("world",plan,roster)
	if not data.has("bundled"): data.bundled = roster.duplicate(true)
	if not data.has("auto_policy"): data.auto_policy = Sim.Automatic.defaults()
	# 空白起步的作品沿用模拟的默认地表，不把自动生成的字段转为作者声明的属性。
	if not data.get("map_pending",false) and not data.has("tile_laws") and data.get("native_attributes",true):
		var tiles = panel.tile_editor
		data.tile_laws = tiles.unbind_fields(tiles.Native.build(panel.sample),panel.sample,{})
	return data


static func species_for(roster):
	var profiles = {}
	for cid in roster:
		var country = roster[cid]
		var custom = Sim.Packs.Residents.profiles(country)
		var people = Sim.Packs.Residents.weights(country)
		for id in people:
			if custom.has(id): profiles[id] = custom[id]
			elif Sim.Packs.SPECIES.has(id): profiles[id] = Sim.Packs.Species.builtin(id,Sim.Packs.SPECIES[id].name)
	return profiles


static func snapshot(panel,plan,opening=""):
	var data = capture(panel,plan)
	Library.Openings.remember(data,panel._spec(plan,plan.key),panel.openings.chosen.get("opening",""))
	return {"format":FORMAT,"versions":VERSIONS.duplicate(),"opening":opening,
		"data":Library.Openings.pack(data),"species":species_for(panel.participants(plan)).duplicate(true)}


static func export_world(path,panel):
	var plan = panel.frozen_draft()
	if plan.get("map_pending",false):
		var empty = snapshot(panel,plan)
		empty.draft = true
		return write(path,empty)
	if panel.trial_button.disabled and not panel.transfer.export_button.disabled and panel.preview_matches(plan):
		var draft = snapshot(panel,plan)
		draft.draft = true
		return write(path,draft)
	var world = panel.prepare_world(plan)
	if not world: return "请等待预览完成并检查开局设定"
	return write(path,snapshot(panel,plan,world.journal.world))


static func write(path,package):
	if not path.to_lower().ends_with(".world"): return "请选择 .world 文件名"
	if package.data.bundled.size()>512: return "世界包最多支持 512 个国家"
	var issue = Library.Openings.unpack(package.data.duplicate())
	if issue: return issue
	var payload = JSON.stringify(package,"",false,true).to_utf8_buffer()
	if payload.size()>MAX_BYTES: return "世界包超过 128 MiB，请减少自定义图片或国家"
	var temp = path+"."+Crypto.new().generate_random_bytes(8).hex_encode()+".tmp"
	var file = FileAccess.open(temp,FileAccess.WRITE)
	if not file: return "无法写入所选目录"
	var ok = file.store_buffer(payload)
	file.flush()
	ok = ok and file.get_error()==OK
	file.close()
	if ok and DirAccess.rename_absolute(temp,path)==OK: return ""
	DirAccess.remove_absolute(temp)
	return "导出失败，请检查磁盘空间和文件权限"


static func read(path,panel):
	var file = FileAccess.open(path,FileAccess.READ)
	if not file: return {"error":"无法打开世界包"}
	if file.get_length()>MAX_BYTES: return {"error":"世界包超过 128 MiB"}
	var json = JSON.new()
	if json.parse(file.get_as_text())!=OK:
		return {"error":"世界包内容损坏，请检查第 %d 行" % (json.get_error_line()+1)}
	file.close()
	return inspect(json.data,panel)


# 批量交换的是世界库原稿。未定稿的世界也必须可重新编辑，且所有引用有效。
static func catalog_problem(data,panel):
	if not data.get("bundled") is Dictionary or data.bundled.size()>512: return "世界国家清单无效"
	var plan = data.duplicate(true)
	var error = panel.presets.world_problem(plan)
	if not error: error = preload("works.gd").check_targets(plan,panel)
	if not error: error = Library.Openings.unpack(Library.Openings.pack(plan))
	return error


static func inspect(package,panel):
	if not package is Dictionary or package.get("format") !=FORMAT: return {"error":"无法识别世界包"}
	if package.get("versions")!=VERSIONS:
		return {"error":"世界包与本机模拟版本不兼容，当前为 %s / %s" % [VERSIONS.rules,VERSIONS.surface]}
	var data = package.get("data")
	if not data is Dictionary or not data.get("bundled") is Dictionary: return {"error":"缺少世界资料"}
	data = data.duplicate()
	data.bundled = data.bundled.duplicate()
	var migration = Library.Openings.unpack(data)
	if migration: return {"error":migration}
	migration = Sim.convert_world(data)
	if migration: return {"error":migration}
	return _verify(package,data,panel)


static func _verify(package,data,panel):
	if not data.has_all(["bundled","auto_policy","resource_mode"]): return {"error":"缺少国家、法则或适配方案"}
	if data.has("map_pending"):
		if data.map_pending!=true or package.get("draft")!=true or package.get("opening")!="" or data.has("fixed_map"): return {"error":"空白世界标记无效"}
		var error = panel.presets.world_problem(data)
		if error: return {"error":error}
		error = preload("works.gd").check_targets(data,panel)
		if error: return {"error":error}
		return {"data":data,"ready":false}
	if not data.has("tile_laws") and data.get("native_attributes",true)!=false:
		return {"error":"缺少地块法则"}
	var map_plan = {}
	for key in data:
		if key in Library.MAP: map_plan[key] = data[key]
		elif key not in Library.WORLD_FIELDS and key not in ["bundled","roster","spacing","stock","speed","pause",
				"player","manual","variant","capitals","origins","resource_links","resource_mode","profile","world_species","world_tiles","wonders","collection","native_attributes"]:
			return {"error":"未知的世界设定 · "+key.left(20)}
	var issue = Library.problem("map",map_plan,panel)
	if issue!="": return {"error":"地图 · "+str(issue)}
	if data.key.strip_edges()!=data.key or data.key.strip_escapes()!=data.key: return {"error":"世界种子无效"}
	var map = panel._build_data(panel._spec(data,data.key),data.get("terrain_edits",{}))
	if map.shape_error: return {"error":map.shape_error}
	if map.frozen.locations.size()!=int(data.regions): return {"error":"地图无法生成足够的陆地区域"}
	if data.has("generator"):
		var layout = panel.tile_editor.Generator.generate(map,data.generator)
		if layout.has("error"): return layout
		map = map.with_distribution(layout,data.get("attributes",{}))
		if map.shape_error: return {"error":map.shape_error}
	issue = Library.problem("world",data,panel,map)
	if issue!="": return {"error":"世界设定 · "+str(issue)}
	issue = preload("works.gd").check_targets(data,panel,map)
	if issue: return {"error":issue}
	var ordered = {}
	for cid in data.roster:
		if not cid is String or ordered.has(cid) or not data.bundled.has(cid): return {"error":"参演顺序与包内国家不匹配"}
		ordered[cid] = data.bundled[cid]
	for cid in data.get("capitals",{}):
		if not ordered.has(cid) or not Sim.Packs.needs_capital(ordered[cid]):
			return {"error":"首都必须属于参演的领土国家"}
	if not map.land.has_all(data.get("terrain_edits",{}).keys()): return {"error":"地形覆盖引用未知地区"}
	for field in data.get("attributes",{}):
		if not map.land.has_all(data.attributes[field].keys()): return {"error":field+"引用未知地区"}
	for key in ["sea","hills","strength","spacing"]:
		if not is_finite(data[key]) or data[key]!=floor(data[key]): return {"error":"开局参数应为整数"}
	if data.get("variant","single") not in ["single","ruling"]:
		return {"error":"种族配置无效"}
	var profiles = species_for(ordered)
	if JSON.stringify(package.get("species"))!=JSON.stringify(JSON.parse_string(JSON.stringify(profiles))):
		return {"error":"包内种族与国家居民或本机基础种族版本不一致"}
	for cid in data.get("origins",{}):
		if not ordered.has(cid) or Sim.Packs.needs_capital(data.bundled[cid]) or not map.index.has(data.origins[cid]):
			return {"error":"实体国家的起始位置无效"}
	var report = {}
	var world = panel._compose_world(data,map,ordered,report)
	if not world: return {"error":report.error if report.get("error") else "请检查地图、选址、物资和地块法则"}
	if package.has("draft"):
		var settled = ordered.values().filter(Sim.Packs.needs_capital).size()
		if package.draft!=true or package.get("opening")!="" or (settled>0 and settled<=world.capacity):
			return {"error":"开局资料与世界草稿标记不符"}
		return {"data":data,"ready":false}
	if not data.roster and not world.has_wonders(): return {"error":"开局世界包缺少参演国家"}
	if not world.configure(ordered): return {"error":"国家名单、首都或法则无法用于此地图"}
	world.start(data.key)
	if world.journal.world!=package.get("opening"):
		return {"error":"重建的开局与导出时不一致，请检查世界包及游戏数据版本"}
	return {"data":data}
