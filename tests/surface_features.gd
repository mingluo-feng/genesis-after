extends "res://tests/workshop.gd"
const Types = preload("res://simulation/tiles/tile_types.gd")
const Features = Types.Features
const Wonders = preload("res://simulation/entities/wonders.gd")


func _run():
	if not _rules():
		quit(1)
		return
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	studio._load(_tile_index(studio,"森林地块"))
	studio.title.text = "晶苔"+tag.right(4)
	studio.feature_tab.pressed.emit()
	var form = studio.features
	assert(form.visible and not form.items)
	form._ask_save(true)
	form.save_name.text = "流沙"
	form._save_preset()
	assert(studio._test() and Types.trial(studio.draft(),1).features[1].fields["流沙覆盖"]==15)
	form._remove()
	form._add()
	var saved = studio.draft()
	assert(not form._insert(form.items[0]) and studio.draft()==saved)
	form.saving = true
	form._path("user://feature.json")
	form._ask_save()
	form.save_name.text = "试验晶簇"
	form._save_preset()
	form._remove()
	form._add()
	assert(form.items[0].name=="试验晶簇")
	form._remove()
	assert(not studio.draft().has("features"))
	form.saving = false
	form._path("user://feature.json")
	assert(JSON.parse_string(JSON.stringify(studio.draft()))==JSON.parse_string(JSON.stringify(saved)),form.hint.text)
	saved = studio.draft()
	form._path("res://data/atlas.json")
	assert(studio.draft()==saved)
	form.picker.select(1)
	form._add()
	form._move(-1)
	form._show(1)
	assert(studio._test(),studio.report.text)
	await _shot("features")
	studio.drawing_tab.pressed.emit()
	assert(studio._test(),studio.report.text)
	await _shot("layers")
	# 空白森林可接收沉积，只有单区覆盖设定的起点开始积能。
	form.items[1].attributes["源石数量"] = 0
	form.items[1].spawn.cost = 20000
	var d = studio.draft()
	studio.save_button.pressed.emit()
	assert(not studio.visible,studio.notice.text)
	_use_saved_tile(d)
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	var gen = panel.tile_editor.generator
	assert(JSON.parse_string(JSON.stringify(gen.templates[d.id].features))==JSON.parse_string(JSON.stringify(d.features)))
	gen._check(false)
	gen.options[d.id].check.button_pressed = true
	gen._apply()
	assert(not gen.visible and not panel.watch.disabled,panel.hint.text)
	var selected = panel.sample.frozen.biomes.sites.find_key(d.id)
	panel.tile_editor.choose(selected)
	panel.tile_editor.field.text = "源石数量"
	panel.tile_editor.amount.value = 100000
	panel.tile_editor._assign()
	var pack = Wonders.blank()
	pack.definitions["originium_storm"] = Wonders.examples().originium_storm
	panel._apply_wonders(pack)
	assert(await _ready_map(),panel.hint.text)
	var plan = panel.frozen_draft()
	assert(panel.preview_matches(plan),panel.hint.text)
	var w = panel.prepare_world(plan)
	assert(w and w.wonders,panel.hint.text)
	var cycle = w.surface_cycle
	assert(cycle.features.sites)
	var t = selected
	var original = w.history[0].duplicate(true)
	var obs = Types.inspect(w,original,t)
	assert(obs.attributes["源石数量"]==100000 and obs.attributes["源石覆盖千分比"]==1000)
	w.step()
	assert(w.history.size()==2 and w.history[0]==original)
	var frame = w.history[1].tile_laws
	assert(frame.feature_requests.size()==1 and frame.feature_requests[0].actual==1)
	assert(not cycle.confirm_wonders([1]))
	assert(cycle.wonder_readings()[t]["孕育能量"]==16500)
	w.step()
	assert(cycle.wonder_readings()[t]["孕育能量"]==13000)
	assert(w.history[2].tile_laws.feature_receipts)
	var fingerprint = Records.fingerprint(w)
	var restored = Records.restore(Records.store(w))
	assert(restored and Records.fingerprint(restored)==fingerprint)
	assert(Records.branch(w,1).history[1]==w.history[1])
	screen._install(w)
	var chart = screen.map.chart
	assert(not chart.shader.get_shader_parameter("use_features"))
	assert(not screen.game_view.quick_layers.features.button_pressed)
	await _themes(chart,t)
	screen.game_view.quick_layers.features.button_pressed = true
	assert(chart.paint.last_layers)
	await _shot("world")
	var tools = screen.terrain_tools
	var id = w.geography.index[t]
	var original_layers = chart.paint.last_layers.duplicate(true)
	var initial_view = tools.snapshot()
	tools.edit_view()
	var editor = tools.editor
	editor.controls["feature/moss"].check.button_pressed = false
	editor.controls.rivers.check.button_pressed = false
	editor.controls.textures.check.button_pressed = false
	assert(chart.paint.last_layers[id][0][0].a==0 and chart.paint.last_layers[id][1]==original_layers[id][1])
	assert(chart.shader.get_shader_parameter("use_features") and not chart.shader.get_shader_parameter("use_paint"))
	await _shot("independent-layers")
	editor.controls.features.check.button_pressed = false
	assert(not chart.shader.get_shader_parameter("use_features"))
	editor.controls.features.slider.value = 55
	editor.tabs[1].pressed.emit()
	editor.source.select(0)
	editor.add.pressed.emit()
	editor.opacity.value = 34
	assert(chart.shader.get_shader_parameter("show_tiles") and chart.shader.get_shader_parameter("use_features"))
	assert(chart.paint.last_layers[id][0][0].a==0 and chart.paint.last_layers[id][1]==original_layers[id][1])
	editor.cancel.pressed.emit()
	assert(tools.snapshot()==initial_view and chart.paint.last_layers==original_layers)
	var split = tools.Views.Settings.Display.new()
	split.configure(initial_view)
	split.set_entities(false,true)
	assert(not split.entities and split.level("other_wonders")==100)
	split.configure(tools.Views.presets()["地表要素"])
	assert(not split.entities and not split.level("other_wonders"))
	tools.apply_view(tools.Views.presets()["地表要素"])
	assert(not chart.strokes.rivers.visible and not chart.wonder_layer.visible and not chart.show_nations)
	await _shot("feature-focus")
	tools.apply_view(initial_view)
	screen._scrub(0)
	assert(chart.paint.last_layers[w.geography.index[t]][1][1].b==0)
	screen.latest.pressed.emit()
	assert(Records.fingerprint(w)==fingerprint)
	print("SURFACE FEATURES PASS")
	quit()


