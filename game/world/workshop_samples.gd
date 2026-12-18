extends RefCounted
## 只读取安装目录内的五个发行原稿。玩家导入的世界及其本地副本不参与发放。
const W = preload("works.gd")
const L = W.L
const Templates = preload("world_templates.gd")
const Pack = W.K.Pack
const Packs = W.S.Packs
const MARKER = L.ROOT+"installed-samples-1"
const MATERIALS = L.ROOT+"installed-world-materials-1"
const COLLECTION = L.ROOT+"installed-world-collection-1"
const Tiles = preload("world_tiles.gd")


static func install(panel):
	var first = not FileAccess.file_exists(MARKER)
	var materials = not FileAccess.file_exists(MATERIALS)
	var collection = not FileAccess.file_exists(COLLECTION)
	if not first and not materials and not collection: return ""
	var items = {}
	var residents = {}
	var natural = {}
	for tile in Tiles.Types.natural(): natural[tile.id] = true
	for title in ["无名之地"]+Templates.STARTS.keys():
		var path = Packs.Files.path("data/worlds/"+title+".json")
		if not FileAccess.file_exists(path): continue
		var row = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not row is Dictionary or row.get("version")!=L.WORLD_VERSION or row.get("title")!=title or not row.get("data") is Dictionary:
			return "无法读取随附世界 · "+title
		var world = row.data
		var issue = L.Openings.unpack(world)
		if not issue: issue = panel.presets.world_definition_problem(world)
		if not issue: issue = L.WorldSpecies.collect(world,world.bundled)
		if not issue: issue = Tiles.collect(world.get_or_add("world_tiles",{}),world.get("generator",{}))
		if issue: return title+" · "+issue
		var original = title=="无名之地"
		if (original and first) or (not original and collection):
			_residents(items,world,title)
		if collection or (original and first):
			issue = _map(items,world,panel,title,original and not first)
			if issue: return title+" · "+issue
		if collection:
			for pack in W.facilities(world.get("entities",{})):
				_add(items,"facility",pack.name,pack,title)
			for tile in world.world_tiles.values():
				for feature in tile.get("features",[]):
					_add(items,"surface_feature",feature.name+" · "+tile.params.surface,feature,title)
		if not materials: continue
		var program = world.get("genesis",{})
		for entry in world.world_species.values():
			var profile = entry.profile
			var work = W.owned(profile,"species/"+L.Species.key(profile),program)
			# 上一批曾提供的种族，即使也住在另一个世界，删除后也不再发放。
			if not first and original:
				residents[_digest(work)] = true
				continue
			if not residents.has(_digest(work)): _add(items,"people",profile.name,work,title)
		for tile in world.world_tiles.values():
			var work = W.owned(tile,"type/"+tile.id,program).duplicate(true)
			if natural.has(work.id):
				work.name = (title+"·"+work.name).left(12)
				Tiles.rekey(work,Tiles.Types.identity(work.name))
			_add(items,"tile",work.name,work,title)
	if first: _template_traits(items,panel.defaults)
	var issue = _save(items,panel)
	if issue: return issue
	for marker in [MARKER,MATERIALS,COLLECTION]:
		if not FileAccess.file_exists(marker) and L.write_text(marker,""): return "无法记录示例安装状态。"
	return ""


# 按数据去重，作品在库中的标题、来源、修改时间不影响判断。
static func _add(items,kind,label,data,origin):
	var rows = items.get_or_add(kind,{})
	var original = label
	var index = 1
	while rows.has(label):
		if rows[label].data==data:
			if origin not in rows[label].origins: rows[label].origins.append(origin)
			return
		var prefix = origin+" · " if index==1 else origin+" "+str(index)+" · "
		label = prefix+original.left(24-prefix.length())
		index += 1
	rows[label] = {"data":data,"origins":[origin]}


