extends RefCounted
## 左侧沿当前试写逐层查看，右侧始终使用游戏自己的阅读接口。
const C = preload("res://game/history/chronicle.gd")
const STAGES = ["原始记录","基础记录","种族混写","国家修正","最终呈现"]
var lab
var result
var pane
var buttons = []
var official
var species_text
var national_text
var lead_field


func build_observation(host):
	lab = host
	var cols = lab.tall(lab.row(lab.page,16))
	var left = lab.panel(cols)
	var right = lab.panel(cols,Color("f8fffb"))
	lab.label(left,lab.current.topic,24,lab.TEAL)
	lab.label(left,"国家文风　"+lab.current.tags if lab.current.tags else "无国家文风技能",18,lab.INK,true)
	official = lab.tall(lab.area(left,lab.current.text,100,true,20))
	lab.label(right,"路径与影响",24,lab.TEAL)
	lab.label(right,"按观测年份列出活动批次、转化和损毁地点",17,lab.MUTED,true)
	var data = lab.study.experiment(2,lab.current.refs[0])
	lab.tall(lab.area(right,data.text,100,true,18))
	lab.label(lab.page,"本国观测　·　共 %d 条年度记录　·　可在记录研究中核对原始数据。"%lab.current.refs.size(),16,lab.MUTED)


func build(host):
	lab = host
	result = lab.replay(lab.pen_now(),lab.current,lab.hidden_fields)
	if lab.study.national:
		lab.label(lab.page,"国家文风　"+"、".join(lab.study.national.values())+"　　本篇触发　"+("、".join(lab.study.triggered.values()) if lab.study.triggered else "无"),16,lab.TEAL,true)
	var steps = lab.row(lab.page,8)
	for i in STAGES.size():
		if i: lab.label(steps,"→",20,lab.MUTED)
		var b = lab.btn(steps,"0%d   %s"%[i+1,STAGES[i]],select_stage.bind(i))
		buttons.append(lab.grow(b))
	var cols = lab.tall(lab.row(lab.page,16))
	pane = lab.panel(cols)
	var right = lab.panel(cols,Color("f8fffb"))
	var head = lab.row(right)
	lab.grow(lab.label(head,"正式年鉴" if lab.demo_annual else "正式国史",24,lab.TEAL))
	lab.label(head,"游戏原稿  ·  只读",16,lab.MUTED)
	var study = lab.study
	var text = study.comparison.official
	if lab.demo_annual:
		text = C.report(lab.demo_world,lab.demo_id,lab.demo_last)
	else:
		for note in study.comparison.notes:
			text += "\n\n"+note.title+"　"+note.text
	lab.label(right,"含本年实录与触发的旁注" if lab.demo_annual else "%s    /    国史旁注 %d 则"%[lab.current.topic,study.comparison.notes.size()],17,lab.MUTED,true)
	official = lab.tall(lab.area(right,text,100,true,20))
	var bar = lab.row(lab.page)
	var mode = "通用盲测" if lab.hidden_fields else "国家译笔"
	lab.grow(lab.label(bar,"%s  ·  %s     /     %s"%[mode,lab.pen_now().pen.title,lab.trial.options()[lab.trial.choice]],16,lab.MUTED,true))
	lab.btn(bar,"还原本篇试写",reset)
	lab.btn(bar,"核对试写",review)
	select_stage(lab.stage)


func reset():
	lab.trial.reset()
	lab.depth = lab.Editions.MEMORY
	lab.hidden_fields = false
	var pair = lab.Editions.for_reader(lab.demo_id)
	lab.voice = pair.slot if pair else lab.generic.size()-1
	lab.home()


