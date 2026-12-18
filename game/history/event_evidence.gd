extends RefCounted
## 记录层只接收已发生的变化。一个账户的一组流水只入账一次，结果类事件通过 source 引用。
const Economy = preload("res://simulation/economy/economy.gd")
const LABELS = {"food":"粮食","ore":"矿产","beast":"驼兽","research":"研究","level":"农业改良",
	"points":"待分配点数","moves":"行动力","land":"领地","pop":"人口","limit":"人口上限",
	"ap":"每年行动力","tech":"科技","rule":"统治","culture":"文化"}


static func account(before,after,flows,label=""):
	return {"before":before,"after":after,"flows":flows,"label":label}


static func label(key,row):
	return row.label if row.label else LABELS.get(key,key)


static func opening(c,stock,limit,upgrade,region,terrain,skills={},labels={}):
	var rows = {}
	for key in ["pop","food","ore","beast","points","moves","rule","tech","culture","ap"]:
		if key in ["rule","tech","culture"] and not skills.has(key): continue
		var name = skills.get(key,{}).get("name","")
		rows[key] = account(0,c[key],{"建国":c[key]},name if name!=LABELS[key] else "")
	if skills.has("pop") and skills.pop.name!="住房" and c.has("housing"):
		rows.housing = account(0,c.housing,{"建国":c.housing},skills.pop.name)
	for k in c.get("goods",{}): rows["product/"+k] = account(0,c.goods[k],{"建国":c.goods[k]},labels.get(k,k))
	for id in c.get("abilities",{}):
		rows[id] = account(0,c.abilities[id],{"建国":c.abilities[id]},skills[id].name)
	if c.get("research",0): rows.research = account(0,c.research,{"建国":c.research})
	rows.land = account(0,1,{"定都":1})
	rows.limit = account(0,limit,{"初始上限":limit})
	return {"rule":"setup.founded","accounts":rows,"environment":{"region":region,"terrain":terrain},
		"inputs":{"stock":stock,"upgrade":upgrade}}


static func investment(c,stat,amount,before,after,old_limit,limit,decision,title=""):
	var rows = {"points":account(c.points+amount,c.points,{"投入":-amount})}
	if stat != "pop":
		rows[stat] = account(before,after,{"投入":after-before},title)
	if limit != old_limit:
		rows.limit = account(old_limit,limit,{"增加基础上限" if stat == "pop" else "统治达标":limit-old_limit})
	return {"rule":"policy.invest","accounts":rows,"decision":decision}


static func _number(value):
	return typeof(value) in [TYPE_FLOAT,TYPE_INT] and is_finite(value)


static func _text(value):
	return (value is String or value is StringName) and not value.strip_edges().is_empty() and not value.contains("\n") and not value.contains("\r")


static func problem(accounts) -> String:
	if not accounts is Dictionary:
		return "需要资源账目表。"
	for key in accounts:
		var row = accounts[key]
		if not _text(key) or not row is Dictionary or not _number(row.get("before")) or not _number(row.get("after")):
			return "资源标识或期初、期末值无效。"
		if not row.get("label") is String or (row.label != "" and not _text(row.label)) or not row.get("flows") is Dictionary:
			return "资源名称或收支表无效。"
		var total = row.before
		for reason in row.flows:
			var amount = row.flows[reason]
			if not _text(reason) or not _number(amount):
				return "收支项目需要名称和有限数值。"
			total += amount
		if not is_finite(total) or Economy.quant(total-row.after) != 0:
			return "收支与期末值不符："+key
	return ""


static func changes(before,after,reason):
	var accounts = {}
	for key in before:
		if before[key] != after[key]:
			accounts[key] = account(before[key],after[key],{reason:Economy.quant(after[key]-before[key])})
	return accounts


# 新局迁居仍计入本国人口，接收原居民和库存时也不能以国家净差倒算派出量。
static func dispatched(d):
	return d.get("check",{}).get("settlers",d.before.pop-d.after.pop)


static func expansion_food(d):
	return d.get("check",{}).get("cost",{}).get("food",d.before.food-d.after.food)


static func field(cid,kind,d,choice):
	var check = d.check
	var parties = [cid]
	if check.owner and not check.owner in parties:
		parties.append(check.owner)
	for neighbor in check.get("neighbors",choice.get("neighbors",[])):
		if not neighbor.country in parties:
			parties.append(neighbor.country)
	var action = "探索" if kind == "explore" else "扩张"
	var accounts = changes(d.before,d.after,action+("成功" if d.success else "失败"))
	return {"rule":"field."+kind,"parties":parties,"accounts":accounts,
		"environment":{"region":d.region,"terrain":d.terrain,"owner":check.owner,"coastal":choice.coastal},
		"decision":choice,"traits":choice.traits}


