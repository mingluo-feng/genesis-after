extends "res://map/geography.gd"
## 地图与地块的统一入口。地理只读，年度状态在外部快照，观察与导出不推进年份。
const Types = preload("res://simulation/tiles/tile_types.gd")
const Generator = preload("res://map/tile_generator.gd")
const Tiles = preload("res://simulation/tiles/model.gd")
const Waters = preload("res://map/coastal_waters.gd")
const Deep = preload("res://map/deep_waters.gd")
const Space = preload("tile_space.gd")
const PartitionMap = preload("partition_map.gd")
var partition_rules = {}
var partition_space = {}
var shape_error = ""
var shifts = {}
var closed = {}
var crossings = {}
var routes = {}
var cells = {}
var lakes = {}
var deep = {}
const Watershed = preload("res://simulation/tiles/watershed.gd")
const Nature = preload("res://simulation/tiles/nature.gd")
const Scenarios = preload("res://simulation/populations/scenarios.gd")
const TERRAIN = Types.Bases.TERRAIN
const RESERVE_YEARS = 2
const FORMAT = "regions-1"
const BYTES = SIZE * 13 # 1 字节地区编号 + 高度、湿度、温度各 4 字节
var index = {}
var frozen = {}
var land = {}
var near = {}
var district_ids = PackedByteArray()


func _environment(key_text,sea,hills,count,relief):
	generate(key_text,sea,hills,count,relief)
	var locations = []
	for id in range(1,regions.size()):
		var r = regions[id]
		var pos = int(r.center.y)*W+int(r.center.x)
		locations.append([r.name,pos])
		index[r.name] = id
	var pixels = ids.duplicate()
	for channel in [elevation,rain,heat]:
		pixels.append_array(channel.to_byte_array())
	frozen = {"format":FORMAT,"key":key,"locations":locations,
		"pixels":Marshalls.raw_to_base64(pixels.compress(FileAccess.COMPRESSION_DEFLATE))}
	_index_tiles()


func build(key_text,sea,hills,count,rules,relief={}):
	_environment(key_text,sea,hills,count,relief)
	_distribute(rules,{})


# 仅用于重建未封存底图的历史局。
func build_legacy(key_text,sea,hills,count,rules,relief={}):
	_environment(key_text,sea,hills,count,relief)
	for row in frozen.locations:
		var r = regions[index[row[0]]]
		var kind = "山地" if r.mountain>=rules.mountain_share*r.area else ("森林" if r.forest>=rules.forest_share*r.area else "平原")
		row.append(kind)
		land[row[0]] = kind


func build_tiles(key_text,sea,hills,count,rules,relief={},edits={}):
	if relief.has("partition"):
		PartitionMap.build(self,key_text,count,relief.partition)
		return
	_environment(key_text,sea,hills,count,relief)
	if relief and frozen.locations.size()!=count: return
	Space.complete(self)
	_distribute(rules,edits)


func _distribute(rules,edits):
	if not land: return
	frozen.tile_model = {"version":2}
	_install(Generator.baseline(self,edits),{})


func independent():
	return frozen.get("tile_model",{}).get("version",0)==2


# 有留白的画布按第一步的面积计量。旧地图沿用原来的像素统计。
func district_area(t):
	if cells.get(t,{}).has("zone_id"): return cells[t].area
	return district_ids.count(index[t])


func _install(biomes,overrides):
	if independent():
		for key in biomes.types: biomes.types[key] = Types.independent(biomes.types[key])
	frozen.generated = true
	# 回放经 JSON 读回的数值为浮点，开局和恢复采用完全相同的表示。
	frozen.biomes = JSON.parse_string(JSON.stringify(biomes))
	_project()
	frozen.erase("place_names")
	var names = Types.Names.generate(self,overrides)
	if names: frozen.place_names = names


# 真实水面由高程决定。陆地区名只作显示，生产、工程和国家选址按地区取作品参数。
func _project():
	for t in land:
		if independent():
			if land[t]!="水域": land[t] = Types.terrain(self,t)
		else: land[t] = Types.Bases.category(Types.Bases.kind(self,t))


func parameters(t):
	return Types.definition(self,t).params if independent() else {}


# land 兼容旧地类与当期水陆，模板来源从封存的 sites 读取。
func is_water(t):
	return land[t]=="水域"


