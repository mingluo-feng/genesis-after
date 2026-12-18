extends SceneTree

const WorldFixture = preload("res://tests/roster.gd")

const Scene = preload("res://world.tscn")
const Generator = preload("res://game/editors/countries/country_generator.gd")
const Records = preload("res://game/history/records.gd")
const Packs = Generator.Packs
const Species = Generator.Species
const STORY = "国名：雾潮联邦。雾鳞族生活在深海，食量小，寿命长，常在海岸建立港口。他们将祖先的记忆刻在贝壳上，重视文化传承。"
var screen


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(label+".png")
		assert(root.get_texture().get_image().save_png(path) == OK)


func _click(button):
	assert(button.is_visible_in_tree())
	for pressed in [true,false]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event,true)
	await process_frame
	await process_frame


func _check_generator():
	assert(Generator.propose("   ","").has("error"))
	var sea = Generator.propose(STORY,"")
	assert(sea == Generator.propose(STORY,""))
	assert(sea.name == "雾潮联邦" and sea.custom_species.name == "雾鳞族")
	assert(sea.policy[1] == "水域" and sea.policy[2] == "culture" and sea.field_preferences.coastal)
	assert(sea.custom_species.traits == ["shore","thrift","slow","recall"])
	var combo = Generator.read_mix("人口构成：人类占 50%，鲛人 30％，雾鳞族20%。农业50%。",Packs.SPECIES,sea.custom_species)
	assert(combo.mix == {"human":5000,"merfolk":3000,Species.key(sea.custom_species):2000})
	assert(Generator.read_mix("70%人类、30%精灵",Packs.SPECIES,sea.custom_species).mix == {"human":7000,"elf":3000})
	assert(Generator.read_mix("人类70%、精灵40%",Packs.SPECIES,sea.custom_species).has("error"))
	assert(Generator.read_mix("农业50%、工业30%、科研20%。",Packs.SPECIES,sea.custom_species).is_empty())
	for invalid in [{},{"human":10100},{"human":8000,"elf":1000},{"human":9950,"elf":50},{"bad":10000}]:
		assert(Packs.Residents.problem({"population_mix":invalid},Packs.SPECIES))
	var mountain = Generator.propose("种族：石羽族。生活在高山，人口500人，擅长采矿和锻造。","自定国名")
	assert(mountain.name == "自定国名" and mountain.custom_species.name == "石羽族")
	assert(mountain.policy[1] == "山地" and mountain.stats.pop == 5 and mountain.industries[1] == 50)
	for sample in [sea,mountain,Generator.propose("来自森林的夜行者，善于学习。",""),Generator.propose("我们漂泊了很久。","")]:
		assert(sample.name and sample.custom_species.name)
		assert(not Species.problem(sample.custom_species,Species.key(sample.custom_species)))
		assert(Packs.Economy.valid(sample.industries))
	var pool = Species.available()
	assert(pool.has("grudge_book"))
	for item in pool.values():
		assert(not Species.describe(item).is_empty())
	var many = Generator.propose("他们食量小又很强壮，长寿而且早熟，擅长观星、锻造和学习。","").custom_species
	assert(many.traits == ["thrift","strain","slow","recall","star","craft"],str(many))
	assert(not Species.problem(many,Species.key(many)))
	for traits in [["quick","quick"],["quick","slow"],["concept","thrift"],["rare","slow"],["unregistered"]]:
		var bad = sea.custom_species.duplicate(true)
		bad.traits = traits
		assert(Species.problem(bad,Species.key(bad)) != "")


