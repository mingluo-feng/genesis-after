extends "res://tests/home_navigation.gd"
## 世界内方案从编辑草稿、世界包到开局。覆盖长名称、资源与能力满额、权限与只读预览。
const Plans = preload("res://game/world/opening_plans.gd")
const Library = preload("res://game/world/workshop_library.gd")
const Package = preload("res://game/world/world_package.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	menu = screen.menu
	panel = menu.settings
	var page = panel.openings
	var draft = panel.defaults.duplicate(true)
	draft.bundled = menu.defaults.duplicate(true)
	draft.collection = {}
	var basis = draft.basis
	for i in range(basis.stores.size(),Plans.WorldBasis.LIMIT):
		var row = Plans.WorldBasis.store_row("自定义开局物资名称甲%02d"%i)
		row.start = 16
		basis.stores["custom_r%d"%i] = row
	for i in range(basis.skills.size(),Plans.WorldBasis.LIMIT):
		var skill = Plans.WorldBasis.skill_row("自定义开局能力名称乙%02d"%i)
		skill.start = 8
		skill.cost = 100
		basis.skills["custom_s%d"%i] = skill
	basis.skills.rule.enabled = false
	draft.bundled[menu.catalog.initial.front()].initial_skills = {"custom_s11":3}
	basis.stores.custom_r5.cap = 27
	assert(not Plans.WorldBasis.problem(basis,draft.production),str(Plans.WorldBasis.problem(basis,draft.production)))
	var other = panel.defaults.merged(panel._preset_plan(1),true)
	assert(not Library.store_local(draft.collection,"map","第二幅地图",Library.extract("map",other,{})))
	for i in 10:
		assert(not Library.store_local(draft.collection,"map","远方大陆与群岛的另一张很长很长的地图%d"%i,Library.extract("map",other,{})))
	assert(Library.store_local(draft.collection,"rules","简易",{}))
	# 旧世界的备用配置不再参与选择，也不应覆盖生效中的能力和物资。
	draft.collection.rules = {"简易":{"basis":other.basis.duplicate(true),"production":other.production.duplicate(true)}}
	assert(not Plans.convert(draft) and not draft.collection.has("rules"))
	panel.open("edit",draft)
	assert(await _ready_map())
	await _shot("desk")
	await _click(panel.desk.buttons["开局方案"])
	assert(page.picker.visible and page.picker.managing)
	assert(page.picker.selected=="默认开局")
	await _click(page.picker.get_ok_button())
	assert(panel.section==1 and page.original)
	var cid = menu.catalog.initial.front()
	var second = menu.catalog.initial[1]
	panel.checks[cid].button_pressed = true
	panel._place(cid)
	var spot = panel.preview.frame.nations[cid].land[0]
	panel._capital_chosen(spot)
	await _shot("author")
	await _click(page.edit_bars[0].get_child(0))
	assert(panel.section==2 and not page.time_box.is_visible_in_tree())
	panel.spacing.value = 7
	page.fields.custom_r5.value = 38
	assert(page.fields.custom_r5.value==27)
	page.fields.custom_r6.value = 1000000
	panel.pages[2].scroll_vertical = 9999
	await _shot("author-stores")
	await _click(panel.watch)
	page.title.text = "固定阵容"
	page.notes.text = "试验方案"
	for key in Plans.RIGHTS: page.flags[key].button_pressed = false
	await _shot("author-save")
	await _click(page.dialog.get_ok_button())
	assert(not page.dialog.visible,page.error_label.text)
	assert(panel._draft().roster==[cid] and panel.basis_pack.stores.custom_r5.start==27 and panel.spacing.value==7)
	assert(panel.collection.opening["固定阵容"].capitals[cid]==spot)
	page.begin_edit("")
	panel._check_all(false)
	page.fields.custom_r5.value = 16
	page.fields.custom_r6.value = 16
	page.title.text = "自由演化"
	page.save()
	page.begin_edit("固定阵容")
	assert(panel.capitals[cid]==spot and panel.spacing.value==7)
	panel._check_all(false)
	panel.cancel()
	assert(panel.collection.opening["固定阵容"].roster==[cid])
	var locked = panel.collection.opening["固定阵容"].duplicate(true)
	locked.allow_remove = true
	assert(Plans.permits(locked,cid,false) and not Plans.permits(locked,second,true))
	locked.allow_remove = false
	locked.allow_add = true
	assert(not Plans.permits(locked,cid,false) and Plans.permits(locked,second,true))
	# 模拟作者收录方案后又新增了一种资源。
	panel.collection.opening["自由演化"].stores.erase("custom_r6")
	var file = "user://方案.world"
	assert(not Package.export_world(file,panel))
	var read = Package.read(file,panel)
	assert(not read.has("error"),str(read.get("error","")))
	var saved = read.data.duplicate(true)
	panel.open("play",panel.presets.world_plan(read.data))
	assert(await _ready_map())
	assert(page.fields.size()==12 and page.fields.custom_r5.value==27)
	assert(panel._draft().roster==[cid] and panel.capitals[cid]==spot)
	assert(panel.checks[cid].disabled and panel.checks[second].disabled)
	panel._set_all(false)
	panel._set_all(true)
	panel._reset_sites(true)
	assert(panel._draft().roster==[cid] and panel.capitals[cid]==spot)
	assert(page.choose("map","第二幅地图"))
	await _shot("locked")
	await _click(panel.tabs[1])
	await _click(panel.seats[cid])
	assert(not panel.player and page.inspected==cid)
	var skills = " ".join(page.measures.get_children().map(func(label):return label.text))
	assert(basis.skills.custom_s11.name in skills and basis.skills.rule.name not in skills)
	assert(page.abilities[cid][basis.skills.custom_s11.name]==3)
	await _shot("skills")
	await _click(page.inspect_button)
	assert(panel.player==cid and panel.portrait.visible)
	await _shot("portrait")
	await _click(panel.tabs[2])
	panel.pages[2].scroll_vertical = 9999
	await _shot("stores")
	assert(page.fields.custom_r6.get_parent().get_global_rect().end.x<=panel.pages[2].get_global_rect().end.x+1)
	panel.speed.select(2)
	panel.pause_year.value = 27
	page.fields.custom_r5.value = 21
	panel.spacing.value = 8
	assert(page.totals[basis.stores.custom_r5.name]==21)
	assert(panel.prepare_world(panel.frozen_draft()).nations[cid].goods[basis.stores.custom_r5.name]==21)
	page.restore()
	assert(panel.spacing.value==7 and page.fields.custom_r5.value==27)
	await _click(panel.tabs[0])
	await _click(page.selections.opening[0])
	await _shot("picker")
	page.picker.search.text = "自由"
	page.picker.search.text_changed.emit("自由")
	assert(not page.picker.buttons["固定阵容"].visible)
	await _click(page.picker.buttons["自由演化"])
	assert(panel._draft().roster==[cid])
	await _click(page.picker.get_ok_button())
	assert(not panel._draft().roster and not panel.capitals and not panel.player)
	assert(page.fields.custom_r6.value==page.world_amounts.custom_r6)
	assert(panel.speed.selected==2 and panel.pause_year.value==27)
	assert(not page.catalog.has("rules") and not page.selections.has("rules"))
	var prior = panel.frozen_draft()
	assert(page.choose("rules","简易") and panel.frozen_draft()==prior)
	assert(page.fields.custom_r5.value==16)
	await _click(page.selections.map[0])
	assert(page.picker.buttons.size()==12)
	await _click(page.picker.buttons["第二幅地图"])
	for i in 240:
		if page.picker.buttons["第二幅地图"].icon.get_width()==168: break
		await process_frame
	assert(page.picker.buttons["第二幅地图"].icon.get_width()==168)
	await _shot("maps")
	await _click(page.picker.get_ok_button())
	assert(await _ready_map())
	assert(panel.key_field.text==other.key)
	assert(panel.basis_pack==prior.basis and panel.production==prior.production and panel.genesis_pack==prior.get("genesis",{}))
	assert(not page.choose("opening","固定阵容"))
	assert(await _ready_map() and panel.capitals[cid]==spot and panel.key_field.text==draft.key)
	assert(read.data.collection==saved.collection and read.data.basis==saved.basis)
	var bad = saved.collection.opening.duplicate(true)
	bad["固定阵容"].roster.append("invalid_id")
	assert(Plans.problem(bad,saved.bundled))
	panel.open("edit",panel.presets.world_plan(saved))
	assert(await _ready_map())
	page.picker.open("opening",true)
	page.picker._select("自由演化")
	page.picker._default()
	assert(Plans.primary(panel.collection.opening)=="自由演化")
	page.picker._delete()
	assert(Plans.primary(panel.collection.opening)=="固定阵容" and panel.collection.opening["固定阵容"].default)
	print("OPENING PLANS PASS")
	quit()
