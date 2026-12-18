extends RefCounted
## 只从传入的封页与定义取值，未触及的空基准不会写入对象。
const Pack = preload("res://simulation/genesis/package.gd")
const KINDS = {"world":"世界","country":"国家","species":"种族","tile":"地块","entity":"实体","relation":"关系"}

static func label(p,key):
	var name_text = p.defs[key].name
	for other in p.defs:
		if key!=other and p.defs[other].name==name_text: return name_text+"·"+key.left(6)
	return name_text

static func value(x):
	if x==null: return "无"
	if x is bool: return "真" if x else "假"
	if x is String: return "“"+x+"”"
	return str(int(x)) if x==floor(x) and abs(x)<9e15 else str(x)

static func title_for(key,h):
	var label_text = h.get("name",h.get("edge",KINDS[h.kind]))
	if key=="world": return "世界"
	return label_text+" · "+key.trim_prefix(h.kind+"/").left(18)

static func inspect(p,state,report,key):
	var lines = []
	if report.get("error",""): lines.append("本年未提交　"+report.error)
	var h = state.get("objects",{}).get(key,{})
	if h:
		lines.append(title_for(key,h)+"　·　时刻 "+str(int(state.time)))
		if h.kind=="relation": lines.append(h.from.left(18)+" → "+h.edge+" → "+h.to.left(18))
		var known = {}
		var traits = []
		for id in h.traits:
			traits.append(p.traits[id].get("name","特性")+"·"+id.left(6))
			for attr in p.traits[id].get("attrs",[]): known[attr] = true
		if traits: lines.append("装配　"+"、".join(traits))
		for id in h.values: known[id] = true
		for id in h.get("removed",{}): known[id] = true
		for id in known:
			var note = value(h.values[id]) if h.values.has(id) else "未初始化，空基准 "+value(p.defs[id].base)
			if h.get("removed",{}).has(id): note = "已移除"
			lines.append(label(p,id)+"　"+note)
	var flows = {}
	for r in report.get("requests",[]):
		if r.target!=key and r.host!=key: continue
		var title_text = p.rules[r.rule].get("name","")
		if not title_text: title_text = r.rule.left(6)
		if r.op=="consume" and r.actual!=null:
			var token = [r.rule,r.attr,r.stage]
			var totals = flows.get_or_add(token,{"name":title_text,"amount":0.0,"actual":0.0})
			totals.amount += r.amount
			totals.actual += r.actual
		elif r.op=="request" and r.actual!=null:
			var token = [r.rule,r.port,r.stage]
			var totals = flows.get_or_add(token,{"name":title_text,"actual":0.0})
			totals.actual += r.actual
	for token in flows:
		var row = flows[token]
		var prefix = "第 %d 阶段　%s　"%[token[2],row.name]
		if row.has("amount"):
			lines.append(prefix+label(p,token[1])+"　申请 "+value(row.amount)+"　实耗 "+value(row.actual))
		else: lines.append(prefix+Pack.PORTS[token[1]]+"　"+value(row.actual))
	var receipt = report.get("receipts",{}).get(key.trim_prefix("tile/"),{})
	if receipt: lines.append("全区收成 %d　需粮 %d　实耗 %d" % [receipt.harvest,receipt.need,receipt.consumed])
	return lines
