extends RefCounted
## 独立于游戏的研究页，沿用翻译器测试台的实录选择器和控件。
const Study = preload("res://labs/translator/records/study.gd")
const Layers = preload("res://labs/translator/records/layers.gd")
const SeaDialogue = preload("res://labs/translator/records/sea_dialogue.gd")
const Groups = preload("res://labs/translator/records/benchmark/four_groups.gd")
const TABS = ["记录详情","正文对照","取材实验","原始数据","分层试写","四组对照","逐年编纂"]
var compilation = preload("compilation_panel.gd").new()
var comparison = {}
var group_year = 0
var ledger = {}
var detail_picks = {}
var material_id = ""
var domain = 0
var sheet = 0
const DOMAINS = ["全部史料","国家","人口","调粮","地块"]
const PAGE_SIZE = 20
const INTRO = "记录研究　/　独立演示局　·　实验只读取所选范围内的事实副本，结果不写回游戏。"
var layers
var scene = {}
var reviewing = false
var choice = 0
var output = 0
var sample
var lab
var study
var selected = ""
var active = 0
var observing = false
var mode = 0
var search
var kinds
var usage
var count
var events
var content
var buttons = []
var save_button
var matches = []


func build(host,bar):
	lab = host
	study = lab.study
	selected = lab.focus_event
	observing = lab.current.get("observation",false)
	if observing: mode = 2
	else: choice = lab.trial.choice
	save_button = lab.btn(bar,"导出研究样本",_save)
	var columns = lab.tall(lab.row(lab.page,18))
	var left = lab.panel(columns,lab.PAPER,18,15)
	left.get_parent().size_flags_stretch_ratio = 0.82
	var heading = lab.row(left)
	lab.grow(lab.label(heading,"封存事件",23))
	count = lab.label(heading,"",16,lab.TEAL)
	search = lab.field(left,"","搜索编号、地名、事件或旁注")
	search.clear_button_enabled = true
	search.text_changed.connect(func(_s): refresh())
	var filters = lab.row(left,8)
	var names = ["全部类型"]
	for item in study.rows.values():
		if item.kind not in names: names.append(item.kind)
	kinds = lab.pick(filters,names,0,func(_i): refresh())
	usage = lab.pick(filters,["全部记录","底稿已引用","底稿未引用"],0,func(_i): refresh())
	usage.visible = not observing
	lab.btn(filters,"重置",reset)
	events = ItemList.new()
	left.add_child(events)
	lab.tall(events)
	events.add_theme_stylebox_override("panel",lab.skin(Color("f2f5f1"),5,6))
	for state in ["selected","selected_focus","hovered_selected","hovered_selected_focus"]:
		events.add_theme_stylebox_override(state,lab.skin(lab.TEAL,4,4))
	events.add_theme_stylebox_override("hovered",lab.skin(Color("dcece3"),4,4))
	events.add_theme_color_override("font_color",lab.INK)
	events.add_theme_color_override("font_hovered_color",lab.INK)
	events.add_theme_color_override("font_selected_color",Color.WHITE)
	events.add_theme_color_override("font_hovered_selected_color",Color.WHITE)
	events.add_theme_constant_override("v_separation",12)
	events.add_theme_font_size_override("font_size",17)
	events.item_selected.connect(func(i):
		if active in [4,5,6]: active = 0
		select_event(i))
	lab.label(left,"●  观测依据" if observing else "●  底稿列为出处　　○  未列为出处",16,lab.MUTED)
	var right = lab.panel(columns,Color("f9fffc"),18,15)
	var tabs = lab.row(right,4)
	for i in TABS.size():
		var b = lab.grow(lab.btn(tabs,TABS[i],show_tab.bind(i)))
		b.add_theme_font_size_override("font_size",16)
		if observing:
			b.visible = i not in [1,4,5,6]
			if i==2: b.text = "路径与影响"
		buttons.append(b)
	content = lab.tall(lab.col(right))
	lab.status = lab.label(lab.page,INTRO,16,lab.MUTED,true)
	if lab.layer_view and not observing: active = 4
	if lab.group_view>=0 and not observing: active = 5
	if lab.compiling and not observing: active = 6
	refresh()


