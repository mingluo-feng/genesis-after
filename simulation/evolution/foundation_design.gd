extends RefCounted
## 把具名动作展开到调用规律的同一批次。始终保留定义和调用点，禁止递归。
const R = preload("rules.gd")
const Live = preload("live.gd")
const OPS = ["产生","消亡","建立","断开"]
const TYPES = {"国家":["country","country"],"种族":["species","species"],"对象":["site","site"],
	"服务国家":["site","country"],"服务种族":["site","species"]}
const KINDS = {"国家":"country","种族":"species","对象":"site"}


static func fail(issue):
	return {"ok":false,"error":issue}


static func describe(e,hosts):
	var ref = e.target
	var label = ""
	if ref.size()==2:
		label = hosts.get(ref[0],{}).get(ref[1],ref[1])
		if e.get("tile",""): label = e.tile+" · "+label
		if e.has("people"): label+="　%d 人" % e.people
		elif ref[0]=="species" and e.actual: label+="　%d 人" % e.actual
	else:
		label = "%s　%s → %s" % [ref[0],hosts.get(ref[1][0],{}).get(ref[1][1],ref[1][1]),
			hosts.get(ref[2][0],{}).get(ref[2][1],ref[2][1])]
	var prefix = "连带" if e.implicit else ("" if e.actual else "未")
	return prefix+e.op+"　"+label+(" · "+e.reason if e.reason else "")


static func edge_ref(edge):
	var kinds = TYPES[edge[1]]
	return [edge[0],[kinds[0],edge[2]],[kinds[1],edge[3]]]


static func graph(pack,hosts,bindings):
	var objects = pack.get("对象",{})
	var waiting = pack.get("待建国家",[])
	if not objects is Dictionary or objects.size()>512 or not waiting is Array:
		return fail("对象图纸限 512 项，待建国家应为编号列表")
	var dormant = {}
	for id in waiting:
		if not R._id(id) or not hosts.get("country",{}).has(id) or dormant.has(id): return fail("待建国家无效或重复")
		dormant[id] = true
	if waiting and waiting.size()>=hosts.country.size(): return fail("请保留至少一个开局国家")
	var start = {"objects":[],"links":[]}
	var tables = hosts.merged({"site":objects},true)
	for id in objects:
		if not R._id(id) or not objects[id] is bool: return fail("独立对象名称或开局状态无效")
		if objects[id]: start.objects.append(["site",id])
	var declared = []
	var seen = {}
	for edge in pack["关系"]:
		if not edge is Array or edge.size() not in [4,5] or not R._id(edge[0]) or not TYPES.has(edge[1]) or (edge.size()==5 and not edge[4] is bool):
			return fail("请检查关系名称、类型、起点、终点和开局状态")
		var ref = edge_ref(edge)
		var enabled = edge.size()==4 or edge[4]
		if ref[1]==ref[2] or seen.has(ref): return fail("端点相同或关系重复 · "+str(edge))
		for point in [ref[1],ref[2]]:
			if not tables.get(point[0],{}).has(point[1]): return fail("关系端点不存在 · "+str(point))
			if enabled and ((point[0]=="site" and not objects[point[1]]) or (point[0]=="country" and dormant.has(point[1]))):
				return fail("关系端点未在场，请取消开局建立 · "+edge[0])
		if edge[1].begins_with("服务") and bindings.get("traits",{}).get(edge[0],{}).get("kind")!=ref[2][0]:
			return fail("服务关系须选择目标类别的特性 · "+edge[0])
		seen[ref] = true
		declared.append(ref)
		if enabled: start.links.append(ref)
	return {"ok":true,"start":start,"declared":declared,"waiting":dormant,"objects":objects.duplicate()}


static func effective(hosts,pack,graph,tick):
	var effective_pack = pack.duplicate(true)
	var providers = {}
	for edge in graph.links:
		if edge[1][0]!="site" or edge[2][0]=="site": continue
		var ref = edge[2]
		effective_pack.bindings.append({"kind":ref[0],"id":ref[1],"trait_id":edge[0],"start":tick})
		providers[[ref,edge[0]]] = edge[1][1]
	var result = Live.compile_for(hosts,effective_pack)
	if result.ok: result.providers = providers
	return result


static func expand(pack,phases):
	var actions = pack.get("组合动作",{})
	if not actions is Dictionary or actions.size()>64: return fail("组合动作上限为 64 项")
	var rows = []
	var used = {}
	for name in actions:
		var action = actions[name]
		if not R._id(name) or not R._shape(action,["环节","步骤"]) or not phases.has(action["环节"]) or not action["步骤"] is Array or action["步骤"].size() not in range(1,9):
			return fail("组合动作需要有效环节和 1 至 8 项操作 · "+str(name))
		for step in action["步骤"]:
			if not R._shape(step,["目标","公式"],["操作","来源","倍率","记录"]): return fail("动作步骤无效或嵌套调用 · "+name)
	var names = pack["规律"].keys()
	names.sort()
	for id in names:
		var row = pack["规律"][id]
		if not row is Dictionary: return fail("规律格式错误 · "+id)
		if not row.has("动作"):
			rows.append({"id":id,"row":row})
			continue
		var name = row["动作"]
		if not R._shape(row,["动作","群","环节"],["特性","关系","阶段","条件","周期","发起者","未连接"]) or not actions.has(name) or actions[name]["环节"]!=row["环节"]:
			return fail("组合动作不存在、环节不符或调用混入其他操作 · "+id)
		used[name] = true
		_append(rows,id,row,actions[name],false)
	# 未引用的动作也须通过公式和目标检查。沿关系读取的步骤用同类声明检查字段。
	for name in actions:
		if used.has(name): continue
		var phase = actions[name]["环节"]
		var header = {"动作":name,"环节":phase,"群":""}
		if phase!="选址":
			for edge in pack["关系"]:
				if edge[1]==phases[phase]:
					header["关系"]=edge[0]
					break
		_append(rows,name,header,actions[name],true)
	return {"ok":true,"rows":rows}


static func _append(rows,id,row,action,unused):
	var header = row.duplicate()
	header.erase("动作")
	var number = 0
	for step in action["步骤"]:
		number+=1
		rows.append({"id":id,"row":header.merged(step),"action":row["动作"],"step":number,"unused":unused})


static func target_problem(op,target,phase,via,hosts,design):
	if phase=="选址": return "选址不得改变对象或关系"
	if op in ["产生","消亡"]:
		if not target is Array or target.size()!=2 or not KINDS.has(target[0]): return "请指定对象类别和编号"
		if target[0]=="对象":
			if not design.objects.has(target[1]): return "没有这个独立对象图纸"
		else:
			if phase!=("生死" if target[0]=="种族" else "存续"): return "种族生命周期限生死环节，国家生命周期限存续环节"
			if target[1]=="自身" and op=="消亡": return ""
			if target[0]=="国家" and op=="产生" and not design.waiting.has(target[1]): return "产生国家须先设为待建国家"
			if not hosts.get(KINDS[target[0]],{}).has(target[1]): return "目标未登记"
		return ""
	if target is String and target=="本关系": return "" if via else "请指定参与关系"
	if not target is Array or target.size()!=4 or not TYPES.has(target[1]) or edge_ref(target) not in design.declared:
		return "目标关系未定义"
	return ""


static func ref_for(rule,kind,id,peer):
	var item = rule.target
	if rule.op in ["产生","消亡"]:
		return [KINDS[item[0]],id if item[1]=="自身" and item[0]!="对象" else item[1]]
	if item is String: return [rule.via,[kind,id],[kind,peer]]
	return edge_ref(item)
