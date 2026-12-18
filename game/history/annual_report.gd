extends RefCounted
## 战报只从指定年份及更早的封页取材。正文、史评、原始编号彼此独立。
const Links = preload("res://game/history/history_links.gd")
const Materials = preload("res://game/narrative/narrative_material.gd")
const Views = preload("res://game/narrative/narrative_perspective.gd")
const Memory = preload("res://game/narrative/narrative_memory.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
const Library = preload("res://game/narrative/narrative_pack.gd")
var prose
var memory_data
var custom = {}
static var PATH = preload("res://game/game_files.gd").path("data/history/annual.json")
var views = Views.new()
var templates = {}
var _book
var _pages = []
var _memory
var _editions = {}


func _init(overrides={}):
	var error = views.load_defaults()
	if error:
		push_error(error)
		views = null
	else:
		_memory = Memory.new(views)
	templates = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	prose = Library.prose.duplicate(true)
	memory_data = Library.memories.duplicate(true)
	for id in overrides:
		var p = overrides[id].duplicate(true)
		if Library.validate(p) or views.install(id,p.view): continue
		templates.profiles[id] = p.annual
		memory_data.profiles[id] = p.memory
		prose.profiles[id] = p.prose
		prose.profiles[id].merge(p.prose.get("links",{}))
		custom[id] = p.prose.form
	if custom: _memory.configure(memory_data)


# 索引只服务最近一卷。比较封页对象，不以种子、世界编号或分支名猜测是否同卷。
# 倒读只查询已确认的当年及更早素材。没有任何未来排序或后见标记参与选材。
func _index(pages,n):
	var same = _book != null
	for i in range(mini(n+1,_pages.size())):
		if not is_same(pages[i],_pages[i]):
			same = false
			break
	if not same:
		_editions.clear()
		_book = Materials.new().build(Links.new().build(pages,n))
		_memory.build(_book)
		_pages = pages.slice(0,n+1)
	elif n >= _pages.size():
		_book.graph.append_sealed(pages,n)
		_book.append_sealed()
		_memory.append_sealed()
		_pages.append_array(pages.slice(_pages.size(),n+1))
	return _book


func edition_cache(pages,cid,n,dates={}):
	# 页对象或叙事包发生变化时，索引与译文一起失效。逆序阅读只取已写好的对应年。
	_index(pages,n)
	if not _editions.has(cid) or _editions[cid].dates!=dates:
		_editions[cid] = {"dates":dates,"leads":[],"recent":[]}
	return _editions[cid]


func recall(pages,cid,n,reader):
	_index(pages,n)
	return _memory.recall(cid,n,reader)


func configure_memories(data):
	_editions.clear()
	if not _memory: return "缺少可用视角"
	return _memory.configure(data)


func chapter(pages,cid,first,last,voice,reader=""):
	if not views: return {}
	var material = _index(pages,last)
	return preload("res://game/history/history_prose.gd").new().compose(material,_memory,views,cid,first,last,voice,prose,reader)


func memories(pages,cid,first,last,reader,expand=false):
	if not views or first > last or last < 0 or pages.is_empty(): return []
	var stop = mini(last,pages.size()-1)
	_index(pages,stop)
	return _memory.select(cid,first,stop,reader,expand)


static func _by_topic(rows,key):
	for row in rows:
		if row.material.topic == key: return row.material
	return {}


# 不让重复库存占据有行动、有新生或有转折的一年。旧疆对外国的修正另归国史，
# 它的锚点不属于本国战报，不能冒用本国的查证链接。
static func _primary(rows):
	for row in rows:
		if row.material.topic in ["last_ration","famine","discovery","first_use","retreat"]:
			return row
	for row in rows:
		if row.material.topic not in ["stores","allocation","research_run","land_run","empty_stores"]:
			return row
	return rows.front()


func _context(book,rows,main):
	var x = main.material
	var f = x.facts
	var n = x.year
	var key = x.topic
	var related = []
	var fields = {"region":f.get("region",""),"term":main.lens.term,"years":str(f.get("years",0))}
	var claim = _by_topic(rows,"claim")
	var balance = _by_topic(rows,"unchanged_population")
	var loss = _by_topic(rows,"scout_loss")
	var run = _by_topic(rows,"research_run")
	var fallow = _by_topic(rows,"fallow")
	var stores = _by_topic(rows,"stores")
	var paired = balance and claim and claim.facts.sent == 1 and balance.facts.sent == 1 and balance.facts.born == 1
	if paired and key in ["claim","choice_claim","unchanged_population","growth"]:
		key = "one_each"
		fields.region = claim.facts.region
		related = [balance,claim]
	elif key == "growth" and loss:
		key = "growth_loss"
		fields.region = loss.facts.region
		related = [loss]
		var taken = _by_topic(rows,"costly_claim")
		if taken and loss.anchor in taken.sources:
			key = "growth_after_claim"
			related.append(taken)
	elif key == "growth" and stores and not balance and stores.facts.paid > 0:
		key = "growth_even"
		if stores.facts.change < 0: key = "growth_draw"
		elif stores.facts.change > 0: key = "growth_save"
		related = [stores]
	elif key == "scout" and claim and claim.facts.region == f.region:
		key = "scout_gain"
		related = [claim]
	elif key == "research_run" and f.years % 5 == 0:
		key = "research_count"
	elif key == "unchanged_population" and f.lost:
		key = "balance_both" if f.sent else "balance_loss"
	elif key == "discovery" and run:
		key = "research_result"
		fields.years = str(run.facts.years)
		related = [run]
	elif key == "last_ration" and fallow and fallow.facts.years > 1:
		key = "final_fallow"
		fields.years = str(fallow.facts.years)
		related = [fallow]
	elif key == "fallow" and f.active == 0:
		key = "full_effort"
	elif key == "scout_loss" and f.fraction == 0.5:
		key = "half"
	elif key == "choice_claim":
		fields.preference = Packs.PREFERENCES.get(f.preference,f.preference)
		fields.alternative = f.alternative
	elif key == "custom":
		fields.summary = f.summary
	elif key == "retreat":
		fields.reason = f.reason
	elif key in ["empty_stores","stores","allocation"]:
		var empty = _by_topic(rows,"empty_stores")
		if empty:
			related = [empty]
			key = "empty_stores"
			var prior = book.select(x.country,n-1,n-1,"famine")
			var receipt = book.graph.entries[empty.anchor]
			if receipt.data.short == 0 and prior:
				key = "empty_break"
				related.append(prior.front())
			elif empty.facts.years % 10 == 0:
				key = "empty_count"
				fields.years = str(empty.facts.years)
			elif receipt.data.short == 0 and receipt.data.eat > 0:
				key = "empty_fed"
		elif key == "stores":
			if f.after == 0: key = "empty"
			elif f.change > 0: key = "rising"
			elif f.change < 0: key = "falling"
		elif key == "allocation" and stores and stores.facts.after == 0:
			key = "empty"
			related = [stores]
	return {"key":key,"fields":fields,"related":related}


func compose(pages,cid,n,reader):
	if not views or not templates: return {}
	var book = _index(pages,n)
	var rows = views.rank(book,reader,cid,n,n).filter(func(row): return row.material.actor == cid)
	if rows.is_empty():
		for e in pages[n][cid]:
			if e.kind == "settlement" and e.data.before.pop == 0 and e.data.after.pop == 0:
				return {"key":"silent","label":"仍无在册人口","text":templates.common.silent[0],
					"note":"","sources":[e.id],"anchor":e.id,"reader":"neutral","memory":{}}
		return {}
	var main = _primary(rows)
	var x = main.material
	var context = _context(book,rows,main)
	if main.reader in custom:
		var view = views.profile(main.reader)
		context.fields.merge(view.concepts)
		context.fields.worldview = view.worldview
		context.fields.image = main.lens.image
		context.fields.question = main.lens.question
	var key = context.key
	var style = templates.profiles.get(main.reader,{})
	var choices = style.get("lines",{}).get(key,templates.common.get(key,[]))
	if not choices: return {}
	var sources = []
	for item in [x]+context.related:
		for id in item.sources:
			if id not in sources: sources.append(id)
	var note = style.get("notes",{}).get(key,"")
	var earlier = []
	if n > 0 and (note or choices.size() > 1): earlier = book.select(cid,0,n-1,x.topic)
	var line = choices[earlier.size() % choices.size()].format(context.fields)
	# 同主题的题记只在首次出现时使用，不给每年结算都加一句感想。
	if earlier: note = ""
	var label = main.label
	var place = context.fields.region
	match key:
		"one_each": label = place+" · 外派与新生"
		"scout_gain": label = "探明并取得"+place
		"choice_claim": label = "择地 · "+place
		"return_claim": label = "再取"+place
		"claim": label = "取得"+place
		"retreat": label = "撤出"+place
		"growth_draw": label = "添丁动用积粮"
		"growth_even": label = "新生与收支持平"
		"growth_save": label = "添丁又添粮"
		"growth_after_claim": label = place+" · 折损与新生"
		"empty_count": label = "连年空仓"
		"empty_stores": label = "年末空仓"
	# 中性底稿保留当年的事，不用典故替换导语。
	var memory = {} if reader == "neutral" else _memory.recall(cid,n,main.reader)
	if memory and (memory.key in ["surpass","apply","recover","remember"] or (memory.key == "return" and key == "return_claim")):
		line = "典故　「"+memory.name+"」"+memory.text
		memory.in_lead = true
	return {"key":key,"label":label,"text":line,"note":note,"sources":sources,"memory":memory,
		"anchor":x.anchor,"reader":main.reader,"duration":int(context.fields.years)}
