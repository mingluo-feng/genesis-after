extends SceneTree
## 在独立 APPDATA 下运行。只生成发行文件，玩家目录中的同名世界由工坊管理。
const Scene = preload("res://world.tscn")
const L = preload("res://game/world/workshop_library.gd")
const T = preload("res://game/world/world_templates.gd")
const Art = preload("art.gd")
const Names = preload("res://map/landmark_rules.gd")
const CountryEditor = preload("res://game/editors/countries/race_editor.gd")
const WORLDS = {
	"熔火原野":["river","燃纪","裂谷五邦","熔岩灼伤"],
	"月影之森":["moon","月升","星落林间"],
	"云海洞天":["cloud","开天","浮陆诸国"],
	"铜海机境":["copper","点火","炉心初燃"]
}
var panel


func _initialize():
	_run.call_deferred()


func _run():
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	panel = screen.menu.settings
	for title in WORLDS:
		var args = OS.get_cmdline_user_args()
		if args and title not in args: continue
		var issue = _build(title)
		if issue:
			push_error(title+" · "+issue)
			quit(1)
			return
	quit()


# 模板中的演化属性独立于居民的供需系统。在样例中将资源落到地块库存，避免重复结算。
func _stocks(plan,title):
	for row in T.STARTS[title].tiles:
		var tile = plan.world_tiles[T.Types.identity(row[1])]
		tile.attributes[row[2]] = row[3]
		if row.size()>5: tile.attributes.merge(row[5])
		if row[4]>0:
			tile.rules.append({"enabled":true,"every":1,"when":row[2],"sign":"<","threshold":row[3],
				"target":row[2],"op":"增加","amount":row[4]})
		plan.generator.types[tile.id] = tile.duplicate(true)
	plan.erase("genesis")


# 从符合国家需求的地块中选择开阔、有同类邻地、离其他首都较远的位置。
func _sites(map,preferences):
	var capitals = {}
	var distances = {}
	for cid in preferences:
		var best = -1
		var home = ""
		for t in map.land:
			if distances.get(t,99)==0 or T.Types.label(map,t)!=preferences[cid]: continue
			var score = 10*mini(6,distances.get(t,99))
			for neighbor in map.near[t]:
				score += 2 if T.Types.label(map,neighbor)==preferences[cid] else 1
			if score>best:
				best = score
				home = t
		if not home: return {}
		capitals[cid] = home
		var queue = [home]
		distances[home] = 0
		while queue:
			var t = queue.pop_front()
			for neighbor in map.near[t]:
				if map.land.has(neighbor) and distances.get(neighbor,99)>distances[t]+1:
					distances[neighbor] = distances[t]+1
					queue.append(neighbor)
	return capitals


func _build(title):
	var spec = WORLDS[title]
	var plan = T.create(panel.defaults.merged({"regions":120},true),title)
	var design = load("res://tools/world_samples/"+spec[0]+".gd")
	var homes = design.design(plan)
	for country in plan.bundled.values():
		CountryEditor.complete_draft(country,panel.host.sim.initial_action_points())
	for row in plan.generator.groups.rows:
		if plan.world_tiles[row.tile].params.surface!="水域": continue
		var link = T.Groups.Distribution.make("g/"+row.id)
		link.id = (plan.key+"/water/"+row.id).sha256_text().left(16)
		link.name = row.name+"连片"
		link.mode = "相互连接"
		link.weight = 40
		plan.generator.groups.distribution.append(link)
	_stocks(plan,title)
	plan.strength = 32
	if not plan.has("view_layers"): plan.view_layers = preload("res://map/view_settings.gd").defaults()
	plan.naming = {"format":Names.FORMAT,"rules":[]}
	for tile in plan.world_tiles.values():
		var test = Names.condition("tile","=",0)
		test.key = tile.name
		var shape = "lake" if tile.params.surface=="水域" else "area"
		var rule = Names.rule(tile.name,shape,"",[test],1)
		rule.pattern = tile.name
		plan.naming.rules.append(rule)
	plan.profile.calendar = {"name":spec[1],"start":0,"yuan":true,"countries":{}}
	plan.profile.cover = Art.cover(spec[0])
	var issue = L.WorldSpecies.collect(plan,plan.bundled)
	if issue: return issue
	var species = {}
	for row in plan.world_species.values():
		species[(plan.key+"/"+row.profile.name).sha256_text().left(32)] = row
	plan.world_species = species
	plan.local_views = preload("topics.gd").make(title,plan)
	plan = L.extract("world",plan,plan.bundled)
	plan = JSON.parse_string(JSON.stringify(plan,"",false,true))
	var signature = panel._spec(plan,plan.key)
	var map = panel._build_data(signature)
	if map.shape_error: return map.shape_error
	var layout = panel.tile_editor.Generator.generate(map,plan.generator)
	if layout.has("error"): return layout.error
	map = map.with_distribution(layout)
	plan.capitals = _sites(map,homes)
	if plan.capitals.size()!=plan.bundled.size(): return "无法按地貌安排全部首都"
	var item = L.Openings.capture(plan)
	item.default = true
	item.map_id = L.Openings.map_id(signature)
	item.description = "、".join(plan.bundled.values().map(func(c):return c.name))+"。"
	plan.collection = {"opening":{spec[2]:item}}
	issue = panel.presets.world_problem(plan)
	if issue: return issue
	var report = {}
	var world = panel._compose_world(plan,map,plan.bundled,report)
	if not world or not world.configure(plan.bundled): return "开局失败 "+str(report)
	if report.fit.missing: return "缺少资源 "+str(report.fit.missing)
	world.start(plan.key)
	print(title," · ",item.description," ",species.size()," 族 ",plan.capitals," 需求 ",report.fit.needs.size()," 响应 ",report.fit.responses.size())
	var row = {"version":L.WORLD_VERSION,"title":title,"data":L.Openings.pack(plan),"id":plan.key.sha256_text().left(32)}
	row.catalog = L.metadata("world",row)
	row.catalog.source = "随附"
	if spec.size()>3: row.edition = spec[3]
	var file = FileAccess.open("res://data/worlds/"+title+".json",FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify(row,"\t",false,true)+"\n"): return "写入失败"
	file.close()
	return ""