func mountainous(t):
	if not independent(): return land[t]=="山地"
	var region = regions[index[t]]
	return region.area>0 and region.mountain>=.24*region.area


func supports(t,role):
	if not independent(): return land[t]==role
	if role=="水域": return is_water(t)
	if not Types.Profile.INDUSTRIES.has(role): return false
	return parameters(t)[Types.Profile.INDUSTRIES[role]]>0


# 母图只封存空间，载入后用默认地块提供编辑预览。重新填充沿用原始边界。
func space_copy():
	var out = {}
	for k in ["key","format","locations","pixels","waters","substrate","scale_data"]:
		if frozen.has(k): out[k] = frozen[k]
	return out.duplicate(true)


func restore_space(space):
	if not space is Dictionary or space.get("format")!=FORMAT or not space.get("key") is String: return false
	if space.keys().any(func(k):return k not in ["key","format","locations","pixels","waters","substrate","scale_data"]): return false
	if space.get("substrate")==PartitionMap.P.VERSION:
		var data = space.duplicate(true)
		data.generated = true
		data.tile_model = {"version":2}
		if not data.get("locations") is Array: return false
		var tile = Types.independent(Types.natural()[0])
		data.biomes = {"types":{tile.id:tile},"sites":{}}
		for row in data.locations:
			if not row is Array or row.size()!=2 or not row[0] is String: return false
			data.biomes.sites[row[0]] = tile.id
		return restore(data)
	if space.get("substrate")!=Space.VERSION: return false
	if not restore(space,true): return false
	_distribute({},{})
	return true


func restore(data,space_only=false) -> bool:
	if not data is Dictionary or data.get("format") != FORMAT or not data.get("key") is String:
		return false
	if data.get("substrate")==PartitionMap.P.VERSION: return PartitionMap.restore(self,data)
	if data.get("waters",Waters.VERSION) not in [Waters.VERSION,Deep.VERSION]: return false
	var locations = data.get("locations")
	var unified = data.has("tile_model") or space_only
	if unified and not space_only:
		if not data.tile_model is Dictionary: return false
	if unified and not space_only and data.tile_model.get("version")==2:
		if data.tile_model.size()!=1: return false
	elif unified and not space_only:
		if data.tile_model.size()!=2: return false
		for field in ["mountain","forest"]:
			var value = data.tile_model.get(field)
			if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(value) or value<0 or value>1: return false
	var payload = data.get("pixels")
	if not locations is Array or locations.is_empty() or locations.size() > 255:
		return false
	if not payload is String or payload.is_empty() or payload.length() > 2*BYTES:
		return false
	var packed = Marshalls.base64_to_raw(payload)
	if packed.is_empty():
		return false
	var pixels = packed.decompress(BYTES,FileAccess.COMPRESSION_DEFLATE)
	if pixels.size() != BYTES:
		return false
	key = data.key
	ids = pixels.slice(0,SIZE)
	elevation = pixels.slice(SIZE,5*SIZE).to_float32_array()
	rain = pixels.slice(5*SIZE,9*SIZE).to_float32_array()
	heat = pixels.slice(9*SIZE).to_float32_array()
	var normalized = []
	for row in locations:
		if not row is Array or row.size() != (2 if unified else 3) or not row[0] is String or row[0].is_empty() or index.has(row[0]):
			return false
		if typeof(row[1]) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(row[1]) or row[1] != floorf(row[1]) or row[1] < 0 or row[1] >= SIZE:
			return false
		var pos = int(row[1])
		if ids[pos] != regions.size() or (not unified and row[2] not in Types.TERRAIN_PRESETS):
			return false
		index[row[0]] = regions.size()
		_add_region(row[0],pos)
		normalized.append([row[0],pos] if unified else [row[0],pos,row[2]])
	for i in SIZE:
		if not (absf(elevation[i]) <= 1.0 and rain[i] >= 0 and rain[i] <= 1 and heat[i] >= 0 and heat[i] <= 1):
			return false
		if ids[i] >= regions.size() or (ids[i] > 0) != (elevation[i] > 0):
			return false
		if ids[i] and (i < W or i >= SIZE-W or i%W in [0,W-1]):
			return false
	shore.resize(SIZE)
	downstream.resize(SIZE)
	downstream.fill(-1)
	flow.resize(SIZE)
	_hydrology()
	_summarize()
	_pack()
	frozen = {"format":FORMAT,"key":key,"locations":normalized,"pixels":payload}
	_index_tiles()
	if data.has("substrate"):
		if data.substrate!=Space.VERSION or data.get("waters")!=Deep.VERSION or locations.size()>240: return false
		Space.complete(self)
	elif data.has("waters"): enable_waters(data.waters)
	if unified and not space_only:
		if not data.has("biomes") or data.get("generated")!=true: return false
		# JSON 将版本号读成 2.0。保持与开局相同的整数表示，避免世界编号与史料出处漂移。
		frozen.tile_model = {"version":2} if data.tile_model.get("version")==2 else data.tile_model.duplicate()
	if data.get("generated",false)==true: frozen.generated = true
	if data.has("paint"):
		if not data.paint is bool: return false
		frozen.paint = data.paint
	if data.has("biomes"):
		if Types.biomes_problem(data.biomes,land): return false
		frozen.biomes = data.biomes.duplicate(true)
		if unified:
			if not frozen.biomes.sites.has_all(land.keys()): return false
			if independent() and frozen.biomes.types.values().any(func(d):return not d.has("params")): return false
			_project()
	if data.has("place_names"):
		if not Types.Names.valid_names(data.place_names,land): return false
		frozen.place_names = data.place_names.duplicate()
	return true


