extends RefCounted
## 离线工具显式转换旧作品。编辑器与模拟只认世界内的定义，转换不读取存档和分支。
const Library = preload("res://game/world/workshop_library.gd")
const Maps = preload("map_upgrade.gd")
const Tiles = preload("res://game/world/world_tiles.gd")
const Species = Library.WorldSpecies
const Packs = Species.Packs


# 只刷新发行时原样安装的示例草稿。世界目录、玩家的修改和已封存的开局都不写回。
const REVISIONS = {
	"熔火原野":["a5d730b06cbe8bfc7e9800f65a1a669fa7e7ff1da1168ee668b69f708e94ea41","df8ba4a5a9dd82b784c3e3e9dd6a978ea3beff14cf848962e1f6fe05a0c70737","7b059ab79cead287653af4288500ca2c56bc41cf5fd7d77b809d36d780026d47"],
	"月影之森":["26d4d0881dcd0ae5b116b3d8d18528f9f00b0fa7c4140bb27d6610ae551ca934","095de52a1c81b97e6e78a848cb42040b532c57d6f68607466454c1a40549160a","8c0056a135bbcb0bbaa635e0fb669d718d18549429c0f659396aadc90cc96f32"],
	"云海洞天":["0abf01f227f3bac146d89cb92fa5b8d049403b33b653b264ac0a56874166b4f9","49b6a61642ea30845628669821cd990cf80ce37d4a9e3c16adedf69a4af14b04","28873ae41f400915c7c403ea19305df1e8f6ed3505321f0c4ccfb4907a0aac33"],
	"铜海机境":["bddaccdfd211b0dd1acb1471e5c3372bf4fa0013f8ce4df68824a93ddc3bc224","d813f60de98883a7d8e02949c9a1ee52f0ede9647dd785603940e0ffcbc397eb","dbe03abb872c33c39f18be926b5cf9bf75d20f9dff10b5ce578c405fecaa67fe"],
	"无名之地":[
		"29c30bf20a70cc1a1a68cd09ca3225780c2ce8b8752c00663887c0d6a8575c3e",
		"c7b421b31d031c07c0142d00470d94bb1eb270a0f495fd7bf2d9cb89db9c0a3a",
		"72e22cb39d6a7c4a05a625d9d326234961d6ac8577ca0cd19d97acc9a0875e43",
		"e9ffcd87b0f35421501d451387f5dacae2c4fb1ca511f097aed7cf35ecfab476",
		"b17be38a85fec160671c39a529d114f620b4c5a45cc582794fe8875723bb2f93"]
}


static func _signature(plan):
	# 本地种族目录的键在安装时分配。只比较内容，保留每种资料的版本和来源。
	var content = plan.duplicate()
	var species = plan.get("world_species",{})
	if not species is Dictionary: return ""
	var profiles = species.values().map(func(row):return JSON.stringify(row,"",true,true))
	profiles.sort()
	content.world_species = profiles
	return JSON.stringify(content,"",true,true).sha256_text()


static func refresh_examples(worlds):
	for title in REVISIONS:
		if not worlds.has(title): continue
		var file = title+".json"
		var marker = Library.ROOT+"installed-"+file.sha256_text()
		if not FileAccess.file_exists(marker) or FileAccess.get_file_as_string(marker)!=title: continue
		var plan = worlds[title]
		if _signature(plan) not in REVISIONS[title]: continue
		var path = Packs.Files.path("data/worlds/"+file)
		if not FileAccess.file_exists(path): continue
		var row = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not row is Dictionary or row.get("title")!=title or not row.get("data") is Dictionary: continue
		var next = row.data
		if Tiles.collect(next.world_tiles,next.generator): continue
		# 保留安装时的本地种族编号和各国已经展开的居民资料。
		var draft = plan.duplicate()
		for field in ["generator","world_tiles","profile"]: draft[field] = next[field]
		if next.has("wonders"): draft.wonders = next.wonders
		if title!="无名之地":
			# 地理变动会影响选址，地图与对应开局一起更新。
			if Library.Openings.unpack(next): continue
			for field in ["collection","capitals","view_layers","naming","strength"]:
				if next.has(field): draft[field] = next[field]
		draft.bundled = plan.bundled.duplicate()
		for cid in next.bundled:
			var country = next.bundled[cid]
			if country.has("entity_rules"):
				draft.bundled[cid] = country
			elif title!="无名之地" and draft.bundled.has(cid):
				draft.bundled[cid] = draft.bundled[cid].merged({"flavor":country.flavor,"stats":country.stats},true)
		worlds[title] = draft