func _run():
	_check_generator()
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var menu = screen.menu
	WorldFixture.edit_world(menu)
	var edit = menu.editor
	await _shot("roster")
	await _click(edit.new_button)
	await _click(edit.generate_button)
	assert(edit.notice.text and not edit.proposal_dialog and not edit.changed())
	edit.story.text = STORY
	edit.story.text_changed.emit()
	var before = edit._pack()
	await _shot("input")
	await _click(edit.generate_button)
	assert(edit.proposal_dialog.visible and edit._pack() == before)
	await _shot("proposal")
	edit.proposal_dialog.hide()
	assert(edit._pack() == before)
	await _click(edit.generate_button)
	edit.proposal_dialog.hide()
	edit.proposal_dialog.confirmed.emit()
	await _shot("species")
	var pack = edit._pack()
	assert(pack.story == STORY and pack.name == "雾潮联邦" and pack.custom_species == edit.proposal.custom_species)
	assert(pack.crest_id == "wave" and pack.color == edit.proposal.color)
	var sub = edit.species_editor
	assert(edit.species_title.text == "雾鳞族" and "低耗代谢" in edit.species_details.get_parsed_text())
	assert(edit.species_buttons[pack.species].button_pressed and not sub.visible)
	assert(edit.next_button.get_global_rect().end.y <= screen.size.y)
	assert(not WorldFixture.countries(menu).has(pack.id) and not WorldFixture.saved(menu).has(pack.id))
	await _click(edit.adjust_species)
	await _shot("adjust")
	assert(sub.visible and not edit.country_body.visible and not edit.next_button.is_visible_in_tree())
	assert(sub.draft_profile() == pack.custom_species)
	sub.species_name.text = ""
	await _click(sub.confirm_button)
	assert(sub.species_name.is_visible_in_tree() and sub.species_name.has_focus())
	sub.species_name.text = "潮歌族"
	sub.species_name.text_changed.emit(sub.species_name.text)
	sub.species_story.text = "以歌声寻找远亲。"
	sub.species_story.text_changed.emit()
	var picker = sub.picker
	await _click(picker.chosen.slow.button)
	await _check_traits(picker)
	assert(edit._pack() == pack)
	await _click(sub.confirm_button)
	assert(not sub.visible and edit.species_title.text == "潮歌族" and edit.step == edit.Step.SPECIES)
	edit.stats.tech.value = 8
	edit.title.text = "潮歌国"
	await _click(edit.tabs[edit.Step.REVIEW])
	await _shot("review")
	var modified = edit._pack()
	assert(modified.species != pack.species and "slow" not in modified.custom_species.traits)
	await _click(edit.save_button)
	var loaded = WorldFixture.saved(menu)
	var saved = loaded[pack.id]
	assert(saved.custom_species == modified.custom_species and saved.stats.tech == 8)
	assert(edit.summary["居民种族"].text == "潮歌族")
	await _click(edit.edit_button)
	await _click(edit.tabs[edit.Step.SPECIES])
	assert(edit._pack().custom_species == saved.custom_species and not edit.changed())
	menu.back()
	await process_frame
	await _click(edit.new_button)
	await _click(edit.tabs[edit.Step.SPECIES])
	var human = edit._species_named("人类")
	var fish = edit._species_named("鲛人")
	var dwarf_id = edit._species_named("矮人")
	assert(edit.species_buttons.has(saved.species) and edit.species_id == human)
	var original = edit._pack()
	for original_id in Packs.SPECIES:
		var sid = edit._species_named(Packs.SPECIES[original_id].name)
		await _click(edit.species_buttons[sid])
		await _click(edit.adjust_species)
		assert(picker.selected == Species.skill_pack.species[original_id] and picker.chosen.keys() == picker.selected,str(sid))
		assert(sub.draft_profile() == edit.species_profiles[sid] and not sub.changed())
		assert(not Species.problem(sub.draft_profile(),Species.key(sub.draft_profile())))
		await _click(sub.cancel_button)
	await _click(edit.species_buttons[dwarf_id])
	assert("文风特性　仇恨之书" in edit.species_details.get_parsed_text())
	assert("这本书的厚度已经远超它的主人了" in edit.species_details.get_parsed_text())
	await _shot("dwarf")
	await _click(edit.adjust_species)
	assert("grudge_book" in sub.draft_profile().traits and not sub.changed())
	await _click(sub.history_voice_button)
	assert(picker.family.text == "文风" and not picker.rows.rock.button.is_visible_in_tree())
	assert(not sub.changed() and edit._pack() == original)
	assert(not picker.rows.grudge_book.button.disabled and "专属" not in picker.rows.grudge_book.tag.text)
	assert(picker.chosen.has("grudge_book"))
	assert(picker.rows.birth_song.button.is_visible_in_tree() and not picker.rows.birth_song.button.disabled)
	await _shot("voices")
	var requests = []
	sub.history_voice_requested.connect(func(profile,voices): requests.append([profile,voices]),CONNECT_ONE_SHOT)
	await _click(sub.history_voice_button)
	assert(requests.size() == 1 and requests[0][0] == sub.draft_profile())
	assert(requests[0][1].size() == 1 and requests[0][1][0].id == "grudge_book")
	requests[0][0].traits.clear()
	requests[0][1][0].topics.clear()
	assert(not sub.changed() and "loss" in Species.library.grudge_book.topics)
	picker.family.select(0)
	await _search(picker,"仇恨之书")
	assert(picker.count_label.text == "1 项")
	await _click(picker.rows.grudge_book.button)
	assert(not picker.chosen.has("grudge_book"))
	await _click(picker.rows.grudge_book.button)
	await _search(picker,"依岩筑居")
	await _click(picker.rows.rock.button)
	assert(sub.changed())
	await _click(picker.rows.rock.button)
	assert(not sub.changed())
	await _click(sub.confirm_button)
	assert(edit.population_mix.has(dwarf_id) and edit.species_id == dwarf_id and edit._pack().species_profiles.has_all([human,dwarf_id]))
	await _click(edit.species_buttons[human])
	await _click(edit.only_resident)
	assert(edit._pack() == original)
	await _click(edit.adjust_species)
	assert(sub.visible and sub.draft_profile().traits == ["farming","learning","market","hearth_names"])
	assert(not picker.rows.grudge_book.button.disabled and not picker.rows.tide.button.disabled)
	await _shot("from-builtin")
	sub.species_name.text = "临时名称"
	menu.back()
	assert(edit.discard.visible and sub.visible)
	edit.discard.hide()
	edit.discard.confirmed.emit()
	await process_frame
	assert(not sub.visible and edit._pack() == original and not edit.changed())
	edit._open_species(true)
	await process_frame
	assert(not sub.species_name.text and not sub.draft_profile().traits)
	await _large_library(sub)
	await _shot("create")
	sub.species_name.text = " 潮歌族 "
	await _click(sub.confirm_button)
	assert(sub.visible and "同名种族" in sub.notice.text and edit._pack() == original)
	await _shot("duplicate-name")
	sub.species_name.text = "试作族"
	sub.species_story.text = "来自原野。"
	sub.species_story.text_changed.emit()
	await _click(picker.rows.farming.button)
	await _search(picker,"迎生谣")
	await _click(picker.rows.birth_song.button)
	await _click(picker.create_button)
	assert(picker.add_button.disabled and sub.confirm_button.disabled and sub.history_voice_button.disabled)
	menu.back()
	assert(sub.visible and picker.browser.visible)
	await _click(picker.create_button)
	picker.trait_name.text = "雨露为食"
	picker.trait_name.text_changed.emit("雨露为食")
	picker.amount.value = 0
	assert(picker.add_button.disabled)
	picker.amount.value = -15
	await _shot("custom-trait")
	await _click(picker.add_button)
	var custom_id = picker.custom.keys()[0]
	assert(custom_id in picker.selected and picker.family.text == "自定义")
	await _shot("custom-library")
	assert(edit._pack() == original)
	await _click(sub.confirm_button)
	var handmade = edit._pack()
	var hand_id = edit.species_id
	assert(handmade.species_profiles[hand_id].traits == ["farming","birth_song",custom_id] and not Packs.problem(_named(handmade),menu.originals.keys()))
	assert("文风特性　迎生谣" in edit.species_details.get_parsed_text())
	var tampered = handmade.species_profiles[hand_id].duplicate(true)
	tampered.custom_traits[custom_id].amount = -30
	assert(Species.problem(tampered,hand_id))
	assert("雨露为食" in edit.species_details.get_parsed_text())
	await _shot("handmade")
	edit.species_scroll.ensure_control_visible(edit.species_buttons[human])
	await process_frame
	await _click(edit.species_buttons[human])
	assert(edit._pack() == handmade)
	edit.species_scroll.ensure_control_visible(edit.species_buttons[hand_id])
	await process_frame
	await _click(edit.species_buttons[hand_id])
	assert(edit._pack() == handmade)
	await _click(edit.species_buttons[saved.species])
	await _click(edit.add_resident)
	await _shot("copy")
	assert(edit._pack().species_profiles[saved.species] == saved.custom_species)
	assert(edit.next_button.get_global_rect().end.y <= screen.size.y)
	edit.title.text = "回潮港"
	var rows = edit.resident_panel.rows
	rows[human].input.value = 50
	await process_frame
	rows[hand_id].input.value = 30
	await process_frame
	assert(edit.population_mix == {human:5000,hand_id:3000,saved.species:2000},str(edit.population_mix))
	assert(rows[human].count.text == "150 人" and rows[hand_id].count.text == "90 人")
	await _shot("mixed")
	var second = edit._pack()
	assert(not Packs.Residents.problem(second,Packs.SPECIES))
	await _click(edit.tabs[edit.Step.REVIEW])
	await _click(edit.save_button)
	loaded = WorldFixture.saved(menu)
	assert(Packs.Residents.weights(loaded[second.id]) == second.population_mix)
	assert(loaded[second.id].species_profiles == second.species_profiles,str([loaded[second.id].species_profiles,second.species_profiles]))
	await _click(edit.edit_button)
	await _click(edit.tabs[edit.Step.SPECIES])
	await _click(edit.resident_panel.rows[saved.species].label)
	assert(edit.species_id == saved.species and not edit.changed())
	await _click(edit.adjust_species)
	assert(custom_id in picker.rows and custom_id not in picker.selected)
	await _search(picker,"雨露")
	await _click(picker.rows[custom_id].button)
	assert(sub.draft_profile().custom_traits.has(custom_id))
	await _click(sub.confirm_button)
	assert(sub.visible and "同名种族" in sub.notice.text and edit._pack() == second)
	sub.species_name.text = "临时修改"
	await _click(sub.cancel_button)
	assert(edit._pack() == second)
	await _click(edit.adjust_species)
	sub.species_name.text = "雾鲛"
	await _click(sub.confirm_button)
	assert(not edit.population_mix.has(saved.species) and edit.population_mix[edit.species_id] == 2000)
	assert(WorldFixture.countries(menu)[pack.id].custom_species.name == "潮歌族")
	await _check_dwarf_copy(edit,loaded,second.id)
	var world = Records.Sim.new(false)
	assert(world.configure(loaded))
	world.start("雾潮")
	var sid = saved.species
	assert(world.nations[pack.id].people == {sid:300} and world.local_state.species[sid].name == "潮歌族")
	assert(world.nations[second.id].people == {human:150,hand_id:90,sid:60})
	var effects = world.Regional.project(world.local_state,world.nations[pack.id].land[0])
	assert(effects.groups[sid].need_pct == 75 and effects.groups[sid].skills.recall.active)
	var mixed = world.Regional.project(world.local_state,world.nations[second.id].land[0])
	assert(mixed.groups[hand_id].need_pct == 85 and mixed.groups[hand_id].skills[custom_id].active)
	var narrative = preload("res://simulation/growth/narrative.gd")
	assert(narrative.lookup(world.local_state,"",dwarf_id,"loss")[0].skill.id == "grudge_book")
	assert(narrative.lookup(world.local_state,"",hand_id,"birth")[0].skill.id == "birth_song")
	assert(not mixed.groups[hand_id].skills.has("birth_song"))
	_check_voices(world.local_state,second.id,hand_id,dwarf_id)
	for n in 3:
		world.step()
	var replay = Records.restore(Records.store(world))
	assert(replay and Records.fingerprint(world) == Records.fingerprint(replay))
	assert(Records.branch(replay,1).races[pack.id].custom_species == saved.custom_species)
	edit.leave()
	edit.discard.hide()
	edit.discard.confirmed.emit()
	await process_frame
	await _click(edit.new_button)
	edit.story.text = "国名：星湾。种族：潮歌族。世代生活在山间。"
	await _click(edit.generate_button)
	assert(edit.proposal.residents.mix == {saved.species:10000} and not edit.proposal.residents.profiles)
	edit.proposal_dialog.hide()
	edit.story.text = "国名：星湾。人口500人，鲛人70%，人类30%，擅长航海。"
	await _click(edit.generate_button)
	assert(edit.proposal_dialog.visible and "350 人" in edit.proposal_text.get_parsed_text())
	edit.proposal_dialog.hide()
	edit.proposal_dialog.confirmed.emit()
	await _shot("story-mix")
	assert(edit.population_mix == {fish:7000,human:3000})
	assert(edit.resident_panel.rows[fish].count.text == "350 人" and edit.resident_panel.rows[human].count.text == "150 人")
	edit.leave()
	edit.discard.hide()
	edit.discard.confirmed.emit()
	edit.leave()
	WorldFixture.open_library_copy(menu)
	WorldFixture.select_settled(menu.settings)
	while menu.settings.watch.disabled:
		await process_frame
	menu.settings.watch.pressed.emit()
	screen.cards[pack.id][0].pressed.emit()
	assert(screen.sim.nations[pack.id].people == {sid:300})
	assert("潮歌族" in screen.bio.text and "以歌声寻找远亲。" in screen.bio.text)
	screen.cards[second.id][0].pressed.emit()
	assert(screen.sim.nations[second.id].people == {human:150,hand_id:90,sid:60})
	await _shot("founded")
	print("COUNTRY GENERATOR PASS")
	quit()


