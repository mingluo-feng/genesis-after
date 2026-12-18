extends RefCounted
## 地区制战报。只读当年封存的结算与行动，不从当前地图推测历史。


static func world(frame):
	var a = frame.annual
	var people = a.pop_after
	var food = a.food_after
	for c in frame.nations.values():
		people -= c.pop
		food -= c.food
	var line = "世界人口 %d　余粮 %d　收粮 %d　实食 %d　缺粮 %d　调运损耗 %d" % [
		a.pop_after,a.food_after,a.harvest,a.consumed,a.shortage,a.loss]
	if a.get("basis_food",0): line += "　基底增减 %+d"%a.basis_food
	if people or food: line += "\n其中无主地区有 %d 人、%d 粮" % [people,food]
	return line


static func residents(counts):
	var parts = []
	for name in counts:
		if counts[name]: parts.append("%s %d" % [name,counts[name]])
	return "、".join(parts)


static func expansion(d,x):
	var line = "扩张至%s%s%s，花费 %d 粮" % [
		d.region,d.terrain,"成功" if d.success else "未果",d.check.cost.food]
	if d.success:
		if d.check.settlers:
			line += "，境内迁居 %d 人" % d.check.settlers
			if x.has("origin"): line += "（来自%s，%s）" % [x.origin,residents(x.residents)]
		else: line += "，无人迁居"
		var prior = d.after.pop-d.before.pop
		var food = d.after.food-d.before.food+d.check.cost.food
		if prior: line += "，原有居民 %d 人纳入户籍" % prior
		if food: line += "，接收存粮 %d" % food
	return line+"。"


static func retained(accounts):
	var items = []
	for key in ["pop","food"]:
		if accounts.has(key):
			var row = accounts[key]
			items.append("%d %s" % [row.before-row.after,"人" if key == "pop" else "粮"])
	return "当地留下"+"、".join(items)+"。" if items else ""


static func shortage(local):
	var gaps = local.shortages
	if not gaps: return ""
	var worst = gaps.find_key(gaps.values().max())
	if gaps.size() == 1: return "%s缺粮 %d" % [worst,gaps[worst]]
	return "%d 区缺粮，%s缺口最大（%d）" % [gaps.size(),worst,gaps[worst]]


static func headline(entries,receipt):
	var x = receipt.evidence.inputs
	var local = x.local
	if receipt.data.short: return shortage(local)
	if x.flows.arrivals: return "境外迁入 %d 人" % x.flows.arrivals
	if x.flows.departures: return "迁往境外 %d 人" % x.flows.departures
	var claim = null
	var scout = null
	for e in entries:
		match e.kind:
			"discovery": return "农业改良达到 %d 级" % e.data.after
			"retreat": return "撤出"+e.data.region+" · "+e.data.reason
			"expand":
				if e.data.success and (not claim or e.data.check.settlers > claim.check.settlers): claim = e.data
			"explore":
				if not e.data.success: scout = e
	if claim:
		return "取得"+claim.region+("，迁居 %d 人" % claim.check.settlers if claim.check.settlers else "，尚未迁居")
	if scout and scout.evidence.inputs.has("residents"):
		return "探路"+scout.data.region+"，折损"+residents(scout.evidence.inputs.residents)+" 人"
	var largest = null
	for r in local.routes:
		if r.kind == "food_transfer" and (not largest or r.count > largest.count): largest = r
	if largest and largest.count: return "%s向%s送达 %d 粮" % [largest.from,largest.to,largest.count]
	var event = null
	for v in local.vitals:
		if not event or v.count > event.count: event = v
	if event:
		var action = "出生" if event.kind=="birth" else ("转化" if event.reason=="entity_country" else "死亡")
		return "%s · %s%s %d 人" % [event.place,local.names[event.species],action,event.count]
	return ""


static func settlement(e,brief):
	var d = e.data
	var x = e.evidence.inputs
	var f = x.flows
	var local = x.local
	var items = ["收粮 %d" % d.harvest,"实食 %d／需 %d" % [d.eat-d.short,d.eat]]
	if d.short: items.append("缺 %d" % d.short)
	var damage = -e.evidence.accounts.food.flows.get("实体毁粮",0)
	if damage: items.append("实体毁粮 %d"%damage)
	if local.sent: items.append("调粮 %d，送达 %d，损耗 %d" % [local.sent,local.received,x.loss])
	var released = -e.evidence.accounts.food.flows["失去辖地"]
	if released: items.append("无主地留粮 %d" % released)
	items.append("余粮 %d" % d.after.food)
	var people = []
	if x.natural: people.append("自然死亡 %d 人" % x.natural)
	if x.get("entity_conversions"): people.append("实体转化 %d 人"%x.entity_conversions)
	if x.get("storm_deaths"): people.append("实体伤亡 %d 人"%x.storm_deaths)
	if local.internal: people.append("年末境内迁居 %d 人" % local.internal)
	if f.arrivals: people.append("境外迁入 %d 人" % f.arrivals)
	if f.departures: people.append("迁往境外 %d 人" % f.departures)
	if f.released: people.append("转为无主地居民 %d 人" % f.released)
	var line = "，".join(items)+"。"
	if d.short: line += shortage(local)+"。"
	if people: line += "，".join(people)+"。"
	if not brief:
		line += "产矿 %s，农研耗矿 %s，研究 +%s。物料生产 %d，工程耗用 %d，余 %d。" % [
			String.num(d.mined,6),String.num(d.tools+d.study_cost,6),String.num(d.study,6),x.made,x.used,x.materials]
	line += "存矿 %s。" % String.num(d.after.ore,6).trim_suffix(".0")
	if d.limits: line += "、".join(d.limits)+"。"
	return line


