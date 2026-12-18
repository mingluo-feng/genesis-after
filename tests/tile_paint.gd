extends "res://tests/workshop.gd"
const Types = preload("res://simulation/tiles/tile_types.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	studio._load(_tile_index(studio,studio.Types.examples()[2].name))
	studio.drawing_tab.pressed.emit()
	var drawing = studio.drawing
	assert(drawing.visible and studio._test(),studio.report.text)
	assert(studio.draft()==Types.stone_example())
	await _shot("drawing-stone")
	var d = studio.draft()
	var bad = d.duplicate(true)
	bad.drawing.height.max = 0
	assert(Types.problem(bad))
	bad.drawing.height.max = 3000
	bad.drawing.height.source = "不存在"
	assert(Types.problem(bad))
	var plan = d.drawing.duplicate(true)
	plan.opacity = {"source":"环境·水面","min":100,"max":0}
	plan.glow = {"source":"晶体","min":10,"max":60}
	var style = Types.Paint.resolve(plan,{"图_高度":2500,"图_晶体":35},{"水面":20})
	assert(style[0].to_html(false)==plan.accent)
	assert(is_equal_approx(style[1].b,.52) and style[1].a==.5)
	assert(Types.Paint.level(-.2,.8,1.,true)<Types.Paint.level(-.2,.2,1.,true))
	drawing.fluid_tab.pressed.emit()
	assert(drawing.fluid.visible and not drawing.ordinary.visible)
	_bind_fluid(drawing)
	assert(studio._test(),studio.report.text)
	await _shot("fluid-editor")
	var fluid = studio.draft().drawing.fluid
	var invalid = studio.draft()
	invalid.drawing.fluid.basin.source = "不存在"
	assert(Types.problem(invalid))
	invalid = studio.draft()
	invalid.drawing.fluid.stream.min = invalid.drawing.fluid.stream.max
	assert(Types.problem(invalid))
	var auto = Types.Paint.fluid_row(Types.Paint.FLUID,{},{},{"pool":2000,"retained":0})
	assert(auto[0].r==0 and auto[0].g==1.)
	assert(Types.Paint.fluid_row(fluid,{"图_高度":1500,"图_晶体":75},{},{})[0].is_equal_approx(Color(.75,.5,1.,.25)))
	var field = studio.fields[0].key
	field.text = ""
	field.text_changed.emit(field.text)
	field.text = "峰高"
	field.text_changed.emit(field.text)
	assert(studio.draft().drawing.height.source=="峰高" and studio.draft().drawing.condition=="峰高")
	assert(studio.draft().drawing.fluid.stream.source=="峰高")
	field.text = "高度"
	field.text_changed.emit(field.text)
	drawing.limits.height[1].value = 0
	assert(not studio._test() and "起点" in studio.report.text)
	drawing.limits.height[1].value = 3000
	drawing._reset_fluid()
	assert(studio.draft()==Types.stone_example())
	drawing.basic_tab.pressed.emit()
	studio._load(0)
	assert(not drawing.previews[0].image.visible)
	studio._load(_tile_index(studio,studio.Types.examples()[0].name))
	assert(studio._test() and not studio.draft().has("drawing"))
	assert(not drawing.previews[0].image.material.get_shader_parameter("use_paint"))
	studio._load(_tile_index(studio,studio.Types.examples()[1].name))
	assert(studio._test())
	await _shot("drawing-tidal")
	var tidal = studio.draft()
	studio._load(_tile_index(studio,studio.Types.examples()[2].name))
	studio.title.text = "石林"+tag.right(4)
	_bind_fluid(drawing)
	d = studio.draft()
	studio.save_button.pressed.emit()
	assert(not studio.visible,studio.notice.text)
	_use_saved_tile(d)
	assert(not panel.WorldTiles.put(panel,tidal))
	panel.tile_editor.generator.open(panel.world_tiles[d.id])
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	var tiles = panel.tile_editor
	var gen = tiles.generator
	assert(gen.templates[d.id].drawing==JSON.parse_string(JSON.stringify(d.drawing)))
	gen._check(false)
	gen.options[d.id].check.button_pressed = true
	gen.options[tidal.id].check.button_pressed = true
	gen.options[gen.Generator.NATURAL].check.button_pressed = true
	gen.options[gen.Generator.NATURAL].weight.value = 50
	gen.method.select(1)
	gen.method.item_selected.emit(1)
	gen.options[d.id].limits = {"水面":[0,0]}
	gen.options[tidal.id].limits = {"水面":[100,100]}
	gen.options[tidal.id].weight.value = 130
	gen.options[d.id].weight.value = 45
	gen._apply()
	assert(not gen.visible and not panel.watch.disabled,panel.hint.text)
	var map = panel.sample
	var sites = map.frozen.biomes.sites
	var high = sites.find_key(d.id)
	var sea = sites.find_key(tidal.id)
	assert(high and sea)
	var id = map.index[high]
	var marine = map.index[sea]
	var chart = panel.preview.chart
	assert(is_equal_approx(chart.paint.last[id][1].r,.1))
	var real = map.elevation.duplicate()
	var source = map.terrain_image.get_data()
	var ids = map.district_ids.duplicate()
	var near = map.near.duplicate(true)
	panel.preview.picked.emit(high)
	tiles.field.text = "高度"
	tiles.amount.value = 1200
	tiles._assign()
	assert(is_equal_approx(chart.paint.last[id][1].r,.4))
	assert(is_equal_approx(chart.paint.last_fluids[id][0].g,.4))
	var opening = chart.base.texture.get_image().get_data()
	assert(opening!=source)
	await _shot("drawing-map")
	var w = panel.prepare_world(panel.frozen_draft())
	assert(w)
	for i in 10: w.step()
	var fingerprint = Records.fingerprint(w)
	screen._install(w)
	chart = screen.map.chart
	var end = chart.base.texture.get_image().get_data()
	assert(end!=opening and chart.paint.last[id][1].r==1.)
	assert(is_equal_approx(chart.paint.last_fluids[id][0].r,.95))
	assert(chart.paint.last_fluids[id][0].g==1.)
	assert(chart.paint.last[marine][1].a==1.)
	screen.terrain_tools.set_view(false,55)
	await _shot("drawing-late")
	screen._scrub(0)
	assert(chart.base.texture.get_image().get_data()==opening)
	assert(is_equal_approx(chart.paint.last_fluids[id][0].r,.05))
	assert(chart.paint.last[marine][1].a==0.)
	await _shot("drawing-start")
	screen.latest.pressed.emit()
	assert(chart.base.texture.get_image().get_data()==end)
	for mode in [1,2,0]:
		var box = screen.game_view.ground_mode
		box.select(mode)
		box.item_selected.emit(mode)
		var expected = [end,opening,source][mode]
		assert(chart.base.texture.get_image().get_data()==expected)
	screen._scrub(0)
	await RenderingServer.frame_post_draw
	assert(chart.base.texture.get_image().get_data()==opening)
	screen.latest.pressed.emit()
	assert(chart.base.texture.get_image().get_data()==end)
	assert(Records.fingerprint(w)==fingerprint and map.elevation==real and map.terrain_image.get_data()==source)
	assert(map.district_ids==ids and map.near==near)
	var saved = Records.restore(Records.store(w))
	assert(saved and Records.fingerprint(saved)==fingerprint)
	screen._install(saved)
	assert(chart.base.texture.get_image().get_data()==end)
	assert(is_equal_approx(chart.paint.last_fluids[id][0].r,.95))
	var fork = Records.branch(w,1)
	assert(fork and fork.history[1]==w.history[1])
	screen._install(fork)
	assert(is_equal_approx(chart.paint.last[id][1].r,1470./3000.))
	assert(is_equal_approx(chart.paint.last_fluids[id][0].g,1470./3000.))
	assert(is_equal_approx(chart.paint.last[marine][1].a,.1))
	assert(Records.fingerprint(w)==fingerprint)
	print("TILE PAINT PASS")
	quit()


func _bind_fluid(drawing):
	drawing.picks.basin.select(2)
	drawing.picks.stream.select(1)
	drawing._toggle()
	drawing.limits.basin[1].value = 100
	drawing.limits.stream[1].value = 3000
	drawing.colors.rim.color = Color("ffd75a")
	drawing.colors.core.color = Color("bb3822")
	drawing.numbers.light.value = 25
	drawing.follow_style.button_pressed = false