# 工坊中的旧世界只转换一次。原稿校验通过后才替换，编号不变。
static func upgrade_worlds(menu=null):
	var dir = Library.ROOT+"world"
	if not DirAccess.dir_exists_absolute(dir): return ""
	var errors = PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".json"): continue
		var path = dir.path_join(file)
		var raw = FileAccess.get_file_as_string(path)
		var row = JSON.parse_string(raw)
		if not _valid(row,file): continue
		var issue = ""
		if row.version==1 and menu:
			var legacy = menu.defaults.merged(Packs.with_entities())
			var countries = Packs.read_legacy_roster(menu.originals,legacy) if FileAccess.file_exists(Packs.ROSTER) else legacy
			issue = _upgrade_first(menu,row,countries) if countries!=null else "旧国家名单无法读取"
		elif row.version==2 or row.version==Library.WORLD_VERSION:
			issue = _upgrade_local(path,raw,row)
		if issue: errors.append(row.title+" · "+issue)
	return "\n".join(errors)


static func _upgrade_local(path,raw,row):
	if not Library._world_id(row): return "世界编号无效"
	var plan = row.data
	var previous = plan.duplicate(true) if row.version==Library.WORLD_VERSION else {}
	var issue = Library.Simulation.convert_world(plan)
	if issue: return issue
	if row.version==2:
		issue = Library.Openings.convert(plan)
		if issue: return issue
		row.data = Library.Openings.pack(plan)
		row.version = Library.WORLD_VERSION
	elif previous==plan:
		return ""
	issue = Library.Openings.unpack(row.data.duplicate())
	if issue: return issue
	if FileAccess.get_sha256(path)!=raw.sha256_text(): return "原稿已变更"
	issue = _preserve(path)
	if issue: return issue
	if FileAccess.get_sha256(path)!=raw.sha256_text(): return "原稿已变更"
	return Library._write(path,row)


static func _upgrade_first(menu,row,countries):
	var id = row.title.sha256_text().left(32) if not row.has("id") else Library._world_id(row)
	if not id: return "世界编号无效"
	var data = row.data
	data.erase("excluded")
	data.erase("added")
	if not data.has("bundled"):
		if not data.get("roster") is Array: return "世界名单无效"
		data.bundled = menu.defaults.duplicate(true)
		for cid in data.roster:
			if not countries.has(cid) and not data.bundled.has(cid): return "世界缺少国家"
			if countries.has(cid): data.bundled[cid] = countries[cid]
	return _save(menu,row.title,data,id,true)


# 发行目录只提供首次安装的作品。之后由玩家管理，改名、删除都不会导致再次安装。
static func install(menu):
	var tile_issue = _install_tiles()
	if tile_issue: return tile_issue
	var root = Packs.Files.path("data/worlds")
	if not DirAccess.dir_exists_absolute(root): return ""
	for file in DirAccess.get_files_at(root):
		if not file.ends_with(".json"): continue
		var marker = Library.ROOT+"installed-"+file.sha256_text()
		if FileAccess.file_exists(marker): continue
		var row = JSON.parse_string(FileAccess.get_file_as_string(root.path_join(file)))
		if not row is Dictionary or row.get("version")!=Library.WORLD_VERSION or not row.get("title") is String or not row.get("data") is Dictionary:
			return "附带世界文件无效 · "+file
		var issue = Library.Openings.unpack(row.data)
		if issue: return file+" · "+issue
		issue = menu.settings.presets.world_definition_problem(row.data)
		if issue: return file+" · "+issue
		var title = row.title
		var installed = Library.list_entries("world")
		var index = 1
		while installed.has(title):
			index += 1
			title = row.title.left(20)+" "+str(index)
		row.data.get_or_add("profile",{"description":""}).name = title
		issue = _save(menu,title,row.data,"")
		if issue: return issue
		var stamp = FileAccess.open(marker,FileAccess.WRITE)
		if not stamp: return "无法记录附带世界的安装状态。"
		stamp.store_string(title)
		stamp.close()
	return preload("workshop_samples.gd").install(menu.settings)


static func _install_tiles():
	# 初次使用时把随附地块写成普通工坊作品，已编辑或删除的内容不再从程序补回。
	var marker = Library.ROOT+"installed-tiles"
	if FileAccess.file_exists(marker): return ""
	var saved = Library.list_entries("tile")
	for tile in Tiles.Types.natural()+Tiles.Types.examples():
		if saved.has(tile.name): continue
		var issue = Library.save("tile",tile.name,tile)
		if issue: return issue
	var stamp = FileAccess.open(marker,FileAccess.WRITE)
	if not stamp: return "无法记录工坊地块的安装状态。"
	stamp.close()
	return ""


