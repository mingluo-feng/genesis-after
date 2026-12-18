extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const C = preload("res://game/history/chronicle.gd")
const Records = preload("res://game/history/records.gd")


func _init():
	var w = Sim.new(false)
	var roster = {}
	for id in w.catalog.initial:
		var pack = Sim.Packs.builtin(id)
		assert(pack.national_pen==C.Editions.for_reader(id).skill)
		roster[id] = pack
	var port = roster.tuomatou
	port.national_pen = "not_a_skill"
	assert(Sim.Packs.problem(port,w.catalog.initial))
	port.national_pen = "victory_voice"
	assert(w.configure(roster))
	w.start("国家文风")
	w.step()
	var pages = w.journal.pages
	var selected = C.Entities.national_skills(w,"tuomatou")
	assert(selected.has_all(["victory_voice","ledger_notes"]) and not selected.has("port_voice"))
	var pair = C.Editions.for_country(pages,"tuomatou")
	assert(pair.skill=="victory_voice" and pair.name==port.name)
	var a = C.annual(pages,"tuomatou",1)
	var v = C.volume(pages,"tuomatou",0,1)
	assert("胜利纪要" in a.text and a.pen==pair.specific.pen.title and v.pen==a.pen)
	assert("胜利纪要" not in C.annual(pages,"tuomatou",1,true).text)
	var replay = Records.restore(Records.store(w))
	assert(replay and C.annual(replay.journal.pages,"tuomatou",1).text==a.text)
	assert(C.volume(replay.journal.pages,"tuomatou",0,1).text==v.text)
	# 老模板无国家译笔字段，仍按原有默认笔法读稿，地区技能列表保持旧格式。
	for p in roster.values(): p.erase("national_pen")
	var old = Sim.new(false)
	assert(old.configure(roster))
	old.start("国家文风")
	assert(old.local_state.countries.tuomatou.growth_skills.all(func(s): return s.id!="port_voice"))
	assert(C.Editions.for_country(old.journal.pages,"tuomatou").skill=="port_voice")
	assert(Records.restore(Records.store(old)))
	var preview = preload("res://text_core/style_preview.gd")
	var profiles = {}
	for sid in Sim.Packs.SPECIES:
		profiles[sid] = Sim.Packs.Species.builtin(sid,Sim.Packs.SPECIES[sid].name)
	var styles = preview.species_styles(profiles,profiles)
	for skill in Sim.Packs.pen_skills():
		var example = {"id":"test","name":"小川","national_pen":skill}
		for i in preview.CASES.size():
			var text = preview.annual(example,profiles,styles,i)
			assert(text and "null" not in text and "undefined" not in text,str(text))
	for has_species in [false,true]:
		for has_pen in [false,true]:
			assert(_case(has_species,has_pen))
			assert(_case(has_species,has_pen,true))
	print("NATIONAL STYLE PASS")
	quit()


func _case(has_species,has_pen,grouped=false):
	var w = Sim.new(false)
	var p = Sim.Packs.builtin("tuomatou")
	p.id = "user_0123456789abcdef01234567"
	p.name = "小川"
	p.style = "mingmingming"
	p.erase("national_pen")
	if has_pen: p.national_pen = "victory_voice"
	p.custom_species = {"name":"川民","description":"","traits":["echo_sign"] if has_species else []}
	if grouped:
		var adapter = Sim.Packs.Species.Composition
		p.custom_species.traits = ["echo_sign"]
		var data = adapter.Traits.package(adapter.flat(p.custom_species),"回响",[],["技能_echo_sign"]).data
		data["特性"]["回响"] = has_species
		p.custom_species = adapter.unpack(p.custom_species,data).data
		var preview = preload("res://text_core/style_preview.gd").species_styles(["local"],{"local":p.custom_species})
		if preview.local.has("echo_sign")!=has_species: return false
	p.species = Sim.Packs.Species.key(p.custom_species)
	if not w.configure({p.id:p}): return false
	w.start("无文风")
	for i in 6: w.step()
	var pages = w.journal.pages
	var history = C.volume(pages,p.id,0,6)
	var plain = C.volume(pages,p.id,0,6,{},true)
	var active = false
	for n in 7:
		# 战报按当年的 reports 核对，国史按 pages 中的整段实录核对。
		var lead = C.annual(w.journal.reports,p.id,n,false,C.national_voice(w,p.id,n))
		var base = C.annual(w.journal.reports,p.id,n,true)
		if not lead: continue
		if lead.pen.is_empty()==has_pen or lead.text not in C.report(w,p.id,n): return false
		if not has_species and not has_pen and lead.text!=base.text: return false
		if "符号" in lead.text: active = true
		if "颜文字" in lead.pen: return false
	if not has_species and not has_pen and history.text!=plain.text: return false
	return active==has_species and history.pen.is_empty()!=has_pen and ("符号" in history.text)==has_species
