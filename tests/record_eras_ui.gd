extends SceneTree
const Records = preload("res://game/history/records.gd")
var lab
var view
var errors = 0


func _initialize():
	call_deferred("_run")


func check(ok,title):
	if not ok:
		errors += 1
		push_error(title)


func click(label):
	for b in view.content.find_children("*","Button",true,false):
		if b.text==label:
			b.pressed.emit()
			return
	check(false,"找不到按钮 "+label)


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
	lab.demo_last = 38
	lab.demo_id = "leviathan"
	lab.tab = "记录"
	root.add_child(lab)
	lab.select_world(lab.worlds.find("云海"))
	var stamp = Records.fingerprint(lab.demo_world)
	view = lab.records
	view.buttons[6].pressed.emit()
	var reader = view.compilation
	click("国史书架")
	reader._change(3,"index",view)
	click("同卷史评")
	var original = view.export_data()
	var t = original.review.topic
	check(t.refs.size()==4 and t.details.get("food")=="6" and t.details.get("settlers")==50 and t.details.get("loss")=="鲛人1人","显示名不干扰原始地号和四笔原件")
	click("历代史观")
	check(view.export_data().era_reviews.eras.size()==1,"成书时仅有首评")
	reader._change(14,"index",view)
	await shot("eras")
	var data = view.export_data()
	check(data.experiment=="历代史观" and data.review==original.review and not data.has("reappraisal"),"固定旧评，隔离后来事实")
	check(data.era_reviews.eras.map(func(e):return e.year)==[3,10,14],"三次读同卷")
	click("看依据")
	await shot("eras-proof")
	var choice = view.content.find_children("*","OptionButton",true,false).filter(func(b):return b.text=="第14年 · 生计与回报")
	choice.front().item_selected.emit(1)
	var eras = reader.shelf.reviews.eras
	check(eras.selected==10,"回查任一时代")
	var ref = data.era_reviews.track.samples[10].events.filter(func(e):return e.kind=="settle").front().refs[0]
	click(reader.by_id[ref].no)
	check(view.export_data().selected==ref,"经历直接回查")
	click("返回编纂")
	check(eras.selected==10 and view.export_data().era_reviews==data.era_reviews,"回查返回不改判断")
	click("收起依据")
	reader._change(38,"index",view)
	await shot("eras-return")
	check(view.export_data().era_reviews.eras.back().axis=="burden","旧经历淡出")
	reader._change(14,"index",view)
	check(view.export_data().era_reviews==data.era_reviews,"回到早年没有未来")
	data.era_reviews.eras.clear()
	check(eras.result.eras.size()==3,"导出是独立副本")
	click("后世重评")
	check(view.export_data().has("reappraisal") and not view.export_data().has("era_reviews"),"切回后世重评")
	click("读旧评")
	check(view.export_data().review==original.review,"静态五国立场不变")
	check(stamp==Records.fingerprint(lab.demo_world),"只读")
	print("ERAS UI errors ",errors)
	quit(errors)
