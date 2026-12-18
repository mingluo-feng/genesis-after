extends RefCounted
## 同卷共读。只用当前印本、父本和入卷条目指明的原件。评者不参与出题。
const Synopsis = preload("synopsis.gd")
const C = Synopsis.C
const Manuscript = preload("res://text_core/records/manuscript.gd")


static func _receipt(entries,context,id,kind,place):
	var e = entries.get(id,{})
	if not e or e.id!=id or e.world!=context.world or e.country!=context.country: return {}
	if e.round>context.year or e.kind!=kind or e.data.get("region")!=place: return {}
	if id!="%s/%d/%d"%[e.branch,e.round,e.seq]: return {}
	return e


static func _topic(rows,kind,label,question,text,priority,details={}):
	var refs = {}
	for row in rows:
		for ref in row.refs: refs[ref] = true
	return {"id":rows.back().id,"kind":kind,"label":label,"question":question,"text":text,
		"priority":priority,"refs":refs.keys(),"details":details}


static func _loss(scout,entries,context):
	var e = _receipt(entries,context,scout.id,"explore",scout.place)
	if not e or e.round!=scout.year or e.data.success!=scout.success: return ""
	var count = C.Ledger.dispatched(e.data)
	if count<=0: return ""
	var people = e.evidence.inputs.get("residents",{})
	if people.size()==1 and people.values().front()==count: return "%s%d人"%[people.keys().front(),count]
	return "%d人"%count


static func _frontier(f,scout,entries,context):
	var place = f.name
	var date = Synopsis._year(f.year)
	var vars = {"place":place,"date":date}
	if f.kind=="retreat":
		return _topic([f],"retreat",place+"撤出","撤出一地，如何衡量得失？",date+"，"+f.base,55,vars)
	if f.kind=="explore":
		var loss = _loss(f,entries,context)
		if loss:
			vars.loss = loss
			return _topic([f],"lost",place+"探路","这趟探路该怎样记？",date+"，"+f.base.trim_suffix("。")+"，折损"+loss+"。",70,vars)
		return _topic([f],"survey" if f.success else "attempt",place+"探路","这趟探路有何价值？",date+"，"+f.base,45,vars)
	if not f.success:
		return _topic([f],"attempt",place+"拓地","怎样看待这次未果的尝试？",date+"，"+f.base,55,vars)
	# 开销只核算这条年鉴明确追溯的拓地行动。缺任一笔，不报合计。
	var food = 0.0
	var complete = true
	var previous = -1
	for id in f.refs:
		var e = _receipt(entries,context,id,"expand",f.place)
		if not e or e.data.success!=(id==f.id) or e.round>f.year or e.round<previous:
			complete = false
			break
		previous = e.round
		var value = C.Ledger.expansion_food(e.data)
		if value<0:
			complete = false
			break
		food += value
	var rows = [f]
	var parts = []
	if scout:
		var loss = _loss(scout,entries,context)
		if loss:
			rows.push_front(scout)
			vars.loss = loss
			parts.append("%s探%s，折损%s。"%[Synopsis._year(scout.year),place,loss])
	var tries = f.refs.size()
	vars.tries = tries
	var clause = "%s拓地未果，"%Synopsis._times(tries-1) if tries>1 else ""
	parts.append(clause+date+("得地。" if vars.has("loss") else "取得"+place+"。"))
	if complete:
		vars.food = C.num(food)
		parts.append("%s拓地耗粮%s。"%[Synopsis._times(tries),vars.food])
	var event = _receipt(entries,context,f.id,"expand",f.place)
	if event and event.data.success and event.round==f.year:
		var settlers = event.data.get("check",{}).get("settlers",0)
		if settlers>0:
			vars.settlers = settlers
			parts.append("迁入%d人。"%settlers)
	var score = 95 if vars.has("loss") else 80 if tries>1 else 60
	return _topic(rows,"claim",place+"得地","取得%s，算不算得偿所失？"%place,"".join(parts),score,vars)


# 沿用提要已有的分组与连接条件，避免两处对同一事件作不同归并。
static func _from_part(part,facts):
	var rows = part.ids.map(func(id):return facts[id])
	var first = rows.front()
	if first.kind in Synopsis.VITALS:
		var details = {"people":first.people,"losses":rows.any(func(r):return r.kind!="birth")}
		return _topic(rows,"vital",first.people+"人口记录","这些记录足以评定兴衰吗？",part.text,50,details)
	if first.kind=="invest":
		return _topic(rows,"invest",part.title,"投入的成效该怎样判断？",part.text,62)
	if first.has("study"):
		return _topic(rows,"study",part.title,"研究的分量该怎样衡量？",part.text,58)
	if first.kind=="discovery" and rows.back().kind=="effective":
		return _topic(rows,"adoption","农法施行","成果何时才算数？",part.text,85)
	if first.kind=="released" and rows.back().kind=="fall":
		return _topic(rows,"fall","解体与转归","国家解体之后，写到哪里才算完整？",part.text,110,{"count":first.count})
	var kind = first.kind if first.kind in ["famine","discovery","effective","founded","land","feedback","plan"] else "other"
	var score = 90 if first.kind in ["famine","fall"] else 35
	return _topic(rows,kind,part.title,"凭这一笔，可以作何评价？",part.text,score)


static func build(history,entries):
	if not history: return {}
	var facts = {}
	var parent = ""
	var current = history.back()
	for volume in history:
		if volume.parent!=parent or volume.volume!=current.volume or volume.context.world!=current.context.world or volume.context.country!=current.context.country or volume.year>current.year: return {}
		facts = Synopsis.merge(facts,volume.lines)
		parent = volume.id
	var ordered = facts.values()
	ordered.sort_custom(Synopsis._order)
	var list = []
	# 同卷里可以有多地拓垦，逐地出题，保留卷首未选作主线的史事。
	var scouts = {}
	var rest = []
	for f in ordered:
		if f.kind not in Synopsis.FRONTIER:
			rest.append(f)
			continue
		list.append(_frontier(f,scouts.get(f.place,{}),entries,current.context))
		if f.kind=="explore": scouts[f.place] = f
		elif f.kind=="retreat" or f.success: scouts.erase(f.place)
	for part in Synopsis._topics(rest): list.append(_from_part(part,facts))
	list.sort_custom(func(a,b):return a.priority>b.priority if a.priority!=b.priority else a.id<b.id)
	return Manuscript.lock({"edition":current.id,"year":current.year,"country":current.context.country,"topics":list})