func _themes(chart,t):
	var tools = screen.terrain_tools
	var before = tools.snapshot()
	var presets = tools.Views.presets()
	tools.apply_view(presets["地表要素密度"])
	assert(is_equal_approx(chart.ground.columns.feature_density[t],100.))
	assert(not chart.shader.get_shader_parameter("use_features"))
	tools.apply_view(presets["地图实体分布"])
	var instances = screen.frame.wonders.instances
	var subject = chart.subject_layer
	assert(subject.target=="wonder/originium_storm" and not chart.ground.columns)
	assert(instances and subject.marks.values().reduce(func(a,b):return a+b.count,0)==instances.size())
	assert(not chart.wonder_layer.visible and not chart.shader.get_shader_parameter("show_tiles"))
	await _shot("wonder-theme")
	screen.game_view.subject_picker.buttons.activity.pressed.emit()
	assert(subject.edges and subject.route_count>0)
	await _shot("wonder-moves")
	tools.edit_view()
	var editor = tools.editor
	editor.tabs[1].pressed.emit()
	assert(editor.category.text=="实体" and editor.choices.any(func(r): return r.source=="wonder/originium_storm"))
	editor.category.item_selected.emit(editor.Metrics.GROUPS.find("地表要素"))
	var key = "feature/originium/孕育能量"
	var options = editor.choices.map(func(r):return r.source)
	assert("feature/moss" in options and "feature/moss/苔被" in options and key in options)
	editor.source.select(options.find(key))
	editor.add.pressed.emit()
	editor.fit_range.pressed.emit()
	assert(editor.start.value==0 and editor.finish.value==13000)
	editor.finish.value = 20000
	assert(chart.ground.mode==chart.ground.CUSTOM and chart.ground.columns[key][t]==13000)
	assert(not chart.shader.get_shader_parameter("use_features"))
	assert(not editor.save.is_visible_in_tree())
	var trial = editor.draft.duplicate(true)
	await _shot("feature-theme-editor")
	editor.apply.pressed.emit()
	tools.apply_view(trial)
	assert(chart.ground.columns[key][t]==13000)
	screen._scrub(0)
	assert(chart.ground.columns[key][t]==0)
	screen.latest.pressed.emit()
	assert(chart.ground.columns[key][t]==13000)
	tools.apply_view(before)


func _rules():
	var d = Types.natural()[0].duplicate(true)
	d.features = Features.examples()
	assert(d.features[0].attributes["源石数量"]==0)
	d.features[0].attributes["源石数量"] = 10
	assert(not Types.problem(d))
	var result = Types.trial(d,1,{"湿度":60})
	assert(result.features[0].fields["源石覆盖千分比"]==400)
	assert(result.features[1].fields["孕育能量"]==14600 and result.features[1].fields["苔被"]==20)
	assert(result.requests[0].amount==1)
	var f = d.features[0]
	f.rules[0].enabled = false
	assert(not Types.trial(d,1).requests)
	f.rules[0].enabled = true
	f.rules.append({"name":"损耗","unit":"日","every":1,"enabled":true,"target":"孕育能量","amount":"-10","when":"1"})
	var before = Types.trial(d,1)
	f.rules.reverse()
	assert(Types.trial(d,1)==before and before.features[1].fields["孕育能量"]==10950)
	f.rules[0].amount = "1/0"
	assert(Types.trial(d,1).error)
	f.rules[0].target = "源石覆盖千分比"
	assert(Types.problem(d))
	# 非恒定的逐日公式不能批量计算。实际沉积、拒绝、重复确认均与观察无关。
	var m = Features.examples()[1]
	m.rules[0].unit = "日"
	m.rules[0].amount = "1"
	m.rules[0].when = "20-A.苔被"
	d.features = [m]
	assert(Types.trial(d,1).features[1].fields["苔被"]==20)
	var sim = Features.new()
	var preset = Features.examples()[0]
	sim.templates["test"] = Features.prepare([preset]).plans
	sim.sites["河谷"] = {"type":"test","name":"样地","env":{"面积":100}}
	var frame = {"state":{"样地":{"图_源石数量":10,"图_孕育能量":0}}}
	var request = {"source":"w1","region":"河谷","feature":"originium","field":"源石数量","amount":2}
	sim.settle(frame,1,[request,request.merged({"region":"远洋"},true)])
	assert(frame.feature_receipts[0].actual==2 and frame.feature_receipts[1].actual==0)
	assert(sim.confirm(frame,[0]) and frame.state["样地"]["图_孕育能量"]==14600)
	assert(frame.state["样地"]["图_源石数量"]==12 and not sim.confirm(frame,[1]))
	assert(frame.feature_log["河谷"].originium["覆盖积能"].count==365)
	print("FEATURE RULES PASS")
	return true