func reset(id=""):
	search.text = ""
	kinds.select(0)
	usage.select(0)
	selected = id
	refresh()


func refresh():
	var kind = kinds.get_item_text(kinds.selected) if kinds.selected else ""
	matches = study.find_rows(search.text,kind,usage.selected)
	events.clear()
	var index = 0
	var used = 0
	for item in matches:
		var mark = "●" if item.cited else "○"
		if item.cited: used += 1
		var brief = item.text.replace("\n"," ")
		var i = events.add_item("%s  %s　%s　%s"%[mark,item.no,item.kind,brief])
		events.set_item_tooltip(i,item.text)
		if item.id == selected: index = i
	count.text = "%d / %d 条　·　引用 %d 条" % [matches.size(),study.rows.size(),used]
	save_button.disabled = matches.is_empty()
	if matches:
		events.select(index)
		if index: events.ensure_current_is_visible.call_deferred()
		else: events.get_v_scroll_bar().value = 0
		select_event(index)
	else:
		selected = ""
		show_tab(active)


func select_event(index):
	selected = matches[index].id
	show_tab(active)


func show_tab(i):
	if observing and i in [1,4,5,6]: i = 0
	active = i
	lab.layer_view = i==4
	lab.compiling = i==6
	lab.group_view = maxi(0,lab.group_view) if i==5 else -1
	lab.status.text = "国家文风　"+lab.current.tags if observing else INTRO
	for j in buttons.size(): lab.paint(buttons[j],i==j)
	lab.clear(content)
	if not selected:
		lab.label(content,"没有匹配的事件。请更改关键词或重置筛选。",18,lab.MUTED,true)
		return
	var item = study.rows[selected]
	match i:
		0: _detail(item)
		1: _compare(item)
		2: _trial(item)
		3:
			lab.label(content,"〔"+item.no+"〕　封存原文与证据",20,lab.TEAL)
			lab.tall(lab.area(content,JSON.stringify(study.original[selected],"  ",false),90,true,16))
		4: _layers()
		5: _groups()
		6: compilation.draw(self)


func _groups():
	if not comparison:
		comparison = Groups.run(lab.current,study)
		var most = 0
		for i in comparison.selection.years.size():
			var picks = comparison.selection.years[i].picks
			var changes = int(picks.A!=picks.B)+int(picks.A!=picks.C)+int(picks.B!=picks.C)
			if changes>most:
				group_year = i
				most = changes
	var bar = lab.row(content,8)
	for i in 3:
		lab.btn(bar,["每年选一件","同稿看写法","单笔史料"][i],func():
			lab.group_view = i
			material_id = ""
			show_tab(5),lab.group_view==i)
	if lab.group_view!=1: _group_choices(bar)
	else: _group_texts(bar)


