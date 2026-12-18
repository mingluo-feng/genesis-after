extends SceneTree
## godot --headless --path . --script labs/translator/records/benchmark/run.gd
const Source = preload("source.gd")
const Annals = preload("annals.gd")
const Records = preload("res://game/history/records.gd")
const BASELINE = "res://labs/translator/samples/record_v1.json"
const OUTPUT = "user://record_review_v1.json"
var cases = {}
var errors = []
var changes = []
var checks = 0


func check(ok,label):
	checks += 1
	if not ok:
		errors.append(label)
		push_error(label)


func _stamp(w):
	return [Records.fingerprint(w),JSON.stringify(w.journal.pages).sha256_text(),JSON.stringify(w.history).sha256_text()]


func _case(key,w,cid,n,local=false):
	var before = _stamp(w)
	var facts = Source.packet(w,cid,n,local)
	var editions = Source.editions(w,cid,n,key)
	var sample = {"input":facts,"editions":editions,"trials":{}}
	for method in (["territory","supply"] if local else ["territory","register"]):
		var book = Annals.write(facts,method)
		check(book==Annals.write(facts,method),key+"/"+method+" 重读一致")
		check(_valid(book,facts),key+"/"+method+" 逐句引用属于本国本卷")
		sample.trials[method] = book
	check(before==_stamp(w),key+" 观察不改变世界、封页和历史")
	cases[key] = sample
	return sample


func _valid(book,facts):
	var years = {}
	for row in facts.rows:
		if years.has(row.ref) or row.year>facts.through: return false
		years[row.ref] = row.year
	var previous = 0
	for line in book:
		if line.year<previous or line.year>facts.through or not line.text or not line.refs: return false
		for id in line.refs:
			if not years.has(id) or years[id]>line.year: return false
		previous = line.year
	return true


func _cloud():
	var w = Source.Sim.new()
	w.start("云海")
	var cid = "leviathan"
	for i in 2: w.step()
	var early = _case("云海二年",w,cid,2)
	w.step()
	var late = _case("云海三年",w,cid,3)
	check(early.input==Source.packet(w,cid,2),"推进后回看第二年只见原页")
	check(early.editions==Source.editions(w,cid,2,"云海二年"),"推进后正式战报与国史不追改")
	var book = late.trials.territory
	check(book.slice(0,early.trials.territory.size())==early.trials.territory,"第三年续记保留第二年原文")
	var ids = late.input.world
	var goal = [ids+"/1/6",ids+"/2/5",ids+"/3/6"]
	check(book.any(func(s): return s.refs==goal and "落津" in s.text and "前2次未果" in s.text),"两次扩张失败，不计探索")
	check(early.trials.territory.size()==3 and early.trials.territory.slice(1).all(func(s): return "未成" in s.text),"截止第二年不能提前得地")
	check(late.trials.register.any(func(s):return "在册204人" in s.text) and
		not late.trials.register.any(func(s): return "取得" in s.text),"同一史料换编纂偏好，选事发生变化")
	check(not _valid(book,early.input),"拒绝引用未来")
	var branch = Records.branch(w,2)
	check(branch!=null,"可从第二年分支")
	if branch:
		branch.step()
		var fork = Source.packet(branch,cid,3)
		check(fork.rows.slice(0,early.input.rows.size())==early.input.rows,"共用分叉前的原始编号")
		check(not _valid(book,fork) and _valid(Annals.write(fork,"territory"),fork),"分支不能冒用另一条未来")
	check(not _valid(book,Source.packet(w,"tuomatou",3)),"拒绝引用别国封页")


func _faith():
	for enabled in [true,false]:
		var w = Source.faith(enabled)
		check(w!=null,"合流开局")
		if not w: continue
		var s = _case("合流解体" if enabled else "合流对照",w,"tuomatou",3)
		var rows = s.input.rows
		var end = rows.filter(func(r):return r.kind=="settlement").back()
		check(end.values=={"people":0 if enabled else 302,"released":302 if enabled else 0,"deaths":2},"合流在册、转出和死亡分开")
		var falls = rows.filter(func(r):return r.kind=="fall")
		check(falls.size()==int(enabled),"只有触发存续规律才解体")
		var lines = s.trials.register
		if enabled and falls:
			var f = falls.front()
			check(f.values.cause=="civil_rule" and f.values.law=="信仰耗尽" and f.values.before==302,"解体依据")
			check(lines.any(func(l):return "信仰耗尽" in l.text and l.refs==[f.ref]) and
				lines.back().refs==[f.ref,end.ref] and "302人转为无主地居民" in lines.back().text,"解体与去向分别查证")
			var incomplete = s.input.duplicate(true)
			incomplete.rows.back().values.law = ""
			incomplete.rows.back().values.before = null
			var uncertain = Annals.write(incomplete,"register")
			check(uncertain.back().text=="第3年末，国家解体。","未知原因和人数留空")
			var after = s.input.duplicate(true)
			after.through += 1
			after.rows.append({"kind":"settlement","year":4,"ref":"synthetic","values":{"people":10}})
			check(Annals.write(after,"register")==lines,"合成反例，已解体国家不再续写")
		elif not enabled:
			check(not lines.any(func(l):return "解体" in l.text) and "302人" in lines.back().text,"对照局继续登记")