static func convert(menu):
	var old = FileAccess.file_exists(Packs.ROSTER)
	var roster_hash = FileAccess.get_sha256(Packs.ROSTER) if old else ""
	var legacy = menu.defaults.merged(Packs.with_entities())
	var countries = Packs.read_legacy_roster(menu.originals,legacy) if old else legacy
	if countries==null: return "国家名单无法转换，请检查 countries.json。原文件未变。"
	var worlds = Library.ROOT+"world"
	var count = 0
	if DirAccess.dir_exists_absolute(worlds):
		for file in DirAccess.get_files_at(worlds):
			if not file.ends_with(".json"): continue
			# 已升级的世界可能带有大量图片，启动时只需识别本程序写出的版本头。
			var input = FileAccess.open(worlds.path_join(file),FileAccess.READ)
			if not input: return "无法读取世界文件 · "+file.left(12)
			var header = '{"version":3,"local":true,"grouped":true,'
			if input.get_buffer(header.length())==header.to_utf8_buffer():
				input.close()
				continue
			input.seek(0)
			var row = JSON.parse_string(input.get_as_text())
			input.close()
			if not _valid(row,file): return "世界文件无效，未改写 "+file.left(12)
			if row.version==2 or row.version==Library.WORLD_VERSION:
				if row.version==Library.WORLD_VERSION:
					var issue = Library.Openings.unpack(row.data)
					if issue: return issue
				var roster = row.data.get("bundled",{})
				var old_roster = not row.get("local",false) and roster is Dictionary and roster.values().any(func(p):
					return p is Dictionary and menu.originals.has(p.get("id","")) and not p.has("species") and not p.has("population_mix"))
				if row.version==Library.WORLD_VERSION and not old_roster and not Maps.needed(row.data): continue
				var current_id = Library._world_id(row)
				if not current_id: return "世界编号无效 · "+row.title
				var result = _save(menu,row.title,row.data,current_id,row.version==2)
				if result: return row.title+" · "+result
				count += 1
				continue
			if row.version!=1: return "未知世界版本 · "+row.title
			var issue = _upgrade_first(menu,row,countries)
			if issue: return row.title+" · "+issue
			count += 1
	var files = {}
	if old: files[Packs.ROSTER] = roster_hash
	var path = Library.ROOT+"species"
	if not old and not DirAccess.dir_exists_absolute(path) and not Library.LOCAL.any(func(kind):return DirAccess.dir_exists_absolute(Library.ROOT+kind)):
		return "已转换 %d 个世界。" % count if count else ""
	var plan = Library.extract("world",menu.settings.defaults,{})
	plan.bundled = (countries if old else menu.defaults).duplicate(true)
	var problem = Species.collect(plan,plan.bundled)
	if problem: return problem
	if DirAccess.dir_exists_absolute(path):
		for file in DirAccess.get_files_at(path):
			if not file.ends_with(".json"): continue
			var source = path.path_join(file)
			var digest = FileAccess.get_sha256(source)
			var row = JSON.parse_string(FileAccess.get_file_as_string(source))
			if not _valid(row,file) or row.version!=1 or Species.profile_problem(row.data):
				return "种族文件无效，原稿未变 · "+file.left(12)
			var key = Species.Species.key(row.data)
			var known = plan.get("world_species",{}).values()
			if not known.any(func(item):return Species.Species.key(item.profile)==key):
				var result = Species.put(plan,"",row.data,key)
				if result.has("error"): return result.error+" · 未改写原种族"
			files[source] = digest
	# 旧公共方案没有所属世界。完整收录为待选方案，不自动覆盖任何世界的生效配置。
	for kind in Library.LOCAL:
		if kind=="opening": continue
		var folder = Library.ROOT+kind
		if not DirAccess.dir_exists_absolute(folder): continue
		for file in DirAccess.get_files_at(folder):
			if not file.ends_with(".json"): continue
			var source = folder.path_join(file)
			var digest = FileAccess.get_sha256(source)
			var row = JSON.parse_string(FileAccess.get_file_as_string(source))
			if not _valid(row,file) or row.version!=1: return "方案文件无效，原稿未变 · "+file.left(12)
			var error = _convert_scheme(menu.settings,kind,row.data)
			if error: return row.title+" · "+error+"，原稿未变。"
			error = Library.store_local(plan.get_or_add("collection",{}),kind,row.title,row.data)
			if error: return error
			files[source] = digest
	if not files:
		return "已转换 %d 个世界。" % count if count else ""
	var title = "工坊原野"
	var saved = Library.list_entries("world")
	var index = 1
	while saved.has(title):
		index += 1
		title = "工坊原野 %d" % index
	plan.profile = {"name":title,"description":""}
	for tile in Library.list_entries("tile").values():
		if not Tiles.Types.problem(tile):
			plan.get_or_add("world_tiles",{})[tile.id] = tile
	var issue = _save(menu,title,plan,"")
	if issue: return "工坊转换失败，原稿未变 · "+issue
	# 只有已完整写入、回读一致且在转换期间未变动的受管文件才退出旧目录。
	for file in files:
		if not files[file] or FileAccess.get_sha256(file)!=files[file]:
			return "工坊原稿已变动，未移除。请检查「"+title+"」。"
		var issue_copy = _preserve(file)
		if issue_copy: return issue_copy
	for file in files:
		if DirAccess.remove_absolute(file)!=OK: return "已转换到「"+title+"」，旧文件清理失败。"
	return "工坊作品已转入「凡世诸界」的「"+title+"」。请在世界属性中核对环境需求。"


