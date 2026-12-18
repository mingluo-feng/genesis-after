extends RefCounted
## 月盘中央的湖泊与林地分别参与水域和陆地结算。
const Packs = preload("res://simulation/countries/civilizations.gd")
const Groups = preload("res://map/group_plan.gd")


static func _moon_disk(plan):
	var groups = plan.generator.groups
	groups.layout = Groups.Zones.initial()
	var zone = groups.layout.zones.front()
	zone.id = "moon/disk".sha256_text().left(16)
	zone.name = "月盘"
	zone.shape = Groups.Zones.SHAPES.find("圆形")
	zone.ratio = 1.0
	groups.distribution = []
	var lake = Groups.Types.natural().filter(func(t):return t.name=="湖泊地块").front()
	lake.name = "月镜湖"
	lake.id = Groups.Types.identity(lake.name)
	preload("res://game/world/world_templates.gd").prepare_tile(lake)
	plan.world_tiles[lake.id] = lake
	var basin = Groups.group(lake)
	basin.id = lake.id.sha256_text().left(16)
	groups.rows.append(basin)
	var plots = {
		"月镜湖":[2,"中心","月盘中央蓄水","2147af","5bbfff","环境·水深","湖潭渊湾池"],
		"月影林":[5,"环状","月影林环湖而生","1b2e4b","228b80","环境·森林","苑庭林榭阁"],
		"微光原":[3,"下方","微光原向南延伸","574375","ad8bce","环境·湿度","原坪陌垣畴"],
		"落星岭":[2,"上方","落星岭横亘北境","716389","c9c9ee","环境·海拔","岭崖峰台壁"]}
	for row in groups.rows:
		var plot = plots[row.name]
		row.weight = plot[0]
		row.area_weight = plot[0]
		row.vary = 18
		var rule = Groups.Distribution.make("g/"+row.id)
		rule.id = ("moon/"+row.id).sha256_text().left(16)
		rule.mode = plot[1]
		rule.name = plot[2]
		rule.weight = 100
		rule.spread = 18
		groups.distribution.append(rule)
		var tile = plan.world_tiles[row.tile]
		tile.params.suffix = plot[6]
		tile.drawing.merge({"mix":76,"low":plot[3],"high":plot[4],
			"tint":{"source":plot[5],"min":0,"max":100}},true)
	plan.generator = Groups.recipe(groups,plan.world_tiles)


static func _found(plan,homes,title,home,crest,color,style,stats,industries,policy,story,people):
	var cid = "user_"+("moon/"+crest).sha256_text().left(24)
	var country = {"schema":1,"id":cid,"name":title,"color":color,"style":style,"crest_id":crest,
		"story":story,"stats":stats,"industries":industries,"policy":policy,
		"population_mix":{},"species_profiles":{}}
	for group in people:
		var sid = group[0]
		if sid is Dictionary:
			sid = Packs.Species.key(group[0])
			country.species_profiles[sid] = group[0]
		country.population_mix[sid] = group[1]
	plan.bundled[cid] = Packs.with_base(country)
	homes[cid] = home


