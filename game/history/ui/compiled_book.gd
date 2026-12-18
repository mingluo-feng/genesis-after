extends HBoxContainer
## 新国史只在试读时编纂。与旧国史共用国家、截止年和战报定位。
const UI = preload("res://game/ui/observer_style.gd")
const Reader = preload("../compilation/reader.gd")
const C = Reader.C
enum Mode { VOLUME, ANNUAL, COMPARE, LATER, ERAS }
const TABS = ["卷内正文","年鉴与族录","同卷史评","后世重评","历代史观"]
var book
var session = Reader.new()
var catalogue
var banner
var heading
var version
var topic
var year
var text
var subtitle
var status
var counter
var sources
var nav = []
var mode = Mode.VOLUME
var volume = 0
var history = []
var questions = {}
var tracing = false
var ready_key = []
var busy = false


func build(owner_book,parent):
	book = owner_book
	parent.add_child(self)
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",16)
	var host = book.host
	var left = book._column(self,320)
	banner = UI.banner(left,142)
	counter = host._label(left,"",19,"text",true)
	counter.add_theme_color_override("font_color",UI.MINT)
	UI.rule(left)
	catalogue = book._list(left)
	catalogue.item_selected.connect(_volume)
	status = host._label(left,"",16,"text_dim")
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var right = book._column(self,0)
	var row = host._box(right,false,false,6)
	for i in TABS.size():
		var tab = UI.action(row,TABS[i],_mode.bind(i),96,18)
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		nav.append(tab)
	sources = UI.action(row,"查出处",_toggle,102,18)
	UI.rule(right)
	var title = host._box(right,false,false,12)
	heading = host._label(title,"",29,"text",true)
	heading.add_theme_font_override("font",host.menu.serif)
	version = _picker(title,226,_edition)
	year = _picker(title,208,_annual)
	var info = host._box(right,false,false,12)
	subtitle = host._label(info,"",16,"text_dim",true)
	topic = _picker(info,230,_question)
	UI.rule(right)
	text = book._text(right,20)
	text.add_theme_constant_override("line_separation",9)
	text.meta_clicked.connect(_locate)
	hide()
	set_process(false)


func _picker(parent,width,action):
	var picker = OptionButton.new()
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.custom_minimum_size = Vector2(width,40)
	UI.button(picker)
	picker.add_theme_font_size_override("font_size",18)
	var popup = picker.get_popup()
	popup.add_theme_stylebox_override("panel",UI.surface(UI.GLASS,12,10))
	popup.add_theme_constant_override("v_separation",10)
	popup.max_size.y = 500
	parent.add_child(picker)
	picker.item_selected.connect(action)
	return picker


func open():
	var key = [book.world.get_instance_id(),book.world.journal.world,book.world.journal.line,book.cid,book.cutoff]
	if ready_key==key and not session.error: return
	ready_key = []
	banner.texture = book.banner.texture
	tracing = false
	busy = true
	catalogue.clear()
	volume = 0
	history = []
	questions = {}
	for node in [version,topic,year]: node.hide()
	for tab in nav: tab.disabled = true
	sources.disabled = true
	sources.text = "查出处"
	heading.text = book.nation_name+"国史"
	counter.text = "国史试读"
	text.clear()
	subtitle.text = ""
	status.text = "正在整理已封存的史料…"
	if not session.begin(book.world,book.cid,book.cutoff):
		_fail()
		return
	set_process(true)
	_process(0)


func _fail():
	set_process(false)
	busy = false
	status.text = "暂不能试读"
	text.add_text(session.error if session.error else "此时还没有完整的国家记录。请返回国史查阅原稿。")


