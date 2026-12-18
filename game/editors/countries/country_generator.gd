extends RefCounted
## 本地提议，不读写名单。触发词只用于填表，结算只读玩家确认后的字段。
const Packs = preload("res://simulation/countries/civilizations.gd")
const Species = Packs.Species
const HABITATS = {
	"水域":["深海","海洋","海底","海岛","海岸","海上","沿海","湖泊","海港","水下","水域","水生","潮汐","群岛","沼泽","河流","河畔","渔","航海","鲸","珊瑚","水乡","港口","海边","大海","水中"],
	"山地":["高山","山脉","山地","群山","山谷","山间","高原","峭壁","岩石","洞穴","地下","矿山","雪峰","山洞","山顶","矿洞"],
	"森林":["森林","丛林","密林","雨林","树冠","巨树","林地","树木","木屋","林海","树梢","林间","古树","树"],
	"平原":["平原","农田","草原","草地","田野","麦田","沙漠","草场","农耕","牧场","平地"],
}
const THEMES = {
	"水域":["潮汐","澜鳞","shore","wave","#8ed4ed"],
	"山地":["叠峰","岩脊","trail","peak","#dcc07a"],
	"森林":["青枝","林羽","woodcraft","pine","#7fd1c1"],
	"平原":["长风","逐野","farming","sprout","#c7db80"],
}
const VOCATIONS = {
	"农业":["农","种植","耕作","稻","粮","牧","捕鱼","渔","采集","丰收"],
	"工业":["工业","机械","矿","锻造","工匠","冶炼","钢铁","工厂","蒸汽","制造","铸造"],
	"科研":["科研","科学","研究","技术","发明","科技","学者","知识","学院","天文","星辰","智慧","实验","机械"],
	"统治":["王权","统治","帝国","君主","军团","纪律","秩序","征服","法律","集权","扩张","等级"],
	"文化":["文化","传统","祭祀","信仰","艺术","诗","歌","记忆","传承","祖先","神殿","宗教","历史"],
}
const TRAITS = {
	"rush":["木筏","结筏","芦苇"], "shore":["临水","水栖","鳃"], "trail":["攀岩","攀登"],
	"woodcraft":["树栖","林下"], "farming":["精耕","善耕"],
	"thrift":["节食","少食","食量小","低耗","很少进食","很少的食物","少量食物","节俭"],
	"appetite":["食量大","贪吃","大胃","食量惊人"], "strain":["强壮","力大","健壮","巨人"],
	"forager":["野果","浆果","采食"], "torpor":["冬眠","蛰伏","蛰眠"],
	"slow":["长寿","寿命长","繁殖缓慢","生育率低","成长缓慢","不易繁殖"],
	"quick":["早熟","短寿","繁衍快","繁殖快","繁衍迅速","繁殖迅速","繁殖力强","多产"],
	"brood":["共育","共同抚养","集体抚养"], "cradle":["产卵","卵生","育苗"],
	"choir":["蜂群","集体意识","共享意识","心灵感应","共鸣","群体意识"],
	"fluid":["混居","包容","多种族","开放","贸易","通商"], "nomad":["独居","游牧","迁徙","流浪"],
	"kin":["互助","团结","群居","协作","家族","合作","氏族"],
	"recall":["记忆","过目不忘","知识","学习","科研","学者","智慧"],
	"star":["星空","观星","星辰","星象","天文"], "craft":["多臂","锻造","工匠","触手","制造"],
	"scout":["好奇","探索","冒险","远行","航海"],
}


static func _hits(text,words):
	var found = []
	for word in words:
		var pos = text.find(word)
		while pos >= 0:
			var before = text.left(pos).right(2)
			if not before.ends_with("不") and before not in ["远离","厌恶","害怕","拒绝","没有","讨厌","不爱","不喜","逃离"]:
				found.append(word)
				break
			pos = text.find(word,pos+1)
	return found


static func _best(text,table):
	var result = ""
	var score = 0
	for key in table:
		var words = _hits(text,table[key])
		for word in words:
			var strength = words.size() + (4 if "住在"+word in text or "生活在"+word in text or "擅长"+word in text else 0)
			if strength > score:
				score = strength
				result = key
	return result


