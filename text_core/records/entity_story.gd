extends RefCounted
## 一次结算按国家分发。作用国看全程，其他国家只能引用发生在当时辖区内的变化。
const Packs = preload("res://simulation/countries/civilizations.gd")
const Behavior = Packs.Behavior


static func seal(w,traces):
	var journal = w.journal
	var page = {}
	var year = journal.pages.size()
	for i in w.entity_countries.size():
		var row = w.entity_countries[i]
		var origin = w.world_setup.entity_countries[i].place
		var trace = traces.get(row.id,{})
		if not year:
			trace = {"visits":{},"routes":[],"owners":{}}
			for t in row.sites:
				trace.owners[t] = w.local_state.tiles[t].owner
		if not trace:
			if row.id not in journal.pending: page[row.id] = []
			continue
		for cid in journal.pending:
			var entries = journal.pending[cid]
			var pos = entries.find_custom(func(e): return e.kind in ["founded","settlement"])
			if pos<0: continue
			var data = extract(w,row,trace,cid)
			if data: entries[pos].evidence.inputs.get_or_add("entities",[]).append(data)
		if row.id in journal.pending: continue
		# 单独封页，既不伪造建都、收支和领土，也不改变常规国家的行动顺序与事件编号。
		var seq = journal.serial+i+1
		var data = extract(w,row,trace,row.id)
		var id = "%s/%d/%d"%[journal.line,year,seq]
		page[row.id] = [{"id":id,"world":journal.world,"branch":journal.line,"round":year,"seq":seq,
			"country":row.id,"civilization":row.id,"kind":"entity","stage":"entity","actor":"system","source":"",
			"data":{"region":origin,"summary":observation([data],true)},
			"evidence":{"version":journal.rules_version,"inputs":{"entities":[data]}}}]
	journal.entity_pages.append(page)


static func pages_for(w,cid):
	return w.journal.reports if cid in w.order else w.journal.observations


static func countries(w):
	var ids = w.order.duplicate()
	if w.journal.entity_pages: ids.append_array(w.journal.entity_pages.front().keys())
	return ids


static func name(w,cid):
	if cid in w.races: return w.races[cid].name
	return w.journal.entity_pages[0][cid][0].evidence.inputs.entities[0].name


# 常规国家读取已装配的国家技能。独立实体从冻结的国家模板装配，同样按国家查询。
static func national_skills(w,cid):
	var skills = Behavior.Traits.Narrative.lookup(w.local_state,cid)
	var result = {}
	for item in skills: result[item.skill.id] = item.skill.name
	if cid in w.races:
		var pack = w.races[cid]
		var pen = pack.get("national_pen","")
		if pen: result[pen] = Behavior.library[pen].name
	for entry in w.world_setup.get("entity_countries",[]):
		if entry.rules.country.id!=cid: continue
		var ids = entry.rules.country.traits.filter(func(id): return id in Behavior.STYLES)
		var extra = Behavior.Traits._resolve(Behavior.Species.skill_pack,"countries",ids)
		var state = {"countries":{cid:{"growth_skills":extra}}}
		for item in Behavior.Traits.Narrative.lookup(state,cid): result[item.skill.id] = item.skill.name
	return result


static func extract(w,row,trace,cid):
	var own = cid==row.id
	var rules = w.world_setup.entity_countries.filter(func(e): return e.rules.country.id==row.id).front().rules
	var data = {"id":row.id,"name":row.name,"own":own,"entity":row.entity,"deposit":row.deposit,
		"collection":row.collection,"visits":{},"coverage":{},"people":[],"losses":[],"contacts":[],
		"contact":rules.get("contact",{}).get("name",row.name),"owners":{},"waters":[],
		"births":row.births if own else [],"routes":trace.routes if own else [],"units":0,"converted":0,
		"inside":row.inside if own else 0,"year":int(row.day/365)}
	if own and row.has("fell"): data.fell = row.fell
	var national = national_skills(w,cid)
	data.focus = "entity_narrative" in national
	data.objective = "objective_record" in national
	data.styles = {}
	for id in Behavior.STYLES:
		if id in national: data.styles[id] = national[id]
	for t in trace.owners:
		if not own and trace.owners[t]!=cid: continue
		data.owners[t] = trace.owners[t]
		if t in trace.visits and w.land.get(t)=="水域": data.waters.append(t)
		var site = row.sites.get(t,{})
		if site.get("units",0)>0:
			data.coverage[t] = {"units":site.units,"density":site.density}
			data.units += site.units
		if site.get("exposed",false): data.contacts.append(t)
		if trace.visits.has(t): data.visits[t] = trace.visits[t]
	for loss in row.losses:
		var owner = trace.owners.get(loss.place,"")
		if own or owner==cid: data.losses.append(loss.merged({"owner":owner}))
	for fact in row.conversions:
		if not own and fact.owner!=cid: continue
		var item = fact.duplicate()
		item.species_name = w.local_state.species[fact.species].name
		item.country = w.races[fact.owner].name if w.races.has(fact.owner) else "无主地区"
		data.people.append(item)
		data.converted += fact.count
	if not own and not (data.coverage or data.visits or data.people or data.losses or data.contacts): return {}
	return data


