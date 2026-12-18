extends "res://tests/workshop.gd"
const C = preload("res://game/history/chronicle.gd")
const Calendar = Records.Calendar
const Sim = preload("res://simulation/core/simulation.gd")
const F = preload("res://simulation/evolution/foundation.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.new_game.pressed.emit()
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map())
	var profile = panel.profile
	profile.edit()
	profile.name_field.text = "曙光群岛"
	profile.era.text = "创世历"
	profile.first.value = 350
	profile._preview_date()
	profile.reign.text = "启明"
	profile.reign.text_changed.emit("启明")
	var cid = profile.country.get_selected_metadata()
	assert(profile.sample.text=="创世历350年 → 创世历351年")
	await _shot("calendar-settings")
	profile.apply()
	assert(not profile.visible,profile.notice.text)
	var value = profile.data.calendar
	assert(value.countries[cid]=="启明")
	assert(not Calendar.valid(value.merged({"start":-1},true)))
	assert(not Calendar.valid(value.merged({"start":0.5},true)))
	assert(Calendar.new(value.merged({"start":1,"yuan":true},true)).date(0)=="创世历元年")
	var world = panel.new_world()
	assert(world and world.creation.data.profile.calendar==value)
	screen._install(world)
	assert(screen.date_label.text=="创世历350年")
	var before = Records.fingerprint(world)
	assert("启明元年" in C.report(world,cid,0))
	var slot = Records.store(world)
	assert(Records.slot_date(slot)=="创世历350年")
	var restored = Records.restore(slot)
	assert(restored and Records.fingerprint(restored)==before)
	assert("启明元年" in C.report(restored,cid,0))
	assert(Calendar.from_creation(restored.creation).date(0)=="创世历350年")
	var fork = Records.branch(restored,0)
	assert(Calendar.from_creation(fork.creation).date(2)=="创世历352年")
	assert(Records.fingerprint(world)==before)
	await _shot("calendar-custom")
	assert(await _delayed())
	print("WORLD CALENDAR PASS")
	quit()


func _delayed():
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("合流",0,58,60,w.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	var ids = w.catalog.initial.slice(0,3)
	var id = ids[1]
	var pack = F.cycle(ids)
	pack["规律"]["元年建邦"]["条件"] = "T.年份-2"
	pack["规律"].erase("三年解约")
	assert(w.set_world({"regions":map,"variant":"ruling","habitat":Sim.Habitat.defaults(),"civil_laws":pack}))
	assert(w.configure_templates(ids))
	w.start(map.key)
	screen._install(w)
	assert(screen.date_label.text=="第0年" and screen.game_view.first_year.text=="第0年")
	var old = Records.read_slot(Records.store(w))
	old.erase("when")
	assert(Records.restore_data(old).history==w.history)
	await _shot("calendar-default")
	var cfg = {"name":"创世历","start":349,"yuan":false,"countries":{id:"开国"}}
	w.creation = {"data":{"profile":{"calendar":cfg}}}
	for i in 4: w.step()
	assert(w.nations[id].established==3)
	var before = Records.fingerprint(w)
	assert("待建国" in C.report(w,id,2))
	assert("开国元年" in C.report(w,id,3))
	assert("开国二年" in C.report(w,id,4))
	screen._install(w,0,id)
	screen._open_book()
	var book = screen.book
	assert(book.years.item_count==2 and book.spans[0]==[3,4])
	assert("开国元年" in book.chapter_dates.text and "创世历352年" in book.chapter_dates.text)
	book.show_era(3)
	assert(book.chosen==3 and "开国元年" in book.narrative.get_parsed_text(),book.narrative.get_parsed_text())
	await _shot("calendar-history")
	book.show_round(3)
	assert(book.chosen==3 and "开国元年" in book.report_title.text and "创世历352年" in book.source.text)
	await _shot("calendar-country")
	var fork = Records.branch(w,3)
	assert(preload("res://game/history/branch_history.gd").new().build(w,fork,3))
	book._archive()
	var archive = book.archive_panel
	archive._switch(4)
	assert(archive.first.value==349 and archive.last.value==353)
	archive.hide()
	book.hide()
	screen._scrub(2)
	assert(screen.date_label.text=="创世历351年")
	book.prepare()
	assert(id not in book.readers and screen.book_button.disabled)
	assert(Records.fingerprint(w)==before)
	return true
