extends "res://tests/home_navigation.gd"
const Plans = preload("res://game/world/opening_plans.gd")
const Library = preload("res://game/world/workshop_library.gd")

func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	menu = screen.menu
	panel = menu.settings
	var page = panel.openings
	var draft = panel.defaults.duplicate(true)
	draft.bundled = menu.defaults.duplicate(true)
	draft.collection = {}
	var cid = menu.catalog.initial.front()
	var other = panel.defaults.merged(panel._preset_plan(1),true)
	other.bundled = draft.bundled.duplicate(true)
	assert(not Library.store_local(draft.collection,"map","B",Library.extract("map",other,{})))
	draft.collection.opening = {}
	for index in 2:
		var base = [draft,other][index].duplicate(true)
		base.erase("collection")
		base.roster = [cid]
		panel.open("edit",base)
		assert(await _ready_map())
		var data = Plans.capture(panel.frozen_draft())
		data.capitals[cid] = panel.preview.frame.nations[cid].land[0]
		data.map_id = Plans.map_id(panel.current_spec())
		data.allow_sites = false
		data.default = index==0
		data.spacing = 9
		draft.collection.opening[["A","B"][index]] = data
	assert(not Plans.problem(draft.collection.opening,draft.bundled))
	# 旧版顶层名单为空，实际默认方案已有一国。试跑、导出和开局使用同一份设置。
	draft.speed = 4
	draft.pause = 45
	draft.collection.trial = {"旧阵容":{"roster":[cid],"spacing":6.0}}
	assert(not Plans.convert(draft))
	panel.open("edit",draft)
	assert(await _ready_map())
	assert(panel.collection.opening["旧阵容"].spacing==6 and not panel.collection.has("trial"))
	assert(panel.frozen_draft().roster==[cid] and panel.spacing.value==9 and not panel.trial_button.disabled)
	panel.basis_editor.edit()
	panel.basis_editor.stock.ore = 43
	panel.basis_editor.apply()
	assert(panel.stock.ore==draft.collection.opening.A.stores.ore)
	panel.desk.buttons["试跑三年"].pressed.emit()
	assert(panel.presets.trial_report.visible and "1 国" in panel.presets.trial_report.dialog_text)
	panel.presets.trial_report.hide()
	var site = draft.collection.opening.B.capitals[cid]
	page.begin_edit("B")
	assert(await _ready_map() and panel.capitals[cid]==site and panel.key_field.text==other.key)
	page.notes.text = "改简介保留出发地"
	page.save()
	assert(await _ready_map() and panel.key_field.text==draft.key)
	assert(panel.collection.opening.B.capitals[cid]==site and panel.collection.opening.B.map_id==draft.collection.opening.B.map_id)
	panel.desk.buttons["资源关联与分配"].pressed.emit()
	assert(not panel.restore_button.is_visible_in_tree() and not page.time_box.is_visible_in_tree())
	page.restore()
	assert(panel.collection.opening.B.description=="改简介保留出发地")
	panel._tab(0)
	var package = preload("res://game/world/world_package.gd")
	assert(not package.export_world("user://check.world",panel))
	var stored = JSON.parse_string(FileAccess.get_file_as_string("user://check.world"))
	assert(stored.format==package.FORMAT and not Plans.RUNTIME_FIELDS.any(func(key):return stored.data.has(key)))
	assert(stored.data.collection.opening.A.default and not stored.data.collection.has("trial"))
	var read = package.read("user://check.world",panel)
	assert(read.has("data") and read.get("ready",true) and read.data.roster==[cid],str(read.get("error")))
	var old = stored.duplicate(true)
	for version in ["genesis-world-1","genesis-world-2"]:
		old.format = version
		assert(package.inspect(old,panel).has("error"))
	var mixed = stored.duplicate(true)
	mixed.data.roster = []
	assert(package.inspect(mixed,panel).has("error"))
	mixed = stored.duplicate(true)
	mixed.data.erase("bundled")
	assert(package.inspect(mixed,panel).has("error"))
	panel.open("play",panel.presets.world_plan(read.data))
	assert(await _ready_map() and not panel.watch.disabled)
	assert(panel.speed.selected==0 and panel.pause_year.value==0)
	panel.presets.ask("world")
	assert(not panel.presets.dialog.visible)
	assert(page.choose("map","B"))
	page.picker.open("opening")
	page.picker._select("B")
	assert(not page.picker.get_ok_button().disabled and "B" in page.picker.notice.text)
	await _shot("follow-map")
	page.picker._accept()
	assert(await _ready_map() and panel.capitals[cid]==site and page.chosen.map=="B")
	assert(not page.choose("opening","A"))
	assert(await _ready_map() and panel.key_field.text==draft.key)
	page.fields.ore.value = 59
	panel.spacing.value = 6
	var world = panel.new_world()
	assert(world)
	var slot = Records.store(world)
	var copies = screen.saved_collection
	copies.from_save(Records.read_slot(slot))
	copies._export("user://recovered.world")
	copies.hide()
	var recovered = package.read("user://recovered.world",panel)
	assert(recovered.has("data"),str(recovered.get("error")))
	panel.open("play",panel.presets.world_plan(recovered.data))
	assert(await _ready_map() and panel.stock.ore==59 and panel.spacing.value==6)
	assert(panel.collection.opening.A.spacing==9 and not panel.collection.opening.A.default)
	assert(panel.prepare_world(panel.frozen_draft()).journal.world==world.journal.world)
	assert(Records.fingerprint(Records.restore(slot))==Records.fingerprint(world))
	draft.collection.erase("map")
	panel.open("edit",draft)
	assert(await _ready_map())
	page.begin_edit("B")
	assert(page.picker.rebind.visible and not page.original and panel.collection.opening.B.capitals[cid]==site)
	page.picker.rebind.hide()
	print("OPENING CONSISTENCY PASS")
	quit()
