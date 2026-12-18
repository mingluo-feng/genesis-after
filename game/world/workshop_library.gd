extends RefCounted
## 工坊与世界共用文件读写。世界保存完整作品副本及其开局方案。
const WORLD_VERSION = 5
# 独立作品共享可引用属性。世界包的定义仅在该世界的草稿中可见。
const DEFINITION_SOURCES = ["trait_pack","tile","people","nation","entity","complete","fill"]
const MAP_WORKS = ["space","partition_plan","complete","fill"]
const SHARED = MAP_WORKS + ["world","tile","surface_feature","relief","people","nation","entity","activity","facility","wonder_def","trait_pack","voice","narrative","pen","accent"]

static func version(kind):
	if kind=="world": return WORLD_VERSION
	return 2 if kind in MAP_WORKS else 1
const ROOT = "user://workshop/"
const SPEEDS = [1,2,4]
const WorldSpecies = preload("res://game/world/world_species.gd")
const Profile = preload("res://game/world/world_profile.gd")
const Species = preload("res://simulation/species/species_profile.gd")
const Simulation = preload("res://simulation/core/simulation.gd")
const Openings = preload("res://game/world/opening_plans.gd")
const LOCAL = ["map","generator","partition","wonder","groups","distribution","opening"]
const BASE = ["key","regions","hills","sea","mask","strength","terrain_edits","relief"]
const BOUND = ["metric","view","labels","relations"]
const MAP = ["fixed_map","key","regions","hills","sea","mask","strength","terrain_edits","attributes","generator","relief","naming","view_layers"]
const WORLD_FIELDS = ["real_view","local_views","basis","production","genesis","entities","habitat","tile_laws","evolution_traits","auto_policy","civil_laws","resource_allocation","resource_links","resource_mode"]


static func store_local(collection,kind,title,data):
	if kind not in LOCAL: return "此项目不属于世界方案。"
	if title.is_empty() or title.length()>24 or title.strip_escapes()!=title: return "名称请填 1 至 24 字"
	var items = collection.get_or_add(kind,{})
	if items.has(title): return "本世界已有同名方案，请换个名称。"
	items[title] = JSON.parse_string(JSON.stringify(data,"",false,true))
	return ""


static func base_map(data):
	var result = {}
	for key in BASE:
		if data.has(key): result[key] = data[key]
	return result


static func drawing_problem(kind,data):
	if kind=="tile" and data is Dictionary and data.has("drawing"):
		if not data.drawing is Dictionary or not data.drawing.has("visual") or not preload("res://map/visual_material.gd").valid(data.drawing.visual):
			return "地块地貌配方无效，请先转换作品"
	if kind in ["world","complete","fill"] and data is Dictionary:
		var issue = preload("res://map/real_view.gd").check(data)
		if issue: return issue
	if kind in BOUND: return "图层与组合只能保存在所属世界"
	if kind in LOCAL or kind in ["species","country","rules","trial"]: return "请保存到所属世界。"
	if kind not in SHARED: return "作品分类无效"
	if kind in ["world","complete"] and data is Dictionary and data.has("surface"): return "地图包含无效字段"
	if kind=="complete" and data is Dictionary and (data.has("view_layers") or data.has("real_view") or data.has("local_views")): return "独立地图不能携带世界图层"
	return ""


