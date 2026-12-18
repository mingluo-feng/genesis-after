extends RefCounted
## 题材、正文、事实和查证锚点一起选。优先级沿用试读库，额外保留游戏里独有的史事。
const C = preload("res://game/history/chronicle.gd")
const Ledger = preload("res://game/history/event_evidence.gd")
var lead
var fields
var receipt
var prior
var by_kind = {}


func _write(key,topic,line,anchor,proof=[]):
	var sources = []
	for e in [anchor,receipt]+proof:
		if e.id not in sources: sources.append(e.id)
	var values = {}
	for k in fields:
		values[k] = C.num(fields[k]) if fields[k] is float else fields[k]
	if "{" in line:
		lead.phrase = {"pattern":line,"values":{}}
		for field in values:
			if "{"+field+"}" in line: lead.phrase.values[field] = str(values[field])
	lead.merge({"key":key,"topic":topic,"label":topic,"text":line.format(values),
		"anchor":anchor.id,"sources":sources,"facts":fields},true)
	return lead


func prepare(pages,cid,n,base):
	lead = base
	if n==0: return lead
	var added = []
	var lost = []
	var scouts = []
	var failed = []
	for e in pages[n][cid]:
		by_kind[e.kind] = e
		match e.kind:
			"expand":
				if e.data.success: added.append(e)
				else: failed.append(e)
			"explore":
				if e.data.before.pop>e.data.after.pop: scouts.append(e)
			"retreat": lost.append(e)
			"settlement": receipt=e
	if not receipt: return lead
	prior = pages[n-1][cid].back() if n>1 else pages[0][cid][0]
	var home = C.founding_entry(pages,cid,n)
	if not home or home.round==n: return lead
	var prev = C.point(pages,cid,n-1)
	var d = receipt.data
	var x = receipt.evidence.inputs
	var local = x.get("local")
	if not local and lead.key in ["silent","custom","half","final_fallow"]: return lead
	var pop = d.after.pop
	var born = by_kind.growth.data.born if by_kind.has("growth") else 0
	var places = func(e): return e.data.region
	var sent = 0
	for e in added: sent += Ledger.dispatched(e.data)
	fields = {"当年":n,"人数":pop,"新地":"、".join(added.map(places)),"旧地":"、".join(lost.map(places)),
		"暂余":pop-born,"派出":sent,"新生":born,"初数":home.data.pop}
	var k = lead.key
	if local:
		fields.merge({"自然死亡":x.natural,"迁入":x.flows.arrivals,"迁出":x.flows.departures,
			"境内迁居":local.internal,"调出粮":local.sent,"送达粮":local.received,"调运损耗":x.loss,
			"需粮":d.eat,"实食":d.eat-d.short,"缺额":d.short,"物料生产":x.made,"工程耗用":x.used})
		lead.facts = fields
		if by_kind.has("fall"):
			return _write("fall","国家灭亡",C.describe(by_kind.fall),by_kind.fall)
		if d.short:
			fields["灾情"] = C.Regional.shortage(local)
			return _write("famine","口粮不足","{灾情}。全国需粮{需粮}，实食{实食}，年末在册{人数}人。",by_kind.get("famine",receipt))
		if x.flows.arrivals or x.flows.departures:
			return _write("migration","跨境迁居","本年迁入{迁入}人，迁出{迁出}人，年末在册{人数}人。",receipt)
		if k in ["silent","custom","half"]: return lead
	if d.short>0 and by_kind.has("famine"):
		fields["缺额"]=C.num(d.short)
		if not pop: return _write("last_ration","最后断粮","本年口粮不继，饥荒过后已无在册人口。",by_kind.famine)
		return _write("famine","口粮不足","今年口粮短缺{缺额}，年末尚有{人数}人。",by_kind.famine)
	if not pop: return lead
	if scouts:
		var loss = 0
		for e in scouts: loss += e.data.before.pop-e.data.after.pop
		fields["损失"] = loss
		fields["地点"] = "、".join(scouts.map(places))
		return _write("scout_loss","探路折损","外出探路折损{损失}人。至岁末，在册{人数}人。",scouts.front(),scouts)
	if added and lost:
		return _write("exchange","有进有退","撤出{旧地}，同年取得{新地}。",lost.front(),lost+added)
	if added.size()>1:
		return _write("multiple","一年数地","本年相继取得{新地}，共派出{派出}人。",added.front(),added)
	if lost:
		fields["缘由"]=lost.front().data.reason
		return _write("retreat","撤出辖地","本年从{旧地}撤出。撤出事由为{缘由}。",lost.front(),lost)
	if added:
		if local and not sent:
			return _write("unsettled_claim","拓地未迁居","本年取得{新地}，尚未派人迁居。",added.front())
		if not local and born==1 and sent==1 and pop==prev.after.pop:
			return _write("one_each","外派与新生","取得{新地}，派出一人。年内新生一人，岁末仍有{人数}人。",added.front(),[prior,by_kind.growth])
		return _write("claim","取得新地","本年取得{新地}，派去{派出}人，年末在册{人数}人。",added.front())
	if k in ["research_result","first_use","full_effort","empty_count","empty_break","empty_fed"]: return lead
	if by_kind.has("discovery"):
		return _write("discovery","农法初成","本年完成一项农业改良。",by_kind.discovery)
	if by_kind.has("effective"):
		return _write("adoption","新法施行","新农法于今年开始生效。",by_kind.effective)
	if failed:
		fields["地点"]=failed.front().data.region
		return _write("repulse","未能拓地","本年往{地点}拓地未成。",failed.front())
	if born:
		if pop>home.data.pop and prev.after.pop<=home.data.pop:
			var past = _receipts(pages,cid,n)
			if past.all(func(e): return e.data.after.pop<=home.data.pop):
				return _write("population_peak","首超初数","年末有{人数}人，首次超过创立时的{初数}人。",by_kind.growth,[home]+past)
		if pop==home.data.pop and prev.after.pop<pop:
			return _write("recover","恢复初数","年内添丁，岁末又有{人数}人，与初立时一样多。",by_kind.growth,[home,prior])
		return _write("growth","添丁","年内添了{新生}人，至岁末共有{人数}人。",by_kind.growth)
	if n>home.round+1 and d.study>0 and prev.study==0:
		var past = _receipts(pages,cid,n)
		if past.any(func(e): return e.data.study>0):
			return _write("resume","重新分人研究","本年恢复了研究。",receipt,past)
		return _write("study","研究起步","本年第一次有研究产出。",receipt,past)
	if n>home.round+1 and d.study==0 and prev.study>0:
		return _write("pause","暂停研究","上年尚有研究产出，本年已告中断。",receipt,[prior])
	if k=="overflow":
		fields["损粮"]=C.num(d.overflow)
		return _write(k,"仓满损粮","仓中盛不下，新粮损失{损粮}。",receipt)
	if k=="first_harvest":
		fields["收粮"]=C.num(d.harvest)
		return _write(k,"第一回收粮","本地第一次有了收成，收粮{收粮}。",receipt,_receipts(pages,cid,n))
	if k=="first_mine":
		fields["采矿"]=C.num(d.mined)
		return _write(k,"初采矿石","本地首次采出矿石{采矿}。",receipt,_receipts(pages,cid,n))
	if k not in ["stores","rising","falling","empty","empty_stores"]: return lead
	var change = d.after.food-prev.after.food
	fields["存粮"]=C.num(d.after.food)
	if not d.after.food:
		if prev.after.food: return _write("empty","仓底见空","旧粮用尽，年末没有存粮。",receipt,[prior])
		return _write("empty","当年用尽","口粮如数供给，到年末没有存粮。",receipt)
	if change>0.00001:
		fields["增粮"]=C.num(change)
		return _write("rising","年末增储","本年多存下{增粮}粮。",receipt,[prior])
	if change< -0.00001:
		fields["减粮"]=C.num(-change)
		return _write("falling","存粮减少","年末存粮比上年少了{减粮}。",receipt,[prior])
	return _write("stores","存粮如旧","本年结存粮食{存粮}，与上年相同。",receipt,[prior])


func _receipts(pages,cid,n):
	var rows = []
	for i in range(1,n):
		for e in pages[i][cid]:
			if e.kind=="settlement": rows.append(e)
	return rows
