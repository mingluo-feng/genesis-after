extends "res://tests/workshop.gd"
const Works = preload("res://game/world/works.gd")
const Catalog = Works.L.WorldSpecies
const Batch = preload("res://game/editors/countries/country_batch.gd")
const Factory = preload("res://game/world/world_templates.gd")
const Model = Works.S.WorldBasis
const Dialog = preload("res://game/ui/country_import_dialog.gd")
const Industry = preload("res://tests/world_production.gd")
const CID = "tuomatou"
var token = Works.K.A.uuid()
var sid
var species_id


func _source():
	var plan = panel.defaults.duplicate(true)
	var c = Works.S.Packs.builtin(CID).duplicate(true)
	plan.bundled = {CID:c}
	plan.roster = [CID]
	plan.basis.skills.custom_s = Model.skill_row("航海")
	c.initial_skills = {"custom_s":7}
	c.policy = Works.S.Packs.make_policy(c.policy[1],"custom_s",plan.basis.skills)
	plan.production = Industry.PACK.duplicate(true)
	c.industries = Industry.PREFS.duplicate(true)
	assert(not Catalog.collect(plan,plan.bundled))
	sid = Catalog.Residents.profiles(plan.bundled[CID]).keys()[0]
	species_id = plan.world_species.keys().filter(func(k):return Catalog.Species.key(plan.world_species[k].profile)==sid)[0]
	var p = Works.K.Pack.blank()
	p.defs[token] = {"name":"星辉","type":"int","base":0}
	p.objects["species/"+sid] = {"kind":"species","initial":{token:25}}
	p.objects["country/"+CID] = {"kind":"country","initial":{token:12}}
	plan.genesis = p
	return plan


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	var source = _source()
	var country = source.bundled[CID]
	var work = Works.owned(country,"country/"+CID,source.genesis,source)
	assert(work.genesis.objects.size()==2 and work.import_labels["skill/custom_s"]=="航海")
	var fresh = panel.defaults.duplicate(true)
	fresh.bundled = {}
	fresh.basis.skills.custom_target = Model.skill_row("航海")
	fresh.basis.skills.custom_target.cap = 5
	panel.open("edit",fresh)
	assert(await _ready_map())
	var before = panel.frozen_draft()
	assert(Works.apply(panel,"nation",[work],"world") and before==panel.frozen_draft())
	var fallback = Works.CountryImport.new(panel.defaults,[work]).resolve().items.front()
	assert(not fallback.has("initial_skills") and not fallback.policy[2])
	assert(fallback.industries.values()==[34.0,33.0,33.0])
	var mixed = work.duplicate(true)
	mixed.initial_skills.custom_old = 8
	var overlap = Works.CountryImport.new(fresh,[mixed])
	for row in overlap.rows:
		if row.id=="custom_old": row.choice = "custom_target"
	assert(overlap.resolve().has("error") and mixed.initial_skills.custom_old==8)
	var review = Works.CountryImport.new(fresh,[work])
	var preview = review.resolve()
	assert(preview.items[0].initial_skills=={"custom_target":5})
	assert(preview.items[0].policy[2]=="custom_target" and preview.items[0].industries.values().reduce(func(a,b):return a+b)==100)
	menu.shelf.open("国家库",panel)
	menu.shelf._present("航海",work)
	menu.shelf.load_button.pressed.emit()
	var review_dialog = menu.shelf.get_children().filter(func(child):return child is Dialog).front()
	assert(review_dialog.visible and before==panel.frozen_draft())
	review_dialog.get_ok_button().pressed.emit()
	assert(not menu.shelf.visible and panel.checks.has(CID),menu.shelf.note.text)
	panel.checks[CID].button_pressed = true
	var sim = panel.prepare_world(panel.frozen_draft())
	assert(sim.nations[CID].abilities.custom_target==5 and sim.genesis.peek("country/"+CID,token)==12)
	assert(source.bundled[CID].initial_skills=={"custom_s":7})
	panel.open("edit",fresh)
	assert(await _ready_map())
	panel._edit_roster(false)
	var editor = menu.editor
	var batch = editor.batch_panel
	assert(not Batch.export_roster("user://fleet.json",source.bundled,source))
	batch.preview(["user://fleet.json"])
	var untouched = editor.world_draft.duplicate(true)
	batch.confirm.pressed.emit()
	var dialog = batch.get_children().filter(func(child):return child is Dialog).front()
	assert(dialog.visible and dialog.review.rows.size()==5)
	await _shot("review-import")
	assert(dialog.position.y+dialog.size.y<=root.get_visible_rect().size.y,str([dialog.position,dialog.size,root.get_visible_rect().size]))
	dialog.hide()
	await process_frame
	assert(untouched==editor.world_draft)
	batch.confirm.pressed.emit()
	dialog = batch.get_children().filter(func(child):return child is Dialog and child.visible).front()
	for row in dialog.review.rows:
		if row.id=="fishing": dialog._select(row.options.keys().find("mine"),row)
	dialog.get_ok_button().pressed.emit()
	var draft = editor.world_draft
	assert(draft.bundled.has(CID),batch.hint.text)
	assert(draft.bundled[CID].industries.mine==100 and not draft.bundled[CID].has("import_labels"))
	assert(draft.genesis.objects["species/"+sid].initial[token]==25)
	draft.roster = [CID]
	var opening = Works.L.Openings.capture(draft)
	opening.default = true
	opening.capitals[CID] = "10"
	draft.collection = {"opening":{"一":opening},"rules":{"测试":{"genesis":draft.genesis.duplicate(true)}}}
	var new_country = draft.bundled[CID].duplicate(true)
	new_country.id = Works.S.Packs.new_id()
	assert(editor._apply_roster({new_country.id:new_country},new_country.id,CID))
	var new_key = "country/"+new_country.id
	assert(draft.collection.opening["一"].capitals[new_country.id]=="10")
	assert(draft.genesis.objects.has(new_key) and draft.collection.rules["测试"].genesis.objects.has("country/"+CID))
	var rule = Works.K.A.uuid()
	draft.genesis.rules[rule] = {"name":"指名","select":{"id":new_key},"actions":[{"op":"add","attr":token,"expr":1}]}
	untouched = draft.duplicate(true)
	assert(not editor._apply_roster({},"") and draft==untouched and "指名" in editor.notice.text)
	draft.genesis.rules.erase(rule)
	assert(editor._apply_roster({},""))
	assert(not draft.collection.opening["一"].roster and not draft.collection.opening["一"].capitals)
	assert(not draft.genesis.objects.has(new_key) and draft.collection.rules["测试"].genesis.objects.has("country/"+CID))
	assert(not Works.check_targets(draft,panel))
	var profile = source.world_species[species_id].profile
	var file = "user://resident.species"
	assert(not Catalog.write_profile(file,profile,source.genesis))
	var data = Catalog.read_profile(file)
	assert(data.genesis.objects.keys()==["species/"+sid])
	editor.world_draft = fresh.duplicate(true)
	var shelf = editor.world_shelf
	shelf.open()
	shelf._file(true)
	shelf.picker.hide()
	shelf._selected_file(file)
	assert(editor.world_draft.genesis.objects["species/"+sid].initial[token]==25)
	assert(not Catalog.remove(editor.world_draft,shelf.selected))
	assert(not editor.world_draft.genesis.objects)
	var alternate = Works.S.Packs.builtin("niciyuan")
	assert(not Catalog.collect(source,{alternate.id:alternate}))
	var target = source.world_species.keys().filter(func(k):return k!=species_id)[0]
	assert(not Catalog.remove(source,species_id,target))
	assert(not Works.check_targets(source,panel) and not source.genesis.objects.has("species/"+sid))
	menu.back()
	var template = Factory.create(panel.defaults,"月影之森")
	var tid = template.world_tiles.keys()[0]
	var tile = Works.owned(template.world_tiles[tid],"type/"+tid,template.genesis)
	panel.open("edit",Factory.create(panel.defaults,""))
	assert(not panel.WorldTiles.put(panel,tile))
	assert(panel.genesis_pack.tile_types.has(tid) and not panel.world_tiles[tid].has("genesis"))
	var renamed = tile.duplicate(true)
	panel.WorldTiles.rekey(renamed,"tile_copy")
	assert(renamed.genesis.tile_types.has("tile_copy") and not renamed.genesis.tile_types.has(tid))
	var blocked = panel.genesis_pack.duplicate(true)
	blocked.rules[rule] = {"name":"锁定","select":{"id":"type/"+tid},"actions":[]}
	panel.genesis_pack = blocked.duplicate(true)
	assert("锁定" in panel.WorldTiles.remove(panel,tid) and panel.world_tiles.has(tid))
	panel.genesis_pack.rules.erase(rule)
	panel.collection = {"rules":{"旧方案":{"genesis":blocked.duplicate(true)}}}
	assert(not panel.WorldTiles.remove(panel,tid))
	assert(not panel.genesis_pack.get("tile_types",{}).has(tid))
	assert(panel.collection.rules["旧方案"].genesis==blocked)
	assert(not panel.WorldTiles.add_many(panel,[tile]))
	assert(panel.genesis_pack.tile_types.has(tid))
	var many = work.duplicate(true)
	for i in 11:
		var key = "custom_ability_"+str(i)
		many.initial_skills[key] = i+1
		many.import_labels["skill/"+key] = "自定义长名称能力测试项"+str(i)
	Dialog.request(panel,fresh,[many],func(_items):assert(false))
	var large = panel.get_children().filter(func(child):return child is Dialog).front()
	await _shot("review-many")
	assert(large.review.rows.size()==16 and large.position.y+large.size.y<=root.get_visible_rect().size.y)
	assert(large.get_ok_button().is_visible_in_tree() and not large.get_ok_button().disabled)
	large.hide()
	await process_frame
	print("WORLD DEPENDENCIES PASS")
	quit()