func _check_dwarf_copy(edit,loaded,cid):
	var dwarf_id = edit._species_named("矮人")
	var sub = edit.species_editor
	edit.species_scroll.ensure_control_visible(edit.species_buttons[dwarf_id])
	await process_frame
	await _click(edit.species_buttons[dwarf_id])
	await _click(edit.adjust_species)
	sub.species_name.text = "深岩矮人"
	for id in ["rare","concept","leaf_years"]:
		await _search(sub.picker,Species.library[id].name)
		await _click(sub.picker.rows[id].button)
	await _click(sub.confirm_button)
	var sid = edit.species_id
	var edited = edit._pack()
	var dwarf = edited.species_profiles[sid]
	assert("grudge_book" in dwarf.traits and dwarf.traits.size() == 8)
	await _click(edit.adjust_species)
	assert(sub.picker.chosen.has("grudge_book") and sub.draft_profile() == dwarf)
	await _click(sub.cancel_button)
	var roster = loaded.duplicate(true)
	roster[cid] = edited
	var world = Records.Sim.new(false)
	assert(world.configure(roster))
	world.start("深岩")
	var groups = world.Regional.project(world.local_state,world.nations[cid].land[0]).groups
	assert(groups[sid].pairs > 0 and groups[sid].need_pct == 0)
	assert(groups[sid].skills.has("terrace") and groups[sid].skills.has("vault"))
	assert(not Species.library.grudge_book.owners.has(sid))
	world.step()
	var restored = Records.restore(Records.store(world))
	assert(restored and restored.races[cid].species_profiles[sid] == dwarf)
	var voices = preload("res://simulation/growth/narrative.gd").lookup(restored.local_state,"",sid,"loss")
	assert(voices.size() == 2 and voices[0].skill.id == "grudge_book")


