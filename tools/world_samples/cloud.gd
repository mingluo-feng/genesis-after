extends RefCounted
## 五国环湖而居。灵气可再生，灵石则会随石灵的消耗渐渐枯竭。
const Packs = preload("res://simulation/countries/civilizations.gd")
const Groups = preload("res://map/group_plan.gd")
const Types = Groups.Types


static func _island(plan):
	var groups = plan.generator.groups
	groups.layout = Groups.Zones.initial()
	var zone = groups.layout.zones.front()
	zone.name = "长风洲"
	zone.id = ("cloud/"+zone.name).sha256_text().left(16)
	zone.shape = Groups.Zones.SHAPES.find("不规则")
	zone.ratio = 1.6
	var waters = {"湿地地块":"龙涎滩","湖泊地块":"镜湖"}
	for tile in Types.natural():
		if tile.name not in waters: continue
		tile.name = waters[tile.name]
		tile.id = Types.identity(tile.name)
		preload("res://game/world/world_templates.gd").prepare_tile(tile)
		if tile.name=="龙涎滩":
			tile.params["地表水"] = 60
			tile.params["土壤水"] = 145
		plan.world_tiles[tile.id] = tile
		var row = Groups.group(tile)
		row.id = tile.id.sha256_text().left(16)
		groups.rows.append(row)
	var plots = {
		"云泽原":[34,"下方","稻鹤雁汀霁阳桑东玉锦长安","原田畴渡乡","afab7a","f2dda0"],
		"丹草林":[27,"左侧","桃丹枫霞松赤芝梅霜青凤岚","林坞麓谷苑","764847","e49774"],
		"灵脉山":[32,"上方","天玉玄瑶霄紫琼雪星苍太虚","峰岳嶂台崖","4d7487","cedee4"],
		"龙涎滩":[15,"右侧","龙珠苇白螺鲤雨沧碧潮云江","泽汀湾滩津","397a72","83d0b7"],
		"镜湖":[12,"指定坐标","明澄寒水青碧斜映夕素流月","湖潭池渊泉","254e76","639fca"]}
	groups.distribution = []
	groups.total = 0
	for row in groups.rows:
		var s = plots[row.name]
		row.mode = 1
		row.count = s[0]
		row.area_weight = row.count
		row.vary = 24
		groups.total += row.count
		var rule = Groups.Distribution.make("g/"+row.id)
		rule.id = ("cloud/"+row.id).sha256_text().left(16)
		rule.mode = s[1]
		if row.name=="镜湖":
			rule.x = 70
			rule.weight = 100
		rule.name = row.name+" · "+rule.mode
		groups.distribution.append(rule)
		var tile = plan.world_tiles[row.tile]
		tile.naming = Types.Names.defaults("")
		tile.naming.first = s[2]
		tile.naming.last = s[3]
		tile.drawing.merge({"mix":78,"low":s[4],"high":s[5],
			"tint":{"source":"环境·湿度","min":0,"max":100}},true)
	plan.regions = groups.total
	plan.generator = Groups.recipe(groups,plan.world_tiles)


static func _found(plan,homes,title,home,color,crest,style,stats,industries,policy,people,story):
	var id = "user_"+("cloud/"+title).sha256_text().left(24)
	var country = {"schema":1,"id":id,"name":title,"color":color,"crest_id":crest,"style":style,
		"stats":stats,"industries":industries,"policy":policy,"story":story,
		"population_mix":{},"species_profiles":{}}
	for pair in people:
		var sid = Packs.Species.key(pair[0])
		country.population_mix[sid] = pair[1]
		country.species_profiles[sid] = pair[0]
	plan.bundled[id] = Packs.with_base(country)
	homes[id] = home


