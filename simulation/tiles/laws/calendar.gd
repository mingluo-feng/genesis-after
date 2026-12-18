extends RefCounted
## 一次结算读取一个期末日期。年尺度直接跳到年末，不运行十二轮月结算。
const UNITS = ["年","月"]
const PERIODS = ["随世界","年","月"]
const REFS = ["T.年份","T.月份","T.累计月","T.时间尺度"]


static func months(unit):
	return 12 if unit=="年" else 1


static func period(rule,unit):
	var choice = rule.get("unit","随世界")
	return int(rule.every)*months(unit if choice=="随世界" else choice)


static func problem(rule,unit):
	if rule.get("unit","随世界") not in PERIODS: return "周期单位仅支持随世界、年或月"
	if rule.enabled and period(rule,unit)%months(unit)!=0:
		return "每 %d 个月执行一次，需要把世界时间尺度改为月，或改用整年周期" % rule.every
	return ""


static func date(tick,unit):
	var span = months(unit)
	var total = tick*span
	@warning_ignore("integer_division")
	var year = (total+11)/12
	return {"年份":year,"月份":(total-1)%12+1 if total else 0,"累计月":total,"时间尺度":span}


static func label(at):
	if not at["累计月"]: return "开局"
	if at["时间尺度"]==12: return "第 %d 年" % at["年份"]
	return "第 %d 年 %d 月" % [at["年份"],at["月份"]]
