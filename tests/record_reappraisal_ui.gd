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
	lab.demo_last = 12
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
	click("后世重评")
	check(not view.export_data().reappraisal.evidence.events,"刚成书不看以后")
	reader._change(7,"index",view)
	await shot("reassess-seven")
	var seven = view.export_data()
	check(seven.review==original.review and seven.reappraisal.evidence.samples==4 and seven.materials.size()==8,"旧评不改，导出截止第七年")
	reader._change(8,"index",view)
	await shot("reassess-eight")
	var eight = view.export_data()
	check(eight.reappraisal.evidence.left==8 and eight.reappraisal.voices[2].status=="改判","撤出改判")
	reader._change(12,"index",view)
	await shot("reassess-return")
	var latest = view.export_data()
	check(latest.review==seven.review and latest.reappraisal.evidence.returned==12,"重获同一地")
	click("看依据")
	await shot("reassess-proof")
	var ref = latest.reappraisal.evidence.events.front().id
	click(reader.by_id[ref].no)
	check(view.export_data().selected==ref,"查年账")
	click("返回编纂")
	check(view.export_data().reappraisal==latest.reappraisal,"保留重评和后证")
	click("收起依据")
	reader._change(7,"index",view)
	check(view.export_data().reappraisal==seven.reappraisal,"回到原截止年不带后来结局")
	click("读旧评")
	check(view.export_data().review==original.review and not view.export_data().has("reappraisal"),"正文与旧评隔离")
	check(stamp==Records.fingerprint(lab.demo_world),"观察不写回")
	print("REAPPRAISAL UI errors ",errors)
	quit(errors)