func _process(_delta):
	if not visible or not book.visible:
		set_process(false)
		return
	var start = Time.get_ticks_usec()
	while not session.finished():
		session.advance(book.world)
		if Time.get_ticks_usec()-start>6000:
			status.text = "编纂至%s…"%book.host.calendar.date(session.pages.size()-1)
			return
	set_process(false)
	if session.error or not session.pages:
		_fail()
		return
	busy = false
	ready_key = [book.world.get_instance_id(),book.world.journal.world,book.world.journal.line,book.cid,book.cutoff]
	var last = session.pages.back()
	var rules = last.policy.charter.nation
	status.text = "%s　·　每%d年成卷\n"%[rules.name,rules.span]
	if last.stopped: status.text += "本国已停笔"
	elif last.books.next<=last.context.year: status.text += "待有新稿再封卷"
	else: status.text += "下一卷拟于%s封卷"%book.host.calendar.date(last.books.next)
	counter.text = "国史书架　·　%d 卷"%session.volumes.size()
	year.clear()
	for n in range(session.pages.size()-1,book.voice.founding-1,-1):
		year.add_item(C.date(n,book.voice)+" · "+book.host.calendar.date(n))
		year.set_item_metadata(year.item_count-1,n)
	for editions in session.volumes.values():
		var b = editions.back()
		var label = "卷%d　%s"%[b.volume,b.synopsis.title]
		var i = catalogue.add_item(label)
		catalogue.set_item_tooltip(i,label+"　"+book.host.calendar.period(b.first,b.last))
	mode = Mode.VOLUME if session.volumes else Mode.ANNUAL
	if session.volumes:
		var i = catalogue.item_count-1
		catalogue.select(i)
		catalogue.ensure_current_is_visible.call_deferred()
		_volume(i)
	else:
		catalogue.add_item("尚未成卷")
		catalogue.set_item_disabled(0,true)
		_render()


func _volume(index):
	if busy or index<0 or index>=session.volumes.size(): return
	volume = session.volumes.keys()[index]
	version.clear()
	for b in session.volumes[volume]:
		var label = "初本" if not b.parent else "第%d次追补"%(b.version-1)
		version.add_item("%s　·　%s"%[label,book.host.calendar.date(b.year)])
	if mode==Mode.ANNUAL: mode = Mode.VOLUME
	version.select(version.item_count-1)
	_edition(version.selected)


func _edition(index):
	history = session.chain(volume,index+1)
	questions = session.topics(history)
	topic.clear()
	for t in questions.get("topics",[]):
		topic.add_item(t.label+"　"+session.decisions[t.id].no)
	_render()


func _mode(i):
	mode = i
	_render()


func _annual(_index):
	_render()


func _question(_index):
	_render()


func _toggle():
	tracing = not tracing
	_render()


func _locate(id):
	var link = session.source(id)
	if link and link.report: book.show_round(link.year,link.report)


func _write(value,color=UI.TEXT,px=20):
	text.push_color(color)
	text.push_font_size(px)
	text.add_text(value)
	text.pop()
	text.pop()


func _refs(ids):
	if not tracing: return
	for id in ids:
		var link = session.source(id)
		if not link: continue
		if link.report:
			text.push_meta(id)
			_write("〔"+link.no+"〕",UI.MINT,16)
			text.pop()
		else: _write("〔"+link.no+" · "+book.host.calendar.date(link.year)+"快照〕",UI.DIM,16)


func _render():
	var annual = mode==Mode.ANNUAL
	var criticism = mode>=Mode.COMPARE
	var has_topics = not questions.get("topics",[]).is_empty()
	if criticism and not has_topics:
		mode = Mode.VOLUME
		criticism = false
	for i in nav.size():
		nav[i].disabled = (not history and i!=Mode.ANNUAL) or (i>=Mode.COMPARE and not has_topics)
		UI.button(nav[i],mode==i,true)
	sources.disabled = false
	sources.text = "收起出处" if tracing else "查出处"
	UI.button(sources,tracing)
	year.visible = annual
	version.visible = not annual
	topic.visible = criticism
	text.clear()
	text.scroll_to_line(0)
	if annual:
		_show_annual(session.pages[year.get_selected_metadata()])
	else:
		var b = history.back()
		heading.text = "卷%d　%s"%[b.volume,b.synopsis.title]
		subtitle.text = book.host.calendar.period(b.first,b.last)+"　·　"+history.front().cause+"　·　试读本"
		if criticism: _show_reviews()
		else: _show_body()
	heading.tooltip_text = heading.text
	subtitle.tooltip_text = subtitle.text


