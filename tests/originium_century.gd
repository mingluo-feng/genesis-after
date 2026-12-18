extends "res://tests/workshop.gd"
## 使用正式世界列表开局，独立目录运行。输出逐年统计，不改动正在游玩的世界。
func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(_select("world","无名之地") and await _ready_map())
	preload("res://tests/roster.gd").select_settled(panel)
	panel.checks.originium.button_pressed = true
	while panel.watch.disabled: await process_frame
	panel.watch.pressed.emit()
	var w = screen.sim
	var swarm = w.nations.chong.people.keys().front()
	var entry = w.world_setup.entity_countries.front()
	var opening = w.history.front().duplicate(true)
	var collected = 0
	var born = 0
	var damage = {}
	print("开局 ",w.master," ",w.order)
	for year in 121:
		if year: w.step()
		var row = w.entity_countries.front()
		assert(w.history.back().round==year)
		for fact in row.conversions:
			assert(fact.species not in entry.bodiless and fact.species not in entry.rules.contact.immune)
			collected += fact.count
		var r = row.realm
		born += r.get("born",0)
		assert(collected==row.inside and row.inside+born==r.people)
		assert(r.nations.values().reduce(func(n,a):return n+a.population,0)==r.people)
		assert(row.archive.reduce(func(n,f):return n+f.count,0)==row.inside)
		var total = 0
		for tile in w.local_state.tiles.values(): total+=tile.people.get(swarm,0)
		for fact in w.wonders.audit:
			if fact.actual>0: damage[fact.target] = damage.get(fact.target,0)+fact.actual
		var living = r.nations.values().reduce(func(n,a):return n+a.people.get(swarm,0),0)
		var zones = row.sites.values().filter(func(s):return s.units>0)
		print("YEAR ",JSON.stringify([year]+w.nations.values().map(func(n):return n.pop)+[
			total,living,row.inside,r.people,zones.size(),zones.filter(func(s):return s.density>=800).size(),
			w.wonders.living.size(),damage.get("灾害死亡",0),damage.get("建筑损毁",0),damage.get("仓损千分比",0)]))
		if year in [40,120]:
			screen._refresh()
			var stamp = Records.fingerprint(w)
			var book = screen.game_view.wonder_history
			book.open()
			assert("居民收纳记录" in book.text.get_parsed_text())
			await _shot("realm-"+str(year))
			screen.game_view.close()
			await _shot("world-"+str(year))
			assert(stamp==Records.fingerprint(w))
	assert(opening==w.history[0] and collected>0 and born>0)
	assert(damage.get("灾害死亡",0)>0 and damage.get("建筑损毁",0)>0)
	print("收纳 ",w.entity_countries[0].realm.ecology," 奇观 ",damage)
	print("ORIGINIUM CENTURY PASS")
	quit()
