extends SceneTree
const Library = preload("res://game/narrative/narrative_pack.gd")
const C = preload("res://game/history/chronicle.gd")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Archive = preload("res://game/history/history_archive.gd")
const Links = preload("res://game/history/history_links.gd")
const Writer = preload("res://game/history/annual_report.gd")
const ID = "user_0123456789abcdef01234567"


func _files():
	for id in Library.views.profiles:
		var pack = Library.preset(id)
		assert(not Library.validate(pack),id+" "+Library.validate(pack))
		var error = Library.write("user://out.json",pack)
		assert(not error,id+" "+error)
		assert(Library.read("user://out.json").pack == pack)
	var a = Library.preset("tuomatou")
	assert(not a.has("documents") and not a.has("literature"))
	for field in ["literature","documents"]:
		var prior = a.duplicate(true)
		prior[field] = {"old":"旧试验"}
		var file = FileAccess.open("user://trial.json",FileAccess.WRITE)
		file.store_string(JSON.stringify(prior))
		file.close()
		var restored = Library.read("user://trial.json")
		assert(not restored.error and restored.notice and restored.pack == a)
		assert(JSON.parse_string(FileAccess.get_file_as_string("user://trial.json")).has(field))
	var legacy = a.duplicate(true)
	legacy.annual.lines.erase("retreat")
	legacy.prose.lines.erase("retreat")
	for key in Library.LONG_TOPICS: legacy.prose.lines.erase(key)
	legacy.prose.lines.found[1] = "{place}开港。"
	var old = FileAccess.open("user://legacy.json",FileAccess.WRITE)
	old.store_string(JSON.stringify(legacy))
	old.close()
	var upgraded = Library.read("user://legacy.json").pack
	assert(upgraded.annual.lines.retreat == a.annual.lines.retreat and upgraded.prose.lines.retreat == a.prose.lines.retreat)
	assert(upgraded.prose.lines.found == legacy.prose.lines.found)
	for key in Library.LONG_TOPICS: assert(upgraded.prose.lines[key] == Library.prose.common[key])
	var b = Library.preset("chong")
	var blend = Library.mix(a,b,50)
	assert(blend and not Library.validate(blend))
	assert(blend == Library.mix(a,b,50) and blend != a and blend != b)
	assert(Library.mix(a,b,0) == a and Library.mix(a,b,100) == b)
	assert(not Library.mix(a,b,101))
	assert(blend.view.weights.bond == roundi((a.view.weights.bond+b.view.weights.bond)/2.0))
	blend.view.motifs.bond[0] = "试"
	assert(b == Library.preset("chong") and a == Library.preset("tuomatou"))
	assert(Library.apply("../x",a))
	assert(Library.apply("neutral",a))
	for bad in [null,{},[],{"schema":2}]: assert(Library.validate(bad))
	for invalid in ["〔9.02〕","← 9.02","[url]","{future}","{region","{years}","甲\n乙","x".repeat(161),false]:
		var draft = a.duplicate(true)
		draft.annual.lines.founding = [invalid]
		assert(Library.validate(draft))
		assert(Library.write("user://out.json",draft))
	var wrong = b.duplicate(true)
	wrong.view.weights.bond = 100.5
	assert(Library.validate(wrong))
	wrong = b.duplicate(true)
	wrong.memory.scar[0] = "{gap}"
	assert(Library.validate(wrong))
	wrong = b.duplicate(true)
	wrong.prose.lines.found[1] = "{unknown}"
	assert(Library.validate(wrong))
	wrong = Library.preset("tuomatou")
	wrong.prose.links.balance_span = "{future}"
	assert(Library.validate(wrong))
	var file = FileAccess.open("user://bad.json",FileAccess.WRITE)
	file.store_string("{")
	file.close()
	assert(Library.read("user://bad.json").error)
	return true


func _reading(w):
	var pages = w.journal.pages
	for cid in w.order:
		var style = Library.preset(cid)
		var writer = Writer.new({cid:style})
		var voice = w.reports[cid].annals
		assert(writer.chapter(pages,cid,0,60,voice).text == C.source_volume(pages,cid,0,60,voice).text)
		assert(writer.compose(pages,cid,1,cid).text == C.source_annual(pages,cid,1).text)
		assert(C.volume(pages,cid,0,60,voice).pen and C.annual(pages,cid,1).pen)
	var original = C.report(w,"chong",1)
	var neutral = C.report(w,"tuomatou",1)
	var p = Library.preset("chong")
	p.annual.lines.growth_after_claim = ["{region}旧痕。{food} · {image} · {question}"]
	p.view.concepts.food = "潮水"
	p.prose.form = "潮汐录"
	p.prose.lines.found = ["起潮","潮起{region}。"]
	assert(not Library.apply("chong",p))
	assert(not Library.apply("chong",p))
	var now = C.report(w,"chong",1)
	assert(now.begins_with("《潮汐录》"))
	assert("自定义" in now.get_slice("\n",0) and "枫谷旧痕。潮水" in now.get_slice("\n",1) and "{" not in now)
	assert(neutral == C.report(w,"tuomatou",1))
	assert("潮汐录" in C.volume(pages,"chong",0,60).title)
	assert("潮起" in C.volume(pages,"chong",0,0).text)
	p.schema = 2
	assert(Library.apply("chong",p) and C.report(w,"chong",1) == now)
	assert(C.report(Records.restore(Records.store(w)),"chong",1) == now)
	var fork = Records.branch(w,21,"0123456789abcdef")
	fork.step()
	assert(C.report(fork,"chong",1) == now)
	assert(C.annual(fork.journal.pages,"chong",22).anchor.begins_with(fork.journal.line+"/"))
	assert(now == C.report(w,"chong",1))
	assert(not Library.reset("chong") and C.report(w,"chong",1) == original)
	p = Library.preset("tuomatou")
	p.memory.alternative[0] = "重读{region}"
	assert(not Library.apply("tuomatou",p))
	assert("重读落野" in C.report(w,"tuomatou",27))
	assert(not Library.reset("tuomatou"))
	p = Library.preset("leviathan")
	p.prose.border_note = "边界仍在，旧约何在？"
	assert(not Library.apply("leviathan",p))
	var archive = Archive.new().build(Links.new().build(pages,60),w.races,w.land)
	assert(p.prose.border_note in str(archive.periods))
	assert(not Library.reset("leviathan"))
	return true


func _personal():
	var w = Sim.new()
	var country = w.races.chong.duplicate(true)
	country.id = ID
	country.name = "潮生"
	assert(w.configure({ID:country}))
	w.start("海潮")
	assert("开港" not in C.report(w,ID,0))
	var p = Library.preset("tuomatou")
	p.annual.lines.founding = ["{region}开港。"]
	assert(not Library.apply(ID,p))
	assert("开港" in C.report(w,ID,0))
	assert(not Library.reset(ID))
	assert("开港" not in C.report(w,ID,0))
	return true


func _init():
	# 只在隔离的测试目录执行，绝不替换已有偏好。
	assert(not DirAccess.dir_exists_absolute(Library.DIR) or DirAccess.get_files_at(Library.DIR).is_empty())
	assert(_files())
	var w = Sim.new()
	w.start_history_demo()
	for i in 60: w.step()
	var stamp = Records.fingerprint(w)
	var pages = JSON.stringify(w.journal.pages)
	assert(_reading(w) and _personal())
	assert(stamp == Records.fingerprint(w) and JSON.stringify(w.journal.pages) == pages)
	print("NARRATIVE PACK PASS")
	quit()
