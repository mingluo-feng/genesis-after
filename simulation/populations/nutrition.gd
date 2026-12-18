extends RefCounted
## 只按实际缺口结算。地方逐族保存营养损伤，人口增减仍由人口模块执行。
const VERSION = "nutrition-1"
const SCALE = 1000


@warning_ignore("integer_division")
static func reserve(tile,need,years):
	if not tile.has("granary"): return need*years
	return need*years if tile.granary else (need*3+4)/5


# 先吃、先调陈粮。结转的新粮损耗较低，有谷仓的地区减损。
@warning_ignore("integer_division")
static func spoilage(tile,row,rates=null):
	var old = maxi(0,row.food_before-row.sent-row.consumed)
	var loss = old*(rates[0] if rates else 20)+(row.food_after-old)*(rates[1] if rates else 5)
	return loss / (400 if tile.granary else 100)


@warning_ignore("integer_division")
static func prepare(tile,row,budget,rates=null):
	var gap = maxi(1,row.shortage*SCALE/row.need) if row.shortage else 0
	tile.nutrition = {}
	tile.rations = {"hungry":0,"recovering":0,"exempt":0,"gap":gap,
		"spoilage":spoilage(tile,row,rates),"damage":0,"streak":0}
	budget.reserve = row.food_after-tile.rations.spoilage
	budget.available -= tile.rations.spoilage
	budget.gap = gap
	# 储备和同等收成仍不够支撑下一年时，部分居民提前避荒。
	if row.need and not gap and row.production.get("weather_percent",100) <= 80:
		var projected = maxi(0,row.need-row.harvest-budget.reserve)
		budget.warning = projected*250/row.need


static func record(tile,sid,count,prior):
	var r = tile.rations
	var health = assess(prior,r.gap)
	if r.gap or health.damage:
		tile.nutrition[sid] = {"damage":health.damage,"streak":health.streak}
		r["hungry" if r.gap else "recovering"] += count
		r.damage = maxi(r.damage,health.damage)
		r.streak = maxi(r.streak,health.streak)
	return health


@warning_ignore("integer_division")
static func assess(prior,gap):
	var damage = int(prior.get("damage",0))
	var streak = int(prior.get("streak",0))
	var risk = 0
	if gap > 0:
		streak += 1
		# 很轻的缺口仍允许恢复。持续重饥加重损伤与当年风险。
		damage = clampi(damage + gap*3/4 - (SCALE-gap)/8,0,SCALE)
		risk = gap*(400 + damage*3/5 + mini(3,streak-1)*60)/SCALE
	else:
		streak = 0
		damage = maxi(0,damage-200)
		risk = damage*damage/20000
	var fertility = (SCALE-gap)*(SCALE-damage)/SCALE
	return {"damage":damage,"streak":streak,"risk":mini(950,risk),"fertility":fertility}


# 同族合居按人数折算。迁移不抹掉营养损伤，也不能把原住民全部变成重饥者。
@warning_ignore("integer_division")
static func transfer(a,b,sid,count,available,settled):
	var source = a.get("nutrition",{})
	var target = b.get("nutrition",{})
	if not source.has(sid) and not target.has(sid): return
	var left = source.get(sid,{})
	var right = target.get(sid,{})
	var merged = {}
	var total = settled+count
	for key in ["damage","streak"]:
		merged[key] = (left.get(key,0)*count+right.get(key,0)*settled+total/2)/total
	if count == available: source.erase(sid)
	b.get_or_add("nutrition",{})[sid] = merged

