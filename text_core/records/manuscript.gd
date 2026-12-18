extends RefCounted
## 游戏与研究台共用。每次修订只生成新的种族稿和出处索引，共用同一份只读底稿与事实。

static func lock(value):
	# make_read_only 只锁当前容器。调用者只传新建的数据或深拷贝，不锁世界和测试台原件。
	if value is Dictionary or value is Array:
		if value.is_read_only(): return value
		for key in value:
			lock(value[key] if value is Dictionary else key)
		value.make_read_only()
	return value


static func attach(article,pages,cid):
	# 只在有种族文风的实录上增加传稿。旧回放和纯中性底稿沿用原接口。
	var entries = {}
	var voiced = false
	for n in range(article.first,article.year+1):
		for e in pages[n][cid]:
			entries[e.id] = e
			if not voiced and e.evidence.has("narrators"):
				voiced = e.evidence.narrators.values().any(func(v): return not v.species.is_empty())
	if voiced or article.has("entity_story"):
		article.manuscript = start(article,entries)
	return article


static func start(article,entries,scene={}):
	var participants = {}
	var styles = {}
	var population = {}
	var names = {}
	var used = {}
	for id in article.refs: used[id] = true
	var anchor = entries.get(article.get("anchor",""))
	if anchor:
		used[anchor.id] = true
		if anchor.source: used[anchor.source] = true
	for e in entries.values():
		var voices = e.evidence.get("narrators",{}).values().filter(func(v): return not v.species.is_empty())
		if article.kind!="年报" and voices:
			styles[e.id] = voices.map(func(v): return {"species":v.species,"title":v.title,"trait":v.id,"ref":e.id})
		if voices and used.has(e.id):
			var event = {"year":e.round,"kind":e.kind,"region":e.data.get("region",""),
				"groups":voices.duplicate(true)}
			if e.data.has("success"): event.success = e.data.success
			if e.kind=="settlement":
				event.vitals = e.evidence.inputs.get("local",{}).get("vitals",[]).duplicate(true)
			participants[e.id] = event
		if article.kind!="年报" and e.kind=="settlement" and e.evidence.inputs.get("local"):
			population[e.id] = e.evidence.inputs.local.after.duplicate(true)
			for sid in population[e.id]:
				names[sid] = e.evidence.inputs.local.names.get(sid,sid)
	var base = article.duplicate()
	base.erase("manuscript")
	base = base.duplicate(true)
	var summary = base.facts
	base.erase("facts")
	base.erase("anchor")
	base.erase("refs")
	if summary.has("段落"):
		base.sections = summary["段落"]
		summary.erase("段落")
	var facts = {"summary":summary,"participants":participants,"population":population,"names":names,"styles":styles,
		"anchor_kind":anchor.kind if anchor else "",
		"territory":scene.get("evidence",[]).duplicate(true)}
	var sources = {"base":article.refs.duplicate(),"anchor":article.get("anchor",""),
		"origin":anchor.source if anchor else "",
		"species":[],"styles":[],"participants":participants.keys(),"census":population.keys(),"context":scene.get("refs",[]).duplicate(),
		"outside":[]}
	sources.outside = _references(sources).filter(func(id): return not entries.has(id))
	return lock({"facts":facts,"base":base,"species":{"text":article.text,"keep":[],"plan":[]},"sources":sources})


static func revise(packet,choices,plan):
	if not choices and not plan: return packet
	var original = packet.base
	var facts = packet.facts.summary
	var text = original.text
	var keep = []
	var refs = {}
	var styles = {}
	var count = 0
	for chosen in choices:
		keep.append({"text":chosen.line,"section":chosen.section,"year":chosen.year,"trait":chosen.trait,
			"species":chosen.species,"count":chosen.count,"refs":[chosen.ref]})
		refs[chosen.ref] = true
		count += chosen.count
	if original.kind=="年报":
		var line = "".join(keep.map(func(s): return s.text))
		var loss = facts.get("损失",0)
		var prefix = "外出探路折损%d人。"%loss
		if facts.get("史事")=="scout_loss" and loss==count and text.begins_with(prefix):
			text = line+text.trim_prefix(prefix)
		else:
			text += line
	else:
		var parts = original.passages.map(func(p): return p.text)
		# 倒序替换，避免前面的改写改变后续史事在底稿中的偏移量。
		for i in range(plan.size()-1,-1,-1):
			var slot = plan[i]
			if not slot.trait: continue
			styles[slot.refs[0]] = true
			var body = parts[slot.section]
			parts[slot.section] = body.left(slot.start)+slot.text+body.substr(slot.start+slot.original.length())
		for line in keep:
			if not parts[line.section].ends_with("。"): parts[line.section] += "。"
			parts[line.section] += line.text
		text = "\n\n".join(parts)
	var sources = packet.sources.merged({"species":refs.keys(),"styles":styles.keys()},true)
	return lock({"facts":packet.facts,"base":original,"species":{"text":text,"keep":keep,"plan":plan},"sources":sources})


static func references(packet):
	return _references(packet.sources)


static func _references(sources):
	var ids = {}
	for group in ["base","species","styles","participants","census","context"]:
		for id in sources[group]: ids[id] = true
	for id in [sources.anchor,sources.origin]:
		if id: ids[id] = true
	return ids.keys()


static func for_pen(packet):
	# 仅在适配旧译笔时构造段落列表。主记录的事实里不会出现改写后的句子。
	var row = packet.base.duplicate()
	row.refs = packet.sources.base
	if packet.sources.anchor: row.anchor = packet.sources.anchor
	row.text = packet.species.text
	row.facts = packet.facts.summary.duplicate()
	row.facts["传稿"] = packet
	var sections = packet.base.get("sections",[]).duplicate(true)
	if row.has("sections"):
		row.erase("sections")
		row.facts["段落"] = sections
	for slot in packet.species.plan:
		if slot.has("pen_text"):
			var item = sections[slot.section][slot.item]
			item.text = slot.pen_text
			# 重写整句时也能沿用分给这条史事的口吻，不从国名或地名猜种族。
			item.trait = slot.trait
	if packet.species.keep:
		row.facts["种族句"] = packet.species.keep[0]
		row.facts["种族句列表"] = packet.species.keep
	for sentence in packet.species.keep:
		if sentence.section<sections.size():
			sections[sentence.section].append({"topic":"species","text":sentence.text,
				"first":sentence.year,"year":sentence.year})
	return lock(row)


static func check_lines(packet,direct,final_text):
	var checks = []
	for sentence in packet.species.keep:
		checks.append({"text":sentence.text,"refs":sentence.refs,"species":sentence.species,"section":sentence.section,
			"direct":direct.count(sentence.text),"final":final_text.count(sentence.text)})
	return checks