static func design(plan):
	_island(plan)
	plan.profile.description = "长风洲浮在云海上。丹草林在西，灵脉山横亘北方，龙宫守着东边的湖泽。山中的灵气年年复苏，石灵赖以续骨的灵石却用一块少一块。"
	plan.bundled = {}
	var homes = {}
	var human = Packs.Species.builtin("human","人类")
	var merfolk = Packs.Species.builtin("merfolk","鲛人")
	var spirit = {"name":"先天灵族","description":"依灵脉修行。灵气达到百点时，每年累积十二点修为，修为满三十六点便可御物劳作。",
		"traits":["thrift","trail","star","home_tales"],
		"habitat":{"consumption":{"灵气":8},"attributes":{"attr_1":{"name":"修为","initial":0,"min":0,"max":100,"carry":true}},
			"responses":[{"field":"灵气","sign":">=","threshold":100,"effect":"attr_1","amount":12},
				{"source":"species","field":"attr_1","sign":">=","threshold":36,"effect":"work","amount":30}]}}
	var fox = {"name":"赤狐妖","description":"在丹草林中辨药，用药露帮幼狐度过第一次换毛。","traits":["woodcraft","exchange","brood","birth_song"],
		"habitat":{"consumption":{"灵药":3},"responses":[{"field":"灵药","sign":">=","threshold":35,"effect":"birth","amount":24}]}}
	var tiger = {"name":"山君","description":"独行时善于开拓，能背负粮袋走过险峻山道。","traits":["nomad","trail","appetite","road_chant"]}
	var herb = {"name":"草木精怪","description":"藏身林冠，遇到灵药丰足的年份便能分出藤蔓帮忙采收。","traits":["canopy","forager","seed","leaf_years"],
		"habitat":{"responses":[{"field":"灵药","sign":">=","threshold":40,"effect":"work","amount":20}]}}
	var stone = {"name":"石灵","description":"每百人每年耗用两份灵石修补骨节。灵石充足时，石灵能用双臂撑起整座矿棚。","traits":["rock","terrace","slow","thrift","hearth_names"],
		"habitat":{"breath":"none","consumption":{"灵石":2},"responses":[{"field":"灵石","sign":">=","threshold":25,"effect":"work","amount":25}]}}
	var dragon = {"name":"龙裔","description":"以湖泽为家，在芦荡中编筏，在深潭里养育幼龙。","traits":["rush","bog","slow","tide_marks"],
		"habitat":{"breath":"amphibious","humidity":[45,100],"salt":[0,65],"water_heat":[100,900]}}
	_found(plan,homes,"大乾王朝","云泽原","#eab74a","sun","tuomatou",
		{"pop":6,"rule":5,"tech":2,"culture":3},{"farm":76,"mine":12,"lab":12},Packs.make_policy("平原","rule"),
		[[human,10000]],
		"云海涨起的第一年，失了故乡的人沿着麦垄扎棚。户部收不到旧籍，便把领种的木牌一劈两半，一半归农户，一半入官仓。如今大乾的户册翻开第一页，仍能摸到木头上的麦芒。")
	_found(plan,homes,"镇岳石国","灵脉山","#d991bd","peak","mingmingming",
		{"pop":3,"rule":4,"tech":4,"culture":2},{"farm":51,"mine":34,"lab":15},Packs.make_policy("山地","tech"),
		[[stone,10000]],
		"山腹中立着一排空像，模样与城里的石灵一一相应。每次续骨，匠人都要从空像上凿去等重的石料。最老的几尊如今只剩了脚踝。朝议散后，总有人独自去看那排石足。")
	_found(plan,homes,"万妖山","丹草林","#df6a50","sprout","chong",
		{"pop":4,"rule":3,"tech":2,"culture":3},{"farm":65,"mine":15,"lab":20},Packs.make_policy("森林","rule"),
		[[fox,4500],[tiger,2500],[herb,3000]],
		"一场山火之后，赤狐衔回半袋种子，山君刨开焦土，幸存的草木精怪把根须探入山泉。新芽破土那天，三族约好每年在第一株丹草开花时相见，轮流执掌山印。")
	_found(plan,homes,"太虚仙宗","灵脉山","#b1a5fa","wing","mingmingming",
		{"pop":2,"rule":2,"tech":5,"culture":5},{"farm":55,"mine":10,"lab":35},Packs.make_policy("山地","culture"),
		[[spirit,7000],[human,3000]],
		"入门先领一副扁担。石阶尽头有口泉，山下有三十亩梯田，挑水的人得赶在辰时前走完一趟。哪一天木桶自己飞过了山门，弟子便把扁担挂上梁，替后来的人修补石阶。")
	_found(plan,homes,"沧溟龙宫","龙涎滩","#42c7dd","wave","leviathan",
		{"pop":3,"rule":3,"tech":3,"culture":4},{"farm":66,"mine":13,"lab":21},Packs.make_policy("水域","tech"),
		[[dragon,4000],[merfolk,6000]],
		"镜湖浮上云海时，鲛人的村子还在湖底，龙裔便把宫梁拆下来，扎成一座浮市。水上水下各挂半口铜钟。两声同时响起，船家就知道今日可以开市了。")
	return homes
