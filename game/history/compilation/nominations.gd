extends RefCounted
## 仅拆解封存提名。四组基准与逐年编纂共用这一处居民匹配规则。
static func candidate(e):
	var d = e.data
	var x = e.evidence.inputs
	var kind = e.kind
	var line = ""
	match kind:
		"founded": line = "定都%s，初有%d人。"%[d.region,d.pop]
		"fall":
			var law = x.get("law","") if x.get("reason")=="civil_rule" else ""
			line = "国家因「%s」解体。"%law if law else "国家解体。"
		"famine": line = "口粮短缺%s，饥荒减员%d人。"%[String.num(d.short,6).trim_suffix(".0"),d.lost]
		"explore": line = "探明%s。"%d.region if d.success else "探索%s未成。"%d.region
		"expand":
			kind = "claim" if d.success else "repulse"
			line = "取得%s。"%d.region if d.success else "向%s拓地未成。"%d.region
		"retreat": line = "撤出%s。"%d.region
		"settlement": line = "年末在册%d人。"%d.after.pop
		"discovery": line = "农业改良达到%d级。"%d.after
		"effective": line = "农业改良开始生效。"
		"invest":
			if d.stat!="rule": return {}
			line = "统治升至%d级。"%d.after
		"plan": line = "农、工、研分配为%d%%、%d%%、%d%%。"%d.after
		_: return {}
	var row = {"ref":e.id,"year":e.round,"seq":e.seq,"kind":kind,"text":line,"species":[],"nation":[]}
	for note in e.evidence.get("narrators",{}).values():
		if note.species:
			if note.count<=0: continue
			var title = note.name+" · "+note.title
			if kind=="settlement":
				var born = note.topic in ["birth","growth"]
				var vitals = x.local.vitals.filter(func(v):
					return v.kind==("birth" if born else "death") and v.species==note.species and v.place==note.place and v.count==note.count)
				if not vitals: continue
				var action = "新生" if born else "减员"
				title += "（%s%s%d人）"%[note.place,action,note.count]
			row.species.append({"id":note.id,"title":title,"sid":note.species,"name":note.name,"feature":note.title,
				"place":note.place,"count":note.count,"topic":note.topic})
		else:
			row.nation.append({"id":note.id,"title":note.title,"topic":note.topic})
	return row


static func candidates_for(packet):
	var candidates = {}
	var local = {}
	for fact in packet.rows.values():
		if fact.scope=="快照": continue
		if fact.scope=="明细":
			if fact.kind not in ["birth","death","conversion"]: continue
			local.get_or_add(fact.ref,[]).append(fact)
			continue
		var row = candidate(packet.evidence[fact.ref])
		if not row: continue
		row.text = fact.text
		row.id = fact.id
		candidates[fact.id] = row
	for ref in local:
		var aggregate = candidates[ref]
		var notes = aggregate.species
		aggregate.species = []
		for fact in local[ref]:
			candidates[fact.id] = {"id":fact.id,"ref":ref,"seq":fact.seq,"kind":fact.kind,
				"text":fact.text,"year":packet.context.year,"species":[],"nation":[]}
		for note in notes:
			var born = note.topic in ["birth","growth"]
			var matches = local[ref].filter(func(f):
				var v = f.values
				return v.kind==("birth" if born else "death") and v.place==note.place and v.species==note.sid and v.count==note.count)
			if matches.size()==1:
				candidates[matches[0].id].species.append(note)
			elif matches.size()>1:
				# 同族、同地、同数仍可能是两批人。无法定位就保留原提名。
				aggregate.species.append(note)
	return candidates