func _forest():
	var w = Source.forest()
	check(w!=null,"林歌开局")
	if not w: return
	var s = _case("林歌分摊",w,w.order.front(),1,true)
	var rows = s.input.rows.filter(func(r):return r.kind=="feedback" and r.values.field=="灵气")
	check(rows.size()==2,"两笔支取")
	if rows.size()!=2: return
	var total = 0.0
	for r in rows:
		var v = r.values
		var take = v.kind=="种族"
		check(v.requested==(12 if take else 18) and is_equal_approx(v.actual,3.6 if take else 5.4) and
			"分摊" in v.issue,"实耗与申请分开 "+v.rule)
		total += v.actual
	check(is_equal_approx(total,9.0),"转入潮能不再重复计支取")
	var lines = s.trials.supply.slice(1)
	check(lines.size()==2 and lines.map(func(l):return l.refs[0])==rows.map(func(r):return r.ref),"零实变不算支取")
	var renamed = s.input.duplicate(true)
	for r in renamed.rows:
		if r.kind=="feedback" and r.values.field=="灵气": r.values.field="雾露"
	var trial = Annals.write(renamed,"supply").slice(1)
	check(trial.size()==2 and trial.all(func(l): return "雾露" in l.text and not "灵气" in l.text),"换自定义字段仍能成文")


func _compare(frozen):
	if not FileAccess.file_exists(BASELINE):
		check(false,"缺少冻结样本")
		return
	var gold = JSON.parse_string(FileAccess.get_file_as_string(BASELINE))
	if not gold is Dictionary or gold.get("version")!=1 or not gold.get("cases") is Dictionary:
		check(false,"基准版本有误")
		return
	if frozen:
		for key in gold.cases:
			var ref = gold.cases[key]
			var facts = Source.Manuscript.lock(ref.input)
			var trials = {}
			for method in ref.trials:
				var book = Annals.write(facts,method)
				check(_valid(book,facts),key+"/"+method+" 冻结史料逐句引用")
				trials[method] = book
			cases[key] = {"input":facts,"editions":ref.editions,"trials":trials}
	check(gold.cases.size()==5 and gold.cases.size()==cases.size(),"样本数量一致")
	for key in cases:
		var sample = cases[key]
		var ref = gold.cases.get(key,{})
		if not frozen:
			# Godot 的 JSON 读取会将整数转成浮点数。两边走相同的读写过程。
			check(JSON.parse_string(JSON.stringify(sample.input))==ref.get("input"),key+" 史料与冻结样本一致")
		for kind in sample.editions:
			for part in ["base","official"]:
				if sample.editions[kind][part]!=ref.get("editions",{}).get(kind,{}).get(part):
					changes.append(key+"/"+kind+"/"+part)
		if JSON.parse_string(JSON.stringify(sample.trials))!=ref.get("trials"): changes.append(key+"/试稿")


func _initialize():
	var frozen = "--frozen" in OS.get_cmdline_user_args()
	if not frozen:
		_cloud()
		_faith()
		_forest()
	_compare(frozen)
	if "--capture" in OS.get_cmdline_user_args():
		var file = FileAccess.open(OUTPUT,FileAccess.WRITE)
		check(file!=null,"写出对照稿")
		if file:
			file.store_string(JSON.stringify({"version":1,"cases":cases},"\t")+"\n")
			file.close()
			print(ProjectSettings.globalize_path(OUTPUT))
	print("RECORD BENCHMARK v1 | ","frozen" if frozen else "live"," cases=",cases.size()," checks=",checks," errors=",errors.size())
	print("稿件变化（另行试读） ",changes)
	if cases.has("合流解体"):
		var sample = cases["合流解体"]
		var lead = sample.editions["年报"].official
		if "人口归零" in lead and "信仰耗尽" not in lead:
			print("待复核 · ","冻结" if frozen else "当前","正式战报以人口归零概括解体，未交代存续规律及302人去向。")
	quit(1 if errors else 0)
