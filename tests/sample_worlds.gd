extends "res://tests/workshop.gd"
## 从全新目录安装并进入每张随附地图。可加 -- --century 跑满百年。
const Templates = preload("res://game/world/world_templates.gd")
const Metrics = preload("res://map/map_metrics.gd")


func _geography(title,world):
	var map = world.geography
	var start = world.capital_site(world.order.front())
	var visited = {start:true}
	var queue = [start]
	while queue:
		var site = queue.pop_front()
		for t in map.near[site]:
			if visited.has(t) or map.land[t]=="水域": continue
			visited[t] = true
			queue.append(t)
	var water = 0
	var mountains = 0
	for t in map.land:
		var env = map.cells[t].environment
		if map.land[t]=="水域":
			assert(env["水深"]>0)
			water += 1
		if env["山地"]: mountains += 1
	print(title," 水域 ",water," 山地 ",mountains," 首都所在连片陆地 ",visited.size())
	if title=="熔火原野":
		assert(water==0 and not map.lakes and not map.deep)
		assert(map.land.values().count("熔岩河")>0)
		for t in map.land:
			for f in ["水面","水深","沿海","河流","湿度"]: assert(map.cells[t].environment.get(f,0)==0)
		for cid in world.order: assert(map.land[world.capital_site(cid)]!="熔岩河")
	else:
		assert(water>0 or title=="铜海机境")
	assert(mountains>0)
	for cid in world.order:
		assert(visited.has(world.capital_site(cid)),title+" · "+cid)


func _dry(world,year):
	var cycle = world.surface_cycle
	assert(not cycle.law_system.current.error,cycle.law_system.current.error)
	var frame = world.history[year]
	assert(frame.surface.size()==120)
	for t in frame.surface:
		var page = frame.surface[t]
		var site = cycle.state.tiles[t]
		assert(page.water==0 and page.pool==0 and not page.has("basin"))
		assert(site.nature.pool==0 and site.nature.water==0 and site.groundwater==0)
		assert(not site.nature.channels.values().any(func(edge):return not edge.to.is_empty()))
		if year:
			assert(page.rain==0 and page.drought==0 and page.flood==0)
			assert(site.actual_heat==world.geography.cells[t].environment["温度"]*10)


func _surface(world):
	var site = world.capital_site(world.order.front())
	for year in [1,10]:
		var frame = world.history[year]
		var page = frame.surface[site]
		var readings = Metrics.project(frame,[Metrics.preset("cover"),Metrics.preset("fields")],null)
		assert(is_equal_approx(readings.cover[site],page.cover*.1))
		assert(is_equal_approx(readings.fields[site],page.fields*.1))
		print(site," ",year," 植被 ",readings.cover[site]," 田地 ",readings.fields[site]," 土壤水 ",page.water)
	assert(world.history[1].surface[site].cover!=world.history[10].surface[site].cover)


func _check_art(title,plan,images):
	assert(not plan.has("surface"),title)
	for tile in plan.world_tiles.values():
		var expected = tile.duplicate(true)
		expected.image = ""
		Templates.Art.paint(expected)
		assert(expected.image and expected.image==tile.image and tile==plan.generator.types[tile.id])
		var digest = tile.image.sha256_text()
		assert(not images.has(digest),tile.name)
		images[digest] = tile.name