static func save(kind,title,data,replace_id="",previous="",info={}):
	var drawing_issue = drawing_problem(kind,data)
	if drawing_issue: return drawing_issue
	if kind=="world" and not data.get("collection",{}) is Dictionary: return "世界内容库格式无效。"
	if kind=="world" and not data.get("bundled") is Dictionary: return "世界缺少国家定义。"
	if kind=="world":
		if data.get("collection",{}).has("rules") or data.get("collection",{}).has("trial"): return "请先转换旧世界"
		var issue = Openings.problem(data.get("collection",{}).get("opening",{}),data.bundled)
		if issue: return issue
	if not valid_title(title): return "作品名称请填 1 至 24 字"
	var path = ROOT+kind
	if DirAccess.make_dir_recursive_absolute(path)!=OK: return "无法创建工坊目录"
	var file = path.path_join(title.sha256_text()+".json")
	if replace_id:
		if not previous: previous = title
		if previous!=title and FileAccess.file_exists(file): return "已存在同名世界，请换个名称"
		if kind!="world" or not _matches_world(previous,replace_id): return "世界已变更，请重新打开"
	elif FileAccess.file_exists(file): return "已存在同名作品，请换个名称另存"
	var row = {"version":version(kind),"title":title,"data":data}
	if kind=="world":
		data = data.duplicate()
		data.bundled = data.bundled.duplicate()
		var error = Simulation.convert_world(data)
		if error: return error
		var id = replace_id if replace_id else info.get("id",Crypto.new().generate_random_bytes(16).hex_encode())
		var grouped = data.get("generator",{}) is Dictionary and data.get("generator",{}).has("groups")
		if data.get("collection",{}).get("generator",{}) or data.get("collection",{}).get("partition",{}): grouped = false
		if grouped:
			var maps = data.get("collection",{}).get("map",{})
			grouped = maps is Dictionary and maps.values().all(func(m):return m is Dictionary and m.get("generator") is Dictionary and m.generator.has("groups"))
		row = {"version":WORLD_VERSION,"local":true,"grouped":grouped,"title":title,"data":Openings.pack(data),"id":id}
	if replace_id: info = metadata(kind,_world_row(previous,replace_id))
	if info: row.catalog = metadata(kind,row).merged(info,true)
	var issue = _write(file,row)
	if issue: return issue
	if previous and previous!=title:
		issue = remove_world(previous,replace_id)
		if issue:
			remove_world(title,replace_id)
			return issue
	return ""


static func valid_title(title):
	return title is String and title.strip_edges()==title and title and title.length()<=24 and title.strip_escapes()==title


static func metadata(kind,row):
	var id = _world_id(row) if kind=="world" else (kind+"/"+row.title).sha256_text().left(32)
	var stamp = 0
	if not row.has("catalog"):
		var path = ROOT+kind+"/"+row.title.sha256_text()+".json"
		if FileAccess.file_exists(path): stamp = FileAccess.get_modified_time(path)
		else:
			stamp = int(Time.get_unix_time_from_system())
			if kind!="world": id = Crypto.new().generate_random_bytes(16).hex_encode()
	return {"id":id,"revision":1,"created":stamp,"modified":stamp,"author":"","tags":"","description":"","source":"本机"}.merged(row.get("catalog",{}),true)


# 先核对全批快照，再把原稿移到同卷暂存。任一步失败则逆序复原。
static func manage(kind,rows,index,rename="",details={}):
	if kind not in SHARED or not rows: return "请选择作品"
	if rename and (rows.size()!=1 or not valid_title(rename)): return "名称请填 1 至 24 字"
	var root = ROOT+kind+"/"
	var staged = {}
	var outputs = {}
	var suffix = "."+Crypto.new().generate_random_bytes(8).hex_encode()+".bak"
	for label in rows:
		var path = root+label.sha256_text()+".json"
		var row = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if not row is Dictionary or row.get("title")!=label or row.get("version")!=version(kind) or metadata(kind,row)!=index.get(label): return "原稿已变更 · "+label
		var data = row.data.duplicate(true)
		if kind=="world" and Openings.unpack(data): return "世界无法展开"
		if data!=rows[label]: return "原稿已变更 · "+label
		staged[path] = path+suffix
		if rename or details:
			var dest = root+rename.sha256_text()+".json" if rename else path
			if dest!=path and FileAccess.file_exists(dest): return "已有同名作品"
			row.catalog = metadata(kind,row).merged(details,true)
			row.catalog.revision += 1
			if rename: row.title = rename
			outputs[dest] = row
	var moved = []
	var written = []
	var err = ""
	for path in staged:
		if DirAccess.rename_absolute(path,staged[path])!=OK:
			err = "无法暂存原稿"
			break
		moved.append(path)
	if not err:
		for dest in outputs:
			err = _write(dest,outputs[dest])
			if err: break
			written.append(dest)
	if err:
		for dest in written: DirAccess.remove_absolute(dest)
		moved.reverse()
		for path in moved:
			if DirAccess.rename_absolute(staged[path],path)!=OK: err += "，原稿位于 "+staged[path]
	else:
		for path in moved: DirAccess.remove_absolute(staged[path])
	return err


