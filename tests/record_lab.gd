extends SceneTree
const Records = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")
const Study = preload("res://labs/translator/records/study.gd")
const Layers = preload("res://labs/translator/records/layers.gd")
const Sea = preload("res://labs/translator/records/sea_dialogue.gd")
var lab
var errors = 0


func _initialize():
	call_deferred("_run")


func check(ok,message):
	if not ok:
		errors += 1
		push_error(message)


func shot(title):
	await process_frame
	await process_frame
	check(lab.page.size.x <= lab.size.x and lab.page.size.y <= lab.size.y,"研究界面超出窗口 "+title)
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(title+".png")
		check(root.get_texture().get_image().save_png(path)==OK,"截图 "+title)


func _run():
	lab = preload("res://labs/translator/lab.tscn").instantiate()
	root.add_child(lab)
	if "--record-lab" in OS.get_cmdline_user_args(): check(lab.tab=="记录","独立入口")
	else: lab.open_records()
	await shot("record-lab")
	var world = lab.demo_world
	var pages = world.journal.pages
	var before = Records.fingerprint(world)
	var sealed = JSON.stringify(pages).sha256_text()
	var view = lab.records
	var study = view.study
	var count = 0
	for page in pages: count += page[lab.demo_id].size()
	check(count==study.rows.size() and view.events.item_count==count,"全卷记录数")
	check(study.comparison.base==lab.current.text and study.comparison.official==C.volume(world.journal.reports,lab.demo_id,0,60,world.reports[lab.demo_id].annals).text,"正式稿")
	check(study.find_rows("","",1).size()+study.find_rows("","",2).size()==count,"引用与非引用")
	view.search.text = "不存在的地名"
	view.refresh()
	check(view.save_button.disabled and not view.selected,"空筛选")
	view.reset()
	view.show_tab(1)
	await shot("record-compare")
	view.set_mode(1)
	var result = study.experiment(1,view.selected)
	check(result.refs.size()==61 and "第 60 年末" in result.text,"人口逐年")
	await shot("record-population")
	view._locate(result.refs[1])
	check(view.selected==result.refs[1] and view.active==0,"回到实验出处")
	view.show_tab(3)
	await shot("record-proof")
	lab.demo_annual = true
	lab.demo_last = 3
	lab.show_live()
	check(lab.tab=="记录" and lab.records.study.rows.size()==pages[3][lab.demo_id].size(),"年度范围")
	check(lab.records.study.comparison.official==C.annual(world.journal.reports,lab.demo_id,3).text,"战报导语")
	check(Records.fingerprint(world)==before and JSON.stringify(pages).sha256_text()==sealed,"研究不得改变世界和历史")
	lab.demo_last = 1
	lab.select_world(lab.worlds.find("云海"))
	lab.choose_reader(lab.demo_world.order.find("leviathan"))
	lab.records.show_tab(4)
	check(lab.records.sample.choice.get("trait")=="tide_marks","按探路事件选鲛人")
	check(lab.records.scene.is_empty(),"云海沿海开局不应诉苦")
	await shot("record-layers")
	lab.choose_reader(lab.demo_world.order.find("niciyuan"))
	check(lab.records.active==4 and lab.records.sample.direct!=lab.records.sample.final,"切换国家保留研究页")
	lab.records._change_output(1)
	await shot("record-direct")
	lab.records._toggle_review()
	await shot("record-handoff")
	var transfer = lab.records.export_data()
	check(transfer.trial.checks[0].direct==0 and transfer.trial.checks[0].final==1,"区分译笔直出和保留结果")
	check(transfer.evidence.has(transfer.trial.packet.species.keep[0].refs[0]),"保留句原始证据")
	transfer.trial.packet.facts.summary["终人"] = 0
	check(lab.records.sample.packet.facts.summary["终人"]==297,"导出副本不得改写原稿")
	lab.records._toggle_review()
	lab.demo_annual = false
	lab.demo_first = 0
	lab.demo_last = 3
	lab.choose_reader(lab.demo_world.order.find("leviathan"))
	check(lab.records.layers.candidates.size()==2,"历史文风候选")
	check(lab.records.sample.choices.size()==2 and lab.records.sample.packet.species.plan.size()==4,"国史默认按人口混写")
	await shot("record-mixed")
	lab.records._toggle_review()
	var review = lab.records.export_data()
	check(review.trial.packet.sources.styles.all(func(id):return review.evidence.has(id)),"导出每族文风依据")
	check(review.trial.style_checks.size()==4 and review.trial.style_checks.all(func(c):return c.final),"文风措辞和原句分开核对")
	await shot("record-mixed-review")
	lab.records._toggle_review()
	lab.records._choose_layer(2)
	check(lab.records.sample.choice.get("trait")=="hearth_names","手动切换少数族")
	check(lab.records.sample.choices.size()==1 and not lab.records.sample.packet.species.plan,"单句对照不混写")
	var layered = lab.records.export_data()
	check(layered.trial.census.size()==3 and layered.trial.refs.all(func(id):return layered.evidence.has(id)),"导出分层文稿和人口依据")
	await shot("record-shares")
	lab.demo_annual = true
	lab.choose_reader(lab.demo_world.order.find("tuomatou"))
	# 从本局实录找首篇多族战报，随模拟版本变动的年份不写死。
	for a in lab.live_years():
		var page = Study.new().load_article(lab.demo_world,lab.demo_id,a,"云海")
		var report = Layers.new(a,page.original,lab.demo_id).run()
		if report.choices.size()<2: continue
		lab.demo_last = a.year
		lab.show_live()
		var issue = lab.records.sample
		check(issue.choices==report.choices and issue.checks.all(func(c):return c.final==1),"多族战报逐句留存")
		print("MIXED ISSUE ",a.year," ",issue.final)
		await shot("record-mixed-annual")
		break
	lab.choose_reader(lab.demo_world.order.find("leviathan"))
	lab.select_world(lab.worlds.find("南海"))
	# 研究台跑当前规则。用年末辖地找实际转折，旧局的固定年份由 sea_dialogue.gd 核对。
	var coast = Sea.coastline(lab.demo_world.geography)
	var arrival = lab.demo_world.history.find_custom(func(frame):
		return frame.nations[lab.demo_id].land.any(func(t): return coast.has(t)))
	check(arrival > 0,"南海样例应覆盖内陆建国和首次临海")
	if arrival <= 0:
		quit(errors)
		return
	var sites = lab.demo_world.history[arrival].nations[lab.demo_id].land.filter(func(t): return coast.has(t))
	lab.demo_last = arrival-1
	lab.show_live()
	view = lab.records
	check(view.output==3 and view.scene.title=="无海的联邦" and sites[0] not in view.scene.text,"无海的联邦")
	check(view.export_data().trial.scene.refs.all(func(id): return view.study.rows.has(id)),"处境出处")
	check(view.sample.packet.sources.context==view.scene.refs and view.sample.packet.facts.territory==view.scene.evidence,"处境事实及来源")
	check(view.scene.text not in JSON.stringify(view.sample.packet.facts),"拟写对白不能成为事实")
	await shot("record-inland")
	lab.demo_last = arrival
	lab.show_live()
	var shore = lab.records.scene
	check(shore.title=="初抵海岸" and shore.text.count(sites[0]+"外面是海")==2,"初抵海岸")
	check(lab.demo_world.journal.pages[arrival][lab.demo_id].any(func(e):
		return e.kind=="expand" and e.data.success and e.data.region==sites[0] and e.id in shore.refs),"临海扩张出处")
	await shot("record-shore")
	lab.demo_annual = false
	lab.demo_last = 3
	lab.select_world(0)
	check(lab.records.sample.choice.is_empty(),"旧局不会沿用上个国家的文风")
	lab.choose_reader(lab.demo_world.order.find("tuomatou"))
	view = lab.records
	study = view.study
	view.search.text = "灵关 扩张"
	view.refresh()
	check(view.matches.size()==3,"旧版同地事件")
	view.set_mode(0)
	await shot("record-place")
	var data = study.export_case(0,view.selected)
	check(data.trial.refs.size()>=3 and "成功 1 次" in data.trial.text,"按地点取材")
	check(data.trial.refs.all(func(id): return data.evidence.has(id) and data.evidence[id].round<=3),"实验出处")
	var path = "user://translator_lab/record-case-test.json"
	check(lab.store_file(path,JSON.stringify(data)),"导出")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(saved.selected==view.selected and saved.trial==data.trial,"研究样本重读")
	data.evidence[view.selected].data.clear()
	check(not study.original[view.selected].data.is_empty(),"样本独立副本")
	lab.demo_first = 3
	lab.show_live()
	study = lab.records.study
	check(study.facts.all(func(f): return f.year==3),"不带入区间外记录")
	lab.read()
	check(lab.tab=="试读" and lab.current.text==study.comparison.base and not lab.cards,"返回同篇试读")
	print("RECORD LAB failures ",errors)
	quit(errors)
