extends "res://tests/workshop.gd"
const Types = preload("res://simulation/tiles/tile_types.gd")
const Names = Types.Names
const Package = preload("res://game/world/world_package.gd")
const Terrain = preload("res://map/terrain_update.gd")


func _select_item(box,i):
	box.select(i)
	box.item_selected.emit(i)


func _rules():
	var r = Names.defaults("plain")
	r.first = "琉璃、碎晶、白晶"
	r.last = "原谷野"
	r.condition = {"field":"环境·温度","op":"<","threshold":30,"first":"霜雪"}
	assert(not Names.problem(r,Types.conditions()))
	assert(Names.pick("甲",1,r,{"温度":29},{},{})[0] in "霜雪")
	assert(Names.pick("甲",1,r,{"温度":30},{},{}).length()==3)
	for invalid in [{"pattern":"{错}"},{"first":""},{"last":42},{"condition":[]},{"retry":0},
			{"condition":r.condition.merged({"field":"不存在"},true)},{"pattern":"{甲}".repeat(9)}]:
		assert(Names.problem(r.merged(invalid,true),Types.conditions()))
	var used = {}
	for i in 9: assert(Names.pick("甲",i,r,{"温度":30},{},used).length()==3)
	assert(used.size()==9)
	r.retry = false
	var label = Names.pick("甲",1,r,{},{},{})
	assert(Names.pick("甲",1,r,{},{},{label:true})==label+"2")


func _run():
	_rules()
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	studio._load(_tile_index(studio,"森林地块"))
	studio.naming_tab.pressed.emit()
	var ui = studio.naming
	assert(ui.mode.selected==1 and studio.draft().naming=={} and "后缀" in ui.examples.text)
	studio._load(_tile_index(studio,studio.Types.examples()[0].name))
	studio.naming_tab.pressed.emit()
	assert(ui.mode.selected==0 and not studio.draft().has("naming"))
	studio.title.text = "结晶荒原" if not studio.Library.list_entries("tile").has("结晶荒原") else "结晶荒原"+tag.right(4)
	_select_item(ui.mode,2)
	ui.inputs.first.text = "琉璃、碎晶、白晶"
	ui.inputs.last.text = "原谷野"
	ui.inputs.pattern.text = "{甲}{乙}"
	_select_item(ui.field,ui._fields().find("魔力"))
	_select_item(ui.op,Names.Words.OPS.find(">="))
	ui.inputs.alt.text = "星辉、流光、紫晶"
	ui.threshold.value = 500
	assert("条件词根" in ui.examples.text and studio._test(),ui.examples.text)
	await _shot("tile-naming")
	var d = studio.draft()
	studio.save_button.pressed.emit()
	assert(not studio.visible,studio.notice.text)
	_use_saved_tile(d)
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map(),panel.hint.text)
	assert(studio.Library.list_entries("tile")[d.name].naming==JSON.parse_string(JSON.stringify(d.naming)))
	var tiles = panel.tile_editor
	var gen = tiles.generator
	_select_item(gen.scope,1)
	gen._check(false)
	gen.options[d.id].check.button_pressed = true
	gen._apply()
	assert(not panel.watch.disabled and not gen.visible,gen.status.text)
	var recipe = tiles.recipe.duplicate(true)
	var map = panel.sample
	var names = map.frozen.place_names
	var restored_recipe = JSON.parse_string(JSON.stringify(recipe))
	var again = panel.base_sample.with_distribution(tiles.Generator.generate(panel.base_sample,restored_recipe))
	assert(again.frozen.place_names==names)
	var inherited = recipe.duplicate(true)
	inherited.types[d.id].naming = {}
	var natural = panel.base_sample.with_distribution(tiles.Generator.generate(panel.base_sample,inherited))
	for key in natural.frozen.place_names:
		assert(natural.place_name(key)[1] in natural.parameters(key).suffix)
	var t = map.frozen.biomes.sites.find_key(d.id)
	assert(t and names.size()==map.index.size() and panel.base_sample.frozen.place_names.size()==map.index.size())
	var used = {}
	for key in map.index:
		var title = map.place_name(key)
		assert(not used.has(title) and map.place_key(title)==key)
		used[title] = true
		if Types.definition(map,key).id==d.id: assert(title.left(2) in ["星辉","流光","紫晶"])
		else: assert(title[1] in map.parameters(key).suffix)
	var invalid = map.frozen.duplicate(true)
	invalid.place_names[t] = names[names.keys().filter(func(other):return other!=t).front()]
	assert(not map.get_script().new().restore(invalid))
	assert(Terrain.build(map,{t:120},{}).place_name(t)==names[t])
	tiles.choose(t)
	tiles.field.text = "魔力"
	tiles.amount.value = 0
	tiles._assign()
	assert(panel.sample.place_name(t).left(2) in ["琉璃","碎晶","白晶"])
	assert(tiles.place.text.begins_with(panel.sample.place_name(t)))
	var named = panel.prepare_world(panel.frozen_draft())
	assert(named,panel.hint.text)
	var package = Package.snapshot(panel,panel.frozen_draft(),named.journal.world)
	var check = Package.inspect(JSON.parse_string(JSON.stringify(package,"",false,true)),panel)
	assert(check.has("data"),str(check.get("error")))
	recipe.types[d.id].erase("naming")
	tiles.generate(recipe)
	var plain = panel.prepare_world(panel.frozen_draft())
	for key in plain.geography.index:
		assert(plain.geography.frozen.place_names.has(key)==(plain.land[key]=="水域"))
	assert(plain.geography.index==named.geography.index and plain.geography.near==named.geography.near)
	for i in 3:
		plain.step()
		named.step()
		assert(plain.dice==named.dice and plain.local_state==named.local_state)
		assert(plain.history[i+1]==named.history[i+1])
	var stamp = Records.fingerprint(named)
	var w = Records.restore(Records.store(named))
	assert(w and Records.fingerprint(w)==stamp and w.journal.reports==named.journal.reports)
	var branch = Records.branch(w,1)
	assert(branch and branch.geography.frozen.place_names==w.geography.frozen.place_names)
	screen._install(w)
	var cid = screen.focus
	var capital = w.capital_site(cid)
	var label = w.geography.place_name(capital)
	assert(w.journal.pages[0][cid][0].data.region==capital)
	assert(screen.C.Article.volume(w,cid,0,3).home==label)
	assert(screen.C.Article.annual(w,cid,0).home==label)
	assert(label!=capital and w.journal.reports[0][cid][0].data.region==label)
	screen.map.show_places = true
	screen._pick(capital)
	assert(screen.game_view.region.title.text==label)
	await _shot("tile-named-map")
	screen._open_book()
	screen.book.show_round(0)
	assert(label in screen.book.report.get_parsed_text())
	assert(screen.book._index().entries[w.journal.pages[0][cid][0].id].data.region==label)
	screen.selected = w.near[capital].front()
	screen.book._report_link("site/"+screen.book.active_ref)
	assert(screen.selected==capital and Records.fingerprint(w)==stamp)
	print("TILE NAMES PASS")
	quit()
