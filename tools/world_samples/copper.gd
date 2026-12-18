extends RefCounted
## 铜海的矿藏有限。电能和冷却液可以再生，产量却只够一座中型聚落。
const Packs = preload("res://simulation/countries/civilizations.gd")
const Groups = preload("res://map/group_plan.gd")


static func design(plan):
	plan.profile.description = "大停机后，五座城各自重启。集电原的灯阵和冷凝谷的泵站还能自行运转，赤铜岭的金属却越铸越少。人类在旧车厢里种麦，隔壁的邻居只等一次充电。"
	_layout(plan)
	var core = _machine("集群智械","每个节点只存一小段记忆。接入邻近机群后，便能借调彼此的算力。",
		["cluster","kin","recall"],"电能",5,120,"work",18)
	var caster = _machine("铸造者","母炉把旧模具上的刻痕留给新机体。金属充足时，更多新铸的孩子能走出炉门。",
		["rock","terrace"],"金属",10,200,"birth",30)
	var hand = _machine("机仆","随车搬运线圈和零件。散落在外的新工班擅长就地搭起简易车间。",
		["camp","nomad"],"电能",2,60,"work",10)
	var liquid = _machine("液态机械","记忆寄存在流动的薄膜里。低温回路用冷却液维持形态，余量充裕时可分出新个体。",
		["pack","slow"],"冷却液",3,90,"birth",45)
	var gear = _machine("自律机械","各台机体保有自己的设计图。和不同构造的伙伴一同定居时，彼此交换修配技巧。",
		["exchange","fluid"],"电能",3,80,"work",12)
	var salvager = {"name":"改造人","description":"拾荒人给子女留下可以替换的义肢。金属储量充足时，工匠会把损坏的肢件全部换新。",
		"traits":["thrift","learning","camp"],"habitat":{"consumption":{"金属":3},
			"responses":[{"field":"金属","sign":">=","threshold":100,"effect":"work","amount":20}]}}

	plan.bundled = {}
	var homes = {}
	_add(plan,homes,"core","统合计算中枢","集电原","#f8da54","polaris",
		"大停机那夜，值班员只来得及把最后一份城图拆成四百段，分别送进四百盏路灯。天亮时，灯盏互相询问方位，拼回了一座城。如今每逢建城日，全城仍要依次熄灯，再由邻居喊醒。",
		{"pop":4,"rule":6,"tech":8,"culture":2},"平原","tech",[15,35,50],[[core,10000]])
	_add(plan,homes,"forge","第七铸造厂","赤铜岭","#ff7648","fire",
		"一至六号炉的铁水全浇成了兵器。七号炉的看火人私藏了一套小小的身躯模具，替自己铸了个接班人。炉门上的铜牌至今一面刻着每一批孩子的名字，另一面记着山里还剩多少矿。",
		{"pop":3,"rule":5,"tech":6,"culture":3},"山地","rule",[10,65,25],[[caster,10000]])
	_add(plan,homes,"rail","锈海拾荒团","赤铜岭","#97d571","peak",
		"一列满载伤员的货车在山口耗尽燃料。人们拆下牵引杆做义腿，把车顶掀开种麦。后来每年都有新车厢接上来，车头那块写着终点站的木牌，成了镇上第一块路标。",
		{"pop":3,"rule":3,"tech":3,"culture":5},"山地","culture",[60,25,15],[["human",6000],[salvager,4000]])
	_add(plan,homes,"coolant","恒温协议","冷凝谷","#5fddf4","wave",
		"旧厂关闭时，守泵人把钥匙扔进了蓄液池。多年后，一只透明的手从水下把钥匙递了回来。谷中每条回路都有一席议位，议事时，代表们沿着玻璃管汇入同一只冷罐。",
		{"pop":4,"rule":7,"tech":4,"culture":4},"平原","rule",[20,45,35],[[liquid,10000]])
	_add(plan,homes,"gear","自由齿轮联邦","集电原","#ce9bff","wing",
		"原厂给每台机器配了一把只能由主人拧动的钥匙。工班逃到集电原，第一件事就是把钥匙互换。现在联邦最热闹的节日仍是换件集市，摊主会给新来的机仆免费锉开锁孔。",
		{"pop":5,"rule":3,"tech":4,"culture":6},"平原","culture",[20,50,30],[[gear,6000],[hand,4000]])
	return homes


static func _machine(title,story,skills,resource,rate,threshold,effect,amount):
	var diet = {"name":"机体供能","trigger":"always","stat":"ration_pct","amount":-100}
	var id = Packs.Species.trait_key(diet)
	return {"name":title,"description":story,"traits":skills+[id],"custom_traits":{id:diet},
		"habitat":{"breath":"none","heat":[0,1000],"humidity":[0,100],"wind":[0,100],
			"consumption":{resource:rate},
			"responses":[{"field":resource,"sign":">=","threshold":threshold,"effect":effect,"amount":amount}]}}


static func _add(plan,homes,key,title,home,color,crest,story,stats,terrain,priority,industries,residents):
	var p = Packs.catalog().new_country
	p.id = "user_"+("copper/"+key).sha256_text().left(24)
	p.name = title
	p.story = story
	p.color = color
	p.crest_id = crest
	p.style = "leviathan"
	p.stats = stats
	p.policy = Packs.make_policy(terrain,priority)
	p.industries = industries
	p.field_preferences = {"support_first":true} if key in ["core","coolant"] else {}
	p.population_mix = {}
	p.species_profiles = {}
	for row in residents:
		var sid = row[0]
		if sid is Dictionary:
			sid = Packs.Species.key(row[0])
			p.species_profiles[sid] = row[0]
		p.population_mix[sid] = row[1]
	plan.bundled[p.id] = Packs.with_base(p)
	homes[p.id] = home


static func _layout(plan):
	# 直线切区，冷却带贯穿中轴。色阶随当地库存变化，枯竭时退成铁灰色。
	var layout = {
		"集电原":["电能",250,"d7b84d","东、西、北、南、弧光、伏安、日轮、紫电、雷鸣、黄铜","塔、站、线、场、台、枢纽","均匀"],
		"赤铜岭":["金属",600,"ce6c43","东、西、北、南、锈、黑铁、青铜、烟、炉心、赤","窑、井、矿、岭、坡、炉","边缘"],
		"冷凝谷":["冷却液",180,"4bb8cd","东、西、北、南、雾、玻璃、蓝、白、寒、深","池、泵、阀、井、管、渠","带状"]}
	var groups = plan.generator.groups
	groups.distribution = []
	for row in groups.rows:
		var spec = layout[row.name]
		var tile = plan.world_tiles[row.tile]
		tile.naming = {"first":spec[3],"last":spec[4],"pattern":"{甲}{乙}","condition":{},"retry":true}
		tile.drawing.merge({"low":"272c35","high":spec[2],"mix":85,
			"tint":{"source":spec[0],"min":0,"max":spec[1]}},true)
		row.merge({"shape":"规则多边","rough":0,"compact":100,"ratio":1,"direction":1},true)
		var rule = Groups.Distribution.make("g/"+row.id)
		rule.id = ("copper/"+row.id).sha256_text().left(16)
		rule.name = row.name+" · "+spec[5]
		rule.mode = spec[5]
		rule.angle = 90
		rule.spread = 25
		groups.distribution.append(rule)
	plan.generator = Groups.recipe(groups,plan.world_tiles)
