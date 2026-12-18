extends SceneTree
const Source = preload("res://labs/translator/records/benchmark/source.gd")
const Book = preload("res://game/history/compilation/compilation.gd")
const Charter = Book.Charter
const M = Book.Materials
const Records = preload("res://game/history/records.gd")
const CID = "leviathan"
const Synopsis = preload("res://game/history/compilation/synopsis.gd")
var errors = 0
var checks = 0


func check(ok,title):
	checks += 1
	if not ok:
		errors += 1
		push_error(title)


func read(w,cid,rules,first,last,reverse=false):
	var book = Book.new()
	check(book.configure(rules),"可加载制度")
	var pages = []
	for n in range(first,last+1):
		var source = M.collect(w,cid,n)
		if reverse:
			var ids = source.entries.keys()
			ids.reverse()
			var entries = {}
			for id in ids: entries[id] = source.entries[id]
			source.entries = entries
		var page = book.append_year(M.project(source),w.journal.branches)
		pages.append(page)
		if page.stopped: break
	return pages


func _cloud(w):
	var rules = Charter.defaults(CID)
	var stamp = [Records.fingerprint(w),hash(w.journal.pages),hash(w.history)]
	var pages = read(w,CID,rules,0,4)
	var first = pages[2].books.editions.front()
	var note = pages[3].books.editions.front()
	var second = pages[4].books.editions.back()
	check(pages[0].books.editions.is_empty() and pages[1].books.editions.is_empty(),"未到期不成卷")
	check(first.first==0 and first.last==2 and first.year==2 and first.version==1 and first.parent=="","初版与范围")
	check(first.lines.size()==4 and first.lines[1].sources.size()==2,"同事多本只算一件")
	check(first.lines[1].sources.any(func(r):return r.written==2 and r.year==1 and r.sid=="merfolk"),"先有族录才可采用")
	check(first.voice.census.size()==2 and first.voice.population.values().reduce(func(a,b):return a+b,0)==402,"年末人口合计")
	check(first.lines.filter(func(l):return l.voice.species=="merfolk").size()==3 and first.lines.back().voice.species=="human","人口份额与题材")
	check(first.lines.all(func(line):return "取得落津" not in line.text) and first.lines.back().sources.front().sid=="human","旧卷保留独有的族录，不提前写结局")
	check(note.parent==first.id and note.version==2 and note.volume==1 and note.year==3,"第三年追记承接初本")
	check(note.lines.front().refs==[w.journal.world+"/1/6",w.journal.world+"/2/5",w.journal.world+"/3/6"],"追记三笔拓地")
	check(second.volume==2 and second.first==3 and second.last==4 and second.parent=="","续开第二卷")
	check(first.is_read_only() and first.lines.is_read_only() and first.lines.front().sources.front().is_read_only(),"旧卷深层只读")
	check(read(w,CID,rules,0,2)==pages.slice(0,3),"截断未来不改变旧稿")
	check(read(w,CID,rules,0,4,true)==pages,"换序独立")
	check(read(Records.restore(Records.store(w)),CID,rules,0,4)==pages,"回放重建一致")
	var branch = Records.branch(w,2)
	branch.step()
	var cross = read(branch,CID,rules,0,3)
	var other = cross[3].books.editions.front()
	check(cross[2]==pages[2] and other.parent==first.id and other.id!=note.id and other.context.branch==branch.journal.line,"分叉继承原卷，各自追记")
	var mid = read(w,CID,rules,3,4)
	check(mid[0].books.editions.is_empty() and mid[1].books.editions.front().first==3,"截取中段不引用早年")
	var altered = rules.duplicate(true)
	altered.nation.revise = false
	var plain = read(w,CID,altered,0,4)
	check(plain[3].books.editions.is_empty() and plain[4].books.editions.front().lines.any(func(l):return l.refs.size()==3),"关闭追补仍可续卷")
	altered.nation.limit = 1
	var short_book = read(w,CID,altered,0,2)[2].books.editions[0]
	check(short_book.lines.size()==2 and short_book.lines.front().basis=="必记","卷选名额不挤掉建国")
	check(short_book.omitted.size()==2 and short_book.omitted.all(func(item):return pages[2].decisions.has(item.id)),"未入卷可回查")
	altered = rules.duplicate(true)
	altered.species.human.interval = 3
	var late = read(w,CID,altered,0,3)
	check(not late[2].books.editions[0].lines.any(func(line):return line.kind=="birth"),"草稿不能提前入卷")
	check(late[3].books.editions[0].lines.any(func(line):return line.year==2 and line.kind=="birth" and line.sources.front().written==3),"族录补入旧卷")
	altered.nation.revise = false
	var carry = read(w,CID,altered,0,4)
	check(carry[4].books.editions[0].lines.any(func(line):return line.year==2 and line.kind=="birth"),"关闭追补，晚稿入下一卷")
	var legacy = rules.duplicate(true)
	legacy.schema = "charter-1"
	for key in ["span","limit","revise"]: legacy.nation.erase(key)
	check(Charter.validate(legacy).nation.span==4 and not legacy.nation.has("span"),"兼容旧制度且不改原件")
	for key in ["span","limit","revise"]:
		var bad = rules.duplicate(true)
		bad.nation[key] = 0
		check(not Charter.validate(bad),"拒绝错误字段 "+key)
	check(stamp==[Records.fingerprint(w),hash(w.journal.pages),hash(w.history)],"世界与历史未变")