static func _convert_scheme(panel,kind,data):
	match kind:
		"map":
			return Library.problem(kind,data,panel)
		"generator":
			return Tiles.Generator.problem(data)
		"partition":
			return panel.partition_editor._check(data)
		"wonder":
			var error = Library.Simulation.Wonders.problem(data)
			if error: return error
			if data.definitions.size()!=1 or data.seeds: return "实体基底格式无效"
			return ""
	return "未知的旧方案类型"


static func _valid(row,file):
	return row is Dictionary and row.get("title") is String and row.title.sha256_text()+".json"==file \
		and row.get("data") is Dictionary and row.has("version")


# 旧稿按内容保留，回读核对后才允许替换工作副本。备份不参加作品扫描。
static func _preserve(path):
	var digest = FileAccess.get_sha256(path)
	var folder = Library.ROOT+"originals/"+path.get_base_dir().get_file()
	if not digest or DirAccess.make_dir_recursive_absolute(folder)!=OK: return "无法归档原稿，已停止转换"
	var copy = folder.path_join(digest+".json")
	if not FileAccess.file_exists(copy) and DirAccess.copy_absolute(path,copy)!=OK: return "无法保存原稿副本"
	if FileAccess.get_sha256(copy)!=digest: return "原稿副本核对失败"
	return ""


static func _save(menu,title,data,id,legacy=false):
	var normal = JSON.parse_string(JSON.stringify(data,"",false,true))
	var issue = Library.Simulation.convert_world(normal)
	if not issue and legacy: issue = Library.Openings.convert(normal)
	if not issue and not legacy: Library.Openings.ensure(normal)
	if not issue: issue = menu.settings.presets.world_definition_problem(normal)
	if issue: return issue
	issue = Species.collect(normal,normal.bundled)
	if issue: return issue
	var imported = Maps.convert(menu.settings,normal)
	if imported.has("error"): return imported.error
	normal = imported.data
	if normal.has("generator"):
		issue = Tiles.collect(normal.get_or_add("world_tiles",{}),normal.generator)
		if issue: return issue
	issue = Library.Simulation.convert_world(normal)
	if issue: return issue
	# 新收录种族的版本号是整数，JSON 解析时统一为浮点。
	normal = JSON.parse_string(JSON.stringify(normal,"",false,true))
	issue = menu.settings.presets.world_problem(normal)
	if issue: return issue
	var path = Library.ROOT+"world/"+title.sha256_text()+".json"
	if id:
		issue = _preserve(path)
		if issue: return issue
	if legacy and id and not Library._matches_world(title,id):
		var old = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not old is Dictionary or old.get("version")!=1 or old.get("title")!=title or old.has("id") or id!=title.sha256_text().left(32):
			return "世界已变更"
		var row = {"title":title,"id":id,"local":true,"grouped":normal.get("generator",{}).has("groups"),
			"version":Library.WORLD_VERSION,"data":Library.Openings.pack(normal)}
		issue = Library._write(path,row)
	else: issue = Library.save("world",title,normal,id)
	if issue: return issue
	var check = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check is Dictionary or check.get("version")!=Library.WORLD_VERSION or check.get("data")!=Library.Openings.pack(normal):
		return "无法核对转换结果"
	return ""
