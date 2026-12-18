extends RefCounted
## 供后续记录模块按归属和主题查询。只返回设定，不生成文字或事件。

const FIELDS := ["id","name","scope","owners","family","effect","points","topics","hint","exclusive","notes","report"]


const EVENTS = {"explore":"探路","claim":"拓地","study":"研究","discovery":"发现","rule":"统治提升","allocation":"分配",
	"stores":"余粮","famine":"缺粮","transfer":"运粮"}
const TOKENS = {"explore":["地区","地形","结果"],"claim":["地区","辖区"],"study":["研究"],"discovery":["等级"],
	"rule":["等级"],"allocation":["分配"],"stores":["余粮","缺粮"],"famine":["余粮","缺粮"],"transfer":["起点","终点","数量"]}


static func valid_notes(notes):
	if not notes is Dictionary or notes.is_empty(): return false
	for topic in notes:
		var line = notes[topic]
		if not TOKENS.has(topic) or not line is String or not line.strip_edges() or line.length()>160 or line.strip_escapes()!=line: return false
		for token in TOKENS[topic]: line = line.replace("{"+token+"}","")
		if "{" in line or "}" in line: return false
	return true


static func valid(skill: Dictionary) -> bool:
	if skill.has("notes") and not valid_notes(skill.notes): return false
	if skill.get("points") != 0 or not skill.get("topics") is Array or skill.topics.is_empty():
		return false
	if not skill.get("hint") is String or skill.hint.strip_edges().is_empty():
		return false
	for key in skill:
		if key not in FIELDS:
			return false
	for topic in skill.topics:
		if not topic is String or topic.strip_edges().is_empty() or skill.topics.count(topic) != 1:
			return false
	return true


# 由调用方从史料确定归属，勿按当前地块居民推断历史当事族别。
static func lookup(state: Dictionary, country: String, species := "", topic := "") -> Array:
	var result := []
	for table in ["countries","species"]:
		var owner: String = country if table == "countries" else species
		if owner.is_empty():
			continue
		var matches := {}
		for skill in state.get(table, {}).get(owner, {}).get("growth_skills", []):
			if skill.get("effect") == "narrative" and (topic.is_empty() or topic in skill.topics):
				matches[skill.id] = skill
		var ids := matches.keys()
		ids.sort()
		for id in ids:
			result.append({"table":table, "owner":owner, "skill":matches[id].duplicate(true)})
	return result
