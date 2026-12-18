extends SceneTree
var lab
var errors=0

func _initialize():
	call_deferred("check")

func verify(ok,msg):
	if not ok:
		errors+=1
		push_error(msg)

func shot(title):
	await process_frame
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute("res://.tmp")
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.tmp/"+title+".png")

func check():
	lab=preload("res://labs/translator/lab.tscn").instantiate()
	root.add_child(lab)
	await shot("lab")
	var C=preload("res://game/history/chronicle.gd")
	var pages=lab.demo_world.journal.reports
	# 当前地区规则下扩张不再固定外派一人，连山全卷走普通国史。旧长篇由校准测试覆盖。
	verify(lab.demo_id=="mingmingming" and lab.current.home==pages[0].mingmingming[0].data.region and lab.current.kind=="国史" and lab.current.first==0 and lab.current.year==60 and lab.current.text==C.volume(pages,"mingmingming",0,60,{},true).text,"默认读取游戏国史")
	for i in lab.demo_world.order.size():
		lab.choose_reader(i)
		var v=C.volume(pages,lab.demo_id,0,60)
		var r=lab.replay(lab.pen_now(),lab.current,lab.hidden_fields)
		verify(v.text==r.text and v.pen==r.pen,"测试台与游戏全卷 "+lab.demo_id)
	lab.select_world(0)
	pages=lab.demo_world.journal.reports
	lab.choose_reader(lab.demo_world.order.find("tuomatou"))
	lab.demo_first=19
	lab.demo_last=19
	lab.show_live()
	verify(lab.current.kind=="国史" and lab.current.text==C.volume(pages,"tuomatou",19,19,{},true).text,"单年国史")
	lab.demo_annual=true
	lab.show_live()
	var issue=lab.replay(lab.pen_now(),lab.current,lab.hidden_fields)
	verify(issue.text==C.annual(pages,"tuomatou",19).text,"游戏与测试台译文一致")
	verify(lab.current.topic=="外派与新生" and lab.current.text==C.annual(pages,"tuomatou",19,true).text,"年度战报")
	verify(issue.recent.size()==3 and issue.recent.back().events[0].text==lab.live_years()[18].text,"接续实录记忆")
	await shot("lab-year")
	lab.batch()
	await lab.run_batch()
	verify(lab.results.size()==61 and lab.results[19]["底稿"]==lab.current.text,"实录逐年检查")
	lab.sequence()
	lab.select_world(lab.worlds.find("南海"))
	verify(lab.demo_world.capacity==180 and lab.current.text==C.annual(lab.demo_world.journal.reports,lab.demo_id,19,true).text,"切换当前地图预设")
	lab.select_world(0)
	verify(lab.cards.is_empty(),"游戏实录不依赖固定样本")
	lab.open_samples()
	verify(lab.current.home=="白关" and lab.current.text.split("\n\n").size()==6,"长篇")
	lab.style_edit(true)
	lab.race_name.text="试读族"
	var choices=lab.source_box.find_children("*","OptionButton",true,false)
	for pair in [[0,3],[2,3],[4,1]]:
		var box=choices[pair[0]]
		box.select(pair[1])
		box.item_selected.emit(pair[1])
	verify("地方从4处添到8处" in lab.preview.text,"文风设置")
	await shot("profile")
	if "--persistence" in OS.get_cmdline_user_args() and ".tmp" in OS.get_user_data_dir():
		var expected=lab.preview.text
		var count_before=lab.presets.size()
		lab.save_style()
		verify(lab.presets.size()==count_before+1,"新建")
		if lab.presets.size()>count_before:
			var loaded=lab.read_pen(lab.files.back())
			verify(loaded.translate(lab.current).text==expected and loaded.pen.title=="试读族","重读自建译笔")
			lab.edit(loaded,lab.voice)
			lab.remove_pen()
			verify(lab.presets.size()==count_before,"移除测试译笔")
			lab.voice=1
	lab.edit(lab.pen_now(),lab.voice)
	await shot("edit")
	lab.learn()
	verify(lab.learned.parts.size()>1 and "咱们从" in lab.generated.text,"归纳")
	await shot("learn")
	lab.batch()
	await lab.run_batch()
	verify(lab.results.size()>0,"批量")
	await shot("report")
	lab.compare()
	await process_frame
	lab.sequence()
	await process_frame
	lab.choose(lab.cards[5170])
	verify(lab.hidden_fields,"新题材")
	lab.simulate()
	verify(lab.current.refs.size()>0,"实录")
	await shot("demo")
	print("translator UI failures ",errors)
	quit(errors)