static func census(before,after,names):
	var rows = []
	for sid in names:
		var a = before.get(sid,0)
		var b = after.get(sid,0)
		if a or b: rows.append(names[sid]+(" %d → %d" % [a,b] if a != b else " %d" % b))
	return "、".join(rows)


static func land_text(land):
	var changes = []
	for key in land:
		changes.append("%s %+d" % [{"road":"道路","cleared":"开垦","soil":"地力"}[key],land[key]])
	return "、".join(changes)


static func place(local,t):
	var site = local.sites[t]
	var rows = []
	if site.has("basin"):
		var b = site.basin
		rows.append("积水 %d → %d 毫米·格，入海 %d，水深 %.1f 毫米，可耕 %d%%%s" % [
			b.opening,b.closing,b.sea,b.depth,b.arable,"，陆路中断" if b.closed else ""])
	if site.has("logging"):
		var cut = site.logging
		if cut.banned: rows.append("本年禁伐制材")
		elif cut.requested_materials>cut.materials:
			rows.append("林木不足，申请制材 %d 份，实得 %d 份" % [cut.requested_materials,cut.materials])
		rows.append("林木 %d → %d，采伐 %d 制成 %d 份物料，开垦清林 %d" % [cut.opening,cut.closing,cut.wood,cut.materials,cut.clearing])
	var groups = census(site.before,site.after,local.names)
	rows.append(groups if groups else "年初、年末均无人定居")
	for v in local.vitals:
		if v.place != t: continue
		var kind = "出生" if v.kind == "birth" else ("缺粮死亡" if v.reason == "shortage" else "自然死亡")
		if v.reason=="entity_country": kind = "实体转化"
		if v.reason=="wonder": kind = "实体伤亡"
		rows.append("%s%s %d 人" % [local.names[v.species],kind,v.count])
	if site.land: rows.append(land_text(site.land))
	for sid in site.skills:
		rows.append(local.names[sid]+"天赋　"+"、".join(site.skills[sid]))
	if site.national: rows.append("国家技能　"+"、".join(site.national))
	return rows


static func districts(local):
	var lines = []
	for t in local.sites:
		var site = local.sites[t]
		var heading = "%s　收粮 %d，实食 %d" % [t,site.harvest,site.consumed]
		if site.short: heading += "，缺粮 %d" % site.short
		lines.append(heading+"\n"+"\n".join(place(local,t)))
	return lines


# 旁注只改写已封存的事实，不把叙事天赋当作事件成因。
static func _voice(v,e):
	var d = e.data
	match v.id:
		"hearth_names": return "%s的家谱又续了一页，添了 %d 个名字。" % [v.place,v.count]
		"birth_song": return "%s又唱起迎生谣，迎来 %d 个孩子。" % [v.place,v.count]
		"leaf_years":
			if v.topic == "growth": return "%s新叶初生，族中添了 %d 人。" % [v.place,v.count]
			return "%s落叶，族中少了 %d 人。" % [v.place,v.count]
		"grudge_book":
			if e.kind == "explore": return "从%s去%s，折损 %d 人。责任一栏留白。" % [v.place,d.region,v.count]
			return "%s账上记下 %d 名亡者，未列仇家。" % [v.place,v.count]
		"hidden_roll":
			if e.kind == "explore": return "自%s往%s探路，%d 人未归。姓名从略。" % [v.place,d.region,v.count]
			return "%s，%s %d 人。姓名从略。" % [v.place,"新生" if v.topic == "birth" else "亡故",v.count]
		"echo_sign":
			if e.kind == "explore": return "（・_・ ）　从%s去%s探路，少了 %d 人，符号也少了一笔。" % [v.place,d.region,v.count]
			return "（・_・ ）　%s少了 %d 人，符号也少了一笔。" % [v.place,v.count]
		"road_chant": return "唱过%s，唱到%s，同行的族人有 %d 个。" % [v.place,d.region,v.count]
		"home_tales": return "从%s出发，%d 人在%s安家。" % [v.place,v.count,d.region]
		"tide_marks": return "从%s向%s探路，潮水退去，少了 %d 名同行者。" % [v.place,d.region,v.count]
	return ""