func select_stage(index):
	lab.stage = index
	for i in buttons.size(): lab.paint(buttons[i],index==i)
	lab.clear(pane)
	var head = lab.row(pane)
	lab.grow(lab.label(head,STAGES[index],24,lab.TEAL))
	var packet = result.packet
	var body = ""
	var detail = ""
	match index:
		0:
			lab.btn(head,"检索与取材",lab.open_records)
			lab.label(pane,"共 %d 条    /    ● 底稿引用    ○ 未引用"%lab.study.rows.size(),17,lab.MUTED)
			var list = ItemList.new()
			pane.add_child(list)
			lab.tall(list)
			list.add_theme_stylebox_override("panel",lab.skin(Color("f1f5f1")))
			list.add_theme_color_override("font_color",lab.INK)
			for item in lab.study.rows.values():
				var idx = list.add_item("%s  %s　%s　%s"%["●" if item.cited else "○",item.no,item.kind,item.text.replace("\n"," ")])
				list.set_item_metadata(idx,item.id)
				list.set_item_tooltip(idx,item.text)
				if item.id==lab.focus_event:
					list.select(idx)
					list.ensure_current_is_visible.call_deferred()
			list.item_selected.connect(func(i): locate(list.get_item_metadata(i)))
			lab.label(pane,"选择一条记录，查看原始数据和引用它的段落。",16,lab.MUTED,true)
			return
		1:
			lab.btn(head,"查看出处",lab.open_sources)
			detail = "%s    /    中性底稿引用 %d 条记录"%[lab.current.topic,packet.sources.base.size()]
			body = packet.base.text
		2:
			lab.btn(head,"调整种族文风",lab.species)
			detail = distribution()
			body = packet.species.text
		3:
			lab.btn(head,"编辑国家译笔",lab.read)
			detail = "译笔直出 · 尚未核对保留句    /    "+lab.pen_now().pen.title
			body = result.direct
		4:
			lab.btn(head,"核对传稿",lab.open_review)
			detail = "试写"+("导语" if lab.demo_annual else "正文")+"    /    "+("与正式稿一致" if result.text==lab.study.comparison.official else "与正式稿有差异")
			body = result.text
	lab.label(pane,detail,17,lab.MUTED,true)
	lab.tall(lab.area(pane,body,90,true,20))
	if index>=3:
		var hint = result.error if result.error else result.status
		if hint=="未触发": hint="本篇没有需要保留的种族句。"
		lab.label(pane,hint,16,lab.RED if result.error else lab.TEAL,true)


func locate(id):
	lab.focus_event = id
	lab.open_records()


func review():
	lab.clear(pane)
	var head = lab.row(pane)
	lab.grow(lab.label(head,"本篇试写核对",22,lab.TEAL))
	lab.btn(head,"返回预览",select_stage.bind(lab.stage))
	show_checks(lab.scroll(pane))


func build_checks(host,parent):
	lab = host
	result = lab.replay(lab.pen_now(),lab.current,lab.hidden_fields)
	var cols = lab.tall(lab.row(parent,16))
	var left = lab.panel(cols)
	lab.label(left,"本篇试写核对",22,lab.TEAL)
	show_checks(lab.scroll(left))
	var right = lab.panel(cols,Color("f8fffb"))
	lab.label(right,"试写导语" if lab.demo_annual else "试写正文",22,lab.TEAL)
	lab.label(right,"与正式稿一致" if result.text==lab.study.comparison.official else "与正式稿有差异，可在全流程预览中逐层对照。",17,lab.MUTED,true)
	lab.tall(lab.area(right,result.text,90,true,19))


func show_checks(box):
	var packet = result.packet
	var f = packet.facts.summary
	if result.error: lab.label(box,result.error,17,lab.RED,true)
	lab.label(box,"封存 %d 条　底稿出处 %d 条　保留句 %d 句"%[lab.study.rows.size(),packet.sources.base.size(),packet.species.keep.size()],17,lab.MUTED,true)
	lab.label(box,"人口 %d → %d 人　新生 %d 人　探路折损 %d 人"%[f["初人"],f["终人"],f["新生"],f["折损"]],17,lab.INK,true)
	lab.label(box,result.status if result.status!="未触发" else "本篇没有需要保留的种族句。",17,lab.TEAL,true)
	for item in lab.trial.Manuscript.check_lines(packet,result.direct,result.text):
		lab.label(box,item.text,18,lab.INK,true)
		lab.label(box,"直接翻译 %d 次    /    核对后 %d 次"%[item.direct,item.final],16,lab.MUTED)
		for ref in item.refs:
			if lab.study.rows.has(ref): lab.btn(lab.row(box),"查看出处 "+lab.study.rows[ref].no,locate.bind(ref))
	for check in lab.trial.Mix.check_styles(packet,result.direct,result.text):
		if not check.has("mark"): continue
		var status = {true:"保留",false:"未保留",null:"段落未对齐"}
		lab.label(box,"第 %d 段　「%s」　%s"%[check.section+1,check.mark,status[check.get("final")]],17,lab.INK,true)


