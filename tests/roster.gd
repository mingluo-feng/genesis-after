extends RefCounted
## 为需要完整常规阵容的开局测试显式选择有国土的国家。
static func select_settled(panel):
	if panel.candidates.is_empty():
		panel._bind_countries(panel.menu.defaults.duplicate(true))
	for cid in panel.checks:
		if panel.Packs.needs_capital(panel.candidates[cid]):
			panel.checks[cid].set_pressed_no_signal(true)
	panel._refresh()


## 旧格式编辑器回归使用显式导入的两个实体，生产环境的新建名单不带源石。
static func edit_legacy_entities(menu):
	var plan = menu.settings.defaults.duplicate(true)
	plan.bundled = menu.originals.merged(menu.Packs.with_entities())
	menu.set_meta("test_world",plan)
	edit_world(menu)


## 直接测试编辑器时保持一份独立的世界草稿，往返编辑、试跑和存取共用它。
static func edit_world(menu):
	if not menu.has_meta("test_world"):
		var plan = menu.settings.defaults.duplicate(true)
		plan.bundled = menu.races.duplicate(true)
		menu.set_meta("test_world",plan)
	menu._edit(false,menu.open,menu.get_meta("test_world"))


static func reset_roster(editor):
	assert(editor._apply_roster(editor.menu.defaults.duplicate(true),""))
	editor.open()


static func countries(menu):
	return menu.get_meta("test_world").bundled


static func saved(menu):
	var library = preload("res://game/world/workshop_library.gd")
	var plan = library.extract("world",menu.get_meta("test_world"),{})
	var title = "试验世界"
	var ids = {}
	library.list_entries("world",ids)
	assert(not library.save("world",title,plan,ids.get(title,"")))
	return library.list_entries("world")[title].bundled


static func open_library_copy(menu):
	var draft = menu.get_meta("test_world",menu.settings.defaults).duplicate(true)
	if not draft.has("bundled"): draft.bundled = menu.races.duplicate(true)
	menu.settings.open("play",draft)
	assert(not is_same(menu.settings.candidates,menu.races))