func _depleted(source):
	var plan = source.duplicate(true)
	for tile in plan.world_tiles.values():
		for name in tile.attributes:
			if Templates.IDS[source.profile.name].defs.has(name): tile.attributes[name] = 0
		tile.rules.clear()
		plan.generator.types[tile.id] = tile
	var map = panel._build_data(panel._spec(plan,plan.key))
	var layout = panel.tile_editor.Generator.generate(map,plan.generator)
	assert(not layout.has("error"))
	map = map.with_distribution(layout)
	assert(map.frozen.biomes.sites==panel.sample.frozen.biomes.sites)
	var report = {}
	var sim = panel._compose_world(plan,map,panel.participants(plan),report)
	assert(sim and sim.configure(panel.participants(plan)),str(report))
	sim.start(plan.key)
	sim.step()
	return sim


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(not menu.conversion_notice,menu.conversion_notice)
	var seen = {}
	var images = {}
	var args = OS.get_cmdline_user_args()
	for title in Templates.STARTS:
		if args.has("--only") and title!=args[args.find("--only")+1]: continue
		print("OPEN ",title)
		menu.worlds.open()
		assert(menu.worlds.rows.has(title),title)
		_check_art(title,menu.worlds.worlds[title],images)
		menu.worlds.rows[title].pressed.emit()
		assert(menu.art.texture!=menu.world_picture)
		await _shot(title+"-封面")
		menu.new_game.pressed.emit()
		assert(await _ready_map(),panel.hint.text)
		var draft = panel.frozen_draft()
		assert(draft.profile.name==title and draft.key==Templates.create(panel.defaults,title).key)
		assert(draft.roster.size()==5 and draft.bundled.size()==5 and not panel.watch.disabled)
		assert(draft.capitals==menu.worlds.worlds[title].capitals and draft.capitals.size()==5)
		for c in draft.bundled.values():
			assert(not seen.has(c.name) and not seen.has(c.id) and c.story)
			assert(c.stats.ap==c.country_base["属性"]["行动力"]["初值"],c.name)
			var saved = preload("res://game/editors/countries/race_editor.gd").complete_draft(c.duplicate(true),-1)
			assert(c.flavor==saved.flavor and c.stats.ap==saved.stats.ap,c.name)
			seen[c.name] = true
			seen[c.id] = true
		var fit = panel.compatibility
		assert(fit.needs and not fit.missing and fit.responses)
		await _shot(title+"-开局")
		var world = panel.new_world()
		assert(world,panel.hint.text)
		_geography(title,world)
		if title=="熔火原野":
			_dry(world,0)
			var package = preload("res://game/world/world_package.gd")
			var file = "user://熔火原野.world"
			assert(not package.write(file,package.snapshot(panel,draft,world.journal.world)))
			var check = package.read(file,panel)
			assert(not check.has("error"),str(check.get("error")))
			assert(check.data.capitals==draft.capitals and check.data.tile_laws==draft.tile_laws)
			assert(fit.needs.size()==5)
			for need in fit.needs:
				var profile = world.Habitat.effective(world.habitat.profiles,need.sid)
				assert(profile.humidity[0]==0 and profile.breath=="air")
			print("DRY OPENING PASS")
			if args.has("--only"):
				screen.terrain_tools.restore_plan(world.creation.data)
				screen._install(world)
				await _shot(title+"-元年")
		for cid in draft.roster: assert(world.capital_site(cid)==draft.capitals[cid])
		world.step()
		if title=="熔火原野": _dry(world,1)
		var control = _depleted(draft)
		for need in fit.needs:
			if not need.rate: continue
			var supply = world.habitat.current[need.site].consumption[need.sid][need.field]
			assert(supply.actual>0,title+" "+str(need))
			assert(control.habitat.current[need.site].consumption[need.sid][need.field].actual==0)
		var stamp = Records.fingerprint(world)
		var replay = Records.restore(Records.store(world))
		assert(replay and Records.fingerprint(replay)==stamp,title)
		var fork = Records.branch(world,0)
		assert(fork)
		fork.step()
		assert(fork.history[1].nations==world.history[1].nations and Records.fingerprint(world)==stamp)
		var years = 100 if args.has("--century") else 10
		for year in range(2,years+1):
			world.step()
			if title=="熔火原野": _dry(world,year)
			if year<=10: control.step()
			if year==10: assert(control.history[10].nations!=world.history[10].nations,title)
			if year==10 and title=="熔火原野": _surface(world)
			if year in [10,50,100]:
				var population = {}
				for cid in world.order:
					population[draft.bundled[cid].name] = world.nations[cid].people.values().reduce(func(a,b):return a+b,0)
				print(title," ",year," ",population)
		if title=="熔火原野":
			print("DRY YEARS PASS ",years)
			if args.has("--only"):
				screen._refresh()
				await _shot(title+"-演化")
		panel.cancel()
	print("SAMPLE WORLDS PASS")
	quit()