func _synopsis(w):
	var a = read(w,CID,Charter.defaults(CID),0,3)
	var names = M.collect(w,CID,3).names
	var first = a[2].books.editions.front()
	var revised = a[3].books.editions.front()
	check(first.synopsis.title==names.get("雨溪","雨溪")+"定都，"+names.get("青陵海","青陵海")+"入图" and "第三年" not in first.synopsis.text,"旧提要不知未来")
	check(revised.synopsis.title==names.get("落津","落津")+"探路与拓地" and "两次未果" in revised.synopsis.text,"不把探路算入拓地")
	check(revised.synopsis.segments.back().refs.size()==5 and first.synopsis.segments.back().refs.size()==2,"追补重新串联，初本独立")
	var facts = Synopsis.merge({},first.lines)
	var civil = Charter.preset("tuomatou")
	var local = Synopsis.compose(facts,civil)
	check("新生" in local.title and names.get("落津","落津") not in local.text,"同一卷只换国家关注题材")
	var renamed = Book.new()
	renamed.configure(Charter.defaults(CID))
	var latest
	for n in 4:
		var src = M.collect(w,CID,n)
		src.names["落津"] = "东渡"
		src.names["青陵海"] = "东渡"
		latest = renamed.append_year(M.project(src))
		if n==2: check(latest.books.editions[0].synopsis.segments.back().relation=="异地纪年","重名不串地")
	check(latest.books.editions.front().synopsis.title=="东渡探路与拓地","按稳定地号串联，按显示名拟题")
	var pop = read(w,"tuomatou",Charter.defaults("tuomatou"),0,3).back().books.editions.front()
	var people = Synopsis.merge({},pop.lines)
	# 地图版本会改变出生数。按入卷编号回查封存分笔，独立核对总数与分地数。
	var born = 0
	var local_born = 0
	for n in range(pop.first,pop.last+1):
		var packet = M.project(M.collect(w,"tuomatou",n))
		for row in packet.rows.values():
			if row.kind!="birth" or row.values.species!="human" or not people.has(row.id): continue
			born += row.values.count
			if row.place=="月渡": local_born += row.values.count
	check(born>local_born and local_born>1 and "%d名人类新生儿"%born in pop.synopsis.text and names.get("月渡","月渡")+"%d人"%local_born in pop.synopsis.text,"仅统计入卷人次")
	check(Synopsis.compose(Synopsis.merge(people,pop.lines),civil)==pop.synopsis,"同一原件重复到达只计一次")
	var science = read(w,"mingmingming",Charter.defaults("mingmingming"),0,4).back().books.editions.front()
	var pair = Synopsis.merge({},science.lines)
	check(science.synopsis.segments.back().relation=="研究与施行的直接出处","凭来源确认研究下文")
	for f in pair.values():
		if f.kind=="effective": f.refs = [f.id]
	var broken = Synopsis.compose(pair,Charter.preset("mingmingming"))
	check(broken.segments.all(func(s):return s.relation!="研究与施行的直接出处"),"同级相邻也不能冒认来源")
	var state = read(w,"niciyuan",Charter.defaults("niciyuan"),0,3).back().books.editions.front()
	check("由5级升至8级" in state.synopsis.text,"连续投入合并前后值")
	var investment = Synopsis.merge({},state.lines)
	investment[state.lines.back().id].before = 4
	var gap = Synopsis.compose(investment,Charter.preset("niciyuan"))
	check("由5级升至8级" not in gap.text,"投入不相接不推断")


