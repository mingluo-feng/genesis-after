extends SceneTree
const Source = preload("res://labs/translator/records/benchmark/source.gd")
const Reviews = preload("res://game/history/compilation/reviews.gd")
const Era = preload("res://game/history/compilation/era_reviews.gd")
const Outlook = Era.Outlook
const Book = Outlook.Source.Book
const Records = preload("res://game/history/records.gd")
const CID = "leviathan"
var critic = Reviews.new()
var errors = 0
var checks = 0


func check(ok,title):
	checks += 1
	if not ok:
		errors += 1
		push_error(title)


func read(w,cid,last):
	var book = Book.new()
	check(book.configure(Book.Charter.defaults(cid)),"本国制度")
	var data = {"pages":[],"entries":{},"cases":[]}
	var history = {}
	for n in range(last+1):
		var page = book.append_year(Book.Materials.project(Book.Materials.collect(w,cid,n)),w.journal.branches)
		data.pages.append(page)
		for e in w.journal.pages[n][cid]: data.entries[e.id] = e
		for b in page.books.editions:
			var chain = history.get_or_add(b.volume,[])
			chain.append(b)
			data.cases.append(Reviews.Topics.build(chain,data.entries))
		if page.stopped: break
	return data


func cloud(w):
	var data = read(w,CID,14)
	var old = critic.compare(data.cases[1],0)
	var profile = critic.views.profile(CID)
	var pages = data.pages
	var entries = data.entries
	var stamp = [Records.fingerprint(w),hash(w.history),hash(w.journal.pages),hash(old),hash(pages)]
	var track = Outlook.build(profile,pages,entries)
	var reading = Era.compare(old,track,critic)
	check(reading.is_read_only() and reading.eras.front().refs.is_read_only() and track.years.front().scores.is_read_only(),"封存立场与旧题")
	check(reading.eras.map(func(e):return e.axis)==["burden","bond","yield"],"共担、延续、生计")
	check(reading.eras.map(func(e):return e.year)==[3,10,14],"转折不提前")
	check(reading.eras.front().text==old.voices.front().text and reading.eras.all(func(e):return e.refs==old.topic.refs),"同卷同题原证不变")
	check(track.years[9].pending=="bond" and track.years[9].axis=="burden","一年领先不变")
	check(track.years[10].counts.settle==6 and track.years[10].scores.bond==132,"八年中六年拓地迁居")
	check(track.years[14].counts.withdraw==5 and track.years[14].scores.yield==152,"撤出与同年储粮并证")
	check(track.samples[11].events.filter(func(e):return e.kind=="settle").size()==1,"一年两次同类不重计")
	check(reading.eras.all(func(e):return "撤出" not in e.text and "再得" not in e.text),"时代经历不能写成旧卷事实")
	var fixed = Outlook.build(profile,pages,entries,{},false)
	check(fixed.samples==track.samples and Era.compare(old,fixed,critic).eras.size()==1,"关闭经历计分，同一国同卷只一评")
	var short_track = Outlook.build(profile,pages.slice(0,11),entries)
	check(short_track.years==track.years.slice(0,11) and Era.compare(old,short_track,critic).eras==reading.eras.slice(0,2),"截断未来")
	check(not Era.compare(old,Outlook.build(profile,pages.slice(0,3),entries),critic),"未成书不评")
	var altered = entries.duplicate()
	# 保留撤出，单改后来年末的储粮记录。印本和静态立场均相同。
	for n in [13,14]:
		var id = track.samples[n].events.filter(func(e):return e.kind=="withdraw").front().refs.back()
		altered[id] = entries[id].duplicate(true)
		altered[id].data.after.food = altered[id].data.after.pop
	var other = Era.compare(old,Outlook.build(profile,pages,altered),critic)
	check(other.eras==reading.eras.slice(0,2),"同年去掉两次低储粮条件，无第三次转折")
	var id = track.samples[10].events.front().refs.front()
	for key in ["world","country","branch"]:
		var wrong = entries.duplicate()
		wrong[id] = entries[id].duplicate(true)
		wrong[id][key] = "foreign"
		check(not Outlook.build(profile,pages,wrong),"拒绝异源 "+key)
	var missing = entries.duplicate()
	missing.erase(id)
	check(not Outlook.build(profile,pages,missing),"缺原件不计分")
	var gap = pages.duplicate()
	gap.remove_at(10)
	check(not Outlook.build(profile,gap,entries),"缺年不续")
	var shuffled = pages.duplicate(true)
	for p in shuffled:
		var keys = p.decisions.keys()
		keys.reverse()
		var decisions = {}
		for key in keys: decisions[key] = p.decisions[key]
		p.decisions = decisions
	check(Outlook.build(profile,shuffled,entries)==track,"换序稳定")
	var fork = Records.branch(w,9)
	fork.step()
	var next = read(fork,CID,10)
	check(not Outlook.build(profile,next.pages,next.entries),"不同分支不能直接拼接")
	var branched = Outlook.build(profile,next.pages,next.entries,fork.journal.branches)
	check(branched.years.slice(0,10)==track.years.slice(0,10) and branched.samples[10]!=track.samples[10],"旧史观共享，后证独立")
	var restored = read(Records.restore(Records.store(w)),CID,14)
	check(Outlook.build(profile,restored.pages,restored.entries)==track,"读档重建")
	check(profile==critic.views.profile(CID) and stamp==[Records.fingerprint(w),hash(w.history),hash(w.journal.pages),hash(old),hash(pages)],"不改原国、原卷、模拟或旧评")
	for era in reading.eras: print(era.year," ",era.label," ",era.verdict," ",era.text)


func long_run(w):
	for i in 46: w.step()
	var stamp = Records.fingerprint(w)
	var totals = {"topics":0,"changed":0,"texts":0}
	for cid in w.order:
		var data = read(w,cid,60)
		var track = Outlook.build(critic.views.profile(cid),data.pages,data.entries)
		var changes = track.years.filter(func(y):return y.previous!=y.axis)
		print(cid," ",changes.map(func(y):return [y.year,y.axis]))
		for y in changes:
			for i in Outlook.YEARS:
				var scores = track.years[y.year-i].scores
				check(scores[y.axis]-scores[y.previous]>=Outlook.MARGIN,"转变须连续领先")
		for sample in track.samples:
			var seen = {}
			for e in sample.events:
				check(not seen.has(e.kind) and e.refs.all(func(id):return data.entries[id].round==sample.year and data.entries[id].country==cid),"一年一次，本国有据")
				seen[e.kind] = true
		for cases in data.cases:
			for i in cases.topics.size():
				var old = critic.compare(cases,i)
				var reading = Era.compare(old,track,critic)
				check(reading.eras.front().year==old.year and reading.eras.back().axis==track.years.back().axis,"从成书到末页")
				check(reading.eras.all(func(e):return e.refs==old.topic.refs and e.text and "{" not in e.text),"各代只评旧题")
				totals.topics += 1
				totals.texts += reading.eras.size()
				if reading.eras.size()>1: totals.changed += 1
		if cid==CID: check(track.years[38].axis=="burden" and track.years[48].axis=="yield","早年记忆淡出，晚年可以再变")
	check(stamp==Records.fingerprint(w),"六十年观察只读")
	print("ERAS LONG ",totals)


func _initialize():
	var w = Source.cloud()
	for i in 14: w.step()
	cloud(w)
	if "--long" in OS.get_cmdline_user_args(): long_run(w)
	print("ERAS checks ",checks," errors ",errors)
	quit(errors)