func _check_voices(state,cid,sid,dwarf_id):
	var vitals = [{"species":dwarf_id,"kind":"death","count":2,"place":"山谷"},
		{"species":sid,"kind":"birth","count":3,"place":"原野"}]
	var entry = {"id":"test/1/1","round":1,"kind":"settlement","data":{"short":0,"study":0},"evidence":{"inputs":{"local":{"vitals":vitals}}}}
	preload("res://game/history/regional_record.gd").seal(state,{"pending":{cid:[entry]}})
	var notes = preload("res://game/history/regional_report.gd").notes(entry,{})
	assert("矮人 · 仇恨之书" in notes and "山谷账上记下 2 名亡者" in notes,str(notes))
	assert("试作族 · 迎生谣" in notes and "迎来 3 个孩子" in notes,str(notes))
	var history = preload("res://game/history/regional_report.gd").history_notes([{}, {cid:[entry]}],cid,1,1,func(_n): return "元年")
	assert(history.size() == 2 and history.any(func(row): return row.title == "试作族 · 迎生谣" and row.refs == [entry.id]))


func _large_library(sub):
	var picker = sub.picker
	var blank = sub.draft_profile()
	var sample = {"name":"林居者","description":"","traits":[],"custom_traits":{}}
	for i in range(300):
		var spec = {"name":"林居%d" % i,"trigger":"forest","stat":"work_pct","amount":10}
		var id = Species.trait_key(spec)
		sample.custom_traits[id] = spec
		sample.traits.append(id)
	assert(not Species.problem(sample,Species.key(sample)))
	var last = sample.traits.back()
	picker.open(blank,{"sample":sample})
	await _search(picker,"林居299 森林")
	assert(picker.count_label.text == "1 项")
	await _click(picker.rows[last].button)
	assert(sub.draft_profile().custom_traits.size() == 1)
	await _search(picker,"")
	assert(picker.chosen.has(last))
	picker.open(sample,{"sample":sample})
	await process_frame
	await process_frame
	var scroll = picker.selected_list.get_parent()
	scroll.ensure_control_visible(picker.chosen[last].panel)
	await process_frame
	assert(scroll.scroll_vertical > 0)
	await _click(picker.chosen[last].button)
	assert(picker.selected.size() == 299 and not sub.draft_profile().custom_traits.has(last))
	picker.open(blank,{})
	await process_frame
	await process_frame
	assert(not sub.changed())