static func day(n):
	return "第%d日"%((int(n)-1)%365+1)


static func path_text(name,route):
	var parts = route.via
	var lead = day(route.day)+"，"+name
	if route.continued: lead += "承上年，自"+parts[0]+"续行"
	elif parts.size()==1: lead += "在"+parts[0]+"活动"
	else: lead += "起于"+parts[0]
	if parts.size()>2: lead += "，经"+"、".join(parts.slice(1,-1))
	if parts.size()>1: lead += "，抵达"+parts.back()
	if route.done: lead += "，于"+day(route.end)+"消散"
	else: lead += "，年末仍在活动"
	return lead+"。"


static func locations(places):
	return "、".join(places.slice(0,3))+("等%d地"%places.size() if places.size()>3 else "")


static func details(d):
	var lines = []
	for p in d.people:
		lines.append("%s　%s　%s　%s转化%d人"%[day(p.day),p.country,p.place,p.species_name,p.count])
	var losses = d.losses.duplicate()
	losses.sort_custom(func(a,b):return a.day<b.day)
	for loss in losses:
		lines.append("%s　%s　%s损毁"%[day(loss.day),loss.place,loss.building])
	if d.visits: lines.append("活动涉及　"+"、".join(d.visits.keys()))
	if d.coverage: lines.append(d.deposit+"分布　"+"、".join(d.coverage.keys()))
	if d.contacts: lines.append("接触范围　"+"、".join(d.contacts))
	return "\n".join(lines) if lines else "当年无地区变化。"


static func conversion(d):
	var counts = {}
	var origins = {}
	var places = {}
	for p in d.people:
		counts[p.species_name] = counts.get(p.species_name,0)+p.count
		origins[p.country] = true
		places[p.place] = true
	var groups = []
	for sid in counts: groups.append("%s%d人"%[sid,counts[sid]])
	var period = day(d.people.front().day)
	if d.people.front().day!=d.people.back().day: period += "至"+day(d.people.back().day)
	var where = locations(places.keys())
	if d.own: where = locations(origins.keys())+"的"+where if origins.size()==1 else locations(origins.keys())
	var text = "%s，%s共%d人因%s转化（%s）。"%[period,where,d.converted,d.contact,"、".join(groups)]
	if d.own and d.collection:
		text += "「%s」本年收纳%d人，累计%d人。"%[d.collection,d.converted,d.inside]
	return text


