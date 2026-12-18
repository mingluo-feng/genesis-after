extends "res://tests/workshop.gd"
const Templates = preload("res://game/world/world_templates.gd")
const R = preload("res://map/real_view.gd")
const F = R.F
const W = preload("res://game/world/works.gd")
const P = preload("res://game/world/world_package.gd")

func sample_world():
	var d = Templates.create(panel.defaults,"月影之森")
	var a = F.A.define(d.genesis.defs,{"type":"real","name":"高程","base":0})
	var b = F.A.define(d.genesis.defs,{"type":"real","name":"强度","base":0})
	d.real_view = F.recipe(a,b)
	d.real_view.defs = {a:d.genesis.defs[a],b:d.genesis.defs[b]}
	d.real_view.line.mode = "down"
	d.real_view.line.count = 22
	var i = 0
	for id in d.world_tiles:
		var t = d.world_tiles[id]
		t.drawing.band = R.BAND.duplicate(true)
		d.generator.types[id] = t.duplicate(true)
		var h = d.genesis.tile_types[id]
		for key in [a,b]:
			d.genesis.traits[h.traits.front()].attrs.append(key)
		h.initial[a] = 80
		h.initial[b] = 90 if i else 0
		i+=1
	return d

func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	await _shot("home")
	menu.workshop_button.pressed.emit()
	var d = sample_world()
	assert(not W.K.Pack.problem(d.genesis),str(W.K.Pack.problem(d.genesis)))
	panel.open("create",d)
	assert(await _ready_map(),panel.hint.text)
	panel.desk.buttons["真实视图"].pressed.emit()
	var ed = panel.real_editor
	await _shot("source")
	assert(not ed._problem(),ed.status.text)
	var r = ed.chart.reality
	assert(r.field and Array(r.paths.visits).max()>1)
	var original = r.field
	var pixels = r.image.get_data()
	ed.flat_preview.button_pressed = true
	assert(r.field==original and not r.lighting and ed.base.lighting)
	ed.flat_preview.button_pressed = false
	assert(r.field==original and r.image.get_data()==pixels)
	ed._tab(1)
	ed._inspect("ridge")
	assert(ed.monitor.texture)
	await _shot("steps")
	ed._inspect("")
	ed._tab(3)
	await _shot("effects")
	ed._add(true)
	ed._tab(2)
	ed._preview()
	assert(r.overlays[0].field.surface==original.surface)
	assert(r.overlays[0].image.get_data()==pixels)
	await _shot("material")
	ed._add(false)
	ed._mode("coords")
	ed._preview()
	assert(Array(r.overlays[1].field.surface).max()>0)
	ed._move(-1)
	ed._preview()
	assert(r.overlays[0].options.mode=="coords")
	ed.draws[0].blend = "滤色"
	ed.draws[0].opacity = .4
	ed.draws[0].enabled = false
	ed.draws[1].enabled = false
	ed._preview()
	assert(r.image.get_data()==pixels)
	ed.draws[0].enabled = true
	ed.order = "LDD"
	ed._apply()
	var chart = panel.preview.chart
	panel.preview.refresh_view()
	assert(chart.above_names.get_child_count()==1 and chart.shader.get_shader_parameter("real_limit")==1)
	panel.layers.edit_view()
	var layers = panel.layers.editor
	layers._tab(4)
	await _shot("order")
	layers._order_ink(1,-1)
	assert(chart.above_names.get_child_count()==0 and layers.draft.stack=="DLD")
	layers._cancel()
	assert(chart.above_names.get_child_count()==1)
	var plan = panel.frozen_draft()
	assert(plan.view_layers.draws.size()==2)
	var saved = P.snapshot(panel,plan)
	saved.draft = true
	assert(not P.write("user://new.world",saved))
	var read = P.read("user://new.world",panel)
	assert(not read.has("error"),read.get("error",""))
	assert(read.data.view_layers.draws==JSON.parse_string(JSON.stringify(plan.view_layers.draws,"",false,true)))
	assert(read.data.real_view==JSON.parse_string(JSON.stringify(plan.real_view,"",false,true)))
	var bad = plan.duplicate(true)
	bad.real_view.defs[bad.real_view.main].base = 99
	assert(R.check(bad))
	assert(not W.complete_map(plan,panel.sample).has("real_view"))
	assert(not W.complete_map(plan,panel.sample).has("view_layers"))
	assert(W.apply(panel,"metric",[{}],"world"))
	panel.desk.buttons["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	studio._load(1)
	studio.drawing_tab.pressed.emit()
	studio.drawing.band_tab.pressed.emit()
	await _shot("tile")
	menu.back()
	panel.open("create",Templates.create(panel.defaults,""))
	assert(not panel.real_view and not panel.preview.chart.reality.overlays)
	assert(not panel.preview.chart.reality.field and not panel.preview.chart.reality.plan and not panel.layers.local_views)
	assert(not ed.chart and not ed.monitor.texture and not ed.pack and not ed.forms.defs)
	panel.desk.buttons["真实视图"].pressed.emit()
	assert(not ed.chart.visible and not ed.chart.world and not ed.chart.reality.field and not ed.draws)
	ed._close()
	print("REAL VIEW PASS")
	quit()