static func settlement(c,r,beast,upgrade,trace,labels={}):
	# 缺口是未满足的需求，不能再扣一次库存。
	var consumed = Economy.quant(r.eat-r.short)
	var accounts = {
		"food":account(c.food,r.food,{"收获":r.harvest,"实际口粮":-consumed,"人口增长":-r.paid,"满仓损耗":-r.overflow}),
		"ore":account(c.ore,r.ore,{"开采":r.mined,"农具":-r.farm_cost,"科研":-r.study_cost}),
		"beast":account(c.beast,beast,{"林地与水域":r.herd}),
		"research":account(c.research,r.research,{"科研产出":r.study}),
		"pop":account(c.pop,r.pop,{"新增":r.born,"饥荒":-r.lost}),
		"points":account(c.points,c.points+upgrade.total,{"年度补充":upgrade.total}),
		"moves":account(c.moves,c.ap,{"年度恢复":c.ap-c.moves})}
	if r.has("goods"):
		trace.inputs.receipts = r.receipts
		trace.inputs.crew = r.crew
		for k in r.goods:
			var flows = {"产业产出":r.products.get(labels.get(k,k),0)}
			if r.has("supply"): flows.merge(r.supply.flows.get(k,{}))
			accounts["product/"+k] = account(c.get("goods",{}).get(k,0),r.goods[k],flows,labels.get(k,k))
	if r.has("actions"):
		var limit = r.actions.limit
		trace.inputs.actions = r.actions
		accounts.moves = account(c.moves,limit,{"未用作废":-c.moves,"次年可用":limit})
		if r.actions.has("score") and (c.has("mobilization") or c.ap != limit):
			var bonus = c.get("mobilization",0)
			accounts.ap = account(c.ap,limit,{"动员结束":-bonus,"行政变化" if limit else "灭国":limit-c.ap+bonus})
		elif c.ap != limit:
			accounts.ap = account(c.ap,limit,{"地区达标变化" if limit else "灭国":limit-c.ap})
	if r.has("flows"):
		if r.get("storm_loss",0): accounts.food.flows["实体毁粮"] = -r.storm_loss
		if r.get("storm_deaths",0):
			accounts.pop.flows["实体伤亡"] = -r.storm_deaths
			trace.inputs.storm_deaths = r.storm_deaths
		if r.get("herd_loss",0):
			accounts.beast.flows["林地与水域"] = Economy.quant(r.herd+r.herd_loss)
			accounts.beast.flows["生态转化"] = -r.herd_loss
		accounts.food.flows["调运损耗"] = -r.loss
		if r.get("spoilage",0): accounts.food.flows["储粮损耗"] = -r.spoilage
		accounts.food.flows["失去辖地"] = -r.released_food
		accounts.pop.flows.merge({"自然死亡":-r.natural_deaths,"迁入":r.flows.arrivals,
			"迁出":-r.flows.departures,"失去辖地":-r.flows.released})
		if r.get("entity_conversions"):
			accounts.pop.flows["实体转化"] = -r.entity_conversions
			trace.inputs.entity_conversions = r.entity_conversions
		accounts.limit = account(c.capacity,r.capacity,{"地区承载变化":r.capacity-c.capacity})
	if r.has("products"):
		for product in ["矿产","研究","驼兽"]:
			var amount = r.products.get(product,0)
			if not amount: continue
			var key = {"矿产":"ore","研究":"research","驼兽":"beast"}[product]
			var source = {"矿产":"开采","研究":"科研产出","驼兽":"林地与水域"}[product]
			var flows = accounts[key].flows
			flows[source] = Economy.quant(flows[source]-amount)
			flows["定额生产"] = amount
	if c.level != r.level:
		accounts.level = account(c.level,r.level,{"研究达标":r.level-c.level})
	if r.has("basis"):
		trace.inputs.basis = r.basis
		for key in r.basis.changes:
			var change = r.basis.changes[key]
			if not accounts.has(key): accounts[key] = account(change.before,change.after,{},change.name)
			accounts[key].flows["世界基底"] = change.actual
	trace.inputs.upgrade = upgrade
	return {"rule":"economy.settle","accounts":accounts,"environment":trace.environment,"inputs":trace.inputs}
