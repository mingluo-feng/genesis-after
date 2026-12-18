extends RefCounted
## 只安装当前版本的随附作品。已安装的文件不改写。
const Library = preload("workshop_library.gd")
const Tiles = preload("world_tiles.gd")
const Packs = Library.Simulation.Packs

static func install(menu):
	var tile_issue = _install_tiles()
	if tile_issue: return tile_issue
	var root = Packs.Files.path("data/worlds")
	if not DirAccess.dir_exists_absolute(root): return ""
	for file in DirAccess.get_files_at(root):
		if not file.ends_with(".json"): continue
		var row = JSON.parse_string(FileAccess.get_file_as_string(root.path_join(file)))
		if not row is Dictionary or row.get("version")!=Library.WORLD_VERSION or not row.get("catalog") is Dictionary or row.catalog.get("id")!=row.get("id") or not row.get("title") is String or not row.get("data") is Dictionary:
			return "附带世界文件无效 · "+file
		# 新版随附作品单独登记。同名原稿保留，新版用下一个空闲名称安装一次。
		var edition = row.get("edition","")
		if not edition is String or edition.length()>8 or edition.strip_escapes()!=edition: return "随附版本名无效 · "+file
		# 沿用随附版的安装标记，防止改名后重复发放或恢复玩家已删除的作品。
		var install_file = "河谷原野.json" if file=="熔火原野.json" else file
		var marker = Library.ROOT+"installed-"+(install_file+edition).sha256_text()
		if FileAccess.file_exists(marker): continue
		var issue = Library.Openings.unpack(row.data)
		if issue: return file+" · "+issue
		issue = menu.settings.presets.world_definition_problem(row.data)
		if issue: return file+" · "+issue
		issue = Library.WorldSpecies.collect(row.data,row.data.bundled)
		if not issue and row.data.has("generator"): issue = Tiles.collect(row.data.get_or_add("world_tiles",{}),row.data.generator)
		if issue: return issue
		var title = row.title
		var installed = Library.list_entries("world")
		# 安装标记丢失或版本名变更时，不再复制已有的相同世界。
		var prior = _same_world(installed,row.data)
		if prior:
			if Library.write_text(marker,prior): return "无法记录附带世界的安装状态。"
			continue
		var index = 1
		while installed.has(title) or FileAccess.file_exists(Library.ROOT+"world/"+title.sha256_text()+".json"):
			index += 1
			var suffix = " · "+edition if edition else ""
			if not edition or index>2: suffix += " "+str(index)
			title = row.title.left(24-suffix.length())+suffix
		row.data.get_or_add("profile",{"description":""}).name = title
		issue = Library.save("world",title,row.data,"","",{"source":"随附"})
		if issue: return issue
		var stamp = FileAccess.open(marker,FileAccess.WRITE)
		if not stamp: return "无法记录附带世界的安装状态。"
		stamp.store_string(title)
		stamp.close()
	return preload("workshop_samples.gd").install(menu.settings)


static func _same_world(installed,world):
	var probe = world.duplicate()
	probe.profile = world.get("profile",{}).duplicate()
	for title in installed:
		probe.profile.name = title
		if installed[title]==probe: return title
	return ""


static func _install_tiles():
	# 初次使用时把随附地块写成普通工坊作品，已编辑或删除的内容不再从程序补回。
	var marker = Library.ROOT+"installed-tiles"
	if FileAccess.file_exists(marker): return ""
	var saved = Library.list_entries("tile")
	for tile in Tiles.Types.natural()+Tiles.Types.examples():
		if saved.has(tile.name): continue
		var issue = Library.save("tile",tile.name,tile,"","",{"source":"随附"})
		if issue: return issue
	var stamp = FileAccess.open(marker,FileAccess.WRITE)
	if not stamp: return "无法记录工坊地块的安装状态。"
	stamp.close()
	return ""
