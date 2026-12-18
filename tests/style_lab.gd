extends SceneTree
const Records = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")
var lab
var errors = 0


func _initialize():
	call_deferred("run")


func check(ok,description):
	if not ok:
		errors += 1
		push_error(description)


func shot(title):
	await process_frame
	await process_frame
	check(lab.page.size.x<=lab.size.x and lab.page.size.y<=lab.size.y,"窗口溢出 "+title)
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute("res://.tmp")
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://.tmp/"+title+".png")==OK,"截图 "+title)


func click(title):
	for b in lab.page.find_children("*","Button",true,false):
		if b.text==title:
			b.pressed.emit()
			return
	check(false,"未找到按钮 "+title)


func run():
	lab = preload("res://labs/translator/lab.tscn").instantiate()
	root.add_child(lab)
	check(lab.tab=="预览" and lab.stage==1 and not lab.cards,"默认全流程预览")
	check(lab.overview.result.text==lab.study.comparison.official,"默认稿与游戏一致")
	await shot("style-home")
	click("查看出处")
	check(lab.records.matches and lab.records.matches.all(func(item): return item.cited),"定位底稿出处")
	click("记录研究")
	var event = lab.records.matches[5].id
	lab.records.select_event(5)
	click("全流程预览")
	lab.overview.select_stage(0)
	check(lab.focus_event==event,"返回预览保留事件")
	await shot("style-events")
	lab.overview.locate(event)
	check(lab.records.selected==event,"单击事件定位")
	click("种族文风")
	lab.demo_first = 0
	lab.demo_last = 3
	lab.select_world(lab.worlds.find("云海"))
	lab.choose_reader(lab.demo_world.order.find("leviathan"))
	var world = lab.demo_world
	var before = Records.fingerprint(world)
	var sealed = JSON.stringify(world.journal.pages).sha256_text()
	var study = lab.study
	var official = study.comparison.official
	check(lab.trial.voices().size()>=2 and lab.overview.result.text==official,"分配国史口吻")
	var prefix = "据旧册，"
	var field = lab.overview.lead_field
	field.text = prefix
	field.text_changed.emit(prefix)
	check(prefix in lab.overview.species_text.text and prefix not in lab.current.text,"只改试写种族稿")
	await shot("style-species")
	click("对照正式稿")
	check(lab.stage==4 and lab.overview.official.text.begins_with(official) and prefix not in lab.overview.official.text,"试写隔离")
	for note in study.comparison.notes: check(note.text in lab.overview.official.text,"国史旁注")
	await shot("style-history")
	click("核对试写")
	await shot("style-review")
	click("国家译笔")
	var custom = lab.Core.new("// @name 试验\nfunction translate(a,p,m,api){return '试阅。'+a.text}")
	var r = lab.replay(custom,lab.current,false)
	check(prefix in r.text and "试阅。" in r.text,"自定义译笔收到试写稿")
	await shot("style-pen")
	click("综合测试")
	check(lab.study==study and lab.demo_id=="leviathan" and lab.demo_last==3,"跨页同篇")
	await shot("style-batch")
	click("核对传稿")
	var exported = lab.records.export_data()
	check(prefix in exported.trial.species and exported.trial.final==lab.replay(lab.pen_now(),lab.current,false).text,"导出试写与预览一致")
	lab.records._choose_layer(1)
	click("种族文风")
	check(lab.trial.choice==1 and lab.overview.result.packet.species.plan.is_empty(),"单句试写跨页同步")
	click("综合测试")
	await lab.run_batch()
	check(lab.results.size()==1 and lab.results[0]["译文"]==lab.replay(lab.pen_now(),lab.current,false).text,"同篇批量测试使用试写")
	click("全流程预览")
	click("还原本篇试写")
	check(lab.overview.result.text==official and not lab.trial.leads,"还原本篇")
	lab.demo_annual = true
	lab.demo_last = 1
	lab.show_live()
	for i in 5: lab.overview.select_stage(i)
	check(lab.overview.official.text==C.report(world,lab.demo_id,1),"逐条战报和旁注")
	await shot("style-annual")
	click("种族文风")
	lab.overview.lead_field.text_changed.emit(prefix)
	check(prefix in lab.overview.national_text.text,"战报保留试写句")
	click("国家译笔")
	lab.depth = 2
	click("固定样本库")
	lab.depth = 1
	click("返回游戏实录")
	check(lab.demo_annual and lab.demo_last==1 and lab.depth==2 and prefix in lab.overview.result.text,"切回同篇实录")
	lab.demo_last = 2
	lab.show_live()
	check(not lab.trial.leads and prefix not in lab.overview.result.text,"换篇重置")
	check(before==Records.fingerprint(world) and sealed==JSON.stringify(world.journal.pages).sha256_text(),"实录只读")
	print("STYLE LAB failures ",errors)
	quit(errors)
