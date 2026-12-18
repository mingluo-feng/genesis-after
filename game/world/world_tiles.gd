extends RefCounted
const References = preload("world_references.gd")
const Pack = preload("res://simulation/genesis/package.gd")
## 世界保存全部地块定义，地图的分布方案只保存启用的副本。
const Generator = preload("res://map/tile_generator.gd")
const Types = Generator.Types


static func scoped(panel):
	return panel.scoped_roster or panel.entry=="export"


static func problem(items,recipe={}):
	if not items is Dictionary: return "世界地块库格式无效"
	for id in items:
		var issue = Types.problem(items[id])
		if issue: return issue
		if id!=items[id].id: return "世界地块编号不匹配"
	return conflict(items,recipe)


static func conflict(items,recipe):
	if not recipe is Dictionary or not recipe.get("types",{}) is Dictionary:
		return "地图地块格式无效"
	for id in recipe.get("types",{}):
		if items.has(id) and items[id]!=recipe.types[id]:
			# 工坊 JSON 中的整数读回为浮点数。同一份作品在另存后仍应能复用。
			if JSON.parse_string(JSON.stringify(items[id],"",false,true))==JSON.parse_string(JSON.stringify(recipe.types[id],"",false,true)): continue
			return "本世界已有不同设定的同名地块「%s」，请先处理重名。" % items[id].name
	return ""


static func collect(items,recipe):
	var issue = conflict(items,recipe)
	if issue: return issue
	for id in recipe.get("types",{}):
		if not items.has(id): items[id] = recipe.types[id].duplicate(true)
	return ""


static func add_many(panel,tiles):
	# 只收录新定义。先检查整批，避免重名或错误让世界只收到一部分。
	var additions = {}
	var program = panel.genesis_pack
	for tile in tiles:
		var issue = Types.problem(tile)
		if issue: return issue
		if panel.world_tiles.has(tile.id): return "本世界已有「%s」，请取消勾选。" % tile.name
		if additions.has(tile.id): return "选中了两个「%s」，请只保留一个。" % tile.name
		var entry = tile.duplicate(true)
		if entry.has("genesis"):
			var joined = Pack.merge_pack(program if program else Pack.blank(),entry.genesis)
			if joined.error: return joined.error
			program = joined.pack
			entry.erase("genesis")
		additions[tile.id] = entry
	var conflict_text = conflict(additions,panel.tile_editor.recipe)
	if conflict_text: return conflict_text
	var visual_issue = preload("res://map/real_view.gd").check({"genesis":program,"world_tiles":panel.world_tiles.merged(additions)}.merged({"real_view":panel.real_view} if panel.real_view else {}))
	if visual_issue: return visual_issue
	if not is_same(program,panel.genesis_pack):
		var preview = panel.frozen_draft()
		preview.genesis = program
		preview.world_tiles = panel.world_tiles.merged(additions)
		var target_issue = preload("works.gd").check_targets(preview,panel)
		if target_issue: return target_issue
	panel.genesis_pack = program
	panel.world_tiles.merge(additions)
	_refresh(panel)
	return ""


static func rekey(tile,id):
	if tile.has("genesis") and tile.id!=id:
		var p = tile.genesis
		Pack.rename_holder(p,"type/"+tile.id,"type/"+id)
		p.tile_types = {id:p.tile_types[tile.id]}
	tile.id = id


static func put(panel,tile,editing=""):
	var issue = Types.problem(tile)
	if issue: return issue
	var id = tile.id
	if id!=editing and panel.world_tiles.has(id):
		return "本世界已有同名地块，请换个名称。"
	if id!=editing: return add_many(panel,[tile])
	var program = panel.genesis_pack
	if tile.has("genesis"):
		var joined = Pack.merge_pack(program if program else Pack.blank(),tile.genesis)
		if joined.error: return joined.error
		program = joined.pack
		tile = tile.duplicate()
		tile.erase("genesis")
	issue = preload("res://map/real_view.gd").check({"genesis":program,"world_tiles":panel.world_tiles.merged({id:tile},true)}.merged({"real_view":panel.real_view} if panel.real_view else {}))
	if issue: return issue
	var recipe = panel.tile_editor.recipe
	var active = recipe.get("types",{}).has(id)
	if active:
		# 先校验地貌匹配等约束，校验失败保留原来的地图和世界地块。
		recipe = recipe.duplicate(true)
		recipe.types[id] = tile.duplicate(true)
		issue = Generator.problem(recipe)
		if issue: return issue
		if panel.base_sample:
			issue = Generator.generate(panel.base_sample,recipe).get("error","")
			if issue: return issue
	panel.genesis_pack = program
	panel.world_tiles[id] = tile.duplicate(true)
	if active: panel.tile_editor.recipe = recipe
	_refresh(panel)
	return ""


static func remove(panel,id):
	var recipe = panel.tile_editor.recipe
	if recipe.has("groups") and recipe.types.has(id): return "请先在「地块配置」中移除引用该地块的分组。"
	var next = {"genesis":panel.genesis_pack.duplicate(true)}
	var blocked = References.change(next,"type/"+id)
	if blocked: return blocked
	if recipe.get("types",{}).has(id):
		recipe = recipe.duplicate(true)
		recipe.types.erase(id)
		recipe.choices.erase(id)
		for choice in recipe.choices.values(): choice.get("neighbors",{}).erase(id)
		if not recipe.choices:
			recipe = {}
		else:
			var issue = Generator.problem(recipe)
			if not issue and panel.base_sample:
				issue = Generator.generate(panel.base_sample,recipe).get("error","")
			if issue: return issue+"。请先在「地图制作」调整地块分布。"
		panel.tile_editor.recipe = recipe
	panel.genesis_pack = next.genesis
	panel.world_tiles.erase(id)
	_refresh(panel)
	return ""


static func _refresh(panel):
	panel.refresh_tile_count()
	# 未分布的地块也能补齐已有种族的属性引用。嵌套编辑时返回总览再刷新预览。
	if panel.visible: panel._refresh()
