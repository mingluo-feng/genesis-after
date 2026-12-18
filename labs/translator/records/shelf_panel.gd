extends RefCounted
## 只翻到所读年份。每个印本依父本编号继承原文，追补页不覆盖初本。
var selected = ""
var tracing = false
var reviewing = false
var reviews = preload("review_panel.gd").new()


static func catalogue(pages,index):
	var editions = []
	for i in range(index+1): editions.append_array(pages[i].books.editions)
	return editions


func _select(i,editions,view):
	selected = editions[i].id
	view.show_tab(6)


func _toggle(view):
	reviewing = false
	tracing = not tracing
	view.show_tab(6)


func _toggle_reviews(view):
	tracing = false
	reviewing = not reviewing
	view.show_tab(6)


static func _date(year):
	return "第%d年"%year if year else "建国"


static func _title(book):
	var label = "初本" if book.version==1 else "第%d次追补"%(book.version-1)
	return "卷%d　%s　·　%s　·　%s"%[book.volume,book.synopsis.title,label,_date(book.year)]


func draw(box,view):
	var lab = view.lab
	var reader = view.compilation
	var page = reader.pages[reader.index]
	var shelf = page.books
	var editions = catalogue(reader.pages,reader.index)
	var lookup = {}
	for item in editions: lookup[item.id] = item
	var hint = "已停笔" if page.stopped else "下一卷拟于%s封卷，已有%d件候选。"%[_date(shelf.next),shelf.candidates]
	if not page.stopped and shelf.next<=page.context.year: hint = "本期尚无可入卷的稿件，有稿后再封卷。"
	lab.status.text = "自主成书　/　截至%s，共%d个版本。%s　未落笔的草稿不入卷。"%[_date(page.context.year),editions.size(),hint]
	if not editions:
		lab.label(box,"尚未成卷",22,lab.TEAL)
		lab.label(box,hint,18,lab.INK,true)
		lab.label(box,"可翻阅「年鉴与族录」查看已写下的史事。若要读跨年国史，请在上方选择国史并拉长时间范围。",17,lab.MUTED,true)
		return
	var current = lookup.get(selected,editions.back())
	selected = current.id
	var bar = lab.row(box,8)
	var labels = editions.map(_title)
	if reviewing: labels = editions.map(func(b):return "卷%d　%s · %s"%[b.volume,b.synopsis.title,_date(b.year)+("追补" if b.parent else "初本")])
	lab.pick(bar,labels,editions.find(current),_select.bind(editions,view))
	if current.parent: lab.btn(bar,"上一版",_select.bind(editions.find(lookup[current.parent]),editions,view))
	lab.btn(bar,"读正文" if tracing else "查出处",_toggle.bind(view),tracing)
	lab.btn(bar,"读正文" if reviewing else "同卷史评",_toggle_reviews.bind(view),reviewing)
	var history = [current]
	while history.front().parent: history.push_front(lookup[history.front().parent])
	if reviewing:
		reviews.draw(box,view,history)
		return
	var base = history.front()
	var title = "《%s史》　卷%d　%s"%[view.study.context.name,base.volume,current.synopsis.title]
	lab.label(box,title,23,lab.TEAL,true)
	lab.label(box,"%s至%s　·　%s　·　%d 件取 %d 件"%[_date(base.first),_date(base.last),base.cause,base.available,base.lines.size()],16,lab.MUTED,true)
	var summary = current.synopsis
	var lead = lab.panel(box,lab.TINT,14,10)
	lead.add_theme_constant_override("separation",6)
	var heading = "卷首提要" if not current.parent else _date(current.year)+"修订提要"
	lab.label(lead,heading+"　·　"+summary.focus,16,lab.TEAL)
	if tracing:
		lab.label(lead,"篇名所据　"+summary.title,17,lab.INK,true)
		_links(lead,view,summary.title_refs)
		for part in summary.segments:
			lab.label(lead,part.relation+"　"+part.text,17,lab.INK,true)
			_links(lead,view,part.refs)
		lab.label(box,"入卷原稿与口吻",18,lab.TEAL)
		_evidence(box,view,base)
	else:
		lab.label(lead,summary.text,18,lab.INK,true)
		var body = lab.col(box,9)
		var years = {}
		for line in base.lines:
			years.get_or_add(line.year,[]).append(line.text)
		for year in years:
			var row = lab.row(body,12)
			lab.label(row,("补记" if year<base.first else "")+_date(year),18,lab.TEAL).custom_minimum_size.x = 74
			lab.label(row,"".join(years[year]),19,lab.INK,true)
	for i in range(1,history.size()):
		var amendment = history[i]
		var card = lab.panel(box,lab.TINT,14,10)
		lab.label(card,"%s追记　·　第%d次修订"%[_date(amendment.year),i],17,lab.TEAL)
		if tracing: _evidence(card,view,amendment)
		else:
			for line in amendment.lines:
				var prefix = "补记%s　"%_date(line.year) if line.year<amendment.year else ""
				lab.label(card,prefix+line.text,18,lab.INK,true)


func _links(box,view,refs):
	var links = HFlowContainer.new()
	box.add_child(links)
	for ref in refs: view.compilation._link(links,ref,view)


func _evidence(box,view,edition):
	var lab = view.lab
	if edition.omitted:
		var choices = ["卷选名额已满　·　回查未入卷的 %d 件史事"%edition.omitted.size()]
		for item in edition.omitted:
			choices.append("%s　%s　%s"%[item.no,item.basis,view.compilation.by_id[item.id].text])
		lab.pick(lab.row(box),choices,0,func(i):
			if i: view.compilation._inspect(edition.omitted[i-1].id,view))
	for line in edition.lines:
		lab.label(box,"%s · %s　%s"%[_date(line.year),line.basis,line.text],18,lab.TEAL,true)
		for src in line.sources:
			lab.label(box,"%s写入 · %s　%s"%[_date(src.written),src.source,src.quote],16,lab.INK,true)
		_links(box,view,line.refs)
		if line.get("voice") and line.voice.trait:
			lab.label(box,"叙述口吻　"+line.voice.title,16,lab.MUTED)
			_links(box,view,line.voice.refs)
	if edition.has("voice") and edition.voice.census:
		var voices = edition.voice
		var totals = []
		for sid in voices.population:
			var count = edition.lines.filter(func(r):return r.voice.get("species")==sid).size()
			totals.append("%s %d · 分配%d条"%[voices.names.get(sid,sid),voices.population[sid],count])
		lab.label(box,"卷内历年年末人口合计　"+"　".join(totals),16,lab.MUTED,true)
		_links(box,view,voices.census)