static func _save(items,panel):
	for kind in items:
		var existing = L.list_entries(kind)
		var seen = {}
		for data in existing.values(): seen[_digest(data)] = true
		for label in items[kind]:
			var entry = items[kind][label]
			var data = JSON.parse_string(JSON.stringify(entry.data,"",false,true))
			var digest = _digest(data)
			if seen.has(digest): continue
			var upgrade = entry.has("previous")
			if upgrade:
				if not existing.has(label) or _digest(existing[label])!=_digest(Pack._json_value(entry.previous)): continue
			elif FileAccess.file_exists(L.ROOT+kind+"/"+label.sha256_text()+".json"):
				# 不覆盖同名作品，也不让同名的自创国家挡住首次发放的官方国家。
				if kind not in ["nation","facility","complete","space","fill"]: continue
				label = (entry.origins[0]+" · "+label).left(24)
				if FileAccess.file_exists(L.ROOT+kind+"/"+label.sha256_text()+".json"): continue
			var issue = W.issue(kind,data,panel)
			var info = {"source":"随附","tags":"演示 "+" ".join(entry.origins)}
			if not issue:
				if upgrade: issue = L.update_work(kind,label,existing[label],data)
				else: issue = L.save(kind,label,data,"","",info)
			if issue: return "工坊示例「"+label+"」 · "+issue
			seen[digest] = true
	return ""


static func _digest(data):
	return JSON.stringify(data,"",true,true).sha256_text()


static func _map(items,world,panel,title,previous):
	var shape = panel._build_data(panel._spec(world,world.key),world.get("terrain_edits",{}))
	if shape.shape_error: return shape.shape_error
	var params = {}
	for key in ["key","sea","regions","hills"]: params[key] = world[key]
	# 五张地图的分组分区随完整地图保存，不能用普通母图的四项参数代替。
	var old = {}
	if previous:
		old.complete = W.complete_map(world,shape)
		old.fill = W.fill_recipe(shape.frozen.biomes,world.get("genesis",{}))
	else:
		_add(items,"space",title,params.merged({"fixed_map":shape.space_copy()}),title)
	if world.has("generator"):
		var layout = W.G.generate(shape,world.generator)
		if layout.has("error"): return layout.error
		shape = shape.with_distribution(layout,world.get("attributes",{}))
		if shape.shape_error: return shape.shape_error
	_add(items,"complete",title,W.complete_map(world,shape,true),title)
	_add(items,"fill",title,W.fill_recipe(shape.frozen.biomes,world.get("genesis",{})),title)
	if previous:
		for kind in old: items[kind][title].previous = old[kind]
		return ""
	for id in world.get("wonders",{}).get("definitions",{}):
		var definition = world.wonders.definitions[id]
		var wonder = W.S.Wonders.blank()
		wonder.definitions[id] = definition
		_add(items,"wonder_def",definition.name,wonder,title)
	return ""


static func _residents(items,world,title):
	var accents = W.accents()
	var pens = Packs.pen_skills()
	for row in world.world_species.values():
		for skill in L.Species.Composition.skills(row.profile):
			if accents.has(skill): _add(items,"accent",accents[skill],{"skill":skill},title)
	for country in world.bundled.values():
		var data = W.owned(country,"country/"+country.id,world.get("genesis",{}),world)
		_add(items,"nation",country.name,data,title)
		if country.has("entity_rules"):
			_add(items,"activity",country.name,Packs.Behavior.definition(country.entity_rules),title)
		var pen = country.get("national_pen","")
		if pens.has(pen):
			_add(items,"pen",pens[pen],{"skill":pen},title)
			_add(items,"narrative",country.name,W.Narrative.preset(country.id),title)
		if country.get("voice",{}): _add(items,"voice",country.voice.name,country.voice,title)


static func _template_traits(items,defaults):
	for title in Templates.STARTS:
		var world = Templates.create(defaults,title)
		var p = world.genesis
		for tile in world.world_tiles.values():
			var host = p.tile_types[tile.id]
			if not host.traits: continue
			_add(items,"trait_pack",title+" · "+tile.name,Pack.extract(p,"type/"+tile.id,false),title)
