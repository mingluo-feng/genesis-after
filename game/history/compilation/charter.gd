extends RefCounted
## 试读与研究台共用的编纂制度。按稳定编号分配初稿，不修改文明模板或旧稿。
const VERSION = "charter-2"
# 封卷间隔、每卷选记上限。旧制度采用通用值。
const VOLUMES = {"leviathan":[2,3],"tuomatou":[3,4],"mingmingming":[4,5],"niciyuan":[3,3],"chong":[6,6],"default":[4,4]}
const NATIONS = {
	"leviathan":["联邦海图","疆域",8,1,1],
	"tuomatou":["诸港户籍","民生",3,1,1],
	"mingmingming":["公理编年","学术",6,2,2],
	"niciyuan":["议席纪要","政务",2,1,2],
	"chong":["塔群合志","辖地",4,3,2],
	"default":["通用年鉴","提名",5,1,2]
}
const TRADITIONS = {
	"human":["炉边家谱","新生",10,1],
	"merfolk":["潮痕路记","探路",3,2],
	"dwarf":["山中旧账","减员",20,1],
	"elf":["林下纪年","生死",6,2],
	"orc":["迁营长歌","迁居",8,1],
	"newt":["空白名册","生死",3,1],
	"sign":["余符","减员",5,1],
	"swarm":["断塔余声","提名",4,1],
	"default":["在地记录","提名",3,1]
}
# 题材只决定选事。种族叙事资格与语句仍由当时的参与者和技能决定。
const INTERESTS = {
	"提名":[],"疆域":["explore","expand","retreat"],"民生":["birth","migration","food_transfer","feedback"],
	"学术":["discovery","effective","study"],"政务":["plan","invest","stores"],
	"辖地":["land","feedback","expand","retreat"],"新生":["birth"],"探路":["explore","feedback"],
	"减员":["death","conversion","explore"],"生死":["birth","death","conversion"],
	"迁居":["expand","migration"],"资源":["feedback"]
}
const NATIONAL = ["提名","疆域","民生","学术","政务","辖地","生死","资源"]
const LOCAL = ["提名","新生","减员","生死","探路","迁居","资源"]
const MAX_YEARS = 100


static func preset(key,national=true):
	var table = NATIONS if national else TRADITIONS
	var values = table.get(key,table.default)
	var rule = {"name":values[0],"focus":values[1],"memory":values[2],"interval":values[3]}
	if national:
		var volume = VOLUMES.get(key,VOLUMES.default)
		rule.merge({"slots":values[4],"span":volume[0],"limit":volume[1],"revise":true})
	return rule


static func defaults(reader):
	var rules = {"schema":VERSION,"nation":preset(reader),"species":{}}
	for id in TRADITIONS: rules.species[id] = preset(id,false)
	return rules


static func _whole(value,low,high):
	return (value is int or value is float) and value>=low and value<=high and int(value)==value


static func _rule(raw,national):
	if not raw is Dictionary or raw.size()!=(8 if national else 4): return {}
	if not raw.get("name") is String or raw.name.strip_edges()=="" or raw.name.length()>30 or "\n" in raw.name: return {}
	if not raw.get("focus") in (NATIONAL if national else LOCAL): return {}
	if not _whole(raw.get("memory"),0,MAX_YEARS) or not _whole(raw.get("interval"),1,10): return {}
	var rule = {"name":raw.name,"focus":raw.focus,"memory":int(raw.memory),"interval":int(raw.interval)}
	if national:
		if not _whole(raw.get("slots"),0,3): return {}
		if not _whole(raw.get("span"),1,20) or not _whole(raw.get("limit"),1,12) or not raw.get("revise") is bool: return {}
		rule.merge({"slots":int(raw.slots),"span":int(raw.span),"limit":int(raw.limit),"revise":raw.revise})
	return rule


# 先完整校验、重建，任何一项失败都不动原规则。兼容 JSON 数字。
static func validate(raw):
	if not raw is Dictionary or raw.size()!=3 or raw.get("schema") not in [VERSION,"charter-1"]: return {}
	var definition = raw.get("nation")
	if raw.schema=="charter-1":
		if not definition is Dictionary or definition.size()!=5: return {}
		var fallback = VOLUMES.default
		definition = definition.merged({"span":fallback[0],"limit":fallback[1],"revise":true})
	var nation = _rule(definition,true)
	if not nation or not raw.get("species") is Dictionary: return {}
	if not raw.species.has("default") or raw.species.size()>256: return {}
	var result = {"schema":VERSION,"nation":nation,"species":{}}
	for sid in raw.species:
		if not sid is String or sid.strip_edges()=="" or sid.length()>128: return {}
		var rule = _rule(raw.species[sid],false)
		if not rule: return {}
		result.species[sid] = rule
	return result


static func matches(rule,kind):
	return kind in INTERESTS[rule.focus]


static func due(year,interval):
	return year+(interval-year%interval)%interval