func _show_body():
	var summary = history.back().synopsis
	_write("卷首提要",UI.MINT,18)
	_refs(summary.title_refs)
	_write("\n")
	for segment in summary.segments:
		_write(segment.text,UI.MARGIN_NOTE)
		_refs(segment.refs)
	_write("\n")
	for b in history:
		if b.parent: _write("\n"+book.host.calendar.date(b.year)+"追补\n",UI.MINT,18)
		var last = -1
		for line in b.lines:
			if last!=line.year:
				_write("\n"+book.host.calendar.date(line.year)+"　",UI.MINT,18)
				last = line.year
			_write(line.text)
			_refs(line.refs)
			if tracing:
				for source in line.sources:
					_write("\n　"+book.host.calendar.date(source.written)+"落笔　"+source.source+"　"+source.quote+"\n",UI.DIM,16)


func _show_annual(page):
	heading.text = book.nation_name+"年鉴"
	subtitle.text = "按落笔年份收录　·　%d 笔　·　试读本"%page.written.size()
	if not page.written:
		_write("本年尚无落笔的记录。",UI.DIM)
		return
	for local in [false,true]:
		var heading_added = false
		for item in page.written:
			if item.sid.is_empty()==local: continue
			if not heading_added:
				_write("族录\n" if local else "年鉴\n",UI.MINT,19)
				heading_added = true
			var d = session.decisions[item.id]
			if item.year!=page.context.year: _write("补记"+book.host.calendar.date(item.year)+"　",UI.DIM,17)
			if local:
				var note = d.species[item.sid]
				_write(note.title+"　",UI.MARGIN_NOTE,18)
				_write(note.text)
				_refs([item.id])
			else:
				_write(d.text)
				_refs(d.refs)
			_write("\n")
		if heading_added: _write("\n")


func _opinion(name,verdict,words,extra=""):
	_write("\n"+name+"　",UI.MINT,19)
	_write(verdict,UI.WHITE,20)
	if extra: _write("　"+extra,UI.DIM,16)
	_write("\n"+words+"\n",UI.TEXT,19)


func _show_reviews():
	var old = session.reviews(questions,topic.selected)
	if not old:
		_write("当前没有可用的史评。",UI.DIM)
		return
	subtitle.text = "原评于%s　·　史评试读"%book.host.calendar.date(old.year)
	_write(old.topic.question+"\n",UI.WHITE,22)
	_write(old.topic.text,UI.MARGIN_NOTE,18)
	_refs(old.topic.refs)
	_write("\n")
	if mode==Mode.COMPARE:
		subtitle.text += "　·　五国共读同一份史料"
		for v in old.voices: _opinion(v.name,v.verdict,v.text,v.label)
		return
	var branches = book.world.journal.branches
	if mode==Mode.LATER:
		var later = session.later(old,branches)
		if not later or not later.evidence.events:
			_write("\n截至本年，尚无可用于重评此题的后续记录。",UI.DIM,18)
			return
		subtitle.text += "　·　重评截至"+book.host.calendar.date(later.as_of)
		_write("\n后续记录\n",UI.MINT,18)
		for e in later.evidence.events:
			_write(book.host.calendar.date(e.year)+"　"+e.text,UI.DIM,17)
			_refs([e.id])
			_write("\n")
		for v in later.voices: _opinion(v.name,v.verdict,v.text,v.status)
		return
	var result = session.eras(old,branches)
	if not result:
		_write("\n本国尚无适用的历代史观资料。",UI.DIM,18)
		return
	subtitle.text += "　·　同国历代共读原卷"
	for era in result.eras:
		_opinion(book.host.calendar.date(era.year),era.verdict,era.text,era.label)
		_write(era.reason+"\n",UI.DIM,16)
		if tracing:
			var track = result.track
			var first = maxi(0,era.year-track.window+1)
			for n in range(first,era.year+1):
				for note in track.samples[n].events:
					if note.axis==era.axis: _refs(note.refs)
			_write("\n")
