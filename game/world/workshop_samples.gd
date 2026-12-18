extends RefCounted
## 随附作品只写入一次。使用独立标记，让已经装过世界和地块的工坊也能收到这批示例。
const W = preload("works.gd")
const L = W.L
const Templates = preload("world_templates.gd")
const Pack = W.K.Pack
const Packs = W.S.Packs
const MARKER = L.ROOT+"installed-samples-1"
const MATERIALS = L.ROOT+"installed-world-materials-1"
const Tiles = preload("world_tiles.gd")


static func install(panel):
	var first = not FileAccess.file_exists(MARKER)
	var materials = not FileAccess.file_exists(MATERIALS)
	if not first and not materials: return ""
	# 只从发行目录的指定原稿提取。绝不根据本机世界的名称、来源标签或作者决定入库。
	var items = {}
	var sources = {}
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
		if first and title=="无名之地":
			issue = _map(items,world,panel)
			if issue: return issue
			_residents(items,world)
			_template_traits(items,panel.defaults)
		if not materials: continue
		var program = world.get("genesis",{})
		for entry in world.world_species.values():
			var profile = entry.profile
			var key = L.Species.key(profile)
			var work = W.owned(profile,"species/"+key,program)
			if residents.get(key)==work: continue
			residents[key] = work
			# 第一批十族已经发放过，尊重玩家后来的改名、编辑和删除。
			if not first and title=="无名之地": continue
			var label = profile.name
			if items.get("people",{}).has(label): label = title+" · "+label
			items.get_or_add("people",{})[label] = work
			sources["people/"+label] = title
		for tile in world.world_tiles.values():
			var work = W.owned(tile,"type/"+tile.id,program).duplicate(true)
			# 无名之地的自然地块还装有地表特性，独立命名以便与空白自然地块同时选用。
			if natural.has(work.id) or items.get("tile",{}).has(work.name):
				work.name = (title+"·"+work.name).left(12)
				Tiles.rekey(work,Tiles.Types.identity(work.name))
			items.get_or_add("tile",{})[work.name] = work
			sources["tile/"+work.name] = title
	for kind in items:
		for title in items[kind]:
			if FileAccess.file_exists(L.ROOT+kind+"/"+title.sha256_text()+".json"): continue
			var data = JSON.parse_string(JSON.stringify(items[kind][title],"",false,true))
			var issue = W.issue(kind,data,panel)
			var info = {"source":"随附"}
			var origin = sources.get(kind+"/"+title,"")
			if origin: info.tags = "演示 "+origin
			if not issue: issue = L.save(kind,title,data,"","",info)
			if issue: return "工坊示例「"+title+"」 · "+issue
	if first and L.write_text(MARKER,""): return "无法记录示例安装状态。"
	if materials and L.write_text(MATERIALS,""): return "无法记录演示素材安装状态。"
	return ""


static func _map(items,world,panel):
	var shape = panel._build_data(panel._spec(world,world.key))
	if shape.shape_error: return shape.shape_error
	var title = world.profile.name
	var space = {"fixed_map":shape.space_copy()}
	for key in ["key","sea","regions","hills"]: space[key] = world[key]
	items.space = {title:space}
	items.complete = {title:W.complete_map(world,shape)}
	items.fill = {title:W.fill_recipe(shape.frozen.biomes,world.get("genesis",{}))}
	items.wonder_def = {}
	for id in world.wonders.definitions:
		var definition = world.wonders.definitions[id]
		var wonder = W.S.Wonders.blank()
		wonder.definitions[id] = definition
		items.wonder_def[definition.name] = wonder
	return ""


static func _residents(items,world):
	var accents = W.accents()
	var pens = Packs.pen_skills()
	for row in world.world_species.values():
		var profile = row.profile
		for skill in L.Species.Composition.skills(profile):
			if accents.has(skill): items.get_or_add("accent",{})[accents[skill]] = {"skill":skill}
	for country in world.bundled.values():
		items.get_or_add("nation",{})[country.name] = country
		if country.has("entity_rules"):
			items.get_or_add("activity",{})[country.name] = Packs.Behavior.definition(country.entity_rules)
		var pen = country.get("national_pen","")
		if pens.has(pen):
			items.get_or_add("pen",{})[pens[pen]] = {"skill":pen}
			items.get_or_add("narrative",{})[country.name] = W.Narrative.preset(country.id)


# 沿用世界模板的编号，让提取的图层、特性和原有地块引用同一个属性。
static func _template_traits(items,defaults):
	items.trait_pack = {}
	for title in Templates.STARTS:
		var world = Templates.create(defaults,title)
		var p = world.genesis
		for tile in world.world_tiles.values():
			var host = p.tile_types[tile.id]
			if not host.traits: continue
			items.trait_pack[title+" · "+tile.name] = Pack.extract(p,"type/"+tile.id,false)