func place_name(t):
	return frozen.get("place_names",{}).get(t,t)


func place_key(label):
	var t = frozen.get("place_names",{}).find_key(label)
	return t if t!=null else label


func enable_waters(version=Waters.VERSION):
	if frozen.has("waters"): return
	if version==Deep.VERSION:
		var ocean = Deep.attach(self)
		district_ids = ocean.ids
		deep = ocean.deep
	else:
		district_ids = Waters.attach(self)
	frozen = frozen.merged({"waters":version})
	if frozen.has("tile_model"):
		_install(Generator.complete(Generator.baseline(self,{}),frozen.biomes),{})


func _index_tiles():
	for row in frozen.locations:
		var t = row[0]
		land[t] = row[2] if row.size()==3 else "陆地"
		near[t] = regions[index[t]].near.map(func(id): return regions[id].name)


# 正式建国与无人开局共用地区尺度。这里不创建任何国家、人口或首都。
func production_templates(scale):
	if not independent(): return Types.Bases.templates(scale,frozen.has("waters"))
	var templates = {}
	for key in frozen.biomes.types:
		templates[key] = Types.Profile.land(frozen.biomes.types[key],key,scale)
	return templates


func production(t,templates,scale):
	if independent():
		return {"land_template":frozen.biomes.sites[t],"land":Types.Profile.local(self,t)}
	var kind = Types.Bases.kind(self,t)
	return {"land_template":Types.Bases.KINDS[kind][1],"land":Types.Bases.local_land(self,t,templates,scale)}


func tile_layout(scale: int, materials: int) -> Dictionary:
	var templates = production_templates(scale)
	var tiles = {}
	for t in land:
		var tile = production(t,templates,scale)
		if not tile.land: tile.erase("land")
		tile.near = near[t].duplicate()
		tile.materials = materials
		tile.food = 0
		tile.land_state = Tiles.Development.INITIAL.duplicate()
		var values = parameters(t) if independent() else Types.Bases.foundation(self,t).get("values",{})
		if land[t]!="水域" and values.has("地力"): tile.land_state.soil = int(values["地力"])
		tiles[t] = tile
	return {"templates":templates,"tiles":tiles}


func natural_neighbors(t):
	# 海区只参与地区往来，植被传播沿相邻陆地计算。
	return near[t].filter(func(n): return land[n] != "水域")


