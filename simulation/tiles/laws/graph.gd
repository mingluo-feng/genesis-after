extends RefCounted
## 对象名、关系三元组是稳定身份。图纸保留在包内，快照只记录实际存在的对象和边。
const OPS = ["产生","消亡","建立","断开"]
var templates = {}
var edges = {}
var initial_links = {}
var conserved = []


static func key(edge):
	return JSON.stringify([edge.name,edge.from,edge.to])


static func identity(edge):
	return {"name":edge.name,"from":edge.from,"to":edge.to}


func register(edge):
	var id = key(edge)
	edges[id] = identity(edge)
	if edge.get("start",true): initial_links[id] = true


func problem(e,r):
	if e.size()!=2: return "结构作用需要一个目标"
	if e.op in ["产生","消亡"]:
		if e.op=="消亡" and e.has("role"):
			if r.via=="世界" or (e.role!="A" and (e.role!="B" or r.via=="自身")): return "没有这个参与对象"
		elif not templates.has(e.get("target")): return "请选择已定义的对象"
	elif not e.has("edge"):
		return "缺少目标关系"
	elif e.edge==null:
		if r.via in ["自身","世界"]: return "请先指定目标关系"
	elif not e.edge is Dictionary or e.edge.size()!=3 or not e.edge.has_all(["name","from","to"]) or not edges.has(key(e.edge)):
		return "请选择已定义的有向关系"
	return ""


static func eligible(m,frame):
	if m.rule.via=="世界": return true
	if not frame.state.has(m.pair.A) or not frame.state.has(m.pair.B): return false
	if m.rule.via=="自身": return true
	return frame.links.has(m.edge)!=m.rule.get("unlinked",false)


static func request(pending,m,e):
	var id
	if e.op in ["产生","消亡"]:
		id = e.target if e.has("target") else m.pair[e.role]
	else:
		id = key(e.edge) if e.edge!=null else m.edge
	# 相同操作只提交一次，保留共同触发的规律名称。
	var group = pending[e.op]
	if not group.has(id): group[id] = []
	if m.rule.name not in group[id]: group[id].append(m.rule.name)


static func _record(events,rules,op,target,reason=""):
	events.append({"rule":"、".join(rules),"rules":rules.duplicate(),"op":op,"target":target,"reason":reason})


static func caption(edge):
	return edge.from+" → "+edge.to+" · "+edge.name


func resolve(frame,after,pending,events):
	var links = frame.links.duplicate()
	var removed = {}
	for name in pending["消亡"]:
		if not after.has(name): continue
		var reason = ""
		for f in conserved:
			if after[name].get(f,0)>0:
				reason = "仍有守恒量「"+f+"」，请先转走"
				break
		_record(events,pending["消亡"][name],"消亡",name,reason)
		if reason: continue
		after.erase(name)
		removed[name] = true
	for name in pending["产生"]:
		if pending["消亡"].has(name):
			_record(events,pending["产生"][name],"产生",name,"同一期消亡优先")
			continue
		if after.has(name): continue
		var values = templates[name].duplicate()
		for f in conserved: values.erase(f)
		after[name] = values
		_record(events,pending["产生"][name],"产生",name)
	var ids = links.keys()
	ids.sort()
	for id in ids:
		var edge = edges[id]
		var source = pending["断开"].get(id,[])
		if not source:
			if removed.has(edge.from): source = pending["消亡"][edge.from]
			elif removed.has(edge.to): source = pending["消亡"][edge.to]
			else: continue
		links.erase(id)
		_record(events,source,"断开",caption(edge))
	for id in pending["建立"]:
		var edge = edges[id]
		var reason = ""
		if pending["断开"].has(id): reason = "同一期断开优先"
		elif not after.has(edge.from) or not after.has(edge.to): reason = "端点尚不存在"
		elif links.has(id): continue
		else: links[id] = true
		_record(events,pending["建立"][id],"建立",caption(edge),reason)
	return links
