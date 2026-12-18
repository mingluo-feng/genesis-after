extends RefCounted
## 只读已封存事件，不依赖当前世界规则、地形或国家数值。
const C = preload("res://game/history/chronicle.gd")
const Evidence = preload("res://game/history/event_evidence.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
const TITLES = {"founded":"建国物资","invest":"属性投入","plan":"产业调整","settlement":"年度收支","custom":"规则记录","retreat":"边地撤守","hold":"守土判定","fall":"灭国"}


static func _n(value):
	return C.num(value)


static func _shares(a):
	return "／".join(a.map(func(n):return str(int(n))))


static func _balances(accounts):
	var lines = []
	for key in accounts:
		var row = accounts[key]
		var parts = []
		for reason in row.flows:
			var amount = row.flows[reason]
			if amount:
				parts.append("%s %s%s" % [reason,"+" if amount > 0 else "",_n(amount)])
		if parts.is_empty() and row.before == 0 and row.after == 0:
			continue
		var tail = "    ·    "+"，".join(parts) if parts else "    ·    无收支"
		lines.append("%s    %s → %s%s" % [Evidence.label(key,row),_n(row.before),_n(row.after),tail])
	return lines


static func _policy(p):
	var rows = ["长期偏好 %s，采用 %s（%s，%%）。" % [_shares(p.target),_shares(p.chosen),"／".join(p.get("sectors",["农","工","研"]))],
		"存粮 %s，安全储备 %s。人口 %d／%d，恢复人口的存粮门槛 %s。" % [
			_n(p.food),_n(p.reserve),p.pop,p.limit,_n(p.threshold)],
		"先看存粮加净粮能否达到安全储备。%s完全同分时取先列出的方案。" % (
			"本年优先恢复人口，依次比较净粮、闲置量和与目标的差距。" if p.growing else "均达标时依次比较闲置量、与目标的差距和净粮。均未达标时把净粮放在首位。")]
	if p.get("prefer_target",false) and not p.growing:
		rows[2] = "储备达标时依次比较与目标的差距、闲置量和净粮。均未达标时把净粮放在首位。"
	if p.has("ore_target"):
		rows[2] = "先看全国储备能否达标，再比较各地调粮前的缺口。"+("储备达标时优先储矿至 %s。" % _n(p.ore_target) if p.ore_target else "")+"同分时按原有产业偏好选择。"
	var seen = []
	for option in p.options:
		if option.shares in seen:
			continue
		seen.append(option.shares)
		rows.append("%s %s    %s    净粮 %s    闲置 %s    偏离 %s" % [
			"采用" if option.shares == p.chosen else "备选",_shares(option.shares),
			"储备达标" if option.safe else "储备不足",_n(option.net),_n(option.idle),_n(option.distance)])
		if option.has("local_gap"): rows.append("预计地方缺粮 %s，剩矿 %s。" % [_n(option.local_gap),_n(option.ore)])
	return rows


static func _production(d,proof):
	var x = proof.inputs
	var env = proof.environment
	if x.get("regional",false):
		var local = ["全国产能 %d，%s投入 %s，闲置 %d。" % [x.power,"／".join(d.get("sectors",["农","工","研"])),_shares(x.active),d.idle],
			"各区按当地居民、技能、地力与工程生产，收粮 %d，调运损耗 %d。" % [d.harvest,x.loss],
			"物料生产 %d，工程耗用 %d，剩余 %d。" % [x.made,x.used,x.materials]]
		if x.has("receipts") and d.has("sector_ids"):
			for i in d.sector_ids.size():
				var produced = x.receipts.get(d.sector_ids[i],{})
				var parts = []
				for key in produced: parts.append(("可供粮" if key=="粮食" else key)+" "+_n(produced[key]))
				if parts: local.append("%s投入 %d 人，%s。" % [d.sectors[i],x.crew[i],"、".join(parts)])
		if x.has("mobilization"):
			local.append("本年动员抽调 %d 人，另耗物料 %d。" % [x.mobilization.workers,x.mobilization.materials])
		return local
	var caps = env.capacity
	var rows = ["人口 %d × 效率 %s = 生产力 %s，闲置 %s。" % [d.before.pop,_n(x.efficiency),_n(x.power),_n(d.idle)],
		"平原容量 %s，山地 %s，森林 %s，水域 %s。" % [_n(caps.farm),_n(caps.industry),_n(caps.forest),_n(caps.water)]]
	if env.dry:
		rows.append("旱灾中，每单位产粮减少 %s，最低为零。" % _n(env.penalty))
	for i in 3:
		rows.append("%s %d%%    分配 %s    实际投入 %s" % [["农业","工业","科研"][i],d.shares[i],_n(x.assigned[i]),_n(x.active[i])])
	if d.limits:
		rows.append("、".join(d.limits)+"。")
	rows.append("山地每单位采矿 %s，额外耗粮 %s。矿产先供农具，再供科研。" % [_n(x.mineYield),_n(x.mineFood)])
	rows.append("平原用矿 %s／单位。有农具 %s × %s 粮，手工 %s × %s 粮。" % [
		_n(x.orePerUnit),_n(x.equipped),_n(x.yieldPerField),_n(x.fields-x.equipped),_n(x.manualFood)])
	if d.before.level:
		rows.append("已生效的农业改良为 %d 级，每级为有农具的平原增加 %s 粮／单位。" % [d.before.level,_n(x.foodPerDiscovery)])
	for key in env.use:
		var used = env.use[key]
		rows.append("%s投入 %s，每单位产粮 %s、驼兽 %s。" % [
			"森林" if key == "forest" else "水域",_n(used.amount),_n(used.food),_n(used.beast)])
	rows.append("科研每单位耗矿 %s，产出 %s 研究。农业改良门槛为 %s，达标次年生效。" % [
		_n(x.orePerResearch),_n(x.outputPerResearch),"、".join(x.discoveries.map(_n))])
	return rows


static func _population(d,x):
	if x.get("regional",false):
		var f = x.flows
		return ["各族技能修正后需粮 %d，实食 %d，缺口 %d。" % [d.eat,d.eat-d.short,d.short],
			"出生 %d，死亡 %d，迁入 %d，迁出 %d，失去辖地人口 %d。" % [f.births,f.deaths,f.arrivals,f.departures,f.released]]
	var rows = ["每人耗粮 %s。共需 %s，实际供给 %s，缺口 %s。" % [
		_n(x.foodPerPop),_n(d.eat),_n(d.eat-d.short),_n(d.short)]]
	if d.short:
		rows.append("缺口除以 %s 后向上取整，最多损失现有人口。本年减员 %d 人。" % [
			_n(x.faminePerPopLoss),d.before.pop-d.after.pop])
	elif d.before.pop == 0:
		rows.append("无人可参与增长。")
	else:
		var blockers = []
		if d.before.pop >= x.limit: blockers.append("人口已达上限 %d" % x.limit)
		if d.harvest < d.eat: blockers.append("本年产粮不足以覆盖口粮")
		if x.available < x.growthPrice+x.reserve: blockers.append("余粮不足以支付增长并留下储备")
		rows.append("供粮后剩 %s，增长需 %s，另留储备 %s。" % [_n(x.available),_n(x.growthPrice),_n(x.reserve)])
		rows.append("、".join(blockers)+"。" if blockers else "满足增长条件，人口增加 1 人。")
	rows.append("按年末人口计，粮仓容量 %s，满仓损耗 %s。" % [_n(x.storage),_n(d.overflow)])
	return rows


static func site(entry):
	var p = entry.evidence.decision
	var lines = ["可选地区 %d 个，%s，偏好%s。所选地区%s，支援修正 %+d。" % [
		p.eligible.size(),"当前需要"+p.need if p.need else "已具备平原和山地",p.preferred,"沿海" if p.coastal else "不沿海",p.support]]
	var order = ["当前需求"]
	if p.has("site_order"):
		order = []
		for key in p.site_order: order.append(preload("res://simulation/core/automatic.gd").FACTORS[key])
		var fit = p.eligible[entry.data.region].fit
		lines.append("从%s出发，可定居 %d 人，适宜度 %d，预计缓解负担 %d 点。" % [fit.origin,fit.available,fit.comfort,fit.relief])
	if p.traits.has("coastal"): order.append("是否沿海")
	order.append_array(["支援修正","地形偏好"] if p.traits.has("support_first") else ["地形偏好","支援修正"])
	lines.append("依次比较"+"、".join(order)+"，同分按种子确定顺序。")
	if p.need and entry.data.terrain != p.need and not p.has("site_order"):
		lines.append("本次没有符合条件的%s地区。" % p.need)
	for key in p.traits:
		var other = p.traits[key]
		var effect = "若仅关闭此项，会选中%s。" % other.without if other.changed else "关闭此项仍会选中本区。"
		lines.append("%s    %s" % [Packs.PREFERENCES[key],effect])
	if p.traits:
		lines.append("比较仅限本次候选地区，未模拟此后的发展。")
	if p.eligible.size() > 1:
		for name in p.eligible:
			var site = p.eligible[name]
			lines.append("%s    %s（%s）    %s    支援 %+d" % [
				"选中" if name == entry.data.region else "备选",name,site.terrain,
				"沿海" if site.coastal else "内陆",site.support])
	return lines


static func sections(entry,races,calendar=preload("res://game/history/world_calendar.gd").new()):
	var p = entry.evidence
	var d = entry.data
	var parts = []
	var choice = p.decision
	match entry.kind:
		"retreat":
			var x = p.inputs
			parts.append(["撤守缘由",[C.describe(entry),
				"年初人口 %d，存粮 %s。距首都 %d 步，本国邻区 %d 个，活跃邻国的接壤地区 %d 个。" % [
					x.pop,_n(x.food),x.distance,x.support,x.rivals.size()],
				"撤守概率 %d%%，第 %d 次掷骰，百面骰掷出 %d。" % [x.chance,x.draw,x.roll],
				"此地本年空置，邻国次年可进驻，原主从%s起可重新扩张至此。" % calendar.date(x.return_year)]])
		"settlement":
			parts.append(["口粮与人口",_population(d,p.inputs)])
			if p.inputs.get("local"):
				var lines = C.Regional.details(p.inputs.local)
				if lines: parts.append(["地区缺粮、调运与迁居",lines])
		"founded":
			parts.append(["开局条件",["在%s（%s）定都，每人配粮 %s，初始产业目标 %s。" % [
				d.region,d.terrain,_n(p.inputs.stock.foodPerPop),C.allocation(d,d.shares) if d.has("sectors") else _shares(d.shares)]]])
		"plan":
			if entry.actor == "player":
				parts.append(["本国手操",[C.describe(entry),"本年按玩家确认的比例生产。"]])
		"invest":
			var lines = [C.describe(entry)]
			if entry.actor == "player":
				lines.append("玩家在本国回合手动分配成长点数。")
			elif choice.has("scores"):
				lines.append("世界基底优先级 %s，投入 %d 点。" % [_n(choice.scores["pop" if d.stat=="housing" else d.stat]),d.cost])
			elif choice.has("law"):
				lines.append("按国家法则执行「%s」。"%choice.law)
			elif choice.has("skill"):
				lines.append("国家优先提升%s。各项上限为 10 级，地方效果次年生效。" % C.STATS[choice.priority])
			elif d.stat == "pop":
				lines.append("行动与外派需要 %d 人。平原容量 %d，%s。目标上限 %d。" % [
					choice.minimum,choice.capacity,"已有山地，计入平原容量" if choice.mine else "尚无山地，暂不计平原容量",choice.goal])
			else:
				if choice.has("culture_limit"):
					lines.append("文化优先投入至 %d 点，再将科技提升至 %d 点或以上，此后投入统治。" % [
						choice.culture_limit,choice.threshold])
				else:
					lines.append("优先%s，然后考虑科技、统治。取首个低于 %d 的属性，全部达标则回到首选。" % [
						C.STATS[choice.favorite],choice.threshold])
				lines.append("投入前    科技 %d    统治 %d    文化 %d" % [choice.values.tech,choice.values.rule,choice.values.culture])
				if d.stat == "rule":
					lines.append("统治每达到一个门槛，人口上限加 1。门槛为 "+"、".join(choice.layers.map(_n))+"。")
			parts.append(["为何这样投入",lines])
		"custom":
			parts.append(["规则结果",[d.summary]])
			if p.rule=="world.action":
				var trace = p.inputs
				var checks = []
				if choice.has("priority"): checks.append("自动优先级 %d"%choice.priority)
				for test in trace.conditions:
					checks.append("%s %s %s　当时 %s"%[test.label,test.op,_n(test.value),_n(test.actual)])
				if trace.mode=="roll": checks.append("%s　%s，修正 %s"%[trace.metric,_n(trace.base),_n(trace.modifier)])
				if trace.mode=="always": checks.append("满足条件后必定成功。")
				else: checks.append("第 %d 次掷骰，掷出 %d，目标 %s。"%[trace.draw,trace.roll,_n(trace.target)])
				parts.append(["行动依据",checks])
			for key in ["environment","traits"]:
				if not p[key].is_empty():
					var lines = []
					for name in p[key]:
						lines.append("%s    %s" % [name,p[key][name]])
					parts.append(["环境" if key == "environment" else "生效特性",lines])
	if entry.kind in ["hold","retreat"] and p.inputs.has("base_chance"):
		var x = p.inputs
		var source = "世界公式 "+x.formula if x.has("formula") else "文化 %d"%x.culture
		parts.append(["守土减免",["%s，普通撤守风险降低 %d%%。原风险 %d%%，折算后取整为 %d%%。" % [
			source,x.reduction,x.base_chance,x.chance],
			"第 %d 次掷骰得 %d，%s。" % [x.draw,x.roll,"超过撤守门槛，守住"+x.region if x.roll > x.chance else "仍须撤出"+x.region]]])
	var balances = _balances(p.accounts)
	if balances:
		parts.append(["资源与属性变化",balances])
	if entry.kind == "fall":
		parts.append([p.inputs.get("primary_name","主体族")+"失去全国单独第一" if p.inputs.get("reason") == "lost_primary" else "年末人口归零",["故都　"+d.region,"失去全部辖地　"+"、".join(d.regions),"次年起其他国家可按通常规则探索、扩张。"]])
	if entry.kind == "settlement":
		parts.append(["生产与用地",_production(d,p)])
		if p.inputs.get("local"):
			parts.append(["各区年初至年末与技能记录",C.Regional.districts(p.inputs.local)])
	if choice.has("supply") or p.inputs.has("advice"):
		var r = choice.get("supply",p.inputs.get("advice"))
		var rows = decision_lines(r,p.inputs.has("advice"))
		parts.append(["供需建议 · 未执行" if p.inputs.has("advice") else "国家决策依据",rows])
		if r.excluded: parts.append(["未采用的原因",r.excluded.map(func(row):return "　".join(row))])
	if p.inputs.has("supply"):
		var rows = []
		for id in p.inputs.supply.processing:
			var item = p.inputs.supply.processing[id]
			rows.append("%s　%s　用工 %d，消耗 %s %d，产出 %s %d"%[id,item.site if item.site else "无可用工坊",item.workers,item.input,item.spent,item.output,item.made])
		for id in p.inputs.supply.consumed:
			var item = p.inputs.supply.consumed[id]
			rows.append("%s　需要 %d，实得 %d，缺 %d"%[id,item.need,item.actual,item.gap])
		parts.append(["工坊与居民补给",rows])
	if choice.has("options"):
		parts.append(["产业方案比较",_policy(choice)])
	if choice.has("weights"):
		var weights = []
		for i in choice.ids.size(): weights.append("%s　%s"%[choice.names[i],_n(choice.weights[choice.ids[i]])])
		parts.append(["世界产业权重",weights])
	if p.inputs.has("basis"):
		var lines = []
		for change in p.inputs.basis.changes.values():
			var detail = "%s　申请 %s，实际 %s"%[change.name,_n(change.request),_n(change.actual)]
			if change.cap: detail += "，上限 %d"%change.cap
			lines.append(detail)
		if lines: parts.append(["世界基底 · 年末结算",lines])
	if p.inputs.has("upgrade"):
		var u = p.inputs.upgrade
		if u.has("basic"):
			parts.append(["成长点数",["年度到账 %d，其中革新奖励 %d。最多保留 %d 点。" % [u.total,u.total-u.basic,u.get("cap",3)]]])
		if u.has("draw"):
			parts.append(["成长点数",["第 %d 次掷骰，%d 面骰掷出 %d，另加 %d 点，获得 %d 点。" % [u.draw,u.die,u.roll,u.bonus,u.total]]])
	parts.append(["记录依据",["相关国家    "+"、".join(p.parties.map(func(id): return races[id].name)),
		"规则    %s    ·    %s" % [p.rule,p.version]]])
	return parts


static func decision_lines(r,advice=false):
	var ctrl = r.control
	var rows = ["行动 · "+ctrl.action+"　产业 · "+ctrl.industry+"　选址 · "+ctrl.site]
	if ctrl.active: rows.append("装配偏好　"+"、".join(ctrl.active))
	if ctrl.idle: rows.append("闲置偏好　"+"、".join(ctrl.idle))
	for t in r.baseline.rows:
		var a = r.baseline.rows[t]
		rows.append("%s　需 %d，存 %d，预计收获 %d，调入 %d，缺 %d" % [t,a.need,a.food_before,a.harvest,a.received,a.gap])
	for key in r.paths:
		var path = r.paths[key]
		rows.append("%s　可改变供给的行动　%s"%[r.get("resources",{}).get(key,key),"、".join(path.actions.map(func(id):return r.get("labels",{}).get(id,id))) if path.actions else "无"])
	for option in r.options:
		var label = r.get("labels",{}).get(option.id,option.id)+" "+option.site if option.id else "留守"
		var outcome = []
		for key in option.success:
			outcome.append("%s 缺 %d／%d"%[r.get("resources",{}).get(key,key),option.success[key].gap,option.failure[key].gap])
		var selected = ("建议 " if advice else "采用 ") if option==r.selected else ""
		if option.id:
			rows.append("%s%s　%s　成功 %d/%d"%[selected,label,_shares(option.shares),option.chance[0],option.chance[1]])
			rows.append("成功／失败　"+"，".join(outcome))
			if option.success.size()==1:
				rows.append("预期缺口　"+_n(option.score[0][0]/float(option.score[0][1])))
		else:
			var gaps = []
			for key in option.success: gaps.append("%s 缺 %d"%[r.get("resources",{}).get(key,key),option.success[key].gap])
			rows.append("%s%s　%s　%s"%[selected,label,_shares(option.shares),"，".join(gaps)])
		if option.id:
			var cost = option.receipt.bill
			var payments = cost.keys().map(func(k):return r.get("resources",{}).get(k,k)+" "+_n(cost[k]))
			rows.append("行动力 %d　%s　成功迁入 %d 人"%[option.receipt.ap,"、".join(payments),option.receipt.get("settlers",0)])
		if option.limits: rows.append("限制　"+"、".join(option.limits))
	if r.has("scouting"): rows.append("探索 "+r.request[1]+"，仅检查失败代价，未知收获未计入供给。")
	if r.has("rejected"): rows.append(r.rejected)
	if r.has("event"): rows.append("行动回执　"+r.event+("　成功" if r.success else "　失败"))
	if ctrl.ban: rows.append("禁止　"+"、".join(ctrl.ban))
	if ctrl.directive: rows.append("玩家指令　"+ctrl.directive.mode)
	if ctrl.conflict: rows.append("装配偏好冲突，采用世界基础值。")
	if ctrl.effective:
		var factors = preload("../../../simulation/core/automatic.gd").FACTORS
		rows.append("选址顺序　"+"、".join(ctrl.effective.site.map(func(k):return factors[k])))
	for id in r.baseline.supply.get("processing",{}):
		var item = r.baseline.supply.processing[id]
		rows.append("%s　原料 %d，可用工坊 %s"%[id,item.available,item.site if item.site else "无"])
	if r.cut or r.omitted: rows.append("已达比较上限，仍有未检查的选择。")
	rows.append("共检查 %d 个目标，精算 %d 组。产量是本轮估算，实际结果见年末收支。"%[r.queries,r.trials])
	return rows