static func annual(d,styled):
	var focus = styled and d.focus
	var event = d.entity if d.own else d.name+"的"+d.entity
	var activity = ""
	var state = ""
	var changes = conversion(d) if d.people else ""
	if d.own and d.births:
		activity = "本年孕育%s%d次，首次在%s（%s）。"%[event,d.births.size(),d.births[0].place,day(d.births[0].day)]
	if d.own and d.routes:
		var route = d.routes[0]
		for r in d.routes:
			if r.via.size()>route.via.size(): route = r
		activity += path_text(event,route)
	elif d.visits:
		var t = d.visits.find_key(d.visits.values().min())
		activity = "%s，%s在%s活动。"%[day(d.visits[t]),event,locations(d.visits.keys())] if d.visits.size()==1 else "%s，%s在%s出现，本年涉及%s。"%[day(d.visits[t]),event,t,locations(d.visits.keys())]
	if d.coverage:
		var name = d.deposit if d.own else d.name+"的"+d.deposit
		state = "%s分布于%s，共%d份。"%[name,locations(d.coverage.keys()),d.units]
		if styled and d.objective:
			var t = d.coverage.keys()[0]
			for place in d.coverage:
				if d.coverage[place].density>d.coverage[t].density: t = place
			state += "%s覆盖率%.1f%%。"%[t,d.coverage[t].density/10.0]
	elif d.contacts:
		state = "%s处于%s的接触范围内。"%[locations(d.contacts),d.name]
	if d.losses:
		var loss = d.losses[0]
		changes += "%s的%s损毁。"%[loss.place,loss.building] if d.losses.size()==1 else "建筑损毁%d处，其中包括%s的%s。"%[d.losses.size(),loss.place,loss.building]
	var text = activity+state+changes if focus else changes+activity+state
	if not d.year and d.own: text = state if state else "初始尚无遗留物。"
	if not text: text = "尚无活动和遗留物。"
	if d.has("fell"): text += "人口归零，国家灭亡。"
	return text


static func history(rows,styled,start):
	var a = rows.front()
	var b = rows.back()
	var text = ""
	var births = 0
	var losses = 0
	var converted = 0
	var first = {}
	var water = {}
	var focus = styled and rows.any(func(r): return r.focus)
	var places = {}
	var origins = {}
	for row in rows:
		births += row.births.size()
		losses += row.losses.size()
		converted += row.converted
		if not first and row.visits: first = row
		if not water and row.waters: water = row
		for p in row.people: origins[p.country] = true
		for t in row.coverage: places[t] = true
	var subject = "" if a.own else a.name+"的"
	if focus and a.coverage and a.own:
		text += "%s，%s见于%s，共%d份。"%["建国之初" if not a.year else "第%d年末"%a.year,a.deposit,locations(a.coverage.keys()),a.units]
	if first:
		var place = first.visits.find_key(first.visits.values().min())
		text += "第%d年，%s出现%s%s。"%[first.year,place,subject,a.entity]
		if focus and water:
			var shore = water.waters[0]
			for t in water.waters:
				if water.visits[t]<water.visits[shore]: shore=t
			text += "第%d年%s，%s%s水域%s。"%[water.year,day(water.visits[shore]),a.entity,"首次见于" if not start else "见于",shore]
	if births: text += "期间共孕育%s%d次。"%[a.entity,births]
	if places:
		if a.own:
			text += "%s，%s分布于%d地，共%d份。"%["至第%d年末"%b.year if b.year else "建国之初",a.deposit,b.coverage.size(),b.units] if not focus or b.year!=a.year else ""
		else: text += "境内%s等%d地曾有%s%s。"%[places.keys()[0],places.size(),subject,a.deposit] if places.size()>1 else "境内%s曾有%s%s。"%[places.keys()[0],subject,a.deposit]
	if losses: text += "建筑损毁%d处。"%losses
	if converted:
		text += "%s因%s转化的居民共%d人。"%[locations(origins.keys()) if a.own else "境内",a.contact,converted]
		if a.own and a.collection: text += "至篇末，「%s」累计收纳%d人。"%[a.collection,b.inside]
	if not text: text = "本篇仅记有与%s的接触。"%a.name if not a.own else "本篇未见活动或遗留物。"
	if b.has("fell"): text += ("第%d年"%b.fell if b.fell else "建国之初")+"，人口归零，国家灭亡。"
	return text


static func section(pages,cid,start,stop,is_year):
	var groups = {}
	var refs = []
	for n in range(start,stop+1):
		for e in pages[n][cid]:
			var facts = e.get("evidence",{}).get("inputs",{}).get("entities",[])
			if not facts: continue
			refs.append(e.id)
			for d in facts:
				groups.get_or_add(d.id,[]).append(d)
	if not groups: return {}
	var plain = []
	var styled = []
	for rows in groups.values():
		plain.append(annual(rows[0],false) if is_year else history(rows,false,start))
		styled.append(annual(rows[0],true) if is_year else history(rows,true,start))
	return {"base":"".join(plain),"styled":"".join(styled),"refs":refs}


