extends "res://tests/workshop.gd"
const Works = preload("res://game/world/works.gd")

func _run():
	if DirAccess.dir_exists_absolute(Works.L.ROOT) or Records.slots():
		push_error("请使用空白隔离目录")
		quit(1)
		return
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	menu.open_workshop()
	var shelf = menu.shelf
	shelf.open("地图库")
	var before = menu.settings.world_tiles.duplicate(true)
	shelf._create_map("complete")
	panel = shelf.standalone
	var ed = panel.group_editor
	assert(ed.stage==0 and not ed.draft.rows)
	ed.work_title.text = "试作群岛"
	ed._new_tile()
	var studio = menu.tile_studio
	studio.title.text = "赤山"
	studio._save()
	var picker = menu.pick_stack.back()
	assert(picker.visible,studio.notice.text)
	picker._use_draft()
	assert(ed.draft.rows.size()==1,picker.note.text)
	ed._import_tiles()
	picker = menu.pick_stack.back()
	picker.list.select(0)
	picker._select(0)
	picker._apply()
	assert(ed.draft.rows.size()==2,picker.note.text)
	ed.draft.total = 20
	ed._page(0)
	await _shot("map-1")
	ed._page(1)
	await _shot("map-2")
	ed._page(2)
	await _shot("map-3")
	ed._page(3)
	ed._generate()
	assert(await _ready_map(),ed.message.text)
	ed._update()
	await _shot("map-4")
	var groups = ed.draft.duplicate(true)
	var local = Works.K.Pack.blank()
	var stock = Works.K.A.define(local.defs,{"name":"魔力","type":"int","base":null})
	var key = "tile/"+panel.sample.index.keys().front()
	local.objects[key] = {"kind":"tile","initial":{stock:123}}
	panel.genesis_pack = local
	var ids = panel.sample.district_ids.duplicate()
	var near = panel.sample.near.duplicate(true)
	assert(ed.next.text=="保存到地图库",ed.next.text)
	ed._next()
	assert(shelf.visible,ed.message.text)
	var saved = shelf.works["试作群岛"]
	var raw = shelf.transfer.encode("complete",{"另一个群岛":saved})
	assert(not shelf.transfer.inspect("complete",raw))
	shelf.transfer._confirm()
	assert(Works.L.list_entries("complete")["另一个群岛"]==saved)
	var changed = saved.duplicate(true)
	changed.blueprint.key = "过期种子"
	assert(not Works.recipe_for(changed) and not Works.issue("complete",changed,menu.settings))
	shelf._locate("试作群岛")
	assert(saved.blueprint.recipe.groups==Works.K.Pack._json_value(groups))
	shelf._edit_selected()
	panel = shelf.standalone
	assert(await _ready_map())
	ed = panel.group_editor
	assert(ed.stage==3 and panel.sample.district_ids==ids and panel.sample.near==near)
	assert(ed.draft==saved.blueprint.recipe.groups)
	assert(panel.genesis_pack.objects[key].initial[stock]==123)
	assert(panel.sample.frozen.biomes.sites==saved.fixed_map.biomes.sites)
	assert(panel.key_field.text==saved.key)
	ed.seed_text = "换种"
	ed._generate()
	assert(ed.reroll_dialog.visible)
	ed.reroll_dialog.hide()
	ed.close()
	assert(ed.leave_map.visible and ed.leave_map.get_ok_button().disabled)
	ed.leave_map.custom_action.emit("discard")
	assert(shelf.visible)
	assert(menu.settings.world_tiles==before and Works.L.list_entries("complete")["试作群岛"]==saved)
	var old = saved.duplicate(true)
	old.erase("blueprint")
	shelf._rebuild(old)
	assert(shelf.standalone!=null,shelf.note.text)
	panel = shelf.standalone
	assert(await _ready_map())
	assert(panel.sample.district_ids==ids and panel.sample.near==near)
	panel.group_editor.close(true)
	assert(Works.L.list_entries("complete")["试作群岛"]==saved)
	print("WORK MAP PASS")
	quit()
