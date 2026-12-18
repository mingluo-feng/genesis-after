extends RefCounted
## 新底图只保存分区公式。保留旧地理方案的读取与校验。
const Partition = preload("res://map/partition.gd")
const PARAMS = {
	"extent":["陆地范围",52,94,77,"控制从世界中心向外延伸的陆地范围。"],
	"roughness":["海岸破碎度",10,110,55,"值越大，海湾和离岸岛屿越多。"],
	"scale":["地貌尺度",25,180,100,"较小的尺度会产生更多细碎的岛屿。"],
	"warp":["轮廓扭曲",0,160,100,"控制陆地轮廓弯曲的程度。"],
	"ridges":["山脉尺度",35,200,100,"较高的值形成更绵长的山脊。"],
	"rain":["平均湿度",5,95,51,"影响林地分布、汇水量和河道。"],
	"heat":["低地温度",25,110,84,"高山和远离暖带的地方仍然更冷。"],
	"belt":["暖带位置",0,100,65,"0 在北端，100 在南端。"],
	"climate":["雨区尺度",25,200,100,"较高的值让干湿区域更集中。"]
}
const PRESETS = {
	"自然大陆":{},
	"辽阔大陆":{"extent":87,"roughness":32,"scale":132,"warp":55},
	"破碎群岛":{"extent":57,"roughness":108,"scale":31,"warp":125},
	"连绵高原":{"extent":82,"roughness":42,"ridges":178,"rain":36,"heat":64},
	"潮湿雨林":{"rain":82,"heat":103,"belt":50,"climate":155},
	"寒冷荒原":{"heat":44,"belt":93,"rain":26,"climate":75}
}


static func normalize(values):
	if values.has("partition"): return values.duplicate(true)
	var result = {}
	for key in PARAMS:
		if values.has(key) and values[key]!=PARAMS[key][3]: result[key] = int(values[key])
	return result


static func problem(values):
	if not values is Dictionary: return "底图参数格式无效"
	if values.has("partition"):
		if values.size()!=1: return "分区方案不能混入旧地理参数"
		if values.partition is Dictionary and values.partition.size()==1 and values.partition.get("grouped")==1: return ""
		return Partition.compile(values.partition).get("error","")
	for key in values:
		if not PARAMS.has(key): return "未知的底图参数"
		var v = values[key]
		var p = PARAMS[key]
		if typeof(v) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(v) or v!=floorf(v) or v<p[1] or v>p[2]:
			return p[0]+"超出范围"
	return ""
