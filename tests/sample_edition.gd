extends "res://tests/workshop.gd"
## 隔离目录模拟已安装标记与玩家同名改稿。只读写当前世界格式。
const Install = preload("res://game/world/world_install.gd")
const Library = Install.Library
const TITLE = "熔火原野"


func _run():
	assert(not DirAccess.dir_exists_absolute(Library.ROOT))
	var original = JSON.parse_string(FileAccess.get_file_as_string("res://data/worlds/"+TITLE+".json")).data
	assert(not Library.Openings.unpack(original))
	original.profile.description = "玩家保留稿"
	assert(not Library.save("world",TITLE,original))
	var path = Library.ROOT+"world/"+TITLE.sha256_text()+".json"
	var digest = FileAccess.get_sha256(path)
	var marker = FileAccess.open(Library.ROOT+"installed-"+(TITLE+".json").sha256_text(),FileAccess.WRITE)
	marker.store_string(TITLE)
	marker.close()
	var previous = FileAccess.open(Library.ROOT+"installed-"+(TITLE+".json熔岩").sha256_text(),FileAccess.WRITE)
	previous.store_string(TITLE)
	previous.close()
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	assert(not menu.conversion_notice,menu.conversion_notice)
	var ids = {}
	var worlds = Library.list_entries("world",ids)
	var other = TITLE+" · 熔岩灼伤"
	assert(worlds[TITLE].profile.description=="玩家保留稿")
	assert(worlds[other].profile.name==other and ids[TITLE]!=ids[other])
	assert(not Install.install(menu))
	assert(worlds==Library.list_entries("world") and FileAccess.get_sha256(path)==digest)
	panel = menu.settings
	menu.worlds.open()
	menu.worlds.rows[other].pressed.emit()
	menu.new_game.pressed.emit()
	assert(await _ready_map(),panel.hint.text)
	var draft = panel.frozen_draft()
	var cid = draft.roster.front()
	var map = panel.sample
	var hot = map.land.find_key("熔岩河")
	assert(hot and panel.openings.can_place() and panel.openings.active.allow_add)
	assert(map.sites(draft.key,120,1).has(hot))
	# 保留默认首都，也允许从开局界面主动改到熔岩。两种选择均用同一规则结算。
	_compare(draft,cid,false)
	panel._tab(1)
	panel.site_buttons[cid].pressed.emit()
	panel.preview.picked.emit(hot)
	assert(await _ready_map() and panel.capitals[cid]==hot,panel.hint.text)
	assert(panel.preview.frame.owners[hot]==cid)
	_compare(panel.frozen_draft(),cid,true)
	panel._tab(0)
	await _shot("熔岩定都")
	var sim = panel.new_world()
	assert(sim and sim.world_id==ids[other] and sim.order.size()==5 and sim.capital_site(cid)==hot)
	sim.step()
	var restored = Records.restore(Records.store(sim))
	assert(restored and restored.capital_site(cid)==hot and Records.fingerprint(restored)==Records.fingerprint(sim))
	print("SAMPLE EDITION PASS")
	quit()


# 关掉单项响应作对照，保留资源短缺与其他环境压力。直接结年以排除行动中的人口调动。
func _compare(plan,cid,hot):
	var site = plan.capitals[cid]
	var sid = plan.bundled[cid].population_mix.keys().front()
	var baseline = plan.duplicate(true)
	var responses = plan.bundled[cid].species_profiles[sid].habitat.responses
	baseline.habitat.profiles[sid] = {"responses":responses.filter(func(r):return r.effect!="mortality")}
	var counts = []
	for d in [baseline,plan]:
		var report = {}
		var roster = panel.participants(d)
		var sim = panel._compose_world(d,panel.sample,roster,report)
		assert(sim and sim.configure(roster),str(report.get("error")))
		sim.start(d.key)
		var env = sim.habitat.current[site]
		for country in roster.values():
			for id in country.species_profiles:
				var q = sim.habitat.assess(id,env)
				var hit = q.get("responses",[]).any(func(r):return r.rule.effect=="mortality")
				var immune = country.species_profiles[id].name=="绒火群"
				assert(hit==(hot and not immune and (id!=sid or not counts.is_empty())))
		sim.close_year()
		counts.append(sim.nations[cid].people[sid])
	assert(counts[0]-counts[1]==(50 if hot else 0),str(counts))
	print("CAPITAL ",site," without/with burn ",counts)
