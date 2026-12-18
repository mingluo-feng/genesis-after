extends RefCounted
## 封存记录 → 中性底稿 → 种族混写。国家译笔返回后按同一份传稿核对原句。
const Manuscript = preload("res://text_core/records/manuscript.gd")
const Mix = preload("res://text_core/records/mix.gd")
var plan = []
var neutral
var annual
var candidates = []
var census = []
var population = {}
var names = {}
var total = 0
var country


func _init(packet,reader):
	neutral = packet
	annual = neutral.base.kind=="年报"
	country = reader
	if not annual:
		census = neutral.sources.census
		for id in census:
			var after = neutral.facts.population[id]
			for sid in after:
				var count = after[sid]
				if count<=0: continue
				names[sid] = neutral.facts.names[sid]
				population[sid] = population.get(sid,0)+count
				total += count
		plan = Manuscript.lock(Mix.history(neutral,population,total))
	_collect()
	Manuscript.lock(candidates)


func _collect():
	# 每种特性选一条代表性史料。只在同一主题内比较人数，不用全国多数族替代当事族。
	var best = {}
	for id in neutral.facts.participants:
		var e = neutral.facts.participants[id]
		var section = _section(id,e.kind)
		if section<0: continue
		for v in e.groups:
			if v.count<=0: continue
			if annual and not _matches(e,v): continue
			if not annual and not population.has(v.species): continue
			var line = _sentence(e,v)
			if not line: continue
			var key = v.species+"/"+v.id
			if best.has(key) and best[key].count>=v.count: continue
			var date = neutral.base.get("receipt_dates",{}).get(e.year,"第%d年"%e.year)
			best[key] = {"species":v.species,"title":v.name+" · "+v.title,"trait":v.id,
				"count":v.count,"weight":v.count if annual else population[v.species],
				"ref":id,"section":section,"year":e.year,"line":line if annual else date+"，"+line}
	candidates = best.values()
	candidates.sort_custom(func(a,b):
		if a.weight!=b.weight: return a.weight>b.weight
		return a.ref+a.trait+a.species < b.ref+b.trait+b.species)


func _section(id,kind):
	if annual:
		if id==neutral.sources.anchor: return 0
		if kind=="settlement" and neutral.sources.origin==id: return 0
		if kind==neutral.facts.anchor_kind and kind in ["explore","expand"] and id in neutral.sources.base: return 0
	else:
		for i in neutral.base.passages.size():
			if neutral.base.has("entity_story") and neutral.base.passages[i].text==neutral.base.entity_story.base: continue
			if id in neutral.base.passages[i].sources: return i
	return -1


func _matches(e,v):
	var topic = neutral.facts.summary.get("史事","")
	match e.kind:
		"explore": return topic=="scout_loss" and e.get("success")==false
		"expand": return e.get("success")==true and topic in ["claim","multiple","exchange","one_each"]
		"settlement":
			if topic in ["growth","recover","population_peak","one_each"]:
				return v.topic in ["growth","birth"]
			if topic in ["famine","last_ration"] and v.topic=="loss":
				return e.vitals.any(func(x):
					return x.kind=="death" and x.reason=="shortage" and x.species==v.species and x.place==v.place and x.count==v.count)
	return false


static func _sentence(e,v):
	var destination = e.region
	match v.id:
		"tide_marks": return "从%s往%s探路的%s，退潮时少了%d名同行者。"%[v.place,destination,v.name,v.count]
		"hearth_names": return "%s的%s在炉边续写家谱，添上了%d个新生儿的名字。"%[v.place,v.name,v.count]
		"birth_song": return "%s的%s唱起迎生谣，迎来%d个孩子。"%[v.place,v.name,v.count]
		"home_tales": return "%d名%s从故乡%s出发，在%s安家。"%[v.count,v.name,v.place,destination]
		"road_chant": return "%d名%s把%s和%s一前一后唱进了迁营长歌。"%[v.count,v.name,v.place,destination]
		"leaf_years":
			if e.kind=="explore": return "从%s往%s探路的%s折损%d人，林下又落一季叶。"%[v.place,destination,v.name,v.count]
			if v.topic=="growth": return "%s新叶初生，%s添了%d人。"%[v.place,v.name,v.count]
			return "%s落叶，%s少了%d人。"%[v.place,v.name,v.count]
		"grudge_book":
			if e.kind=="explore": return "%s的%s记下前往%s探路的%d名未归者，责任一栏留白。"%[v.place,v.name,destination,v.count]
			return "%s的%s把%d名亡者记进旧账，责任一栏留白。"%[v.place,v.name,v.count]
		"hidden_roll":
			if e.kind=="explore": return "从%s去%s探路的%s，有%d人没回来。名册只报数，别追问名字。"%[v.place,destination,v.name,v.count]
			if v.topic=="birth": return "%s的%s添了%d个孩子。名册上只填人数，名字就不贴了。"%[v.place,v.name,v.count]
			return "%s的%s有%d人过世了。名册上留个空，别追问是谁。"%[v.place,v.name,v.count]
		"echo_sign":
			if e.kind=="explore": return "从%s往%s探路，%s少了%d人，符号也缺了一笔。"%[v.place,destination,v.name,v.count]
			return "（・_・ ）%s的%s少了%d人，合写的符号也缺了一笔。"%[v.place,v.name,v.count]
	return ""


