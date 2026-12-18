extends RefCounted
## 在封页前摘取地区年度模块的结果。年末归属可能已因灭国改变，生产归属以结算时为准。
const Narrative = preload("res://simulation/growth/narrative.gd")


static func _active(skills):
	var names = []
	for row in skills.values():
		if row.active and row.delta.values().any(func(v): return v != 0):
			names.append(row.skill.name)
	return names


static func land_changes(before,after):
	var result = {}
	for key in ["road","cleared","soil"]:
		var delta = after[key]-before[key]
		if delta: result[key] = delta
	return result


static func collect(result,prior):
	var reports = {}
	for cid in result.budgets:
		var economy = result.countries[cid].economy
		reports[cid] = {"sent":economy.sent,"received":economy.received,"shortages":{},
			"routes":[],"internal":0,"sites":{},"vitals":[],"names":{},
			"before":prior.nations[cid].people,"after":result.budgets[cid].people}
	for t in result.tiles:
		var row = result.tiles[t].economy
		if not reports.has(row.owner): continue
		var local = reports[row.owner]
		var g = result.tiles[t].growth
		var tile = result.state.tiles[t]
		var site = {"before":prior.tiles[t].people,"after":tile.people,"harvest":row.harvest,
			"consumed":row.consumed,"short":row.shortage,"skills":{},"national":_active(g.national),
			"land":land_changes(prior.tiles[t].land_state,tile.land_state)}
		if result.get("basins",{}).has(t): site.basin = result.basins[t]
		if result.get("logging",{}).has(t): site.logging = result.logging[t].duplicate()
		for sid in g.groups:
			var skills = _active(g.groups[sid].skills)
			if skills: site.skills[sid] = skills
		if row.shortage: local.shortages[t] = row.shortage
		local.sites[t] = site
	for e in result.events:
		if e.kind not in ["migration","food_transfer","birth","death"]: continue
		var d = e.data
		for cid in e.countries:
			if not reports.has(cid): continue
			var local = reports[cid]
			if e.kind in ["birth","death"]:
				local.vitals.append({"kind":e.kind,"place":e.tiles.front(),"species":d.species,
					"count":d.count,"reason":d.get("reason","")})
			else:
				var route = {"kind":e.kind,"from":d.from,"to":d.to,"loss":d.get("loss",0),
					"count":d.get("count",d.get("received"))}
				if e.kind == "migration":
					route.species = result.state.species[d.species].name
					if d.from_country == d.to_country: local.internal += d.count
					if d.get("reason") == "refuge": route.refuge = true
				local.routes.append(route)
	for local in reports.values():
		for sid in result.state.species: local.names[sid] = result.state.species[sid].name
	return reports


# 每个题材仅匹配明确参与的国家或族群。查不到探员族别时不按多数族补写。
static func _match(e,skills,topic,place="",count=0):
	for item in skills:
		if topic not in item.skill.topics: continue
		if item.table=="countries" and not item.skill.get("notes",{}).has(topic): continue
		var notes = e.evidence.get_or_add("narrators",{})
		var key = item.table+"/"+item.owner+"/"+item.skill.id
		if notes.has(key) and notes[key].count >= count: continue
		notes[key] = {"id":item.skill.id,"title":item.skill.name,"topic":topic,
			"species":item.owner if item.table == "species" else "","place":place,"count":count}
		if item.table=="countries": notes[key].pattern = item.skill.notes[topic]


static func seal(state,journal):
	var voices = {}
	for sid in state.species: voices[sid] = Narrative.lookup(state,"",sid)
	for cid in journal.pending:
		var national = Narrative.lookup(state,cid)
		for e in journal.pending[cid]:
			var d = e.data
			match e.kind:
				"founded":
					e.evidence.inputs.residents = {}
					for sid in state.tiles[d.region].people:
						e.evidence.inputs.residents[state.species[sid].name] = state.tiles[d.region].people[sid]
				"explore","expand":
					var scout = e.kind == "explore"
					_match(e,national,"explore" if scout else ("claim" if d.success else "repulse"))
					var party = journal.expeditions.get(e.id)
					if not party: continue
					e.evidence.inputs.origin = party.origin
					e.evidence.inputs.residents = {}
					for sid in party.people:
						var count = party.people[sid]
						if not count: continue
						e.evidence.inputs.residents[state.species[sid].name] = count
						_match(e,voices[sid],"explore" if scout else "claim",party.origin,count)
						if scout:
							_match(e,voices[sid],"scout_loss",party.origin,count)
							_match(e,voices[sid],"loss",party.origin,count)
				"plan": _match(e,national,"allocation")
				"invest":
					if d.stat == "rule": _match(e,national,"rule")
				"discovery": _match(e,national,"discovery")
				"settlement":
					_match(e,national,"famine" if d.short else "stores")
					if e.evidence.inputs.local.get("routes",[]).any(func(r):return r.kind=="food_transfer"):
						_match(e,national,"transfer")
					if d.study > 0: _match(e,national,"study")
					for v in e.evidence.inputs.local.vitals:
						_match(e,voices[v.species],"birth" if v.kind == "birth" else "loss",v.place,v.count)
						if v.kind == "birth": _match(e,voices[v.species],"growth",v.place,v.count)
			for note in e.evidence.get("narrators",{}).values():
				if note.species: note.name = state.species[note.species].name