static func _extract(text,pattern):
	var regex = RegEx.new()
	regex.compile(pattern)
	var result = regex.search(text)
	return result.get_string(1) if result else ""


static func _description(text,folk):
	# 优先摘取玩家写下的族群描写，避免把生成的数值结论写死在文字里。
	var clauses = text.replace("\n","。").replace("！","。").replace("；","。").split("。",false)
	var selected = []
	for clause in clauses:
		var line = clause.strip_edges()
		if not line or line.begins_with("国名") or line.begins_with("国家名称"):
			continue
		if folk in line or _hits(line,["他们","它们","我们","族人","居民","栖息","生活","祖先","生长","天生","长着"]):
			selected.append(line)
			if selected.size() == 2:
				break
	var result = "。".join(selected)+"。" if selected else text
	return result if result.length() <= Species.MAX_DESCRIPTION else result.left(Species.MAX_DESCRIPTION-1)+"…"


# 只解析紧邻种族名的百分数，避免把产业比例当成人口。名称按原文匹配，不作为正则表达式。
static func read_mix(text,profiles,generated):
	var amounts = RegEx.new()
	amounts.compile("(?<![0-9.])([0-9]{1,3}(?:\\.[0-9]{1,2})?)\\s*[%％]")
	var by_name = {}
	for id in profiles:
		by_name[profiles[id].name] = id
	var mix = {}
	var added = {}
	var total = 0
	for amount in amounts.search_all(text):
		var left = text.left(amount.get_start()).strip_edges().trim_suffix("：").trim_suffix(":").trim_suffix("占比").trim_suffix("占").strip_edges()
		var right = text.substr(amount.get_end()).strip_edges().trim_prefix("的")
		var label = ""
		for candidate in by_name:
			if (left.ends_with(candidate) or right.begins_with(candidate)) and candidate.length() > label.length():
				label = candidate
		if not label:
			label = _extract(left,"(?:^|[，。；、：: ,\\n]|由|其中)([一-龥]{1,6}族)$")
			if not label:
				label = _extract(right,"^([一-龥]{1,6}?族)")
		if not label:
			continue
		var id = by_name.get(label,"")
		if not id:
			var profile = generated if label == generated.name else {"name":label,"description":"","traits":[]}
			id = Species.key(profile)
			added[id] = profile
		var weight = roundi(amount.get_string(1).to_float()*100)
		if mix.has(id) or weight < Packs.Residents.MINIMUM:
			return {"error":"请为每个种族填写一次比例，每族至少占 1%。"}
		mix[id] = weight
		total += weight
	if not mix:
		return {}
	if total != Packs.Residents.TOTAL:
		return {"error":"故事中识别到的种族比例合计为 %s，请补足到 100%%。" % Packs.Residents.percent(total)}
	return {"mix":mix,"profiles":added}