# 编辑前核对磁盘原稿。
static func update_work(kind,title,original,data,expected={},details={}):
	var drawing_issue = drawing_problem(kind,data)
	if drawing_issue: return drawing_issue
	if kind=="world" or kind not in SHARED: return "作品分类无效"
	var path = ROOT.path_join(kind).path_join(title.sha256_text()+".json")
	var row = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not row is Dictionary or row.get("version")!=version(kind) or row.get("title")!=title or row.get("data")!=original:
		return "原稿已变更，请重新打开。"
	if expected and metadata(kind,row)!=expected: return "原稿修订已变更，请重新打开。"
	row.catalog = metadata(kind,row).merged(details,true)
	row.data = data
	return _write(path,row)


static func delete_work(kind,title,original):
	if kind in BOUND: return "旧图层原稿只读"
	if kind=="world" or kind not in SHARED: return "作品分类无效"
	var path = ROOT.path_join(kind).path_join(title.sha256_text()+".json")
	var row = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not row is Dictionary or row.get("title")!=title or row.get("data")!=original: return "原稿已变更，请重新打开。"
	return "" if DirAccess.remove_absolute(path)==OK else "删除作品失败。"


static func _write(file,row):
	var kind = file.get_base_dir().get_file()
	var info = metadata(kind,row)
	if FileAccess.file_exists(file): info.revision += 1
	info.modified = int(Time.get_unix_time_from_system())
	row.catalog = info
	return write_text(file,JSON.stringify(row,"",false,true))


static func write_text(file,text):
	var tmp = file+"."+Crypto.new().generate_random_bytes(8).hex_encode()+".tmp"
	var stream = FileAccess.open(tmp,FileAccess.WRITE)
	if not stream: return "无法写入工坊目录"
	var ok = stream.store_string(text)
	stream.flush()
	ok = ok and stream.get_error()==OK
	stream.close()
	if not ok or DirAccess.rename_absolute(tmp,file)!=OK:
		DirAccess.remove_absolute(tmp)
		return "未能保存作品，请检查磁盘空间"
	return ""


static func edit_tile(before,after=null):
	var types = preload("res://simulation/tiles/tile_types.gd")
	var file = ROOT+"tile/"+before.name.sha256_text()+".json"
	var row = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	if not row is Dictionary or row.get("title")!=before.name or types.problem(row.get("data")):
		return "找不到原地块，请重新打开地块库。"
	if types.version_key(types.independent(row.data))!=types.version_key(before):
		return "地块已变更，请重新打开地块库。"
	if after==null:
		return "" if DirAccess.remove_absolute(file)==OK else "删除地块失败。"
	var issue = types.problem(after)
	if issue: return issue
	if before.name!=after.name: return "名称不同，请另存地块。"
	row.data = after
	return _write(file,row)


static func _world_id(row):
	var id = row.get("id","")
	if id is String and id.length()==32 and id.is_valid_hex_number(): return id
	return ""


static func _world_row(title,id):
	var file = ROOT+"world/"+title.sha256_text()+".json"
	if not FileAccess.file_exists(file): return null
	var row = JSON.parse_string(FileAccess.get_file_as_string(file))
	return row if row is Dictionary and row.get("title")==title and _world_id(row)==id else null


static func _matches_world(title,id):
	return _world_row(title,id)!=null


# 封面直接改磁盘原稿的简介，不重新生成地图、开局方案或其他世界资料。
static func update_description(title,id,original,text):
	var row = _world_row(title,id)
	if not row or row.get("version")!=WORLD_VERSION or not row.get("data") is Dictionary or row.data.get("profile",{})!=original:
		return "世界资料已变更，请重新打开。"
	var profile = row.data.get_or_add("profile",{"name":title})
	profile.description = text
	var issue = Profile.problem(profile)
	if issue: return issue
	return _write(ROOT+"world/"+title.sha256_text()+".json",row)


static func remove_world(title,id):
	if not _matches_world(title,id): return "世界已变更，请重新打开"
	var file = ROOT+"world/"+title.sha256_text()+".json"
	return "" if DirAccess.remove_absolute(file)==OK else "无法删除世界，请检查文件权限"