static func _national_note(v,e):
	var d = e.data
	var values = {}
	match v.topic:
		"explore": values = {"地区":d.region,"地形":d.terrain,"结果":"探明" if d.success else "未探明"}
		"claim": values = {"地区":d.region,"辖区":int(d.after.land)}
		"rule","discovery": values = {"等级":int(d.after)}
		"study": values = {"研究":String.num(d.study,6)}
		"allocation":
			values["分配"] = "产业分配为"+preload("chronicle.gd").allocation(d,d.after) if d.has("sectors") else "农工研分配为 %d／%d／%d" % d.after
		"stores","famine": values = {"余粮":int(d.after.food),"缺粮":int(d.short)}
		"transfer":
			for route in e.evidence.inputs.local.get("routes",[]):
				if route.kind=="food_transfer":
					values = {"起点":route.from,"终点":route.to,"数量":int(route.count)}
					break
	if not values: return ""
	return v.pattern.format(values)


static func _notes(e,seen):
	var rows = []
	for key in e.evidence.get("narrators",{}):
		if seen.has(key): continue
		var v = e.evidence.narrators[key]
		var text = _voice(v,e) if v.species else _national_note(v,e)
		if not text: continue
		seen[key] = true
		var owner = v.name+" · " if v.species else ""
		rows.append({"key":key,"title":owner+v.title,"text":text,"note":v})
	return rows


static func _covered(lines,id,sid,voice_id):
	return lines.any(func(line): return id in line.refs and line.species==sid and line.trait==voice_id)


static func notes(e,seen,lines=[]):
	var notes_text = []
	for row in _notes(e,seen):
		var in_lead = _covered(lines,e.id,row.note.species,row.note.id)
		notes_text.append("「"+row.title+"」"+("见本年导语。" if in_lead else row.text))
	return "\n".join(notes_text)


# 与当年战报共用去重顺序。只摘录实际刊出的种族旁注，不从今日居民或技能反推。
static func history_notes(pages,cid,first,last,format_date):
	var selected = {}
	var scouting = {}
	var closing = null
	for n in range(first,last+1):
		var seen = {}
		for e in pages[n][cid]:
			if n == last and e.kind == "settlement": closing = e
			if e.kind == "expand" and e.data.success and scouting.has(e.data.region):
				for row in scouting[e.data.region]:
					# 同一地第一次取得时才接续探路旧事，不把后来接管写作当年的迁居。
					var prior = selected[row.key]
					if prior.has("claim"): continue
					row.claim = e
					selected[row.key] = row
				scouting.erase(e.data.region)
			if not e.evidence.has("narrators"): continue
			for row in _notes(e,seen):
				if not row.note.species: continue
				row.event = e
				var prior = selected.get(row.key)
				if not prior or (not prior.has("claim") and row.note.count > prior.note.count):
					selected[row.key] = row
				if e.kind == "explore":
					scouting.get_or_add(e.data.region,[]).append(row)
	var rows = selected.values()
	rows.sort_custom(func(a,b): return a.event.round < b.event.round)
	return rows.map(func(row): return _history_note(row,closing,format_date))


static func _history_note(row,closing,format_date):
	var v = row.note
	var e = row.event
	var text = format_date.call(e.round)+"，"+row.text
	var opening = text
	var refs = [e.id]
	if row.has("claim"):
		var claim = row.claim
		var settlers = claim.evidence.inputs.get("residents",{})
		var total = claim.data.check.settlers
		text += format_date.call(claim.round)+"，"+claim.data.region+"归入版图"
		if total:
			if settlers.get(v.name) == total:
				text += "，迁入的 %d 人都是%s" % [total,v.name]
			else:
				text += "，迁入 %d 人" % total
				if settlers.has(v.name) and settlers.values().reduce(func(a,b): return a+b,0) == total:
					text += "，其中%s %d 人" % [v.name,settlers[v.name]]
		text += "。"
		refs.append(claim.id)
	elif e.kind != "explore" and closing and e.round < closing.round:
		var place = e.data.region if e.kind == "expand" else v.place
		var site = closing.evidence.inputs.get("local",{}).get("sites",{}).get(place)
		if site:
			var count = site.after.get(v.species,0)
			text += "至%s末，" % format_date.call(closing.round)
			text += "定居%s的%s共有 %d 人。" % [place,v.name,count] if count else "%s已无%s定居。" % [place,v.name]
			refs.append(closing.id)
	return {"title":row.title,"text":text,"refs":refs,"continuation":text.trim_prefix(opening),
		"species":v.species,"trait":v.id}


# 保留完整旁注供导出与查证。正文已经讲过的那一笔，在阅读页只补后续。
static func reading_notes(volume):
	var lines = volume.get("species_lines",[])
	var result = []
	for note in volume.species_notes:
		var display = note.duplicate()
		if _covered(lines,note.refs.front(),note.species,note.trait):
			display.text = note.continuation if note.continuation else "见本篇正文。"
		result.append(display)
	return result


static func details(local):
	var lines = []
	for t in local.shortages:
		lines.append("%s缺粮 %d。" % [t,local.shortages[t]])
	for r in local.routes:
		var path = "%s → %s　" % [r.from,r.to]
		if r.kind == "food_transfer":
			lines.append(path+"发粮 %d，送达 %d，损耗 %d。" % [r.count+r.loss,r.count,r.loss])
		else:
			lines.append(path+"%s%s %d 人。" % [r.species,"流民安置" if r.get("refuge",false) else "迁居",r.count])
	return lines