func _fall():
	var rules = Charter.defaults("tuomatou")
	rules.nation.span = 10
	rules.nation.interval = 10
	rules.nation.limit = 1
	for enabled in [true,false]:
		var pages = read(Source.faith(enabled),"tuomatou",rules,0,3)
		var editions = pages.back().books.editions
		check(editions.size()==int(enabled),"只有实际解体才提前成卷")
		if enabled:
			var b = editions.front()
			check(b.cause=="解体封卷" and b.lines.any(func(l):return l.kind=="fall" and "信仰耗尽" in l.base),"解体原因")
			check(b.lines.any(func(l):return l.kind=="released" and "302人" in l.base),"居民转归必录")
			check("信仰耗尽" in b.synopsis.text and "302人转为无主地居民" in b.synopsis.text,"解体与居民转归同一结算")


func _long(w):
	for i in 56: w.step()
	var stats = {"volumes":0,"revisions":0,"selected":0,"candidates":0,"species_only":0,"linked":0,"retitled":0}
	for cid in w.order:
		var pages = read(w,cid,Charter.defaults(cid),0,60)
		var parents = {}
		var collected = {}
		var titles = {}
		var written = {}
		var seen = {}
		for p in pages:
			seen.merge(p.decisions)
			for item in p.written: written[[item.id,item.sid]] = p.context.year
			for b in p.books.editions:
				check(b.year==p.context.year and parents.get(b.volume,"")==b.parent,"版本链")
				parents[b.volume] = b.id
				var summary = b.synopsis
				if b.parent and titles[b.volume]!=summary.title: stats.retitled += 1
				titles[b.volume] = summary.title
				var included = collected.get_or_add(b.volume,{})
				for line in b.lines:
					for id in line.refs: included[id] = true
				check(not summary.title.is_empty() and not summary.text.is_empty() and summary.segments.is_read_only(),"篇名、提要已封存")
				check(summary.title_refs and summary.title_refs.all(func(id):return included.has(id)),"篇名只用本卷出处")
				check(summary.segments.all(func(s):return s.refs and s.refs.all(func(id):return included.has(id))),"逐段有据")
				if not b.parent and summary.segments.any(func(s):return s.ids.size()>1): stats.linked += 1
				if b.parent: stats.revisions += 1
				else:
					stats.volumes += 1
					stats.candidates += b.available
					stats.selected += b.lines.size()
				check(b.omitted.size()+b.lines.size()==b.available,"候选去向可核对")
				var unique = {}
				for line in b.lines:
					if not b.parent and line.sources.all(func(r):return r.sid!=""): stats.species_only += 1
					check(not unique.has(line.id) and line.refs.all(func(id):return seen.has(id)),"卷内唯一且出处不晚于成书年")
					unique[line.id] = true
					for src in line.sources:
						check(written.get([src.id,src.sid])==src.written and src.year<=src.written and src.written<=b.year,"只用已落笔的年鉴与族录")
	print("VOLUMES LONG ",stats)


func _initialize():
	var w = Source.cloud()
	for i in 4: w.step()
	_cloud(w)
	_synopsis(w)
	_fall()
	if "--long" in OS.get_cmdline_user_args(): _long(w)
	print("VOLUMES checks ",checks," errors ",errors)
	quit(errors)
