extends SceneTree
## 只依赖正式工程。也在不含研究台的发布目录副本中执行。
const Sim = preload("res://simulation/core/simulation.gd")
const Reader = preload("res://game/history/compilation/reader.gd")
const Records = preload("res://game/history/records.gd")
const COUNTRY = "leviathan"
var checks = 0
var errors = 0


func check(ok,message):
	checks += 1
	if not ok:
		errors += 1
		push_error(message)


func _read(session,world,country,last):
	if not session.begin(world,country,last): return false
	while not session.finished(): session.advance(world)
	return not session.error and session.pages.size()==last+1


func _initialize():
	var w = Sim.new(false)
	var maps = w.cfg.world_maps.regional
	var params = maps.presets["云海"]
	var regions = Sim.RegionWorld.new()
	regions.build("云海",params.get("sea",maps.sea),params.get("hills",maps.hills),params.get("regions",maps.default_count),maps)
	if not w.set_world({"regions":regions}) or not w.configure_templates(w.catalog.initial):
		push_error("云海开局")
		quit(1)
		return
	w.start("云海")
	for i in 14: w.step()
	var stamp = [Records.fingerprint(w),hash(w.history),hash(w.journal.pages)]
	var s = Reader.new()
	check(not s.begin(w,"",3) and not s.begin(w,COUNTRY,15),"拒绝非国家或未封页年份")
	check(_read(s,w,COUNTRY,0) and s.volumes.is_empty() and s.pages[0].written,"建国时可读年鉴")
	check(_read(s,w,COUNTRY,2) and s.volumes.size()==1,"首次封卷")
	var first = s.chain(1,1).front()
	check(_read(s,w,COUNTRY,3) and s.volumes[1].size()==2,"第三年承接")
	check(is_same(first,s.chain(1,1).front()) and first.is_read_only(),"多读一年不重编初本")
	var note = s.chain(1,2)
	var old = s.reviews(s.topics(note),0)
	check(old.topic.refs.size()==4 and old.topic.details.get("food")=="6","四笔原件按稳定地号合并")
	check(s.later(old,w.journal.branches).evidence.events.is_empty(),"成书当年没有后证")
	check(s.eras(old,w.journal.branches).eras.size()==1,"成书时无后世史观")
	check(_read(s,w,COUNTRY,14),"按需补到末页")
	var shelf = s.volumes.duplicate(true)
	check(s.later(old,w.journal.branches).evidence.returned==12,"重评引用后来原件")
	check(s.eras(old,w.journal.branches).eras.size()==3,"跨年度刷新史观")
	for editions in s.volumes.values():
		for b in editions:
			for l in b.lines:
				for id in l.refs:
					var src = s.source(id)
					check(src.year<=b.year and (src.report!="" or src.ref.begins_with("frame/")),"史书引用可查且不越过印本")
	check(_read(s,w,COUNTRY,2) and s.volumes[1]==[first] and not s.source(old.topic.id),"回看无后页")
	check(_read(s,w,"tuomatou",3) and s.country=="tuomatou" and not s.source(old.topic.id),"切换国家不串证")
	var fork = Records.branch(w,2)
	if fork:
		fork.step()
		check(_read(s,fork,COUNTRY,3) and s.volumes[1].front()==first,"分支承接旧本")
		check(not s.source(old.topic.id) and s.pages.back().context.branch==fork.journal.line,"分支独立追补")
	else: check(false,"历史分支可读")
	var restored = Records.restore(Records.store(w))
	check(restored!=null,"云海读档")
	if restored:
		check(_read(s,restored,COUNTRY,14) and s.volumes==shelf,"读档后重建相同卷册")
	check(stamp==[Records.fingerprint(w),hash(w.history),hash(w.journal.pages)],"原世界只读")
	print("COMPILED READER ",checks," checks, errors ",errors)
	quit(errors)
