extends SceneTree
const Sea = preload("res://labs/translator/records/sea_dialogue.gd")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const CID = "leviathan"
var errors = 0


func check(ok,message):
	if not ok:
		errors += 1
		push_error(message)


func _init():
	var w = Sim.new(false)
	var maps = w.cfg.world_maps.regional
	var p = maps.presets["南海"]
	var g = Sim.RegionWorld.new()
	g.build("南海",p.get("sea",maps.sea),p.get("hills",maps.hills),p.get("regions",maps.default_count),maps)
	check(w.set_world({"regions":g}) and w.configure_templates(w.catalog.initial),"建局")
	w.start("南海")
	# 第十四年取得赤崖和事件序号来自营养规则启用前的局，按原有规则复演。
	var setup = w.world_setup.duplicate(true)
	setup.erase("nutrition")
	var legacy = Sim.new(false)
	check(legacy.set_world(setup) and legacy.configure(w.races,w.order),"复原旧局")
	# 当时五国已经统一行动力，其他四项属性仍是补点前的数值。
	legacy.use_history_demo_stats()
	for id in legacy.order:
		legacy.races[id].stats.ap = 2.0
	legacy.start_recorded(w.master)
	_current(w)
	w = legacy
	var opening = Sea.read(w,CID,0,0,true)
	check("雾关" in opening.text and opening.refs.size()==1,"内陆建国")
	for n in 13: w.step()
	var inland = Sea.read(w,CID,13,13,true)
	check("霜港" in inland.text and "赤崖" not in inland.text,"地名不是海岸依据")
	check("见一次海" in Sea.read(w,CID,10,10,true).text,"周年")
	check(Sea.read(w,"tuomatou",0,13,false).is_empty(),"限定国家")
	for n in 2: w.step()
	var before = Records.fingerprint(w)
	var pages = JSON.stringify(w.journal.pages)
	check(inland==Sea.read(w,CID,13,13,true),"不可提前读取将来")
	var shore = Sea.read(w,CID,14,14,true)
	check("赤崖" in shore.text and "十四年" in shore.text,"海岸转折")
	check(shore.refs.has(w.journal.world+"/14/8"),"能查到取得赤崖")
	check(Sea.read(w,CID,15,15,true).is_empty(),"平常沿海年不重复")
	check("赤崖" in Sea.read(w,CID,0,15,false).text and Sea.read(w,CID,15,15,false).is_empty(),"国史区间")
	check(before==Records.fingerprint(w) and pages==JSON.stringify(w.journal.pages),"不可改写历史")
	var frames = [{"year":0,"land":["甲"],"coast":["甲"]},{"year":1,"land":["乙"],"coast":[]}]
	check(Sea.compose(frames,1,true).title=="再度内陆","失去最后一处海岸")
	frames.append({"year":2,"land":["乙","丙"],"coast":["丙"]})
	check(Sea.compose(frames,2,true).title=="重回海岸","不能误作首次")
	print("SEA DIALOGUE errors ",errors)
	quit(errors)


func _current(w):
	# 当前数值会改变扩张时机，按实际年末辖地核对首次临海。
	var coast = Sea.coastline(w.geography)
	for year in range(1,101):
		w.step()
		var sites = w.history.back().nations[CID].land.filter(func(t): return coast.has(t))
		if not sites: continue
		var before = Records.fingerprint(w)
		var entry = Sea.read(w,CID,year,year,true)
		check(entry.get("title")=="初抵海岸" and sites.front() in entry.text,"新版首次临海")
		check(w.journal.pages[year][CID].any(func(e):
			return e.kind=="expand" and e.data.success and e.id in entry.get("refs",[])),"新版扩张出处")
		check(before==Records.fingerprint(w),"新版只读")
		print("CURRENT COAST year=",year," sites=",sites)
		return
	check(false,"当前样本未覆盖首次临海")