func _group_choices(bar):
	var selection = comparison.selection
	if not selection.years:
		lab.label(content,"本篇没有适用的候选事件。",17,lab.MUTED)
		return
	var years = []
	var changed = 0
	var detailed = lab.group_view==2
	for y in selection.years:
		var split = y.picks.values().any(func(id):return id!=y.picks.A)
		if split: changed += 1
		years.append(("第 %d 年"%y.year if y.year else "建国之初")+("　·　有分歧" if split and not detailed else ""))
	lab.pick(bar,years,group_year,func(index):
		group_year = index
		material_id = ""
		sheet = 0
		show_tab(5))
	var box = lab.scroll(content)
	var year = selection.years[group_year]
	if detailed:
		if not ledger or ledger.context.year!=year.year:
			ledger = study.materials(lab.demo_world,year.year)
			detail_picks = Groups.select_materials(ledger)
		if not detail_picks:
			lab.label(box,"本年没有可用的封存材料。",17,lab.MUTED)
			return
		lab.status.text = "单笔史料　/　只把能唯一定位的种族提名移到人口明细。调粮、地块与存续规律供查证，不参与本轮提名。"
		if material_id:
			_material_proof(box)
			return
		selection = detail_picks
		year = detail_picks
		lab.label(box,"本年 %d 笔史料。共同组本期%s"%[ledger.rows.size(),year.decision],16,lab.MUTED,true)
	else:
		lab.label(box,"本篇 %d 期中有 %d 期选材不同。共同组本期%s"%[years.size(),changed,year.decision],16,lab.MUTED,true)
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",10)
	box.add_child(grid)
	for key in Groups.GROUPS:
		var r = selection.candidates[year.picks[key]]
		var card = lab.panel(grid,lab.TINT if key=="D" else lab.PAPER,14,12)
		var head = lab.row(card)
		lab.grow(lab.label(head,key+"　"+Groups.GROUPS[key],18,lab.TEAL))
		if detailed: lab.btn(head,ledger.rows[r.id].no,_inspect.bind(r.id))
		else: lab.btn(head,study.rows[r.ref].no,_locate.bind(r.ref))
		lab.label(card,r.text,18,lab.INK,true)
		var notes = []
		if key in ["B","D"]: notes.append_array(r.species)
		if key in ["C","D"]: notes.append_array(r.nation)
		lab.label(card,"、".join(notes.map(func(v):return v.title)) if notes else "按基础顺序",16,lab.MUTED,true)
	if detailed:
		_material_list(box)
		return
	lab.label(box,"本期候选　·　点编号查实录",17,lab.TEAL)
	for ref in year.refs:
		var r = selection.candidates[ref]
		var row = lab.row(box)
		lab.btn(row,study.rows[ref].no,_locate.bind(ref))
		var tags = (r.species+r.nation).map(func(v):return v.title)
		lab.label(row,r.text+("　"+"、".join(tags) if tags else ""),16,lab.INK,true)
	lab.status.text = "选材试验　/　按封存的特性提名，每条记录每层最多一票。先记解体和饥荒，同票按基础顺序，再按事件编号。"


func _inspect(id):
	material_id = id
	show_tab(5)


func _material_list(box):
	var rows = ledger.rows.values().filter(func(r):return not domain or r.domain==DOMAINS[domain])
	var bar = lab.row(box)
	lab.pick(bar,DOMAINS,domain,func(i):
		domain = i
		sheet = 0
		show_tab(5),146)
	var first = sheet*PAGE_SIZE
	var last = mini(first+PAGE_SIZE,rows.size())
	lab.grow(lab.label(bar,"%d–%d / %d 笔"%[first+1,last,rows.size()] if rows else "本年没有这类史料",16,lab.MUTED))
	if first: lab.btn(bar,"上一页",func(): sheet -= 1; show_tab(5))
	if last<rows.size(): lab.btn(bar,"下一页",func(): sheet += 1; show_tab(5))
	for r in rows.slice(first,last):
		var line = lab.row(box)
		lab.btn(line,r.no,_inspect.bind(r.id))
		lab.label(line,r.domain+" · "+r.scope,16,lab.TEAL)
		lab.label(line,r.text,17,lab.INK,true)


func _material_proof(box):
	var r = ledger.rows[material_id]
	var bar = lab.row(box)
	lab.grow(lab.label(bar,r.no+"　"+r.domain+" · "+r.scope,19,lab.TEAL))
	lab.btn(bar,"返回单笔",_inspect.bind(""))
	lab.label(box,r.text,21,lab.INK,true)
	if r.kind=="fall" and ledger.rows.has(r.values.receipt):
		var receipt = ledger.rows[r.values.receipt]
		if r.values.before!=null and r.values.before>0 and receipt.values.released==r.values.before:
			lab.label(box,"解体前在册%d人。结算 %s 记载，这%d人转为无主地居民。"%[r.values.before,receipt.no,r.values.before],17,lab.TEAL,true)
			lab.btn(box,"查当年结算　"+receipt.no,_inspect.bind(receipt.id))
	if r.scope=="明细":
		var parent = ledger.rows[r.ref]
		lab.label(box,"所属结算　"+parent.no+"　"+parent.text,17,lab.MUTED,true)
		if r.kind=="birth":
			for event in ledger.rows.values():
				if event.kind=="growth" and event.values.receipt==r.ref:
					lab.label(box,"本笔计入 "+event.no+"　"+event.text+"不再另加。",17,lab.TEAL,true)
					break
	var proof = ledger.evidence[r.ref]
	var path = proof.path if r.scope=="快照" else r.path
	lab.label(box,"来源　"+r.ref,16,lab.MUTED,true)
	if path: lab.label(box,"字段　"+JSON.stringify(path),16,lab.MUTED,true)
	if r.scope=="快照":
		lab.label(box,"年度快照中的原始明细",17,lab.TEAL)
		proof = proof.row
	else:
		lab.btn(box,"打开封存事件　"+study.rows[r.ref].no,_locate.bind(r.ref))
		for key in path: proof = proof[key]
	lab.label(box,JSON.stringify(proof,"  ",false),16,lab.INK,true)