func distribution():
	var trial = lab.trial
	if trial.choice: return trial.options()[trial.choice]
	var parts = []
	if trial.annual:
		for c in trial._choices(-1): parts.append("%s %d 人"%[c.title,c.count])
	elif trial.total:
		for sid in trial.population:
			parts.append("%s %.1f%%"%[trial.names[sid],100.0*trial.population[sid]/trial.total])
	if not parts: return "本篇没有匹配的种族文风，沿用中性底稿。"
	return ("实际参与者　" if trial.annual else "年末人口占比　")+"　/　".join(parts)


func build_species(host):
	lab = host
	var trial = lab.trial
	var cols = lab.tall(lab.row(lab.page,16))
	var left = lab.panel(cols)
	var right = lab.panel(cols,Color("f8fffb"))
	var head = lab.row(left)
	lab.label(head,"种族文风",23,lab.TEAL)
	lab.pick(head,trial.options(),trial.choice,func(i):
		trial.choice = i
		trial.target = 0
		lab.species())
	lab.label(left,distribution(),17,lab.MUTED,true)
	var voices = trial.voices()
	if voices:
		var bar = lab.row(left)
		lab.pick(bar,voices.values(),trial.target,func(i):
			trial.target = i
			lab.species())
		var sid = voices.keys()[trial.target]
		lead_field = lab.field(left,trial.leads.get(sid,""),"本篇引句，例如「翻开旧册，」",40)
		lead_field.text_changed.connect(func(value):
			if value: trial.leads[sid] = value
			else: trial.leads.erase(sid)
			refresh())
		lab.btn(bar,"重置试写",func():
			trial.reset()
			lab.species())
		lab.label(left,"引句只加在所选族群的试写句前，切换篇目后清除。",16,lab.MUTED,true)
	else:
		lab.label(left,"本篇没有可编辑的种族句。可试读「云海」利维坦联合众国第 1 年年鉴。",17,lab.MUTED,true)
	lab.label(left,"文风特性与旁注  ·  正式稿",19,lab.TEAL)
	var notes = lab.scroll(left)
	var count = 0
	if trial.annual:
		for item in lab.study.rows.values():
			if not item.note: continue
			count += 1
			lab.btn(lab.row(notes),item.no+"　"+item.kind,locate.bind(item.id))
			lab.label(notes,item.note,17,lab.INK,true)
	else:
		for note in lab.study.comparison.notes:
			count += 1
			lab.label(notes,note.title+"　"+note.text,17,lab.INK,true)
			var links = HFlowContainer.new()
			notes.add_child(links)
			for ref in note.refs:
				if lab.study.rows.has(ref): lab.btn(links,lab.study.rows[ref].no,locate.bind(ref))
	if not count: lab.label(notes,"本篇没有旁注。",17,lab.MUTED)
	lab.label(right,"种族稿",21,lab.TEAL)
	species_text = lab.tall(lab.area(right,"",80,true,19))
	lab.label(right,"国家修正后  ·  "+lab.pen_now().pen.title,21,lab.TEAL,true)
	national_text = lab.tall(lab.area(right,"",80,true,19))
	var tools = lab.row(lab.page)
	lab.status = lab.label(tools,"",16,lab.MUTED,true)
	lab.btn(tools,"对照正式稿",func():
		lab.stage = 4
		lab.home())
	refresh()


func refresh():
	# 输入引句时只有本篇变化，之前各年的短期记忆沿用首次试读的结果。
	if result:
		var prior = result.recent
		var pair = lab.live_pair(lab.pen_now(),lab.current,lab.hidden_fields)
		result = lab.translate_trial(lab.pen_now(),lab.current,lab.hidden_fields,prior,pair)
		result.recent = prior
	else:
		result = lab.replay(lab.pen_now(),lab.current,lab.hidden_fields)
	species_text.text = result.packet.species.text
	national_text.text = result.text
	lab.status.text = result.error if result.error else "试写不写回游戏。"+("国史口吻不代表事件参与者。" if not lab.demo_annual else "参与人数不代表全国总数。")
