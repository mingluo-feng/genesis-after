extends RefCounted
## 读者的选题和依据开关留在研究页，不进入卷册。
var critic = preload("res://game/history/compilation/reviews.gd").new()
var result = {}
var evidence = false
const Reappraisal = preload("res://game/history/compilation/reappraisal.gd")
var revisiting = false
var revision = {}
var comparing = false
var eras = preload("era_panel.gd").new()


func _eras(view):
	comparing = not comparing
	eras.selected = -1
	revisiting = false
	evidence = false
	view.show_tab(6)


func _revisit(view):
	comparing = false
	revisiting = not revisiting
	evidence = false
	view.show_tab(6)


func _select(i,book,view):
	result = critic.compare(book,i)
	view.show_tab(6)


func _toggle(view):
	evidence = not evidence
	view.show_tab(6)


func draw(box,view,history):
	var lab = view.lab
	revision = {}
	eras.result = {}
	box.add_theme_constant_override("separation",7)
	var reader = view.compilation
	var entries = view.study.receipts(lab.demo_world,reader.pages[reader.index].context.year)
	var book = critic.Topics.build(history,entries)
	lab.status.text = "同卷史评　/　五国共读《%s史》的同一版本。评语按各国价值观试写，点「看依据」可核对原件和立场。"%view.study.context.name
	if not book or not book.topics:
		result = {}
		lab.label(box,"本版尚无可供共读的题目。",17,lab.MUTED)
		return
	var i = 0
	if result.get("edition")==book.edition:
		i = maxi(0,book.topics.find_custom(func(t):return t.id==result.topic.id))
	result = critic.compare(book,i)
	if not result:
		lab.label(box,"无法读取国家视角。",17,lab.MUTED)
		return
	var t = result.topic
	var bar = lab.row(box,8)
	var labels = book.topics.map(func(row):return row.label)
	var names = labels.duplicate()
	for j in labels.size():
		if labels.count(labels[j])>1: names[j] += " · "+view.compilation.by_id[book.topics[j].id].no
	lab.pick(bar,names,i,_select.bind(book,view),142)
	var supported = t.kind in Reappraisal.Aftermath.KINDS
	if not supported: revisiting = false
	lab.label(bar,t.question,17,lab.TEAL,true)
	if supported: lab.btn(bar,"读旧评" if revisiting else "后世重评",_revisit.bind(view),revisiting)
	lab.btn(bar,"读旧评" if comparing else "历代史观",_eras.bind(view),comparing)
	lab.btn(bar,"收起依据" if evidence else "看依据",_toggle.bind(view),evidence)
	if comparing:
		eras.draw(box,view,self,entries)
		return
	if revisiting:
		_revisions(box,view,entries)
		return
	lab.label(box,t.text,17,lab.INK,true)
	if evidence:
		var links = HFlowContainer.new()
		box.add_child(links)
		for ref in t.refs: view.compilation._link(links,ref,view)
	for v in result.voices:
		var card = lab.panel(box,lab.TINT,12,4)
		card.add_theme_constant_override("separation",1)
		var heading = lab.row(card,12)
		lab.label(heading,v.name,17,lab.TEAL)
		lab.label(heading,v.verdict,17,lab.INK,true)
		lab.label(heading,v.label,15,lab.MUTED)
		lab.label(card,v.text,17,lab.INK,true)
		if evidence:
			lab.label(card,"立场　"+v.worldview,16,lab.MUTED,true)
			lab.label(card,"首重%s（%d）　%s"%[v.label,v.weight,v.question],16,lab.MUTED,true)


func _revisions(box,view,entries):
	var lab = view.lab
	var reader = view.compilation
	var pages = reader.pages.slice(0,reader.index+1)
	revision = Reappraisal.read_again(result,pages,entries,lab.demo_world.journal.branches)
	lab.status.text = "后世重评　/　上方年份决定后证截止时间。切换年份保留所读旧卷，点「读旧评」可看当时原文。"
	if not revision:
		lab.label(box,"本题的后续在成书前已有记载，或原件不全。请选更早的印本或另一题。",17,lab.MUTED,true)
		return
	var s = revision.evidence
	var when = "第%d年旧评 → 第%d年重评"%[result.year,s.as_of]
	if s.as_of==result.year:
		lab.label(box,"此时刚成书。把上方编纂年份调到更晚，就能看后来的评价。若无可选年份，请延长国史范围。",17,lab.TEAL,true)
		return
	var notes = []
	if s.samples:
		notes.append("%d份年账合计收粮%d、食用%d、外调送达%d"%[s.samples,s.harvest,s.consumed,s.delivered])
	for e in s.events:
		if e.kind!="site": notes.append("第%d年"%e.year+e.brief)
	if not notes: notes.append("本期未见相关后证，暂存原评")
	lab.label(box,when+"　"+"，".join(notes)+"。",16,lab.TEAL,true)
	if evidence:
		lab.label(box,"旧评所据　"+result.topic.text,16,lab.INK,true)
		var links = HFlowContainer.new()
		box.add_child(links)
		for ref in result.topic.refs: reader._link(links,ref,view)
		lab.label(box,"后来的本国封页　·　点编号查原件",16,lab.TEAL)
		for e in s.events:
			var row = lab.row(box,8)
			reader._link(row,e.id,view)
			lab.label(row,"第%d年　"%e.year+e.text,16,lab.INK,true)
	for i in revision.voices.size():
		var v = revision.voices[i]
		var card = lab.panel(box,lab.TINT,12,4)
		card.add_theme_constant_override("separation",1)
		var heading = lab.row(card,10)
		lab.label(heading,v.name,17,lab.TEAL)
		lab.label(heading,v.previous+("　→　"+v.verdict if v.previous!=v.verdict else ""),17,lab.INK,true)
		lab.label(heading,v.status,16,lab.TEAL if v.status=="改判" else lab.MUTED)
		if evidence: lab.label(card,"原评　"+result.voices[i].text,16,lab.MUTED,true)
		lab.label(card,v.text,17,lab.INK,true)