func _group_texts(bar):
	lab.grow(lab.label(bar,"国家译笔　"+(comparison.pens.C if comparison.pens.C else "沿用底稿"),16,lab.TEAL,true))
	var box = lab.scroll(content)
	lab.label(box,"固定本篇底稿，不沿用试验选材、往年译笔记忆或临时改稿。共同组与正式稿"+("一致。" if comparison.same_as_official else "有差异，可在正文对照核对。"),16,lab.MUTED,true)
	for key in Groups.GROUPS:
		var card = lab.panel(box,lab.TINT if key=="D" else lab.PAPER,14,12)
		var same = ""
		for prior in Groups.GROUPS:
			if prior==key: break
			if comparison.texts[prior]==comparison.texts[key]:
				same = "　·　与 "+prior+" 相同"
				break
		lab.label(card,key+"　"+Groups.GROUPS[key]+same,18,lab.TEAL,true)
		if not same: lab.label(card,comparison.texts[key],18,lab.INK,true)
	_links(box,"当事族原句",comparison.sources.species)
	_links(box,"国史口吻",comparison.sources.styles)
	_links(box,"年末人口",comparison.sources.census)
	_links(box,"底稿依据",comparison.sources.base)
	lab.status.text = "写法试验　/　年鉴按实际当事者，国史按篇内各年末人口分配口吻。国家译笔只按开局封存技能选择。"


func _choose_layer(i):
	choice = i
	lab.trial.choice = i
	lab.trial.target = 0
	show_tab(4)


func _change_output(i):
	output = i
	show_tab(4)


func _toggle_review():
	reviewing = not reviewing
	show_tab(4)


