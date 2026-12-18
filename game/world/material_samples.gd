extends RefCounted
## 只在取用时创建副本。样例没有个人作品路径，也不参与首次安装或旧世界迁移。
const Types = preload("res://simulation/tiles/tile_types.gd")
const Features = Types.Features
const VEGETATION = {
	"湿林":{"base":"森林","canopy":800,"grass":300,"tip":"树草共用土壤水。比较第一年两者的耗水量，再看林冠是否收缩。"},
	"草原":{"base":"平原","canopy":0,"grass":750,"tip":"这里起初只有草。与湿林相邻时，观察树木能否从邻地传入。"},
	"裸地":{"base":"平原","canopy":0,"grass":0,"tip":"两种植物都从零开始。把它放在草原旁边，与没有邻地种源的地区对照。"}
}
const BASE_HINTS = {
	"云海":"河谷与山林相间。适合第一次选址，比较不同首都附近的水源。",
	"南海":"海平面较高。沿海岸线寻找港湾，比较水陆通路。",
	"重峦":"山势起伏较大。沿山脊寻找通道。",
	"苍原":"地区较多、山势较低。适合观察平原上的聚落与道路。"
}


static func vegetation(name):
	var spec = VEGETATION[name]
	var seed = Features.local(name+"初值")
	seed.attributes = {"初始林冠":spec.canopy,"初始草被":spec.grass}
	return Features.switch_kind(seed)


static func features():
	var items = Features.examples()
	for name in VEGETATION: items.append(vegetation(name))
	return items


static func tiles():
	var bases = {}
	for d in Types.natural(): bases[d.name] = d
	var result = []
	for name in VEGETATION:
		var spec = VEGETATION[name]
		var tile = bases[spec.base+"地块"].duplicate(true)
		tile.name = name
		tile.id = Types.identity(name)
		tile.params.limits = {}
		tile.params.cover_gain = 0
		tile.params["植被"] = roundi((spec.canopy+spec.grass-spec.canopy*spec.grass*.001)*.1)
		tile.features = [vegetation(name)]
		if name=="裸地": tile.image = Types.texture(false,Color("997354"))
		result.append(tile)
	return result


static func seed_text(values):
	return "初始林冠　%s%%　　 初始草被　%s%%" % [String.num(values["初始林冠"]*.1,1),String.num(values["初始草被"]*.1,1)]
