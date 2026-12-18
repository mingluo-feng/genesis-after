extends "res://tests/workshop.gd"
const Links = preload("res://simulation/tiles/habitat/resource_links.gd")


func _pick_source(row,source):
	for i in row.choice.item_count:
		if row.choice.get_item_metadata(i)==source:
			row.choice.select(i)
			row.choice.item_selected.emit(i)
			return
	assert(false,source)


func _run():
	for ratio in [0,-1,NAN,INF,"0.8",true]:
		assert(Links.problem({"魔力":{"source":"灵气","ratio":ratio}}))
	assert(Links.problem({"魔力":{"source":"魔力","ratio":1}}))
	assert(Links.problem({"魔力":{"source":"灵气","ratio":1},"灵气":{"source":"魔力","ratio":2}}))
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.new_game.pressed.emit()
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map())
	panel.link_button.pressed.emit()
	var editor = panel.link_editor
	assert(editor.visible and not editor.rows)
	await _shot("no-needs")
	assert(editor.position.y+editor.size.y<=root.size.y)
	panel.cancel()
	var draft = panel.frozen_draft()
	var cid = menu.catalog.initial.front()
	var sid = draft.bundled[cid].population_mix.keys().front()
	var t = panel.preview.frame.nations[cid].land.front()
	draft.habitat.profiles.get_or_add(sid,{}).minimums = {"魔力":300}
	draft.habitat.profiles[sid].attributes = {"attr_1":{"name":"修为","initial":60,"min":0,"max":100,"carry":true}}
	draft.habitat.profiles[sid].responses = [{"conditions":[
		{"source":"species","field":"attr_1","sign":">=","threshold":60},
		{"field":"灵气","sign":">=","threshold":400}],"effect":"attr_1","amount":1}]
	draft.resource_mode = "seed"
	draft.attributes = {"灵气":{t:400}}
	panel._fill(draft)
	assert(panel.compatibility.missing.has("魔力"))
	panel.link_button.pressed.emit()
	assert(editor.rows.has("灵气") and not editor.rows.has("attr_1") and not editor.rows.has("修为"))
	var row = editor.rows["魔力"]
	assert(not row.choice.selected)
	_pick_source(row,"灵气")
	row.ratio.text = "0"
	row.ratio.text_changed.emit("0")
	assert(editor.get_ok_button().disabled)
	row.ratio.text = "0.8"
	row.ratio.text_changed.emit("0.8")
	assert("1 灵气 = 0.8 魔力" in row.note.text and not editor.get_ok_button().disabled)
	await _shot("resource-links")
	assert(editor.position.y+editor.size.y<=root.size.y,str([editor.position,editor.size]))
	editor.get_ok_button().pressed.emit()
	assert(not editor.visible and panel.resource_links["魔力"].ratio==0.8)
	assert(not panel.compatibility.missing and not panel.compatibility.initial)
	var plan = panel.frozen_draft()
	assert(not panel.presets.Library.extract("map",plan,{}).has("resource_links"))
	assert(panel.presets.Library.extract("world",plan,panel.participants(plan)).resource_links==plan.resource_links)
	panel.fit_button.pressed.emit()
	assert("灵气 400" in panel.fit_text.text and "魔力 320" in panel.fit_text.text,panel.fit_text.text)
	await _shot("linked-needs")
	panel.fit_dialog.hide()
	var w = panel.prepare_world(plan)
	assert(w.habitat.current[t].resources["魔力"]==320)
	assert(not w.world_setup.tile_laws.fields.any(func(f):return f.name=="图_魔力"))
	assert(w.history[0].tile_laws.state[t]["图_灵气"]==400)
	var readings = w.habitat.current[t].duplicate(true)
	var stress = w.habitat.assess("未声明需求",readings)
	readings.resources["魔力"] = 0
	assert(w.habitat.assess(sid,readings).stress==100)
	assert(w.habitat.assess("未声明需求",readings)==stress)
	_save("world","关联"+tag)
	panel._fill(panel.defaults)
	assert(_select("world","关联"+tag))
	assert(await _ready_map())
	assert(panel.resource_links==plan.resource_links)
	panel.link_button.pressed.emit()
	row = editor.rows["魔力"]
	assert(row.choice.get_selected_metadata()=="灵气")
	row.ratio.text = "0.2"
	panel.cancel()
	assert(panel.resource_links==plan.resource_links)
	var mixed = plan.duplicate(true)
	var other = panel.preview.frame.nations[menu.catalog.initial[1]].land.front()
	mixed.attributes["魔力"] = {other:0}
	mixed.attributes["灵气"][other] = 600
	panel._fill(mixed)
	var local = panel.prepare_world(mixed)
	assert(local.habitat.current[t].resources["魔力"]==320)
	assert(local.habitat.current[other].resources["魔力"]==0)
	mixed.attributes["魔力"][other] = 90
	panel._fill(mixed)
	assert(panel.prepare_world(mixed).habitat.current[other].resources["魔力"]==90)
	var absent = plan.duplicate(true)
	absent.erase("attributes")
	absent.resource_mode = "skip"
	panel._fill(absent)
	assert(panel.compatibility.unavailable["魔力"]=="灵气" and panel.compatibility.missing.has("魔力"))
	assert(not panel.prepare_world(absent).habitat.current[t].get("resources",{}).has("魔力"))
	# 每年由地块法则增加灵气，验证换算随真实读数更新。
	var changing = plan.duplicate(true)
	var P = panel.tile_editor.P
	var laws = panel.tile_editor.Native.build(panel.sample)
	var rule = P.rule("聚气","自身","地块","全部",[],[P.effect("增加","","A.图_灵气","10")],1,"年")
	rule.group = laws.groups.front().name
	laws.rules.append(rule)
	changing.tile_laws = laws
	panel._fill(changing)
	assert(not panel.watch.disabled,panel.hint.text)
	panel.watch.pressed.emit()
	w = screen.sim
	w.step()
	w.step()
	var raw = w.habitat.current[t].resource_sources["魔力"].raw
	assert(raw>400 and w.habitat.current[t].resources["魔力"]==raw*0.8)
	var replay = Records.restore(Records.store(w))
	assert(replay and replay.history==w.history)
	var branch = Records.branch(w,1)
	branch.step()
	assert(branch.history==w.history)
	print("RESOURCE LINKS PASS")
	quit()