func _layers():
	if not layers:
		var reader = lab.demo_id
		var prior = lab.live_years().slice(0,lab.demo_last) if lab.demo_annual else []
		scene = SeaDialogue.read(lab.demo_world,lab.demo_id,study.context.first,study.context.last,lab.demo_annual)
		layers = Layers.new(lab.current,study.original,reader,prior,scene,lab.demo_world.journal.pages)
		layers.leads = lab.trial.leads
		if scene: output = 3
	var translated = lab.replay(lab.pen_now(),lab.current,lab.hidden_fields,layers)
	sample = layers.run(choice-1,translated)
	sample.leads = layers.leads.duplicate()
	sample.error = translated.error
	if scene:
		sample.scene = scene
		sample.contextual = sample.final+"\n\n"+scene.text
	if sample.refs:
		for i in matches.size():
			if matches[i].id==sample.refs[0]:
				events.select(i)
				selected = matches[i].id
				events.ensure_current_is_visible.call_deferred()
				break
	lab.status.text = translated.error if translated.error else "分层试写　/　与种族文风、国家译笔共用本篇试写。选中事件查看详情，研究稿不写回游戏。"
	var options = ["混写　按事件参与者" if layers.annual else "混写　按人口占比"]
	for i in layers.candidates.size():
		var c = layers.candidates[i]
		var value = "%d 人"%c.count if layers.annual else "%.1f%%"%(100.0*c.weight/layers.total)
		options.append("单句　"+c.title+"　"+value)
	var bar = lab.row(content,8)
	if layers.candidates or layers.plan:
		lab.pick(bar,options,choice,_choose_layer)
	else:
		lab.grow(lab.label(bar,"无匹配的种族文风",17,lab.MUTED))
	var modes = ["保留种族句","直接翻译","现行正式稿"]
	if scene: modes.append("国家处境")
	modes.append("仅国家译笔")
	if not reviewing: lab.pick(bar,modes,output,_change_output,170)
	lab.btn(bar,"返回试写" if reviewing else "核对传稿",_toggle_review,reviewing)
	var box = lab.scroll(content)
	if reviewing:
		_review(box)
		return
	if scene and output==3:
		lab.label(box,lab.current.country+"　/　"+scene.title,21,lab.TEAL,true)
		lab.label(box,scene.fact,17,lab.MUTED,true)
		var quote = lab.panel(box,lab.TINT,15,12)
		lab.label(quote,"国家翻译器试写　·　"+("拟写对白" if layers.annual else "国史拟稿"),16,lab.TEAL)
		lab.label(quote,scene.text,19,lab.INK,true)
		_links(box,"辖地记录",scene.refs)
		lab.label(box,"以下为分层试写对照。地理处境只影响国家层，拟写内容不作为事件证据。",16,lab.MUTED,true)
	_distribution(box)
	lab.label(box,"① 基础记录　·　无特色",18,lab.TEAL)
	lab.label(box,sample.base,18,lab.INK,true)
	var heading = sample.choice.get("title","单句对照")
	if sample.mixed: heading = "参与者口吻" if layers.annual else "全文口吻"
	lab.label(box,"② 种族修正　·　"+heading,18,lab.TEAL,true)
	lab.label(box,sample.species if sample.species!=sample.base else "与基础记录相同。",18,lab.INK,true)
	var label_text = modes[output]
	var pen = "" if output==2 or output==modes.size()-1 else "　/　"+sample.pen
	lab.label(box,"③ 国家翻译器　·　"+label_text+pen,18,lab.TEAL,true)
	var status = sample.status
	var displayed = sample.final
	if output==1:
		status = "译笔接收种族稿，尚未补写原句"
		displayed = sample.direct
	elif output==2:
		status = "游戏正式正文，不随手选文风和处境试写变化"
		displayed = study.comparison.official
	elif output==modes.size()-1:
		status = "中性底稿直接交游戏内置国家译笔，不经过种族混写"
		displayed = layers.baseline
	lab.label(box,status,16,lab.MUTED,true)
	lab.label(box,displayed,18,lab.INK,true)
	_links(box,"保留句出处",sample.refs)
	_links(box,"文风特性出处",sample.packet.sources.styles)
	if layers.census: _links(box,"年末人口依据",layers.census)
	_links(box,"基础记录出处",study.comparison.refs)


func _distribution(box):
	var parts = []
	if layers.annual:
		for c in sample.choices: parts.append("%s %d 人"%[c.title,c.count])
		if parts: lab.label(box,"参与事件　"+"　／　".join(parts),17,lab.TEAL,true)
	elif layers.total:
		var plan = sample.packet.species.plan
		for sid in layers.population:
			var share = "%s %.1f%%"%[layers.names[sid],100.0*layers.population[sid]/layers.total]
			var slots = plan.filter(func(s): return s.species==sid)
			if plan:
				share += " · %d 条"%slots.size()
				if slots and not slots[0].trait: share += "中性"
			parts.append(share)
		lab.label(box,"　／　".join(parts),17,lab.TEAL,true)
		if plan:
			lab.label(box,"按历年年末人口分配 %d 条史事的口吻。口吻不代表当事者。"%plan.size(),16,lab.MUTED,true)
	if sample.species==sample.base:
		lab.label(box,"没有匹配的文风或可分配的史事，沿用基础记录。",16,lab.MUTED,true)


