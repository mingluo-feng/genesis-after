extends SceneTree
const Source = preload("res://labs/translator/records/benchmark/source.gd")
const Book = preload("res://game/history/compilation/compilation.gd")
const Reviews = preload("res://game/history/compilation/reviews.gd")
const Records = preload("res://game/history/records.gd")
const CID = "leviathan"
var critic = Reviews.new()
var errors = 0
var checks = 0
var stats = {}
var versions = 0


func check(ok,title):
	checks += 1
	if not ok:
		errors += 1
		push_error(title)


func _read(w,cid,last,rules={}):
	var book = Book.new()
	check(book.configure(rules if rules else Book.Charter.defaults(cid)),"编纂制度")
	var volumes = {}
	var entries = {}
	var results = []
	var originals = {}
	for n in range(last+1):
		for e in w.journal.pages[n].get(cid,[]): entries[e.id] = e
	for n in range(last+1):
		var packet = Book.Materials.project(Book.Materials.collect(w,cid,n))
		for row in packet.rows.values(): originals[row.id] = row.ref
		var page = book.append_year(packet,w.journal.branches)
		for b in page.books.editions:
			var history = volumes.get_or_add(b.volume,[])
			history.append(b)
			var before = hash(history)
			var cases = Reviews.Topics.build(history,entries)
			check(cases and cases.topics and cases.edition==b.id and cases.year==n,"题目属于本版")
			var refs = {}
			for v in history:
				for l in v.lines:
					for ref in l.refs: refs[ref] = true
			versions += 1
			for i in cases.topics.size():
				var r = critic.compare(cases,i)
				var t = cases.topics[i]
				stats[t.kind] = stats.get(t.kind,0)+1
				check(r.is_read_only() and r.voices.is_read_only() and r.topic==t and r.voices.size()==5,"同题封定")
				check(t.refs and t.refs.all(func(id):return refs.has(id) and originals.has(id) and entries[originals[id]].round<=n),"逐题限本卷原件")
				var seen = {}
				for v in r.voices:
					check(v.refs==t.refs and v.topic==t.id and v.text and "{" not in v.text and not seen.has(v.text),"各国独评同一题")
					seen[v.text] = true
			check(hash(history)==before,"史评不入卷")
			if last<=3: results.append({"cases":cases,"history":history.duplicate(),"entries":entries})
		if page.stopped: break
	return results


func _cloud(w):
	var stamp = [Records.fingerprint(w),hash(w.journal.pages),hash(w.history)]
	var pair = _read(w,CID,3)
	var initial = pair.front().cases
	var last = pair.back()
	var a = critic.compare(initial,0)
	var b = critic.compare(last.cases,0)
	check(a.topic.kind=="lost" and a.topic.refs.size()==1 and "得地" not in str(a) and "第三年" not in str(a),"初本未偷看结果")
	check(b.topic.kind=="claim" and b.topic.refs.size()==4 and b.topic.details=={"place":Book.Materials.collect(w,CID,3).names.get("落津","落津"),"date":"第三年","tries":3,"loss":"鲛人1人","food":"6","settlers":50},"同地四笔")
	check(b.voices.map(func(v):return v.axis)==["burden","yield","bond","credit","ranks"],"五国取本国价值权重")
	check("6粮" in b.voices[1].text and "50人" in b.voices[2].text and "前两次" in b.voices[3].text,"论据来自本题")
	var readers = Reviews.READERS.duplicate()
	readers.reverse()
	var reversed = critic.compare(last.cases,0,readers).voices.duplicate()
	reversed.reverse()
	check(reversed==b.voices,"换序不变")
	var altered = Reviews.new()
	var pack = altered.views.profile(CID)
	pack.weights = altered.views.profile("tuomatou").weights
	check(not altered.views.install(CID,pack),"独立视角")
	var swapped = altered.compare(last.cases,0)
	check(swapped.topic==b.topic and swapped.voices.front().text==b.voices[1].text and swapped.voices.slice(1)==b.voices.slice(1),"只换权重，立场随之改变")
	check(critic.compare(last.cases,0)==b,"不改原配置")
	var missing = last.entries.duplicate()
	missing.erase(b.topic.refs[1])
	var scarce = critic.compare(Reviews.Topics.build(last.history,missing),0)
	check(not scarce.topic.details.has("food") and "6粮" not in scarce.voices[1].text,"缺一笔不算粮")
	var id = b.topic.refs.front()
	var foreign = last.entries.duplicate()
	foreign[id] = last.entries[id].duplicate(true)
	foreign[id].country = "tuomatou"
	var without = critic.compare(Reviews.Topics.build(last.history,foreign),0)
	check(not without.topic.details.has("loss") and "没能回来" not in without.voices.front().text,"异国原件不补损失")
	check(not Reviews.Topics.build([last.history.back()],last.entries),"缺父本不评")
	check(_read(w,CID,2).front().cases==initial,"截断未来")
	check(critic.compare(_read(Records.restore(Records.store(w)),CID,3).back().cases,0)==b,"存读后重建")
	var branch = Records.branch(w,2)
	branch.step()
	var next = _read(branch,CID,3)
	check(next.front().cases==initial and next.back().cases.topics.front().refs.back()!=b.topic.refs.back(),"分支共享旧本，独立续写")
	check(stamp==[Records.fingerprint(w),hash(w.journal.pages),hash(w.history)],"观察与回放只读")
	print(b.topic.text)
	for v in b.voices: print(v.name,"　",v.verdict,"　",v.text)


func _initialize():
	var w = Source.cloud()
	for i in 3: w.step()
	_cloud(w)
	var rules = Book.Charter.defaults("tuomatou")
	rules.nation.span = 10
	rules.nation.interval = 10
	rules.nation.limit = 1
	var fall = critic.compare(_read(Source.faith(true),"tuomatou",3,rules).back().cases,0)
	check(fall.topic.kind=="fall" and fall.topic.details.count==302 and "死亡" not in str(fall),"解体与转归不当作死亡")
	if "--long" in OS.get_cmdline_user_args():
		for i in 57: w.step()
		stats.clear()
		versions = 0
		var stamp = Records.fingerprint(w)
		for cid in w.order: _read(w,cid,60)
		check(stamp==Records.fingerprint(w),"长局只读")
		print("REVIEWS LONG ",versions," ",stats)
	print("REVIEWS checks ",checks," errors ",errors)
	quit(errors)
