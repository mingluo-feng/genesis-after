extends "res://tests/workshop.gd"
const Fixture = preload("res://tests/roster.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	Fixture.edit_legacy_entities(menu)
	var editor = menu.editor
	editor._request("originium")
	editor._tab(editor.Step.POLICY)
	editor.trait_button.pressed.emit()
	var setup = editor.trait_editor
	setup.edit_base()
	var entity = setup.base_editor
	entity._combinations()
	var panel1 = entity.combinations
	assert(panel1.dialog.visible and panel1.tags.item_count)
	await _shot("entity-traits")
	panel1._toggle()
	assert(panel1.draft!=entity.draft)
	panel1.dialog.hide()
	entity.cancel()
	setup.hide()
	editor._request(menu.originals.keys().front())
	editor._edit_base(0)
	var country = editor.base_editor
	country._load(country.Base.sample())
	country._combinations()
	var panel2 = country.combinations
	assert(panel2.dialog.visible and panel2.available.item_count==2)
	panel2.available.select(0,false)
	panel2._package(true)
	assert(panel2.draft["归属"]["水利"]=="兴修水利")
	panel2.slot.text = "灌溉方式"
	panel2._set_slot()
	assert(panel2.plan.items["兴修水利"].exclusive=="灌溉方式")
	panel2._remove(true)
	assert("灌溉" in panel2.hint.text and panel2.selected=="兴修水利")
	panel2._toggle()
	assert(not panel2.draft["特性"]["兴修水利"])
	panel2._toggle()
	await _shot("country-traits")
	panel2.file.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	panel2._transfer("user://irrigation.json")
	panel2.file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	panel2._transfer("user://irrigation.json")
	assert("同名" in panel2.hint.text)
	panel2._apply()
	assert(country.draft["归属"]["水利"]=="兴修水利")
	country.hide()
	editor._tab(editor.Step.SPECIES)
	editor.adjust_species.pressed.emit()
	var species = editor.species_editor
	var initial = species.draft_profile()
	species.combination_button.pressed.emit()
	var p = species.combinations
	assert(p.available.item_count>0)
	p.available.select(0,false)
	p.title.text = "传承"
	p._package(false)
	assert(p.selected=="传承",p.hint.text)
	p.slot.text = "传承方式"
	p._set_slot()
	p._toggle()
	await _shot("species-traits")
	p._apply()
	var draft = species.draft_profile()
	assert(not draft["组合"]["特性"]["传承"] and species.changed())
	assert(draft["组合"]["互斥"]["传承"]=="传承方式")
	assert(species.Species.skills(draft).size()==initial.traits.size()-1)
	species._combinations()
	p._toggle()
	p.file.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	p._transfer("user://custom-trait.json")
	p._remove(true)
	p.file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	p._transfer("user://irrigation.json")
	assert(not p.draft["特性"] and "同类" in p.hint.text)
	p._transfer("user://custom-trait.json")
	assert(p.selected=="传承",p.hint.text)
	p._remove(false)
	p._apply()
	assert(not species.changed())
	species.cancel_button.pressed.emit()
	var w = preload("res://game/editors/entities/wonder_editor.gd").new()
	screen.add_child(w)
	var sim = Records.Sim.new(false)
	var map = Records.Sim.RegionWorld.new()
	map.build("林地",0,58,40,sim.cfg.world_maps.regional)
	w.open({},map,func(_x):pass)
	w._insert("world_tree",w.W.examples().world_tree)
	w._combinations()
	var tree = w.combinations
	tree.available.select(0,false)
	tree._package(true)
	tree._apply()
	assert(w.draft.definitions.world_tree["归属"]["树冠"]=="萌发")
	w.hide()
	species.world_mode = true
	var sample = {"name":"泉灵","description":"","traits":[],"habitat":{
		"attributes":{"attr_1":{"name":"灵力","initial":10,"min":0,"max":100,"carry":true}},
		"responses":[{"field":"湿度","sign":">=","threshold":0,"effect":"attr_1","amount":3},
			{"source":"species","field":"attr_1","sign":">=","threshold":5,"effect":"work","amount":2}]}}
	species.open(sample,{})
	species._combinations()
	p.available.select(0,false)
	p.available.select(2,false)
	p.title.text = "泉涌"
	p._package(false)
	assert(p.selected=="泉涌",p.hint.text)
	p._toggle()
	p._apply()
	var current = species.draft_profile()
	assert(current["组合"]["归属"]=={"attr_1":"泉涌"})
	assert(current["组合"]["响应"]==["","泉涌"])
	var reactions = species.adaptation.reactions
	assert("已停用" in reactions.rows[1].title.text)
	reactions._remove(reactions.rows[0].card)
	assert(species.draft_profile()["组合"]["响应"]==["泉涌"])
	assert(not species.Species.Composition.environment(species.draft_profile()).responses)
	print("TEMPLATE TRAIT UI PASS")
	quit()