func _review(box):
	var p = sample.packet
	var f = p.facts.summary
	lab.label(box,"① 只读事实　·　"+p.base.country,19,lab.TEAL,true)
	lab.label(box,"人口 %d → %d 人　　新生 %d　　探路折损 %d　　辖地 %d → %d 处"%[
		f["初人"],f["终人"],f["新生"],f["折损"],f["原辖"],f["今辖"]],17,lab.INK,true)
	if scene: lab.label(box,scene.fact,17,lab.INK,true)
	lab.label(box,"② 基础记录　·　"+p.base.topic,19,lab.TEAL,true)
	lab.label(box,p.base.text,18,lab.INK,true)
	lab.label(box,"③ 种族修正稿　·　%d 句需保留"%p.species.keep.size(),19,lab.TEAL,true)
	_distribution(box)
	lab.label(box,p.species.text,18,lab.INK,true)
	for i in p.species.plan.size():
		var slot = p.species.plan[i]
		var owner = layers.names[slot.species]
		var title = slot.get("title","沿用中性原文")
		lab.label(box,"第 %d 段　%s · %s"%[slot.section+1,owner,title],17,lab.TEAL,true)
		lab.label(box,slot.text,17,lab.INK,true)
		if slot.trait:
			var check = sample.style_checks[i]
			var statuses = {true:"找到",false:"未找到",null:"段落未对齐"}
			lab.label(box,"核对「%s」　直接翻译%s　保留处理后%s"%[slot.mark,statuses[check.get("direct")],statuses[check.get("final")]],16,lab.MUTED,true)
		_links(box,"口吻依据",slot.refs)
	for item in sample.checks:
		var card = lab.panel(box,lab.TINT,12,10)
		lab.label(card,item.text,18,lab.INK,true)
		lab.label(card,"原句出现次数　直接翻译 %d 次　保留处理后 %d 次"%[item.direct,item.final],16,lab.TEAL,true)
		_links(card,"本句出处",item.refs)
	lab.label(box,"④ 事件出处　·　点编号回查",19,lab.TEAL)
	if p.base.get("passages",[]):
		for i in p.base.passages.size():
			_links(box,"底稿第 %d 段"%(i+1),p.base.passages[i].sources)
	else:
		_links(box,"导语依据",p.sources.base)
		if p.sources.origin and p.sources.origin not in p.sources.base:
			_links(box,"主事件的直接来源",[p.sources.origin])
	_links(box,"年末各族人口",p.sources.census)
	_links(box,"文风特性依据",p.sources.styles)
	_links(box,"国家处境",p.sources.context)
	lab.label(box,"只读事实明细",18,lab.TEAL)
	lab.area(box,JSON.stringify(p.facts,"  ",false),250,true,16)


func _detail(item):
	var box = lab.scroll(content)
	var entry = study.original[item.id]
	var actor = {"player":"玩家","ai":"自主决策","system":"系统"}.get(entry.actor,entry.actor)
	lab.label(box,"〔%s〕 %s　·　%s"%[item.no,item.kind,actor],22,lab.TEAL)
	lab.label(box,item.text,20,lab.INK,true)
	var inputs = entry.evidence.inputs
	if inputs.get("entities"):
		lab.btn(lab.row(box),"查看实体路径与影响",set_mode.bind(2))
		for entity in inputs.entities:
			lab.label(box,Study.C.Entities.details(entity),17,lab.MUTED,true)
	if entry.kind=="founded" and inputs.get("residents"):
		lab.label(box,"初始居民　"+Study.C.Regional.residents(inputs.residents),18,lab.MUTED,true)
	if entry.kind=="settlement" and inputs.get("local"):
		var local = inputs.local
		lab.label(box,"各族年初至年末　"+Study.C.Regional.census(local.before,local.after,local.names),18,lab.MUTED,true)
	if item.note:
		lab.label(box,"年鉴旁注",17,lab.MUTED)
		lab.label(box,item.note,18,lab.TEAL,true)
	if entry.source:
		_links(box,"直接来源",[entry.source])
	if observing:
		lab.label(box,"记录编号　"+item.id,15,lab.MUTED,true)
		return
	var title = "基础记录未引用这条事件"
	if item.cited:
		title = "年鉴导语的出处" if lab.demo_annual else "国史底稿的出处"
	lab.label(box,title,17,lab.MUTED)
	if item.passages:
		for n in item.passages:
			lab.label(box,"第 %d 段　%s"%[n,lab.current.passages[n-1].text],18,lab.INK,true)
	elif item.cited:
		lab.label(box,study.comparison.base,18,lab.INK,true)
	lab.label(box,"记录编号　"+item.id,15,lab.MUTED,true)
	if item.region and entry.kind in ["founded","explore","expand","retreat"]:
		lab.btn(lab.row(box),"试写"+item.region+"沿革",set_mode.bind(0))
	elif entry.kind in ["settlement","growth","famine"]:
		lab.btn(lab.row(box),"查看本篇人口变化",set_mode.bind(1))


