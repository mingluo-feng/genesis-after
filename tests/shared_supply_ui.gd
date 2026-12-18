extends "res://tests/resource_links.gd"
const Example = preload("res://tests/shared_supply.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	var country = Example.mixed()
	menu.races = {country.id:country}
	preload("res://tests/roster.gd").open_library_copy(menu)
	panel.checks[country.id].button_pressed = true
	assert(await _ready_map(),panel.hint.text)
	var plan = panel.frozen_draft()
	var t = panel.preview.frame.nations[country.id].land.front()
	var sid = country.species_profiles.keys().front()
	var elf = plan.bundled[country.id].population_mix.keys().filter(func(k):return k!=sid).front()
	plan.habitat.profiles[elf] = {"consumption":{"魔力":80}}
	plan.habitat.profiles[sid] = {"consumption":{"灵气":100}}
	plan.attributes = {"灵气":{t:100}}
	panel._fill(plan)
	assert(panel.compatibility.missing.has("魔力"))
	panel.link_button.pressed.emit()
	var editor = panel.link_editor
	var row = editor.rows["魔力"]
	assert("高度" not in row.available and "灵气" in row.available)
	_pick_source(row,"灵气")
	row.ratio.text = "0.8"
	row.ratio.text_changed.emit("0.8")
	editor.get_ok_button().pressed.emit()
	assert(not panel.compatibility.missing)
	var before = panel.frozen_draft()
	panel.fit_button.pressed.emit()
	assert("魔力 需求 80，实得 40" in panel.fit_text.text and "灵气 需求 100，实得 50" in panel.fit_text.text,panel.fit_text.text)
	assert(panel.fit_text.text.count("灵气库存 100 → 0　合计扣取 100")==1)
	await _shot("shared-supply")
	panel.fit_dialog.hide()
	panel.trial_button.pressed.emit()
	assert(panel.presets.trial_report.visible and panel.frozen_draft()==before)
	panel.presets.trial_report.hide()
	_save("world","共享"+tag)
	var empty = before.duplicate(true)
	empty.erase("attributes")
	empty.erase("resource_links")
	# 保留资源定义，地图上没有现成库存，由开局补足。
	var reserve = panel.WorldTiles.Types.examples().front().duplicate(true)
	reserve.attributes = {"灵气":0,"魔力":0}
	empty.get_or_add("world_tiles",{})[reserve.id] = reserve
	empty.resource_mode = "seed"
	panel._fill(empty)
	assert(panel.compatibility.initial["魔力"][t]==80 and panel.compatibility.initial["灵气"][t]==100)
	var seeded = panel.prepare_world(panel.frozen_draft())
	assert(seeded,"%s / %s / %s" % [panel.hint.text,panel.trial_button.disabled,panel.preview_matches(panel.frozen_draft())])
	seeded.close_year()
	assert(seeded.history[1].tile_laws.state[t]["图_魔力"]==0)
	assert(seeded.habitat.current[t].consumption[elf]["魔力"].gain==0)
	assert(_select("world","共享"+tag))
	assert(await _ready_map())
	panel.watch.pressed.emit()
	var w = screen.sim
	assert(w.history[0].tile_laws.state[t]["图_灵气"]==100)
	screen.advance.pressed.emit()
	var claim = w.history[1].habitat.conditions[t].consumption[elf]["魔力"]
	assert(claim.actual>0 and claim.gain==claim.actual*0.8)
	assert(w.history[1].tile_laws.state[t]["图_灵气"]==claim.left)
	screen._pick(t)
	var region = screen.game_view.region
	if not region.details.visible: region.button.pressed.emit()
	await _shot("shared-supply-region")
	assert("扣取" in region.details.get_parsed_text())
	print("SHARED SUPPLY UI PASS")
	quit()
