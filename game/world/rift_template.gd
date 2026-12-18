extends RefCounted
## 工坊模板与随附作品共用的创作数据。地图、法则与地块在创建时展开。
const Groups = preload("res://map/group_plan.gd")
const P = preload("res://simulation/tiles/laws/presets.gd")
# 地区内各族按年结算，数值单位为千分点。另有响应列表的种族可自行选择是否采用。
const BURN = {"field":"温度","sign":">=","threshold":100,"effect":"mortality","amount":100}
const LAND = {
	"烬麦原":[5,"左侧","穗麦禾金赤风狐烬石雀铜南炽牧","原丘田野坂垄",43,66],
	"琉晶林":[4,"右侧","琉晶紫棱赤玉璃镜雀鸦瑛曜棘辉","林麓坡谷苑坞",65,69],
	"火绒坡":[3,"带状","火绒炭灰赤橙金砂烟星炬焰红烬","坡谷台坪坳原",32,78],
	"黑曜岭":[3,"上方","铁赤磁岩砾铜黑烟炭炉斧石苍北","峰梁隘岗岭崖",6,55],
	"熔岩河":[3,"带状","熔烈赤灼焦炎焰烙烬火金炽裂曜","脉喉隙渊沟口",0,100],
}


# 可换图的地块法则。地区对象由编辑器提供，只结算热量与非裸地的再生。
static func _laws():
	var p = P.empty()
	p.name = "地热原野"
	p.native_layout = true
	p.substrate = preload("res://map/partition.gd").VERSION
	for key in ["objects","links","space"]: p.erase(key)
	for key in P.ROLES:
		var f = P.field(key)
		if key in ["年降雨","热量","旱损","涝损"]: f.reset = true
		if key in ["土壤水","地表水","地下水"]: f.total = true
		p.fields.append(f)
		p.outputs[key] = key
	p.fields.append(P.field("地温").merged({"input":"温度"}))
	p.rules = [
		P.rule("地热","自身","地块","全部",[],[P.effect("增加","","A.热量","A.地温*10")]),
		P.rule("余烬萌发","自身","地块","全部",[P.condition("A.植被",">","0")],
			[P.effect("增加","","A.植被","min(max(0,70-A.植被),A.地温*0.025)")])]
	return p


static func configure(plan,groups):
	plan.tile_laws = _laws()
	plan.habitat.profiles["*"].responses = [BURN.duplicate()]
	plan.view_layers = preload("res://map/view_settings.gd").defaults()
	plan.view_layers.visibility = {"fields":40,"rivers":0,"pools":0,"vegetation":0}
	groups.distribution = []
	for row in groups.rows:
		var tile = plan.world_tiles[row.tile]
		var s = LAND[tile.name]
		tile.naming = Groups.Types.Names.defaults("")
		tile.naming.first = s[2]
		tile.naming.last = s[3]
		tile.attributes["温度"] = s[5]
		tile.params.merge({"suffix":s[3],"土壤水":0,"植被":s[4],"cover_gain":0},true)
		if tile.name=="熔岩河":
			tile.params.merge({"skills":[],"habitat":0,"food_capacity":0,"farm":0,"food":0,
				"clear_limit":0,"road_limit":0,"industry":2,"ore":2},true)
		row.weight = s[0]
		row.area_weight = row.weight
		row.vary = 32
		var rule = Groups.Distribution.make("g/"+row.id)
		rule.id = ("rift/"+row.id).sha256_text().left(16)
		rule.name = tile.name+" · "+s[1]
		rule.mode = s[1]
		if rule.mode=="带状":
			row.merge({"shape":"曲折形","ratio":4.5,"rough":86,"compact":20},true)
			rule.angle = 30
			rule.spread = 24 if tile.name=="火绒坡" else 9
			rule.weight = 70 if tile.name=="火绒坡" else 100
		if tile.name=="熔岩河":
			rule.mode = "公式"
			rule.name = "主谷和支脉"
			rule.formula = "100-5*min(abs(A.纵坐标-0.72*A.横坐标-10),abs(A.纵坐标+1.25*A.横坐标-112))"
		groups.distribution.append(rule)