func natural_world() -> Dictionary:
	if frozen.is_empty():
		return {"ok":false,"error":"需要已生成或恢复的地区地图"}
	var scale = int(JSON.parse_string(FileAccess.get_file_as_string(Scenarios.PRESETS)).people_per_point)
	var layout = tile_layout(scale, 0)
	if frozen.has("waters"):
		for t in land:
			if land[t] == "水域":
				layout.tiles.erase(t)
			else:
				layout.tiles[t].near = natural_neighbors(t)
	var config = JSON.parse_string(FileAccess.get_file_as_string(preload("res://game/game_files.gd").atlas()))
	var state = {"year":1,"seed":key,"rules_version":config.rules_version,"people_per_point":scale,
		"reserve_years":RESERVE_YEARS,"countries":{},"species":{},"tiles":layout.tiles}
	for tile in state.tiles.values():
		tile.owner = ""
	var built = Tiles.create({"state":state,"land_templates":layout.templates})
	if not built.ok:
		return built
	Watershed.attach(self, built.state.tiles)
	return built


func sites(seed_key: String, count: int, spacing: int, fixed = {}) -> Array:
	# 在共边邻接图上按最少步数留出间距。先选适合发展的陆地，再以余地补足。
	var pool = frozen.locations.map(func(row): return row[0])
	if partition_space: pool = pool.filter(func(t):return land[t]!="水域")
	var scores = {}
	for t in pool:
		var r = regions[index[t]]
		scores[t] = ("1" if r.near.is_empty() else "0") + (seed_key+t).sha256_text()
	pool.sort_custom(func(a,b): return scores[a] < scores[b])
	var result = _spaced(pool,count,spacing)
	if fixed.is_empty(): return result
	# 先保留手选位置，再优先沿用各国原址，避免前一国改址导致后面整列错位。
	var preferred = []
	for i in count:
		if fixed.has(i):
			result[i] = fixed[i]
		else:
			preferred.append(result[i])
	var reserved = fixed.values()
	var available = _spaced(preferred+pool,count,spacing,reserved).slice(reserved.size())
	var missing = []
	for i in count:
		if fixed.has(i): continue
		if result[i] in available:
			available.erase(result[i])
		else:
			missing.append(i)
	for i in missing.size():
		result[missing[i]] = available[i]
	return result


func _spaced(pool,count,spacing,reserved = []):
	var chosen = []
	var blocked = {}
	for t in reserved+pool:
		# 手选首都允许相邻，自动选址仍尽量避开所有已定首都。
		if chosen.size() >= reserved.size() and blocked.has(index[t]):
			continue
		chosen.append(t)
		if chosen.size() == count:
			return chosen
		var wave = [index[t]]
		var seen = {index[t]:true}
		for step in range(spacing-1):
			var following = []
			for id in wave:
				for n in regions[id].near:
					if not seen.has(n):
						seen[n] = true
						following.append(n)
			wave = following
		blocked.merge(seen)
	for t in pool:
		if chosen.size() == count:
			break
		if t not in chosen:
			chosen.append(t)
	return chosen


func copy_surface():
	var result = get_script().new()
	for field in ["key","elevation","rain","heat","shore","downstream","flow","fill_depth","ids","regions",
			"terrain_image","land_count","cells","lakes","deep","index","near","district_ids","partition_space","partition_rules"]:
		result.set(field,get(field))
	result.frozen = frozen.duplicate()
	result.land = land.duplicate()
	return result


# 共用生成好的只读像素、水流和邻接。复制会变化的主地形，生成器不回写正在观察的世界。
func with_distribution(layout,overrides={}):
	var biomes = layout.biomes
	if partition_space:
		var result = get_script().new()
		var complete = Generator.complete(frozen.biomes,biomes)
		for id in complete.types: complete.types[id] = Types.independent(complete.types[id])
		PartitionMap.build(result,key,index.size(),partition_rules,complete,overrides,self)
		return result
	var result = copy_surface()
	if frozen.has("tile_model"):
		var complete = Generator.complete(frozen.biomes,biomes)
		result._install(complete,overrides)
		return result
	result.frozen.locations = frozen.locations.duplicate(true)
	for row in result.frozen.locations:
		var t = row[0]
		row[2] = layout.terrain.get(t,row[2])
		result.land[t] = row[2]
	result.frozen.erase("biomes")
	result.frozen.erase("place_names")
	result.frozen.generated = true
	result.frozen.paint = layout.get("paint",true)
	if biomes:
		# 与回放中 JSON 的数字表示一致。
		result.frozen.biomes = JSON.parse_string(JSON.stringify(biomes))
		var names = Types.Names.generate(result,overrides)
		if names: result.frozen.place_names = names
	return result
