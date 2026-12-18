extends RefCounted
## 重建所选篇幅，只缓存逐年裁决。原件在点开或导出时再向研究页索取。
const Book = preload("res://game/history/compilation/compilation.gd")
const MODES = ["年鉴与族录","未完事项","取舍依据","编纂制度","国史书架"]
var shelf = preload("shelf_panel.gd").new()
var editor = preload("charter_panel.gd").new()
var originals = []
const LIMIT = 15
var pages = []
var by_id = {}
var index = -1
var priority = 2
var slots = 2
var mode = 0
var offset = 0
var proof = ""


func _build(view):
	var study = view.study
	var world = view.lab.demo_world
	var book = Book.new(priority==1,slots)
	var original = Book.new()
	pages.clear()
	originals.clear()
	by_id.clear()
	if priority==2:
		editor.setup(view)
		if not book.configure(editor.rules) or not original.configure(editor.initial): return
	for n in range(study.context.first,study.context.last+1):
		var packet = study.materials(world,n)
		var year = book.append_year(packet,world.journal.branches)
		if not year:
			pages.clear()
			by_id.clear()
			return
		if priority==2:
			originals.append(year if editor.rules==editor.initial else original.append_year(packet,world.journal.branches))
		pages.append(year)
		by_id.merge(year.decisions)
		if book.stopped: break
	if index<0: index = pages.size()-1


func _change(i,key,view):
	set(key,i)
	if key in ["priority","slots"] or (key=="index" and not (mode==4 and shelf.reviewing)): shelf.selected = ""
	if key=="mode" and mode in [3,4] and priority!=2:
		priority = 2
		pages.clear()
	if key=="priority" and priority!=2 and mode in [3,4]: mode = 0
	if key in ["priority","slots"]: pages.clear()
	if key!="offset": offset = 0
	proof = ""
	view.show_tab(6)


func _inspect(id,view):
	proof = id
	view.show_tab(6)


func _year(n):
	return "第 %d 年"%n if n else "建国之初"


func draw(view):
	var lab = view.lab
	var content = view.content
	if not pages: _build(view)
	if not pages:
		lab.label(content,"封页缺失或时间线不连续，已停止编纂。",17,lab.MUTED,true)
		view.save_button.disabled = true
		return
	var page = pages[index]
	var bar = lab.row(content,8)
	lab.pick(bar,pages.map(func(p):return _year(p.context.year)),index,_change.bind("index",view))
	lab.pick(bar,["基准 · 国事优先","基准 · 族录优先","依编纂制度"],priority,_change.bind("priority",view))
	if priority==2: editor.picker(bar,view)
	else: lab.pick(bar,["只记必记","另选 1 笔","另选 2 笔","另选 3 笔"],slots,_change.bind("slots",view))
	var tabs = lab.row(content,8)
	for i in MODES.size():
		var suffix = ["","  %d"%(page.pending.size()+page.get("waiting",[]).size()),"  %d"%page.decisions.size(),"",""][i]
		var tab = lab.grow(lab.btn(tabs,MODES[i]+suffix,_change.bind(i,"mode",view),i==mode))
		tab.add_theme_font_size_override("font_size",16)
	var start = _year(pages.front().context.year)
	lab.status.text = "编纂试验　/　从%s起记，范围外的旧事不带入。必记与续事优先，名额只限制年鉴选记。点编号可查当年原件。"%start
	if priority==2:
		var rule = editor.rules.nation
		lab.status.text = "制度试验　/　从%s起记。国家偏重%s，回看%d年，%d年一记。必记当年写入。右上可换用其他国家的制度。"%[start,rule.focus,rule.memory,rule.interval]
	if proof:
		_proof(view)
		return
	var box = lab.scroll(content)
	if page.stopped: lab.label(box,"本年解体，至此停笔。未完事项保留原状。",17,lab.TEAL,true)
	match mode:
		0: _read(box,page,view)
		1:
			if priority==2:
				for ref in page.waiting:
					var draft = by_id[ref.id]
					var line = lab.row(box)
					_link(line,draft.id,view)
					var text = draft.species[ref.sid].text if ref.sid else draft.text
					var source = draft.species[ref.sid].title if ref.sid else "年鉴"
					lab.label(line,"%s · %s写入　%s"%[source,_year(ref.due),text],17,lab.TEAL,true)
				for id in page.expired:
					var line = lab.row(box)
					_link(line,id,view)
					lab.label(line,"已过回看年限　"+by_id[id].text,17,lab.MUTED,true)
			if not page.pending and not page.get("waiting"): lab.label(box,"截至本年，没有待续事项。",18,lab.MUTED)
			for item in page.pending:
				var row = lab.row(box)
				_link(row,item.last.id,view)
				lab.label(row,"%s起，共%d笔。最近一次　%s"%[_year(item.first),item.count,item.last.text],17,lab.INK,true)
		2: _review(box,page,view)
		3: editor.draw(box,view)
		4: shelf.draw(box,view)


func _link(row,id,view):
	view.lab.btn(row,by_id[id].no,_inspect.bind(id,view))


