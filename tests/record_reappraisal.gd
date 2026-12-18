extends SceneTree
const Source = preload("res://labs/translator/records/benchmark/source.gd")
const Reviews = preload("res://game/history/compilation/reviews.gd")
const Again = preload("res://game/history/compilation/reappraisal.gd")
const Book = Again.Aftermath.Book
const Records = preload("res://game/history/records.gd")
const CID = "leviathan"
var critic = Reviews.new()
var checks = 0
var errors = 0


func check(ok,title):
	checks += 1
	if not ok:
		errors += 1
		push_error(title)


func read(w,cid,last):
	var book = Book.new()
	check(book.configure(Book.Charter.defaults(cid)),"制度")
	var data = {"pages":[],"entries":{},"cases":[]}
	var history = {}
	for n in range(last+1):
		var m = Book.Materials.project(Book.Materials.collect(w,cid,n))
		var p = book.append_year(m,w.journal.branches)
		data.pages.append(p)
		for e in w.journal.pages[n][cid]: data.entries[e.id] = e
		for b in p.books.editions:
			var chain = history.get_or_add(b.volume,[])
			chain.append(b)
			data.cases.append(Reviews.Topics.build(chain,data.entries))
		if p.stopped: break
	return data


func cloud(w):
	var before = [Records.fingerprint(w),hash(w.journal.pages),hash(w.history)]
	var data = read(w,CID,13)
	var entries = data.entries
	var pages = data.pages
	var old = critic.compare(data.cases[1],0)
	var stamp = [hash(old),hash(pages),hash(entries)]
	var just = Again.read_again(old,pages.slice(0,4),entries)
	var seven = Again.read_again(old,pages.slice(0,8),entries)
	var eight = Again.read_again(old,pages.slice(0,9),entries)
	var twelve = Again.read_again(old,pages.slice(0,13),entries)
	check(just.evidence.events.is_empty() and just.voices.all(func(v):return v.status=="存疑"),"无后证不改判")
	var a = seven.evidence
	check(a.samples==4 and a.harvest==229 and a.consumed==204 and a.delivered==0,"只用印本以后四年账")
	check("多25" in seven.voices[1].text and seven.voices[1].status=="补评","当地有余不等于回本")
	check(a.left==0 and a.returned==0 and "撤出" not in str(seven),"全量原件不能带入未来")
	check(eight.evidence.left==8 and not eight.evidence.returned and eight.voices[2].status=="改判","撤出使延续之说改判")
	check(twelve.voices[2].verdict=="断而复续" and twelve.evidence.returned==12,"另起一次取得")
	check(twelve.voices[0].status=="维持" and twelve.voices[3].status=="补评","同事各有判断")
	check(Again.read_again(old,pages,entries).evidence.events==twelve.evidence.events,"再得以后另立新账")
	check(twelve.is_read_only() and twelve.evidence.events.front().is_read_only() and twelve.voices.front().is_read_only(),"旧稿与重评分开封定")
	var initial = critic.compare(data.cases.front(),0)
	check(initial.topic.kind=="lost" and Again.read_again(initial,pages.slice(0,4),entries).evidence.gained==3,"初本探路有了后续")
	var miss = entries.duplicate()
	var ref = a.events.front().id
	miss.erase(ref)
	check(not Again.read_again(old,pages,miss),"缺原件不做整段判断")
	for key in ["branch","world","country"]:
		var other = entries.duplicate()
		other[ref] = entries[ref].duplicate(true)
		other[ref][key] = "foreign"
		check(not Again.read_again(old,pages,other),"不串原件 "+key)
	var gap = pages.duplicate()
	gap.remove_at(5)
	check(not Again.read_again(old,gap,entries),"不跨缺年")
	# 仅改变封页副本的一条调粮明细，核对方向、实到量与改判阈值。
	var trial = entries.duplicate()
	trial[ref] = entries[ref].duplicate(true)
	var routes = trial[ref].evidence.inputs.local.routes
	routes.append({"kind":"food_transfer","from":"雨溪","to":a.place,"count":9,"loss":1})
	routes.append({"kind":"food_transfer","from":a.place,"to":"雨溪","count":5,"loss":1})
	var low = Again.read_again(old,pages.slice(0,8),trial)
	check(low.evidence.delivered==5 and low.voices[1].status=="补评","不把调入或损耗当送达")
	routes.back().count = 6
	var high = Again.read_again(old,pages.slice(0,8),trial)
	check(high.voices[1].status=="改判" and high.voices[2]==low.voices[2],"实到覆盖粮耗，只改相关判断")
	var ids = Reviews.READERS.duplicate()
	ids.reverse()
	var reverse = Again.read_again(critic.compare(data.cases[1],0,ids),pages.slice(0,8),entries).voices.duplicate()
	reverse.reverse()
	check(seven.voices==reverse,"换序独立")
	var restored = read(Records.restore(Records.store(w)),CID,12)
	check(Again.read_again(old,restored.pages,restored.entries)==twelve,"读档重建一致")
	var fork = Records.branch(w,7)
	fork.step()
	var next = read(fork,CID,8)
	check(not Again.read_again(old,next.pages,next.entries),"无分支关联不拼接")
	var branched = Again.read_again(old,next.pages,next.entries,fork.journal.branches)
	check(branched.evidence.events.back().id!=eight.evidence.events.back().id and branched.evidence.events.slice(0,4)==a.events,"旧页共享，续事独立")
	check(stamp==[hash(old),hash(pages),hash(entries)] and before==[Records.fingerprint(w),hash(w.journal.pages),hash(w.history)],"观察、分支和重评不写回")


func long_run(w):
	for i in 47: w.step()
	var stamp = Records.fingerprint(w)
	var totals = {}
	var seen = 0
	var linked = 0
	var closed = 0
	for cid in w.order:
		var data = read(w,cid,60)
		for cases in data.cases:
			for i in cases.topics.size():
				var old = critic.compare(cases,i)
				if old.topic.kind not in Again.Aftermath.KINDS: continue
				var r = Again.read_again(old,data.pages,data.entries)
				if not r:
					closed += 1
					continue
				seen += 1
				if r.evidence.events: linked += 1
				check(r.voices.size()==old.voices.size() and r.as_of==data.pages.back().context.year,"共用截止页")
				for e in r.evidence.events:
					var d = data.entries[e.id]
					check(old.year<e.year and e.year<=r.as_of and d.country==cid and d.round==e.year,"后证同国有据")
					if e.kind=="site": check(d.evidence.inputs.local.sites.has(r.evidence.place) and (not r.evidence.left or e.year<=r.evidence.left),"同地且未撤出")
				for v in r.voices:
					totals[v.status] = totals.get(v.status,0)+1
					check(v.text and v.verdict and "{" not in v.text,"评语完整")
	check(stamp==Records.fingerprint(w),"长局只读")
	print("REAPPRAISAL LONG ",seen," with evidence ",linked," skipped ",closed," ",totals)


func _initialize():
	var w = Source.cloud()
	for i in 13: w.step()
	cloud(w)
	if "--long" in OS.get_cmdline_user_args(): long_run(w)
	print("REAPPRAISAL checks ",checks," errors ",errors)
	quit(errors)