static func attach(target,section_data,base,is_year):
	if not section_data: return target
	target.entity_story = section_data
	var text = section_data.base if base else section_data.styled
	if is_year:
		target.text += text
		target.sources = target.sources.duplicate()
		for id in section_data.refs:
			if id not in target.sources: target.sources.append(id)
	else:
		var refs = section_data.refs
		var item = {"title":"实体活动","text":text,"refs":[refs[0]],"sources":refs,
			"topic":"entity","first":target.start,"year":target.stop}
		if target.text: target.text += "\n\n"
		target.text += text
		target.passages.append({"items":[item],"text":text,"refs":item.refs,"sources":refs})
		target.paragraphs.append(item)
	return target


static func date(n):
	return "第%d年"%n if n else "初始观测"


static func title(d):
	return "天灾观测记录" if d.focus and d.objective and d.entity else "观测记录"


static func tags(d):
	return "＋".join(d.styles.values().map(func(label): return "【"+label+"】"))


# 观测记录只使用本国各年封页。客观记录列出测量值，实体叙事增加路径和分布变化。
static func observation(rows,is_year):
	var a = rows.front()
	var b = rows.back()
	if not a.objective:
		return annual(a,a.focus) if is_year else history(rows,a.focus,a.year)
	var lines = []
	var converted = 0
	var births = 0
	var losses = 0
	var visited = {}
	var water = ""
	var groups = {}
	for d in rows:
		births += d.births.size()
		converted += d.converted
		losses += d.losses.size()
		for p in d.people: groups[p.species_name] = groups.get(p.species_name,0)+p.count
		visited.merge(d.visits)
		if d.waters and not water:
			var t = d.waters[0]
			for place in d.waters:
				if d.visits[place]<d.visits[t]: t = place
			water = date(d.year)+day(d.visits[t])+"　"+t
	if a.entity:
		lines.append("活动　%s　孕育%d次　涉及%d地"%[a.entity,births,visited.size()])
	if a.focus and is_year and a.routes:
		var route = a.routes[0]
		for r in a.routes:
			if r.via.size()>route.via.size(): route = r
		var end = day(route.end)+"消散" if route.done else "年末仍在活动"
		lines.append("路径样本　%s%s　%s　%s"%["承上年　" if route.continued else "",day(route.day)," → ".join(route.via),end])
	if a.focus and not is_year and water: lines.append("期内首次进入水域　"+water)
	if b.deposit:
		var state = "%s　%d地　%d份"%[b.deposit,b.coverage.size(),b.units]
		if a.focus and not is_year:
			state = "%s　%d地 → %d地　%d份 → %d份"%[b.deposit,a.coverage.size(),b.coverage.size(),a.units,b.units]
		lines.append("分布　"+state)
		if b.coverage:
			var peak = b.coverage.keys()[0]
			for t in b.coverage:
				if b.coverage[t].density>b.coverage[peak].density: peak = t
			lines.append("最高覆盖率　%s　%.1f%%"%[peak,b.coverage[peak].density/10.0])
	if converted:
		var breakdown = []
		for group in groups: breakdown.append("%s%d人"%[group,groups[group]])
		lines.append("转化　%s　%d人（%s）"%[a.contact,converted,"、".join(breakdown)])
	if b.collection: lines.append("收纳　%s　累计%d人"%[b.collection,b.inside])
	if losses: lines.append("建筑损毁　%d处"%losses)
	if b.has("fell"): lines.append("观测终止　"+date(b.fell)+"　人口归零")
	return "\n".join(lines) if lines else "未观测到变化。"


static func standalone(pages,cid,start,stop,is_year):
	var rows = []
	var refs = []
	for n in range(start,stop+1):
		for e in pages[n][cid]:
			rows.append(e.evidence.inputs.entities[0])
			refs.append(e.id)
	if not rows: return {}
	var d = rows[0]
	var text = observation(rows,is_year)
	var item = {"title":title(d),"text":text,"refs":[refs[0]],"sources":refs,
		"topic":"entity","first":start,"year":stop}
	return {"text":text,"start":start,"stop":stop,"species_notes":[],"title":title(d),"tags":tags(d),
		"form":"观测","passages":[{"items":[item],"text":text,"refs":item.refs,"sources":refs}],
		"paragraphs":[item],"label":title(d),"key":"entity","anchor":refs[0],"sources":refs}
