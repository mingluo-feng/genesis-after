extends RefCounted
## 年度史料。只依赖正式工程。collect 只读本国封页与同年快照，project 只接收副本。
const C = preload("res://game/history/chronicle.gd")
const Manuscript = preload("res://text_core/records/manuscript.gd")
const VERSION = "annual-materials-1"


# 只摘取选中年份和国家有权查看的来源。原始地区编号用于关联，显示名最后再替换。
static func collect(world,cid,n):
	if cid not in world.order or n<0 or n>=world.journal.pages.size() or n>=world.history.size(): return {}
	var entries = {}
	for e in world.journal.pages[n].get(cid,[]):
		entries[e.id] = e.duplicate(true)
	if not entries: return {}
	var branch = entries.values().front().branch
	var source = {"world":world.journal.world,"rules":entries.values().front().evidence.version,"country":cid,"year":n,"branch":branch,
		"entries":entries,"frames":{},"names":{}}
	var frame = world.history[n]
	var effects = frame.get("feedback",{})
	for t in effects:
		if frame.owners.get(t)!=cid: continue
		var people = frame.tiles[t].people
		for i in effects[t].size():
			var r = effects[t][i]
			if not ((r.kind=="国家" and r.id==cid) or (r.kind=="种族" and people.get(r.id,0)>0)): continue
			var ref = "frame/%s/%d/feedback/%s/%d"%[branch,n,t.uri_encode(),i]
			source.frames[ref] = {"path":["feedback",t,i],"place":t,"row":r.duplicate(true)}
	# 国家存续规律的输出可能只是请求。是否解体必须另查 fall 封页。
	var events = frame.get("annual",{}).get("foundation",{}).get("events",[])
	for i in events.size():
		var r = events[i]
		if r.get("phase")!="存续" or r.get("actor")!=cid or r.get("tile","")!="": continue
		var ref = "frame/%s/%d/foundation/%d"%[branch,n,i]
		source.frames[ref] = {"path":["annual","foundation","events",i],"place":"","row":r.duplicate(true)}
	if world.journal.reading:
		source.names = world.journal.reading.names.duplicate()
	return source


static func _row(ref,path,kind,domain,place,text,values):
	var id = ref
	if path: id += "#"+JSON.stringify(path)
	return {"id":id,"ref":ref,"path":path,"kind":kind,"domain":domain,
		"place":place,"text":text,"values":values}


static func _event(e,names):
	var d = e.data
	var x = e.evidence.inputs
	var t = d.get("region","")
	var place = names.get(t,t)
	var text = ""
	var values = {}
	var domain = "国家"
	match e.kind:
		"founded":
			values = {"people":d.pop}
			text = "定都%s，初有%d人。"%[place,d.pop]
		"expand","explore":
			values.success = d.success
			if e.kind=="expand":
				text = "取得%s。"%place if d.success else "向%s拓地未成。"%place
				if d.success: values.settlers = C.Ledger.dispatched(d)
			else: text = "探明%s。"%place if d.success else "探索%s未成。"%place
		"retreat": text = "撤出%s。"%place
		"fall":
			values = {"cause":x.get("reason",""),"law":x.get("law",""),"before":x.get("population"),"receipt":e.source}
			text = fall_text(e)
		"settlement":
			domain = "人口"
			var flows = x.get("flows",{})
			values = {"people":d.after.pop,"deaths":flows.get("deaths"),"released":flows.get("released")}
			text = "年末在册%d人。"%d.after.pop
		"growth":
			domain = "人口"
			text = "全国新生%d人。"%d.born
			values = {"count":d.born,"receipt":e.source}
		"famine":
			values = {"short":d.short,"lost":d.lost}
			text = "口粮短缺%s，饥荒减员%d人。"%[C.num(d.short),d.lost]
		_:
			text = C.describe(e)
			values = d.duplicate(true)
	var r = _row(e.id,[],e.kind,domain,t,text,values)
	r.no = C.ref_no(e)
	r.seq = e.seq
	r.scope = "汇总" if e.kind in ["growth","famine","settlement"] else "事件"
	return r


static func fall_text(e):
	var x = e.evidence.inputs
	if x.get("reason")=="civil_rule" and x.get("law"): return "国家因「%s」解体。"%x.law
	if x.get("reason")=="lost_primary": return C.describe(e)
	return "国家解体。"