func _read(box,page,view):
	var lab = view.lab
	var card = lab.panel(box,lab.TINT,16,14)
	lab.label(card,"%s年鉴　·　%s"%[view.study.context.name,_year(page.context.year)],21,lab.TEAL,true)
	var entries = page.entries
	var voices = []
	if priority==2:
		entries = []
		for item in page.written:
			if item.sid: voices.append(item)
			else: entries.append(item.id)
	else:
		for d in page.decisions.values():
			for sid in d.species: voices.append({"id":d.id,"sid":sid})
	if not entries: lab.label(card,"本年未落笔。" if priority==2 else "本年留白。",18,lab.MUTED)
	for id in entries:
		var d = by_id[id]
		var line = "补记%s「%s」"%[_year(d.year),d.text] if d.year<page.context.year else d.text
		lab.label(card,line,19,lab.INK,true)
		var links = HFlowContainer.new()
		card.add_child(links)
		lab.label(links,d.reason+"　",16,lab.TEAL)
		for ref in d.refs: _link(links,ref,view)
	if page.get("waiting"):
		lab.btn(lab.row(box),"已选待写  %d 笔　查看落笔时间"%page.waiting.size(),_change.bind(1,"mode",view))
	lab.label(box,"各族自记",19,lab.TEAL)
	for item in voices:
		var d = by_id[item.id]
		var note = d.species[item.sid]
		var row = lab.row(box,8)
		_link(row,d.id,view)
		var prefix = "补记%s　"%_year(d.year) if d.year<page.context.year else ""
		lab.label(row,prefix+note.title+"　"+note.text,17,lab.INK,true)
		if note.previous:
			lab.label(row,"上笔",16,lab.MUTED)
			_link(row,note.previous.id,view)
	if not voices: lab.label(box,"本年未写入族录。",17,lab.MUTED)


func _review(box,page,view):
	var lab = view.lab
	var bar = lab.row(box)
	var end = mini(offset+LIMIT,page.decisions.size())
	lab.grow(lab.label(bar,"年鉴入选 %d 笔　·　查看 %d–%d"%[page.entries.size(),offset+1,end],16,lab.TEAL))
	if offset: lab.btn(bar,"上一页",_change.bind(offset-LIMIT,"offset",view))
	if end<page.decisions.size(): lab.btn(bar,"下一页",_change.bind(end,"offset",view))
	for d in page.decisions.values().slice(offset,end):
		var row = lab.row(box)
		_link(row,d.id,view)
		var reasons = [("入选" if d.chosen else "未选")+" · "+d.reason]
		if "待续" in d.tags and "待续" not in d.reason: reasons.append("留待续记")
		for item in d.nation+d.species.values(): reasons.append(item.title)
		for why in d.get("omitted",{}).values(): reasons.append(why)
		lab.label(row,d.text+"\n"+"　".join(reasons),17,lab.TEAL if d.chosen else lab.INK,true)


func _proof(view):
	var lab = view.lab
	var d = by_id[proof]
	var packet = view.study.materials(lab.demo_world,d.year)
	var fact = packet.rows[d.id]
	var bar = lab.row(view.content)
	lab.grow(lab.label(bar,_year(d.year)+"　"+d.no+"　·　"+d.reason,17,lab.TEAL,true))
	lab.btn(bar,"返回编纂",_inspect.bind("",view))
	lab.label(view.content,d.text,19,lab.INK,true)
	if d.text!=fact.text: lab.label(view.content,"原笔　"+fact.text,16,lab.MUTED,true)
	var raw = {"路径":fact.path,"本笔":fact.values,"来源":packet.evidence[fact.ref]}
	lab.tall(lab.area(view.content,JSON.stringify(raw,"  ",false),90,true,16))


func export_data(view):
	# 截止所读年份，另起导出结构，避免夹带全篇正式稿和未来事件。
	var data = {"schema":"record-compilation-1","experiment":"逐年编纂","selected":proof,
		"trial":pages.slice(0,index+1,1,true),"materials":[],"branches":{}}
	if priority==2:
		data.schema = "record-compilation-2"
		data.charter = editor.rules.duplicate(true)
		if mode==4:
			data.experiment = "国史书架"
			data.edition = shelf.selected
			if shelf.reviewing and shelf.selected and shelf.reviews.result.get("edition")==shelf.selected:
				data.experiment = "同卷史评"
				data.review = shelf.reviews.result.duplicate(true)
				var eras = shelf.reviews.eras.result
				if shelf.reviews.comparing and eras and eras.as_of==pages[index].context.year:
					data.experiment = "历代史观"
					data.era_reviews = eras.duplicate(true)
				var revision = shelf.reviews.revision
				if shelf.reviews.revisiting and revision and revision.as_of==pages[index].context.year:
					data.experiment = "后世重评"
					data.reappraisal = revision.duplicate(true)
	for page in data.trial:
		var n = page.context.year
		data.materials.append(view.study.materials(view.lab.demo_world,n).duplicate(true))
		var branch = page.context.branch
		var forks = view.lab.demo_world.journal.branches
		while forks.has(branch) and not data.branches.has(branch):
			data.branches[branch] = {"parent":forks[branch].parent,"after":forks[branch].after}
			branch = forks[branch].parent
	return data