func _search(picker,query):
	picker.search.text = query
	picker.search.text_changed.emit(query)
	await process_frame
	await process_frame


func _check_traits(picker):
	await _search(picker,"代谢 耗粮")
	assert(picker.rows.appetite.button.disabled and "低耗代谢" in picker.rows.appetite.tag.text)
	assert(not picker.rows.recall.button.is_visible_in_tree())
	await _shot("conflict")
	await _click(picker.chosen.thrift.button)
	assert(not picker.rows.appetite.button.disabled)
	await _click(picker.rows.thrift.button)
	await _search(picker,"不存在的特性")
	assert(picker.no_results.visible)
	await _search(picker,"")
	picker.family.select(2)
	picker.family.item_selected.emit(2)
	await process_frame
	assert(not picker.rows.recall.button.is_visible_in_tree())
	for id in ["farming","rock","trail","woodcraft"]:
		await _click(picker.rows[id].button)
	assert(picker.selected.size() == 7,str(picker.selected))
	await _shot("many")
	await _click(picker.clear_button)
	assert(picker.selected.is_empty() and picker.empty_label.visible)
	picker.family.select(0)
	for id in ["shore","thrift","recall","trail","woodcraft","farming"]:
		await _search(picker,Species.library[id].name)
		await _click(picker.rows[id].button)


func _named(pack):
	var named = pack.duplicate(true)
	named.name = "原野"
	return named