static func list_entries(kind,world_ids=null,index=null):
	var entries = {}
	if kind not in SHARED: return entries
	var path = ROOT+kind
	if not DirAccess.dir_exists_absolute(path): return entries
	for file in DirAccess.get_files_at(path):
		if not file.ends_with(".json"): continue
		var json = JSON.new()
		if json.parse(FileAccess.get_file_as_string(path.path_join(file)))!=OK: continue
		var row = json.data
		if not row is Dictionary or row.get("version")!=version(kind) or not row.get("data") is Dictionary: continue
		if not row.get("title") is String or row.title.sha256_text()+".json"!=file: continue
		if drawing_problem(kind,row.data): continue
		if kind=="world":
			if not row.data.get("bundled") is Dictionary or not _world_id(row): continue
			if not row.get("catalog") is Dictionary or row.catalog.get("id")!=row.id: continue
			if Openings.unpack(row.data): continue
			if world_ids!=null: world_ids[row.title] = _world_id(row)
		if index!=null: index[row.title] = metadata(kind,row)
		entries[row.title] = row.data
	return entries


static func extract(kind,plan,roster):
	var result = {}
	if kind=="world":
		result = plan.duplicate(true)
		result.roster = roster.keys()
		if not result.has("bundled"): result.bundled = roster.duplicate(true)
		Simulation.convert_world(result)
		# 包内预设用有序参演名单恢复勾选状态，选址缓存由地图参数重建。
		for key in ["capital_map","origin_map"]: result.erase(key)
	elif kind=="map":
		for key in MAP:
			if plan.has(key): result[key] = plan[key]
	return result


