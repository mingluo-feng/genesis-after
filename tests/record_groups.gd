extends SceneTree
const Source = preload("res://labs/translator/records/benchmark/source.gd")
const Groups = preload("res://labs/translator/records/benchmark/four_groups.gd")
const Records = preload("res://game/history/records.gd")
var errors = 0
var checked = 0


func check(ok,reason):
	checked += 1
	if not ok:
		errors += 1
		push_error(reason)


func sample(w,cid,article):
	var study = Source.Study.new().load_article(w,cid,article,w.master)
	var before = JSON.stringify([article,study.original,study.comparison]).sha256_text()
	var r = Groups.run(article,study)
	var name = cid+" "+article.kind+" "+str(article.year)
	check(r==Groups.run(article,study) and before==JSON.stringify([article,study.original,study.comparison]).sha256_text(),name+" 重读与原稿")
	check(r.texts.A==study.comparison.base and r.skill==w.journal.pages[0][cid][0].evidence.inputs.get("national_pen",""),name+" 底稿与译笔")
	check(r.refs.all(func(id):return study.original.has(id) or id in r.sources.outside),name+" 出处")
	check(r.checks.all(func(row):return row.final==1),name+" 原句保留")
	check(r.selection.years.all(func(y):return y.picks.values().all(func(id):return id in y.refs and study.original[id].round==y.year)),name+" 当年选材")
	var keys = study.original.keys()
	keys.reverse()
	var reversed = {}
	for id in keys: reversed[id] = study.original[id]
	var other = Groups.select_years(reversed)
	check(other.years.map(func(y):return y.picks)==r.selection.years.map(func(y):return y.picks),name+" 换序")
	return r


func _initialize():
	var w = Source.Sim.new()
	w.start("云海")
	for i in 3: w.step()
	var stamp = Records.fingerprint(w)
	var pages = JSON.stringify(w.journal.pages).sha256_text()
	for cid in w.order:
		var a = sample(w,cid,Source.Article.annual(w,cid,1))
		var b = sample(w,cid,Source.Article.volume(w,cid,0,3))
		check(a.same_as_official and b.same_as_official,cid+" 首年战报与三年国史分别对照")
		if cid=="niciyuan":
			check("名册" not in a.texts.A and "名册" in a.texts.B and "名册" not in a.texts.C and "名册" in a.texts.D,"种族开关")
			check("版里" not in a.texts.B and "版里" in a.texts.C and "版里" in a.texts.D,"国家开关")
			check(a.keep.size()==1 and a.keep[0].species=="newt" and a.keep[0].count==1 and a.plan.is_empty(),"战报取当事者")
		if cid=="leviathan":
			check(b.plan.size()==4 and b.plan.filter(func(s):return s.species=="merfolk").size()==3 and
				b.plan.filter(func(s):return s.species=="human").size()==1,"国史按人口分配")
			var y = b.selection.years[2]
			var prefix = w.journal.world+"/2/"
			check(y.picks=={"A":prefix+"5","B":prefix+"20","C":prefix+"6","D":prefix+"6"},"落津、雨溪与青陵海分歧")
			var short = sample(w,cid,Source.Article.volume(w,cid,2,2))
			check(short.selection.years==[y] and short.selection.candidates.values().all(func(r):return r.year==2),"截取中段不带前后事件")
			var article = Source.Article.annual(w,cid,1)
			var study = Source.Study.new().load_article(w,cid,article,w.master)
			study.context.national_pen = ""
			var plain = Groups.run(article,study)
			check(plain.texts.A==plain.texts.C and plain.texts.B==plain.texts.D,"无国家笔法不借用模板")
			for e in study.original.values(): e.evidence.erase("narrators")
			plain = Groups.run(article,study)
			check(plain.texts.values().all(func(t):return t==article.text) and plain.selection.years[0].picks.values().count(plain.selection.years[0].picks.A)==4,"无特性时四组相同")
	check(Records.fingerprint(w)==stamp and JSON.stringify(w.journal.pages).sha256_text()==pages,"世界和封页只读")
	var fallen = Source.faith(true)
	var f = sample(fallen,"tuomatou",Source.Article.volume(fallen,"tuomatou",0,3))
	check(f.selection.years.back().picks.values().all(func(id):return f.selection.candidates[id].kind=="fall" and "信仰耗尽" in f.selection.candidates[id].text),"存续优先")
	if "--long" in OS.get_cmdline_user_args():
		for i in 57: w.step()
		var stats = {"years":0,"different":0,"species":0,"nation":0,"split":0,"both_split":0,"tie_species":0,"tie_nation":0,"joint_other":0}
		for cid in w.order:
			var s = sample(w,cid,Source.Article.volume(w,cid,0,60))
			for item in s.selection.years:
				if item.year==0: continue
				var p = item.picks
				stats.years += 1
				if p.values().count(p.A)!=4: stats.different += 1
				if p.B!=p.A: stats.species += 1
				if p.C!=p.A: stats.nation += 1
				if p.B!=p.C:
					stats.split += 1
					var rows = s.selection.candidates
					if rows[p.B].species and rows[p.C].nation:
						stats.both_split += 1
						if p.D not in [p.B,p.C]: stats.joint_other += 1
						elif not (rows[p.D].species and rows[p.D].nation):
							if p.D==p.B: stats.tie_species += 1
							else: stats.tie_nation += 1
		print("GROUP STATS ",stats)
	print("RECORD GROUPS checks ",checked," errors ",errors)
	quit(1 if errors else 0)