func _compare(item):
	var pair = study.comparison
	var kind = "年鉴导语" if lab.demo_annual else "国史正文"
	lab.label(content,"基础记录　/　"+kind+"　·　"+pair.topic,18,lab.TEAL,true)
	var base = lab.scroll(content)
	lab.label(base,pair.base,18,lab.INK,true)
	_links(base,"底稿出处",pair.refs)
	lab.label(content,"国家翻译器修正　/　游戏正式稿",18,lab.TEAL)
	var official = lab.scroll(content)
	lab.label(official,pair.official,18,lab.INK,true)
	for note in pair.notes:
		lab.label(official,note.title+"　"+note.text,17,lab.TEAL,true)
		_links(official,"旁注出处",note.refs)
	if lab.demo_annual and item.note:
		lab.label(official,"选中事件的旁注　"+item.note,17,lab.TEAL,true)


func set_mode(index):
	mode = index
	show_tab(2)


func _trial(item):
	var bar = lab.row(content)
	if not observing: lab.pick(bar,Study.Trials.MODES,mode,set_mode)
	lab.label(bar,"封存实录" if mode==2 else "实验稿　·　未接入游戏",16,lab.TEAL)
	var result = study.experiment(mode,item.id)
	var box = lab.scroll(content)
	var hint = ["按选中事件的地点串联篇内行动。","比较范围内的建国与年末人口，相邻年份才标注净变化。","逐年查阅本国活动与受影响地点。"][mode]
	lab.label(box,hint+"左侧筛选只用于定位事件。",16,lab.MUTED,true)
	lab.label(box,result.text,19,lab.INK,true)
	_links(box,"观测依据" if observing else "实验出处",result.refs)


func _links(box,title,refs):
	if not refs: return
	lab.label(box,"%s　·　%d 条"%[title,refs.size()],17,lab.MUTED)
	var links = HFlowContainer.new()
	box.add_child(links)
	for ref in refs:
		if study.rows.has(ref):
			lab.btn(links,study.rows[ref].no,_locate.bind(ref),ref==selected)
		else:
			lab.label(links,ref+"（范围外）",15,lab.MUTED)


func _locate(id):
	active = 0
	reset(id)


func export_data():
	if active==6: return compilation.export_data(self)
	var data = study.export_case(mode if active==2 else -1,selected)
	if active==5:
		data.experiment = "四组对照"
		data.trial = comparison.duplicate(true)
		if lab.group_view==2 and ledger:
			data.experiment = "单笔史料"
			data.materials = ledger.duplicate(true)
			data.trial.detail = detail_picks.duplicate(true)
			data.trial.selected_material = material_id
		for ref in comparison.refs:
			if study.original.has(ref): data.evidence[ref] = study.original[ref].duplicate(true)
	if active==4:
		data.experiment = "分层试写"
		data.trial = sample.duplicate(true)
		data.trial.population = layers.population.duplicate()
		data.trial.names = layers.names.duplicate()
		data.trial.census = layers.census.duplicate()
		data.trial.candidates = layers.candidates.duplicate(true)
		for ref in Layers.Manuscript.references(sample.packet):
			if study.original.has(ref): data.evidence[ref] = study.original[ref].duplicate(true)
	return data


func _save():
	var data = export_data()
	var filename = "记录研究-%s-%s.json"%[study.context.name,study.rows[selected].no]
	lab.file_picker(true,func(path): lab.store_file(path,JSON.stringify(data,"  ",false)),filename)
