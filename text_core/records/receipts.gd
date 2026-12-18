extends RefCounted
## 每次只读同国同年的封页。行动取实际流水，分配取最终份额，岁计取结算回执。
const Ledger = preload("res://game/history/event_evidence.gd")
const Choice = preload("res://text_core/records/choice_evidence.gd")


static func num(value):
	return String.num(value,6).trim_suffix(".0")


static func sentence(line):
	if not line or line.right(1) in ["。","！","？","!","?","…"]: return line
	return line+"。"


static func action_name(e):
	var moves = e.evidence.accounts.get("moves",{}).get("flows",{})
	if moves.size()!=1 or moves.values()[0]>=0: return ""
	return moves.keys()[0]


static func is_action(e):
	return e.kind=="custom" and e.evidence.get("rule")=="world.action" and e.data.get("success") is bool and e.data.get("action_id","")!=""


static func action(e):
	if not is_action(e): return ""
	var d = e.data
	var name = action_name(e)
	var site = d.get("region","")
	var line = ("在"+site if site else "")+("" if d.success else "尝试")+("「"+name+"」" if name else "行动")+("成功" if d.success else "，未成")
	if site and d.get("operation")=="explore" and d.success:
		line = ("" if name in ["","探索"] else "经「"+name+"」")+"探明"+site
	if site and d.get("operation")=="expand" and name=="扩张" and not d.success:
		line = "向"+site+"拓地未果"
	var accounts = e.evidence.accounts
	var land = accounts.get("land",{})
	if site and d.success and land and land.after-land.before==1:
		line = ("「"+name+"」成功，" if name and name!="扩张" else "")+site+"新归辖下"
	if site and d.success and d.get("settlers",0)>0:
		line += "，迁入%d人"%d.settlers
	if accounts.has("pop") and accounts.pop.before>accounts.pop.after:
		line += "，人口减少%s人"%num(accounts.pop.before-accounts.pop.after)
	for verb in ["消耗","获得"]:
		var parts = []
		for key in accounts:
			var row = accounts[key]
			var n = row.flows.get(verb,0)
			if n: parts.append(Ledger.label(key,row)+num(abs(n)))
		if parts: line += "，"+verb+"、".join(parts)
	return line+"。"


static func change(name,before,after,unit=""):
	var verb = "增至" if after>before else "减至" if after<before else "维持在"
	return name+"由"+num(before)+unit+verb+num(after)+unit


static func goods(e,priority=""):
	var rows = []
	var readings = []
	var changes = e.evidence.inputs.get("basis",{}).get("changes",{})
	for key in changes:
		var x = changes[key]
		if x.actual and not key.begins_with("product/"):
			var noun = x.name+"库存" if key in ["food","ore","beast"] else x.name
			readings.append(change(noun,x.before,x.after))
	if readings: rows.append("岁末结算时，"+"，".join(readings))
	var supply = e.evidence.inputs.get("supply",{}).get("consumed",{})
	for key in e.evidence.accounts:
		if not key.begins_with("product/"): continue
		var row = e.evidence.accounts[key]
		var id = key.trim_prefix("product/")
		var parts = []
		var totals = {}
		for flow in row.flows:
			var n = row.flows[flow]
			if not n: continue
			var category = flow.get_slice(" · ",0)
			totals[category] = totals.get(category,0)+n
		for category in ["产业产出","工坊用料","加工产出","居民实耗","世界基底"]:
			var n = totals.get(category,0)
			if not n and not (category=="居民实耗" and supply.has(id)): continue
			if category=="世界基底":
				parts.append(("另增" if n>0 else "另减")+num(abs(n)))
			elif category=="居民实耗" and supply.has(id) and supply[id].actual==-n:
				parts.append("居民需%s，实耗%s"%[num(supply[id].need),num(-n)])
			else: parts.append(category+num(abs(n)))
		if parts:
			var line = Ledger.label(key,row)+"，".join(parts)+"，结存"+num(row.after)
			if priority==id: rows.push_front(line)
			else: rows.append(line)
		elif row.before!=row.after:
			rows.append(change(Ledger.label(key,row),row.before,row.after))
	return rows


static func allocation(d):
	var names = d.get("sectors",["农业","工业","研究"])
	if names.size()!=d.shares.size(): return ""
	var parts = []
	for i in names.size(): parts.append(names[i]+num(d.shares[i])+"%")
	return "产业分配为"+"、".join(parts)+"。"


static func collect(entries,with_reason=true):
	var actions = []
	var investments = []
	var receipt
	var plan
	for e in entries:
		if is_action(e): actions.append(e)
		elif e.kind=="settlement": receipt = e
		elif e.kind=="plan": plan = e
		elif e.kind=="invest" and e.data.get("title","") not in ["","住房"]: investments.append(e)
	if not receipt: return {}
	var d = receipt.data
	var shares = d.has("sectors") or (plan and plan.evidence.decision.has("supply") and plan.data.before!=plan.data.after)
	var comparison = Choice.reason(actions,plan,receipt) if with_reason and (actions or shares) else null
	var products = goods(receipt,comparison.resource if comparison else "")
	if not actions and not investments and not products and not shares: return {}
	var refs = []
	var reason = comparison.text if comparison else ""
	var body = ""
	var explored = []
	var gain = false
	var group = actions.all(func(e): return e.data.get("operation")=="explore" and e.data.success and e.data.has("region") and action_name(e)=="探索" and e.evidence.accounts.keys()==["moves"])
	for e in actions:
		if group:
			explored.append(e.data.region)
		else: body += action(e)
		refs.append(e.id)
		gain = gain or e.data.success
	if explored: body = "探明"+"、".join(explored)+"。"+body
	var changes = []
	for e in investments:
		changes.append(change(e.data.title,e.data.before,e.data.after))
		refs.append(e.id)
	if changes: body += "，".join(changes)+"。"
	if shares:
		body += allocation(d)
	if (shares or reason) and plan and plan.data.after==d.shares: refs.append(plan.id)
	if products: body += "。".join(products.slice(0,5))+"。"
	if not body: return {}
	refs.append(receipt.id)
	var closing = ""
	if d.short or (comparison and comparison.resource=="food"):
		closing = "岁末需粮%s，实食%s"%[num(d.eat),num(d.eat-d.short)]
		closing += "，缺%s。"%num(d.short) if d.short else "，口粮给足。"
		for e in entries:
			if e.kind=="famine" and e.source==receipt.id and e.data.lost:
				closing += "饥荒减员%d人。"%e.data.lost
				refs.append(e.id)
	var title = "产业与收支" if shares else "岁末收支"
	if actions:
		var first = actions.front()
		title = action_name(first)+(" · "+first.data.region if first.data.get("region","") else "")
		if not action_name(first): title = "行动纪事"
	return {"text":reason+body+closing,"reason":reason,"body":body,"closing":closing,"title":title,"refs":refs,"gain":gain,"receipt":receipt.id,
		"topic":"行动" if actions else "收支","short":d.short,"pop":d.after.pop}


static func annual(entries,lead):
	var item = collect(entries)
	if not item or lead.get("key") in ["silent","fall","last_ration"]: return lead
	var key = "famine" if item.short else "receipts"
	return {"key":key,"label":"本年"+item.topic,"anchor":item.receipt,"sources":item.refs,
		"reader":"neutral","note":"","memory":{},"text":item.text+"年末在册%d人。"%item.pop,
		"facts":{"回执":true,"成果":item.gain,"缺额":item.short,"预估":item.reason,"实录":item.body,"实结":item.closing}}