# 为已知国家句式做局部适配。只替代同一次探路的完整损失句，保留国家称谓、人数和收尾。
func _loss_slot(packet,text,skill):
	var facts = packet.facts.summary
	if not annual or facts.get("史事")!="scout_loss": return ""
	var count = 0
	var lines = ""
	for sentence in packet.species.keep:
		if text.contains(sentence.text): return ""
		count += sentence.count
		lines += sentence.text
	if facts.get("损失")!=count: return ""
	var slot = {
		"forum_voice":"这回出去探路折了%d个。",
		"face_voice":"少了%d个。",
		"port_voice":"探路折%d人，"
	}.get(skill,"")
	if not slot: return ""
	slot = slot%count
	if text.count(slot)!=1: return ""
	return text.replace(slot,lines)


func _choices(index):
	if index>=0: return [candidates[index]] if index<candidates.size() else []
	var selected = {}
	# 同一批人可能触发多种特性，每族只取一笔，防止重复计算折损。
	for c in candidates:
		if selected.has(c.species): continue
		if not annual and not plan.any(func(s): return s.species==c.species and s.trait==c.trait): continue
		selected[c.species] = c
	return selected.values()


func draft(index=-1):
	return Manuscript.revise(neutral,_choices(index),plan if index<0 else [])


func finish(packet,translated):
	var result = {"packet":packet,"final":translated.text,"status":"未触发","skill":translated.get("skill",""),
		"extra":translated.get("record",{}).get("fields",{}).get("附段","")}
	if packet.species.keep: _preserve(result,translated.pen)
	elif packet.species.plan: result.status = "按人口分配口吻，本篇没有相应的保留句"
	if packet.base.has("entity_story"): _national_entity(result)
	translated.direct = translated.text
	translated.text = result.final
	translated.status = result.status
	translated.packet = packet
	if translated.has("record"): translated.record.text = result.final
	return translated


# 实体事实属于记录国。译笔漏写时按原段补入，不占用种族句、参与人数或人口权重。
func _national_entity(result):
	var base = result.packet.base
	var part = base.entity_story
	var text = result.final.replace(part.base,part.styled)
	var parts = text.split("\n\n")
	var offset = int("卷题" in result.extra)
	var index = 0 if annual else offset+base.passages.find_custom(func(p): return p.text==part.base)
	var aligned = annual or parts.size()==base.passages.size()+offset+int("回帖" in result.extra)
	if not aligned or text.count(part.styled)>1 or (not annual and part.styled in text and part.styled not in parts[index]):
		result.final = result.packet.species.text.replace(part.base,part.styled)
		result.status = "实体记录重复或段落无法对齐，按原段保留事实"
	elif part.styled in text:
		result.final = text
	elif annual:
		result.final = text+("" if text.ends_with("。") else "\n")+part.styled
	else:
		parts[index] = part.styled
		result.final = "\n\n".join(parts)


func _preserve(result,pen):
	if not pen:
		result.status = "国家译笔未接题，沿用种族稿"
		return
	var keep = result.packet.species.keep
	var missing = []
	var parts = result.final.split("\n\n")
	var extra = result.get("extra","")
	var offset = int("卷题" in extra)
	var body_size = parts.size()-offset-int("回帖" in extra)
	for sentence in keep:
		var occurrences = result.final.count(sentence.text)
		if occurrences>1 or (not annual and (body_size!=result.packet.base.passages.size() or
				(occurrences==1 and not parts[offset+sentence.section].contains(sentence.text)))):
			result.final = result.packet.species.text
			result.status = "原句重复或段落无法对齐，回退到种族稿"
			return
		if not occurrences: missing.append(sentence)
	if not missing:
		result.status = "国家译笔保留了全部 %d 句"%keep.size()
		return
	var adapted = _loss_slot(result.packet,result.final,result.get("skill",""))
	if adapted:
		result.final = adapted
		result.status = "用种族句替换同一笔探路损失，保留国家译文的其余部分"
		return
	for sentence in missing:
		var segment = parts[offset+sentence.section]
		parts[offset+sentence.section] += ("" if segment.ends_with("。") else "\n")+sentence.text
	result.final = "\n\n".join(parts)
	result.status = "译笔直接保留 %d 句，按原段补入 %d 句"%[keep.size()-missing.size(),missing.size()]
