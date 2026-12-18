extends RefCounted
## 规则只存在研究台会话内。以世界、国家标识保存独立副本，换读本或分支时从头重建。
const Charter = preload("res://game/history/compilation/charter.gd")
const TOPICS = {"提名":"依封存提名与资源缺口","疆域":"探索、拓地、撤出","民生":"新生、迁居、调粮、资源",
	"学术":"研究进度、达标、施行","政务":"分工、投入、余粮","辖地":"地块、资源、拓地、撤出",
	"生死":"新生、死亡、转化","新生":"本族新生","探路":"探路折损、资源","减员":"死亡、转化、探路折损",
	"迁居":"参与拓地安家","资源":"资源申请记录"}
var owner = ""
var key
var initial
var rules
var message = ""


func setup(view):
	var c = view.study.context
	key = JSON.stringify([c.world,c.country])
	initial = Charter.defaults(c.reader)
	rules = view.lab.charters.get(key,initial)


func apply(raw,view):
	var result = Charter.validate(raw)
	if not result:
		view.lab.status.text = "制度无效，原稿已保留。请核对版本、题材、记忆年限、落笔间隔和名额。"
		return false
	rules = result
	view.lab.charters[key] = rules
	message = "已按新制度从篇首重编，旧封页保持原样。"
	view.compilation._change(2,"priority",view)
	return true


func _borrow(i,view):
	var next = rules.duplicate(true)
	next.nation = initial.nation if i==0 else Charter.preset(Charter.NATIONS.keys()[i-1])
	apply(next,view)


func picker(bar,view):
	var list = ["本国原制"]
	for item in Charter.NATIONS.values(): list.append("改用"+item[0])
	list.append("现行 · "+rules.nation.name)
	view.lab.pick(bar,list,list.size()-1,func(i):
		if i<list.size()-1: _borrow(i,view))


func _change(i,field,options,view):
	var next = rules.duplicate(true)
	var item = next.nation if not owner else next.species.get_or_add(owner,next.species.default.duplicate())
	item[field] = options[i]
	apply(next,view)


func _select(parent,view,field,rule,options,titles):
	view.lab.pick(parent,titles,options.find(rule[field]),_change.bind(field,options,view))


func _load(path,view):
	var json = JSON.new()
	var file = FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>262144 or json.parse(file.get_as_text())!=OK:
		view.lab.status.text = "无法读取制度文件，原稿已保留。"
		return
	apply(json.data,view)


func _save(view):
	view.lab.export_file(JSON.stringify(rules,"  ",false),"编纂制度-"+view.study.context.name+".json")


func _switch(i,ids,view):
	owner = ids[i]
	message = ""
	view.show_tab(6)


func _summary(page,history):
	var lines = []
	for item in page.written:
		if item.sid: continue
		var first = history.front().context.year
		var d = history[item.year-first].decisions[item.id]
		lines.append(d.text if item.year==page.context.year else "补记第%d年「%s」"%[item.year,d.text])
	return "".join(lines) if lines else "本年未落笔"


func draw(box,view):
	var lab = view.lab
	var reader = view.compilation
	var page = reader.pages[reader.index]
	var names = {"":"国家 · "+view.study.context.name}
	for i in range(reader.index+1):
		for sid in reader.pages[i].residents:
			names[sid] = "种族 · "+reader.pages[i].residents[sid]
	if not names.has(owner): owner = ""
	var rule = rules.nation if not owner else rules.species.get(owner,rules.species.default)
	var bar = lab.row(box,8)
	lab.pick(bar,names.values(),names.keys().find(owner),_switch.bind(names.keys(),view))
	lab.btn(bar,"导入",lab.file_picker.bind(false,_load.bind(view),"编纂制度.json"))
	lab.btn(bar,"导出制度",_save.bind(view))
	lab.btn(bar,"恢复全套",apply.bind(initial,view))
	var card = lab.panel(box,lab.TINT,14,12)
	lab.label(card,rule.name+"　·　"+TOPICS[rule.focus],19,lab.TEAL,true)
	var row = lab.row(card,6)
	var options = Charter.LOCAL if owner else Charter.NATIONAL
	_select(row,view,"focus",rule,options,options)
	var years = range(Charter.MAX_YEARS+1)
	_select(row,view,"memory",rule,years,years.map(func(n):return "回看 %d 年"%n if n else "只看当年"))
	var cycle = range(1,11)
	_select(row,view,"interval",rule,cycle,cycle.map(func(n):return "%d 年一记"%n if n>1 else "每年写"))
	if not owner: _select(row,view,"slots",rule,range(4),["只记必记","另选 1 笔","另选 2 笔","另选 3 笔"])
	if not owner:
		var issue = lab.row(card,6)
		var spans = range(1,21)
		var limits = range(1,13)
		_select(issue,view,"span",rule,spans,spans.map(func(n):return "%d 年一卷"%n))
		_select(issue,view,"limit",rule,limits,limits.map(func(n):return "卷选 %d 件"%n))
		_select(issue,view,"revise",rule,[true,false],["追补旧卷","只续新卷"])
	var hint = "只从本族有据可查的经历中选材，回看年限决定能否连到上一笔。" if owner else "卷选名额另计，必记不占名额。解体当年封卷。"
	lab.label(card,hint+"到期按世界纪年落笔，已选稿件保留到写入为止。",16,lab.MUTED,true)
	var original = reader.originals[reader.index]
	lab.label(box,reader._year(page.context.year)+"　·　同一批史料对照",18,lab.TEAL)
	for pair in [["本国原制",original,reader.originals],["现行制度",page,reader.pages]]:
		var p = pair[1]
		var national = p.policy.charter.nation
		var text = _summary(p,pair[2])
		if owner:
			var count = p.written.filter(func(r):return r.sid==owner).size()
			var queued = p.waiting.filter(func(r):return r.sid==owner).size()
			var local = p.policy.charter.species
			var active = local.get(owner,local.default)
			var schedule = "每年写" if active.interval==1 else "%d年一记"%active.interval
			text = "%s · %s　本年写入 %d 笔，待写 %d 笔"%[active.focus,schedule,count,queued]
		lab.label(box,"%s　%s　%s"%[pair[0],"" if owner else national.name,text],17,lab.INK,true)
	if message: lab.status.text = message