static func propose(text:String, title:String):
	text = text.strip_edges()
	if not text or text.length() > Packs.MAX_STORY:
		return {"error":"请先写下 1 至 %d 字的国家设定。" % Packs.MAX_STORY}
	var place = _best(text,HABITATS)
	var theme = THEMES.get(place,["晨曦","曦行","","polaris","#7ea6d8"])
	var name = title.strip_edges()
	if not name:
		name = _extract(text,"(?:国家名称|国名|国号|国家叫|国度叫|国家名为)[为是叫：:「“ ]*([一-龥A-Za-z0-9·]{1,8})(?=[，。；、」” \\n]|$)")
	if not name:
		name = _extract(text,"(?:建立了|建立|名为|^|[，。\\n「“])([一-龥]{1,5}?(?:共和国|帝国|联邦|王国|公国|联盟|城邦|共同体))")
	var folk = _extract(text,"(?:居民种族|种族名称|种族名|种族|族名)[为是叫：:「“ ]+([一-龥A-Za-z0-9·]{1,12})(?=[，。；、」” \\n]|$)")
	if not folk:
		folk = _extract(text,"(?:我们是|自称|名叫|名为|由|的|族人叫)([一-龥]{1,5}?族)")
	if not folk or folk.ends_with("种族"):
		folk = _extract(text,"(?:^|[，。\\n「“])([一-龥]{1,5}?族)")
	if folk.ends_with("种族") or folk in ["民族","氏族","家族","贵族","部族","一族"]:
		folk = ""
	var root = theme[0]
	if not place:
		var motifs = _hits(text,["星辰","机械","蒸汽","月光","水晶","龙","雪","羽","虫","火","云","风","光","影"])
		root = motifs[0]+"辉" if motifs else ["暮星","长歌","晨曦","云岚","初阳"][text.hash()%5]
	if not name:
		var government = _hits(text,["联邦","王国","帝国","联盟","共和国","城邦"])
		name = (folk.trim_suffix("族").left(4) if folk else root) + (government[0] if government else "共同体")
	if not folk:
		folk = (theme[1] if place else root)+"族"
	var chosen = []
	var traits = []
	var reasons = []
	for id in TRAITS:
		var item = Species.library[id]
		var words = _hits(text,TRAITS[id])
		if words and not Species.conflict(item,chosen):
			chosen.append(item)
			traits.append(id)
			reasons.append("「%s」→ %s" % [words[0],item.name])
	if place:
		var reason = "「%s」→ %s" % [_hits(text,HABITATS[place])[0],place]
		if not chosen.any(func(item): return item.family == "生境"):
			traits.push_front(theme[2])
			reason += "、"+Species.library[theme[2]].name
		reasons.push_front(reason)
	var detail = _description(text,folk)
	var profile = {"name":folk.left(Species.MAX_NAME),"description":detail,"traits":traits}
	var hits = {}
	for topic in VOCATIONS:
		var matches = _hits(text,VOCATIONS[topic])
		hits[topic] = mini(3,matches.size())
	var industry = _best(text,{"农业":VOCATIONS["农业"],"工业":VOCATIONS["工业"],"科研":VOCATIONS["科研"]})
	if industry:
		reasons.append("「%s」→ 增加%s投入" % [_hits(text,VOCATIONS[industry])[0],industry])
	var shares = {"农业":[65,20,15],"工业":[35,50,15],"科研":[35,20,45]}.get(industry,[50,25,25])
	var stats = {"pop":3,"rule":3+hits["统治"],"tech":4+hits["科研"]+mini(1,hits["工业"]),"culture":3+hits["文化"]}
	if _hits(text,["人烟稀少","稀少","幸存者","濒危","人口稀疏"]):
		stats.pop = 1
	elif _hits(text,["人口众多","人丁兴旺","人口稠密","繁盛","人口密集"]):
		stats.pop = 6
	var population = _extract(text,"(?:人口|居民|共有|开局)[有为约：: ]*([1-9]00|1000)人")
	if population:
		stats.pop = roundi(int(population)/100.0)
		reasons.append("「%s人」→ 初始人口" % population)
	var priority = "tech"
	if hits["文化"] > hits["科研"] and hits["文化"] >= hits["统治"]:
		priority = "culture"
	elif hits["统治"] > hits["科研"]:
		priority = "rule"
	var focus = "科研" if priority == "tech" else Packs.PRIORITIES[priority]
	if hits[focus]:
		var signals = _hits(text,VOCATIONS[focus]).slice(0,3)
		reasons.append("「%s」→ %s优先" % ["、".join(signals),Packs.PRIORITIES[priority]])
	var preferences = {}
	if place == "水域" or _hits(text,["海运","港口","船队"]):
		preferences.coastal = true
	if _hits(text,["互助","支援","团结","协作","联盟"]):
		preferences.support_first = true
	return {"name":name.left(Packs.MAX_NAME),"custom_species":profile,"stats":stats,"industries":shares,
		"policy":Packs.make_policy(place if place else "平原",priority),"field_preferences":preferences,
		"crest_id":theme[3],"color":theme[4],"reasons":reasons}