static func design(plan):
	_moon_disk(plan)
	plan.profile.description = "月镜湖畔生着深林，北方的落星岭里埋着星砂，南边是微光原。月精灵用月华点灯，花灵靠魔力结籽，夜魇在岩壁间凿出一座不眠之城。"
	plan.bundled = {}
	var homes = {}
	var silver = {"name":"月精灵","description":"栖身树冠，在月华丰沛的林间以银镜引光，照亮夜间作坊。",
		"traits":["canopy","woodcraft","star","leaf_years"],
		"habitat":{"consumption":{"月华":5},"responses":[
			{"field":"月华","sign":">=","threshold":40,"effect":"work","amount":20}]}}
	var moth = {"name":"灯蛾妖精","description":"背着花粉穿行林间，两两合翅，便能替一株花苗挡住整夜的冷雨。",
		"traits":["thrift","brood","exchange","birth_song"],
		"habitat":{"consumption":{"魔力":2},"responses":[
			{"field":"魔力","sign":">=","threshold":40,"effect":"work","amount":12}]}}
	var bud = {"name":"花灵","description":"在树下结籽。花苞要吸足魔力才能成片绽放，稀疏的原野上很难养出同样多的新芽。",
		"traits":["forager","seed","kin"],"habitat":{"consumption":{"魔力":7},"responses":[
			{"field":"魔力","sign":">=","threshold":120,"effect":"birth","amount":24}]}}
	var dusk = {"name":"夜魇","description":"用星砂磨亮额心的复眼。岩壁是他们的屋顶，细窄的山路两旁种满了耐寒的谷子。",
		"traits":["rock","terrace","thrift","star","hidden_roll"],"habitat":{"consumption":{"星砂":4},"responses":[
			{"field":"星砂","sign":">=","threshold":45,"effect":"work","amount":24}]}}
	var elder = {"name":"行走古木","description":"幼树长成极慢，每逢魔力丰足的年景，树皮上的伤口便会自行闭合。老树用年轮保存议事记录。",
		"traits":["slow","rings","canopy","thrift","leaf_years"],"habitat":{"consumption":{"魔力":3},"responses":[
			{"field":"魔力","sign":">=","threshold":100,"effect":"mortality","amount":-10}]}}
	_found(plan,homes,"银月王庭","月影林","moon","#90dfff","tuomatou",
		{"pop":3,"tech":3,"rule":4,"culture":5},{"farm":63,"mine":12,"lab":25},
		Packs.make_policy("森林","culture"),
		"王冠由七面小银镜缝成。每逢新月，王庭把它拆开，各坊分得一面，轮流点亮树冠间的长桥。只有七坊都交回镜子，王座的主人才能再戴上它。",
		[[silver,10000]])
	_found(plan,homes,"迷途者联盟","微光原","fire","#ffae65","niciyuan",
		{"pop":5,"tech":3,"rule":3,"culture":2},{"farm":72,"mine":18,"lab":10},
		Packs.make_policy("平原","rule"),
		"初到原上的车队绕了整整一圈，又撞见自己留下的篝火。人类卸下麦种，兽人支起大帐，矮人把车轴打成路标。如今每一座驿站都在门边留着一口热锅，过路人添一把谷子就能住下。",
		[["human",5000],["orc",3000],["dwarf",2000]])
	_found(plan,homes,"萤火花园","月影林","butterfly","#ffc2dc","chong",
		{"pop":3,"tech":2,"rule":3,"culture":4},{"farm":68,"mine":10,"lab":22},
		Packs.make_policy("森林","rule"),
		"一只灯蛾曾把整座花园的种子背过山口。从那年起，花灵便将新结的种子分作两份，一份留在根旁，一份交给远飞的妖精。两族每年在最早亮起的花苞下重订盟约。",
		[[moth,4000],[bud,6000]])
	_found(plan,homes,"永夜巢群","落星岭","polaris","#c0a0ff","leviathan",
		{"pop":2,"tech":5,"rule":3,"culture":2},{"farm":65,"mine":25,"lab":10},
		Packs.make_policy("山地","tech"),
		"第一场星雨打穿了山腹。夜魇循着微光凿出一条条巷道，把掘出的碎石垒成梯田。巢门上刻着每条矿脉最初的深度，巡夜人每走完一趟，便在旁边记下新的刻线。",
		[[dusk,10000]])
	_found(plan,homes,"古木议会","月影林","pine","#9cd585","mingmingming",
		{"pop":4,"tech":3,"rule":5,"culture":4},{"farm":58,"mine":14,"lab":28},
		Packs.make_policy("森林","tech"),
		"古木把提议刻在自己的枝条上，等伤口合拢，再请精灵读出纹路。年轻的信使常常要走遍各地，才能集齐上一代留下的答复。议会至今还空着一个树坑，留给那棵独自去看山外的老树。",
		[[elder,7000],["elf",3000]])
	return homes