static func problem(kind,data,panel,source_map=null):
	var maps = panel.maps
	var stock = panel.stock
	if kind not in ["world","map"]: return "作品分类无效"
	if kind=="map":
		for key in data:
			if key not in MAP: return "作品包含其他模块的设定"
	if not data.get("key") is String or not data.key or data.key.length()>64: return "地图种子无效"
	var grouped = data.get("generator") is Dictionary and data.generator.has("groups")
	if data.has("fixed_map"):
		var shape = data.fixed_map
		if not shape is Dictionary or shape.get("key")!=data.key or not shape.get("locations") is Array or shape.locations.size()!=data.get("regions"): return "定稿地图参数不符"
		var frozen = Simulation.RegionWorld.new()
		if not (frozen.restore(shape) if shape.has("biomes") else frozen.restore_space(shape)): return "空间数据无效"
	elif grouped:
		if not Simulation.RegionWorld.Types.whole(data.get("regions"),1,255): return "分组地块总数无效"
	elif data.get("regions") not in maps.regional.counts: return "地区数无效"
	for key in ["sea","hills","strength"]:
		if not data.get(key) is float: return "地图参数无效"
	if abs(data.sea)>14 or data.hills<35 or data.hills>85 or data.strength<0 or data.strength>100: return "地图参数越界"
	if not data.get("mask") is bool: return "疆域显示设置无效"
	if data.has("view_layers") and not preload("res://map/view_settings.gd").valid(data.view_layers): return "地图视图无效"
	if data.has("naming"):
		var error = preload("res://map/landmark_rules.gd").validate(data.naming)
		if error: return "山河命名 · "+error
	if not data.get("terrain_edits",{}) is Dictionary or not data.get("attributes",{}) is Dictionary: return "地块设定无效"
	for terrain in data.get("terrain_edits",{}).values():
		if terrain not in ["平原","山地","森林"]: return "未知地形"
	if data.has("relief"):
		var issue = preload("res://map/relief.gd").problem(data.relief)
		if issue: return issue
	if data.has("generator"):
		var problem_text = preload("res://map/tile_generator.gd").problem(data.generator)
		if problem_text: return problem_text
	var appearance_error = preload("res://map/real_view.gd").check(data)
	if appearance_error: return appearance_error
	if grouped!=data.get("relief",{}).get("partition",{}).has("grouped"): return "生成分组与分区方案不匹配"
	if grouped and data.generator.groups.total!=data.regions: return "地块总数与分组设置不符"
	if not data.get("attributes",{}) is Dictionary: return "地图属性无效"
	if data.get("attributes",{}).size()>16: return "地图属性过多"
	var identifier = RegEx.create_from_string("^"+panel.tile_editor.Formula.IDENT+"$")
	for field in data.get("attributes",{}):
		if field.length()>10 or not identifier.search(field): return "地块属性名无效"
		if not data.attributes[field] is Dictionary: return "地块属性无效"
		for n in data.attributes[field].values():
			if not n is float or n<0 or n>1000000: return "地块属性越界"
	if kind!="map":
		if data.has("production"):
			var issue = Simulation.Production.problem(data.production)
			if issue: return issue
		if data.has("basis"):
			var issue = Simulation.WorldBasis.problem(data.basis,data.get("production",Simulation.Production.defaults()))
			if issue: return issue
		for key in WORLD_FIELDS:
			if key!="resource_mode" and data.has(key) and not data[key] is Dictionary: return "规则格式无效"
		if data.has("local_views") and not preload("res://map/view_library.gd").valid_local(data.local_views): return "本世界的图层或组合无效"
		if data.has("genesis"):
			var issue = Simulation.Genesis.Pack.problem(data.genesis)
			if issue: return issue
		var link_error = Simulation.Habitat.Links.problem(data.get("resource_links",{}))
		if link_error: return link_error
		if data.get("resource_mode","skip") not in Simulation.Habitat.RESOURCE_MODES: return "缺失资源方案无效"
		var rule_error = Simulation.Habitat.Supply.Allocation.problem(data.get("resource_allocation",{}))
		if rule_error: return rule_error
		if data.has("auto_policy"):
			var error = Simulation.Automatic.problem(data.auto_policy)
			if error: return error
		if data.has("civil_laws"):
			var pack = data.civil_laws
			if not pack.get("name") is String or not pack.get("待建国家",[]) is Array: return "种族与国家法则格式无效"
			if pack.get("format") not in [Simulation.Foundation.F.FORMAT,Simulation.Foundation.F.LEGACY]: return "种族与国家法则版本无效"
		if data.has("entities") and Simulation.EntityCatalog.problem(data.entities): return "用地与设施无效"
		if data.has("habitat") and Simulation.Habitat.problem(data.habitat): return "环境适应无效"
		if data.has("tile_laws"):
			var sample = source_map if source_map else panel.sample
			if data.tile_laws.get("native_layout",false) and not sample: return "请等待地图生成"
			var expanded = panel.tile_editor.expand(data.tile_laws,sample)
			var issue = Simulation.SurfaceCycle.Laws.World.new().prepare(expanded)
			if issue: return issue
			if not data.tile_laws.has("groups"): return "请先在地块法则中导入旧版方案"
		if data.has("evolution_traits") and not Simulation.Evolution.PackIO.parse(JSON.stringify(data.evolution_traits)).ok: return "旧方案的演化特性无效"
	if kind=="world":
		if not data.get("map_pending",false) is bool: return "制图状态无效"
		if not data.get("native_attributes",true) is bool: return "原生地表属性选项无效"
		var collection = data.get("collection",{})
		if not collection is Dictionary: return "世界内容库无效"
		for category in collection:
			if category not in LOCAL or not collection[category] is Dictionary: return "世界方案分类无效"
			for title in collection[category]:
				if not title is String or not title or title.length()>24 or not collection[category][title] is Dictionary:
					return "世界方案格式无效"
		if data.has("wonders"):
			var issue = Simulation.Wonders.problem(data.wonders,source_map.land if source_map else null)
			if issue: return issue
		var library_issue = WorldSpecies.problem(data.get("world_species",{}))
		if library_issue: return library_issue
		var tile_issue = preload("res://game/world/world_tiles.gd").problem(data.get("world_tiles",{}),data.get("generator",{}))
		if tile_issue: return tile_issue
		if data.has("profile"):
			var profile_issue = Profile.problem(data.profile)
			if profile_issue: return profile_issue
		if not data.get("roster") is Array: return "名单无效"
		var countries = data.get("bundled")
		if not countries is Dictionary or countries.size()>512: return "包内国家数量无效"
		for cid in countries:
			var issue = Simulation.Packs.problem(countries[cid],panel.menu.originals.keys())
			if issue: return "国家 · %s · %s" % [cid,issue]
			if cid!=countries[cid].id: return "包内国家编号不匹配"
		var opening_issue = Openings.problem(collection.get("opening",{}),countries)
		if opening_issue: return opening_issue
		var conflict = WorldSpecies.conflict(data.get("world_species",{}),countries)
		if conflict: return conflict
		if not data.get("stock") is Dictionary or not data.stock.has_all(stock.keys()): return "物资无效"
		for key in stock:
			if not data.stock[key] is float: return "物资无效"
		if not Simulation.WorldBasis._whole(data.get("spacing"),1,12): return "首都间距无效"
		for key in ["capitals","origins"]:
			if not data.get(key,{}) is Dictionary: return "位置无效"
			for t in data.get(key,{}).values():
				if not t is String: return "位置无效"
	return ""
