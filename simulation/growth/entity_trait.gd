extends RefCounted
## 国家的实体特性只在地区上结算。活动是按地区与剩余天数合并的强度，不分配个体。
static func _whole(n,low,high):
	return (n is int or n is float) and is_finite(n) and n >= low and n <= high and n == int(n)


static func valid(skill):
	if not skill.get("name") is String or skill.name.strip_edges().is_empty() or skill.name.length() > 24 or "\n" in skill.name: return false
	if skill.get("exclusive") != "regional_activity" or skill.get("family") != "实体特性": return false
	var b = skill.get("entity")
	if not b is Dictionary or b.size() != 5 or b.get("motion") not in ["wind","still"]: return false
	if not _whole(b.get("days"),1,1000000) or not _whole(b.get("initial"),0,100) or not _whole(b.get("per_visit"),0,1000000): return false
	if not b.get("destroy") is Array or b.destroy.size() > 2: return false
	for layer in b.destroy:
		if layer not in ["settlement","facility"] or b.destroy.count(layer) != 1: return false
	return true


static func describe(skill):
	var b = skill.entity
	var lines = ["随风移动" if b.motion == "wind" else "停留原地","持续 %d 天" % b.days]
	if b.destroy: lines.append("摧毁"+"和".join(b.destroy.map(func(k): return "聚落" if k == "settlement" else "设施")))
	if b.per_visit: lines.append("每日留下 %d 份遗留物" % b.per_visit)
	lines.append("在世界设定中投放")
	return " · ".join(lines)
