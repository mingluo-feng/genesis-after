extends RefCounted
## 熔火原野。五邦各自依靠首都的地热产物，跨过熔岩带后要另寻补给。
const Packs = preload("res://simulation/countries/civilizations.gd")


static func _country(plan,homes,title,home,color,crest,stats,industry,terrain,target,people,story):
	var country = Packs.catalog().new_country
	country.id = "user_"+("river/"+title).sha256_text().left(24)
	country.name = title
	country.style = "tuomatou"
	country.crest_id = crest
	country.color = color
	country.story = story
	country.policy = Packs.make_policy(terrain,target)
	country.stats = stats
	country.industries = {"farm":industry[0],"mine":industry[1],"lab":industry[2]}
	country.population_mix = {}
	country.species_profiles = {}
	for pair in people:
		var sid = Packs.Species.key(pair[0])
		country.population_mix[sid] = pair[1]
		country.species_profiles[sid] = pair[0]
	plan.bundled[country.id] = Packs.with_base(country)
	homes[country.id] = home


static func _folk(title,story,traits,stock,rate,threshold,effect,heatproof=false):
	var responses = [{"field":stock,"sign":">=","threshold":threshold,"effect":effect,"amount":20}]
	if not heatproof: responses.append(preload("res://game/world/rift_template.gd").BURN.duplicate())
	return {"name":title,"description":story,"traits":traits,
		"habitat":{"humidity":[0,25],"oxygen":[45,100],"heat":[480,880],"consumption":{stock:rate},"responses":responses}}


static func design(plan):
	plan.profile.description = "熔岩从黑曜岭下穿过原野。西边的烬麦靠地热抽穗，东边的晶林每年结出新晶。五邦都可在熔岩上定都。每年结算时，熔岩区的居民因灼伤额外死亡 100‰，绒火群免疫。"
	plan.bundled = {}
	var homes = {}
	var millers = _folk("灰裔","把烬麦碾成细粉，填满胸前的火囊。麦粒充足时便能分出新火。",
		["downs","kin","birth_song"],"烬麦",4,45,"birth")
	var crystal = _folk("晶灵","在晶簇中长出新的棱面。新晶充足时，幼体更容易成形。",
		["canopy","slow","thrift","leaf_years"],"琉晶",4,75,"birth")
	var herd = _folk("炉角兽","用长角掘取埋在灰下的烬麦。吃饱后能背着整座炉架迁徙。",
		["downs","appetite","kin","road_chant"],"烬麦",6,45,"work")
	var smiths = _folk("铁心族","每年用曜铁补铸关节，矿石充足时能轮班开炉。",
		["slow","thrift","road_chant"],"曜铁",5,90,"work")
	var sparks = _folk("绒火群","火星寄居在耐热的绒丛里，能抵御熔岩灼伤。攒足火绒，一团火就能分成两簇。",
		["cluster","clans","quick","birth_song"],"火绒",4,30,"birth",true)
	_country(plan,homes,"烬穗王国","烬麦原","#ebbc48","sun",{"pop":5,"rule":4,"tech":2,"culture":2},[75,10,15],"平原","rule",[[millers,10000]],
		"熔岩吞掉旧王宫那年，王后带着三袋烬麦走遍西坡。借种的人各交一束麦穗，合筑了一座石仓。如今加冕仍在仓门前举行，第一件国事是当众过秤。")
	_country(plan,homes,"千棱庭","琉晶林","#eb91b1","pine",{"pop":4,"rule":2,"tech":3,"culture":4},[55,10,35],"森林","culture",[[crystal,10000]],
		"晶灵在林间架起长桥，把今年长出的琉晶嵌在桥栏上。哪几枚留作育幼，哪几枚磨成镜片，得等桥头最后一场议会散了才有定论。")
	_country(plan,homes,"赤角部落","烬麦原","#db6549","fire",{"pop":4,"rule":2,"tech":2,"culture":2},[65,25,10],"平原","rule",[[herd,10000]],
		"领兽把长角探进灰里，挑出第一束金穗，背上的炉架便一座接一座卸下来。旧营的火塘边总埋着一罐烬麦，留给来年折返的族群。")
	_country(plan,homes,"岩炉公国","黑曜岭","#c3b1a1","peak",{"pop":3,"rule":3,"tech":5,"culture":2},[45,35,20],"山地","tech",[[smiths,10000]],
		"地震封住旧矿口后，两班铁心族隔着石壁轮流敲镐。矿道贯通那天，他们把折断的镐头熔成一口钟。钟声传遍山梁，各炉才准开工。")
	_country(plan,homes,"七炬同盟","火绒坡","#bc94ea","lotus",{"pop":3,"rule":2,"tech":2,"culture":4},[60,10,30],"平原","culture",[[sparks,10000]],
		"岩壳崩裂那晚，七簇余火各自抱住一团火绒。后来它们沿着渐冷的石脊重逢，把第一座议厅砌在裂口旁。每逢新火诞生，坡顶的七炬便一同燃起。")
	return homes
