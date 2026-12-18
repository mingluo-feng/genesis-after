extends SceneTree
const Records = preload("res://game/history/records.gd")
var lab
var errors = 0


func _initialize():
	call_deferred("_run")


func check(ok,message):
	if not ok:
		errors += 1
		push_error(message)


func shot(title):
	for i in 3: await process_frame
	check(lab.page.size.x<=lab.size.x and lab.page.size.y<=lab.size.y,"页面溢出 "+title)
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(title+".png")
		check(root.get_texture().get_image().save_png(path)==OK,"截图 "+title)


func _run():
	lab = preload("res://labs/translator/lab.tscn").instantiate()
	lab.demo_last = 3
	lab.demo_id = "leviathan"
	lab.tab = "记录"
	root.add_child(lab)
	lab.select_world(lab.worlds.find("云海"))
	var stamp = Records.fingerprint(lab.demo_world)
	var v = lab.records
	v.buttons[6].pressed.emit()
	var reader = v.compilation
	v.content.get_child(1).get_child(4).pressed.emit()
	await shot("synopsis-revised")
	var revised = v.export_data()
	check(revised.edition==revised.trial[3].books.editions.front().id,"默认显示最新修订")
	var review = reader.shelf.reviews
	reader.shelf._toggle_reviews(v)
	await shot("reviews")
	var exported = v.export_data()
	check(exported.review.voices.size()==5 and exported.review.topic.kind=="claim" and exported.trial==revised.trial,"读同卷不改原书")
	review._toggle(v)
	await shot("reviews-evidence")
	v.content.find_children("*","Button",true,false).filter(func(b):return b.text=="1.05").front().pressed.emit()
	check(v.export_data().selected==exported.review.topic.refs.front(),"回查共同史料")
	reader._inspect("",v)
	check(review.evidence and v.export_data().review==exported.review,"返回保留选题")
	var topics = v.content.find_children("*","OptionButton",true,false).filter(func(b):return b.text==exported.review.topic.label)
	topics.front().item_selected.emit(2)
	check(v.export_data().review.topic.kind=="vital" and v.export_data().review.topic.refs.front().contains("#"),"同卷换题，回查结算分笔")
	review._toggle(v)
	reader.shelf._select(0,reader.shelf.catalogue(reader.pages,reader.index),v)
	check(v.export_data().review.topic.kind=="lost","初本没有拓地结局")
	reader.shelf._select(1,reader.shelf.catalogue(reader.pages,reader.index),v)
	reader.shelf._toggle_reviews(v)
	check(not v.export_data().has("review"),"返回正文不夹带史评")
	reader.shelf._toggle(v)
	await shot("synopsis-evidence")
	var shelf = reader.shelf
	var editions = shelf.catalogue(reader.pages,reader.index)
	shelf._select(0,editions,v)
	check(v.export_data().edition==editions[0].id,"回到初版")
	reader._inspect(editions[0].lines[0].refs[0],v)
	check(v.export_data().selected==editions[0].lines[0].id,"史书回查")
	reader._inspect("",v)
	shelf._toggle(v)
	reader._change(2,"index",v)
	await shot("synopsis-first")
	var title = v.export_data().trial.back().books.editions.front().synopsis.title
	var names = reader.Book.Materials.collect(lab.demo_world,lab.demo_id,3).names
	var home = names.get("雨溪","雨溪")
	check(title==home+"定都，"+names.get("青陵海","青陵海")+"入图" and revised.trial[3].books.editions.front().synopsis.title==names.get("落津","落津")+"探路与拓地","修订提要不改旧名")
	reader.editor._change(0,"limit",[1],v)
	shelf._toggle(v)
	await shot("volumes-selection")
	check(reader.pages[2].books.editions.front().omitted.size()==2,"卷选落选回查")
	shelf._toggle(v)
	reader.editor.apply(reader.editor.initial,v)
	check(v.export_data().trial.size()==3 and shelf.catalogue(reader.pages,reader.index).size()==1,"截止第二年没有第三年追记")
	reader._change(1,"index",v)
	check(shelf.selected=="" and not shelf.catalogue(reader.pages,reader.index),"未到封卷年")
	reader._change(0,"mode",v)
	reader._change(2,"index",v)
	await shot("charter-year")
	var original = v.export_data()
	check(original.schema=="record-compilation-2" and original.trial.size()==3 and original.trial.back().written.size()==3,"两族分期落笔")
	v.content.get_child(1).get_child(3).pressed.emit()
	v.content.get_child(0).get_child(2).item_selected.emit(2)
	await shot("charter-swap")
	var swapped = v.export_data()
	check(swapped.trial.back().entries!=original.trial.back().entries and swapped.materials==original.materials,"借用制度，材料相同")
	var editor = reader.editor
	check(not editor.apply({"schema":"bad"},v) and editor.rules==swapped.charter,"无效制度不覆盖")
	editor._switch(1,["","merfolk"],v)
	editor._change(0,"interval",[1],v)
	await shot("charter-species")
	check(reader.pages[1].written.size()==2 and reader.pages[1].waiting.is_empty(),"鲛人改为每年落笔")
	editor.apply(editor.initial,v)
	reader._change(0,"priority",v)
	reader._change(3,"index",v)
	await shot("compiled")
	check(reader.pages.size()==4 and reader.index==3,"显示本篇截止年")
	v.content.get_child(0).get_child(0).item_selected.emit(2)
	v.content.get_child(1).get_child(2).pressed.emit()
	check(reader.index==2 and reader.mode==2,"点选第二年与取舍依据")
	await shot("compiled-review")
	var bundle = v.export_data()
	check(bundle.trial.size()==3 and bundle.materials.back().context.year==2,"只导出已读的年份")
	bundle.trial.front().entries.clear()
	check(reader.pages.front().entries.size()==1,"试稿可独立导出")
	reader._change(1,"mode",v)
	await shot("compiled-pending")
	reader._inspect(reader.pages[2].pending.front().last.id,v)
	await shot("compiled-proof")
	reader._change(1,"slots",v)
	reader._change(1,"priority",v)
	check(reader.pages[2].entries.front().contains("#"),"族录优先")
	v.buttons[5].pressed.emit()
	await shot("groups-picks")
	check(v.group_year==2,"定位分歧最多的一年")
	var data = v.export_data()
	check(data.experiment=="四组对照" and data.trial.refs.all(func(id):return data.evidence.has(id)),"导出出处")
	data.trial.selection.years.clear()
	check(v.comparison.selection.years.size()==4,"导出为独立副本")
	v.content.get_child(0).get_child(2).pressed.emit()
	await shot("materials-picks")
	var id = v.detail_picks.picks.B
	check(v.ledger.rows[id].text==home+"的人类新生1人。","按族别取一笔")
	v._inspect(id)
	await shot("materials-proof")
	var copied = v.export_data()
	check(copied.trial.selected_material==id and copied.materials.rows[id].values.count==1,"导出单笔")
	copied.materials.rows[id].values.count = 30
	check(v.ledger.rows[id].values.count==1,"单笔导出不改动原件")
	v.content.get_child(0).get_child(1).pressed.emit()
	check(lab.group_view==1,"切换写法")
	lab.demo_annual = true
	lab.demo_last = 1
	lab.choose_reader(lab.demo_world.order.find("niciyuan"))
	check(lab.records.active==5 and lab.group_view==1,"跨篇保留对照模式")
	await shot("groups-text")
	var page = lab.records
	check(page.comparison.checks.size()==1 and page.comparison.checks[0].final==1,"共同组保留当事族")
	var ref = page.comparison.keep[0].refs[0]
	page._locate(ref)
	check(page.active==0 and page.selected==ref,"返回封页")
	check(stamp==Records.fingerprint(lab.demo_world),"观察不改变模拟")
	lab.select_world(lab.worlds.find(lab.FOREST_MAP))
	lab.group_view = 2
	lab.records.show_tab(5)
	var forest = lab.records
	var effects = forest.ledger.rows.values().filter(func(r):return r.kind=="feedback" and r.values.rule=="炼化")
	check(effects.size()==1,"林歌分摊样本")
	forest._inspect(effects.front().id)
	await shot("materials-forest")
	forest.buttons[6].pressed.emit()
	forest.compilation._change(1,"mode",forest)
	await shot("compiled-forest")
	forest.buttons[5].pressed.emit()
	lab.group_view = 2
	lab.select_world(lab.worlds.find(lab.FAITH_MAP))
	var faith = lab.records
	faith._inspect(faith.detail_picks.picks.D)
	check(faith.ledger.rows[faith.material_id].values.before==302,"合流解体样本")
	await shot("materials-faith")
	lab.select_world(lab.worlds.find(lab.ENTITY_MAP))
	lab.records.show_tab(6)
	check(not lab.records.buttons[6].visible and lab.records.active==0,"观测不参加编纂")
	lab.records.show_tab(5)
	check(lab.records.observing and not lab.records.buttons[5].visible and lab.records.active==0,"观测不参加混写")
	print("RECORD GROUPS UI errors ",errors)
	quit(errors)