static func _local(rows,e,names):
	var local = e.evidence.inputs.get("local",{})
	if not local: return
	var released = e.evidence.inputs.get("flows",{}).get("released",0)
	if released>0:
		rows.append(_row(e.id,["evidence","inputs","flows","released"],"released","人口","",
			"%d人转为无主地居民。"%released,{"count":released}))
	var root = ["evidence","inputs","local"]
	for i in local.vitals.size():
		var v = local.vitals[i]
		var kind = "conversion" if v.get("reason")=="entity_country" else v.kind
		var action = {"birth":"新生","conversion":"被实体转化","death":"死亡"}.get(kind,"变动")
		var species = local.names.get(v.species,v.species)
		var line = "%s的%s%s%d人。"%[names.get(v.place,v.place),species,action,v.count]
		rows.append(_row(e.id,root+["vitals",i],kind,"人口",v.place,line,v.duplicate(true)))
	for i in local.routes.size():
		var route = local.routes[i]
		var shown = route.duplicate()
		shown.from = names.get(route.from,route.from)
		shown.to = names.get(route.to,route.to)
		var line = C.Regional.details({"shortages":{},"routes":[shown]})[0]
		var domain = "人口" if route.kind=="migration" else "调粮"
		rows.append(_row(e.id,root+["routes",i],route.kind,domain,route.to,line,route.duplicate(true)))
	for t in local.sites:
		var land = local.sites[t].land
		for key in land:
			var change = {key:land[key]}
			var text = "%s%s。"%[names.get(t,t),C.Regional.land_text(change)]
			rows.append(_row(e.id,root+["sites",t,"land",key],"land","地块",t,text,change))


static func _frame(id,proof,names):
	var v = proof.row
	var t = proof.place
	var feedback = proof.path[0]=="feedback"
	var text = ""
	if feedback:
		var target = v.field+(" → "+v.to if v.to else "")
		text = "%s · %s「%s」%s%s，申请%s，实际%s。"%[
			names.get(t,t),v.source,v.rule,v.op,target,C.num(v.requested),C.num(v.actual)]
		if v.issue: text += v.issue+"。"
	else:
		text = "存续第%d阶段「%s」　%s"%[v.stage,v.rule,v.target]
		if v.has("actual") and v.has("requested"):
			var action = v.get("op","")
			if action=="增减": action = "减少" if v.amount<0 else "增加"
			text += "%s，申请量%s，实际量%s。"%[action,C.num(v.requested),C.num(v.actual)]
		else: text += "，规律输出%s。"%C.num(v.amount)
	var row = _row(id,[],"feedback" if feedback else "foundation","地块" if feedback else "国家",t,text,v.duplicate(true))
	row.scope = "快照"
	return row


static func project(source):
	if not source: return {}
	var rows = {}
	var evidence = {}
	var names = source.names
	var aliases = {}
	for e in source.entries.values():
		if e.world!=source.world or e.country!=source.country or e.branch!=source.branch or e.round!=source.year: return {}
		evidence[e.id] = e.duplicate(true)
		var r = _event(e,names)
		if names.has(r.place): aliases[r.place] = names[r.place]
		for note in e.evidence.get("narrators",{}).values():
			if names.has(note.place): aliases[note.place] = names[note.place]
		rows[r.id] = r
		if e.kind!="settlement": continue
		var details = []
		_local(details,e,names)
		for i in details.size():
			var sub = details[i]
			if names.has(sub.place): aliases[sub.place] = names[sub.place]
			sub.scope = "明细"
			sub.seq = r.seq
			sub.no = r.no+"·"+str(i+1)
			rows[sub.id] = sub
	var index = 0
	for id in source.frames:
		var proof = source.frames[id]
		var f = _frame(id,proof,names)
		if names.has(f.place): aliases[f.place] = names[f.place]
		index += 1
		f.no = "帧·"+str(index)
		f.seq = -1
		rows[f.id] = f
		evidence[id] = proof.duplicate(true)
	var context = {"world":source.world,"branch":source.branch,"country":source.country,
		"year":source.year,"rules":source.rules}
	return Manuscript.lock({"schema":VERSION,"context":context,"rows":rows,"evidence":evidence,"aliases":aliases})
