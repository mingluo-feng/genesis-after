extends RefCounted
## 句式先改写，专名和数量最后填入。国家译笔作品与建国封页共用此格式。
const Style = preload("style.gd")
const FORMAT = "country-voice-1"
const RHYTHMS = ["连写","短句","分行","分项"]
const FOCUS = ["顺叙","先报人数","先问结果","先问人数","先问去处","先问缘由"]
const LIMITS = {"speaker":14,"frame":100,"up":36,"down":36,"words":650}
const BASE = {
	"port_voice":["本港","连写","顺叙","{自称}记　{正文}","录入港簿。","另记一笔。",
		"本年→是岁\n取得→新领\n派去→遣往该地\n年末在册→岁末户册共\n至岁末，在册→岁末计籍\n人→口\n拓地未成→拓界未果\n外出探路折损→出探折\n年内添了→是岁添丁\n至岁末共有→合籍\n探索→往探\n在册人数由→册载丁口自\n减至→减为\n前后有过→前后计\n岁末人口已增至→核岁末户口，共\n超过以往各年→为历年之最\n接连→凡\n年都有新地入册→载，岁岁增埠\n存粮逐年减少→仓储连岁递减\n起初有→初存\n最后只余→末余\n撤出→撤守\n这一年→是岁\n再度成为无主之地→复为无主之地\n研究连续→考工凡\n年没有进展→年，未见寸进"],
	"victory_voice":["联邦","分项","顺叙","{自称}总统府　·　胜利纪要\n{正文}","这份成绩单，欢迎逐项核对。","连这一笔，我们也照样公布。",
		"本年取得→本届政府将版图扩至\n派去→派驻人员共\n年末在册→年末登记人口为\n拓地未成→的拓地行动未达目标\n外出探路折损→本次探路损失\n年内添了→本年度出生\n至岁末共有→年度总人口达到\n至岁末，在册→年末登记人口为\n探索→联邦派队探索\n未成→未达预期\n在册人数由→登记人口从\n受阻→遭遇挫折\n取得此地→将此地纳入联邦版图\n前后有过→我们共经历了\n年末人口已增至→年末登记人口达到\n超过以往各年→刷新联邦历史纪录\n年都有新地入册→年，每年都为联邦扩大了版图\n存粮逐年减少→粮食储备连续下降，首尾两笔均已列明\n起初有→期初\n最后只余→期末\n撤出→决定撤离\n再度成为无主之地→再次成为无主地区\n研究连续→科研部门连续\n年没有进展→年未能取得进展"],
	"collective_voice":["我","短句","顺叙","{正文}","这些事，{自称}都记得。","{自称}还记得当时的滋味。",
		"本年取得→那年{自称}在另一处也扎了根。那地方叫\n派去→{自称}往那边分了\n年末在册→年底把散在各处的{自称}一数，正好\n外出探路折损→{自称}去探路，没回来的有\n至岁末，在册→到年底{自称}还有\n本年往→那年{自称}去了\n拓地未成→，没能在那里落脚\n年内添了→那年{自称}又添了\n至岁末共有→年底{自称}一数，一共\n本年相继取得→那年{自称}先后在这几处落脚了，\n共派出→{自称}一共分过去\n探索→{自称}去探\n未成→没走通\n在册人数由→{自称}从\n减至→减到了\n受阻→没能落脚\n取得此地→{自称}终于在那儿扎了根\n前后有过→{自称}记得自己栽过\n次失利→次跟头\n年末人口已增至→散在各处的{自称}加起来有\n超过以往各年→以前还没有这么多的{自称}\n年都有新地入册→年，{自称}每年都往外长一点\n存粮逐年减少→{自称}每回去看，仓里的粮都比上回少\n起初有→头一年，还有\n最后只余→到后来只剩\n，离开→，{自称}只好离开\n再度成为无主之地→又不属于谁了\n研究连续→{自称}翻来覆去地想了\n年没有进展→年，研究还是卡在原地"],
	"forum_voice":["楼主","短句","先报人数","{自称}　{正文}","截图搁二楼了。","这帖就别顶了。",
		"本年取得→今年开的新区叫\n派去→分过去了\n年末在册→回楼里问人数的，年底群里一共\n外出探路折损→出去探路，没回来的有\n至岁末，在册→年底点了下名，还剩\n本年往→今年跑去\n拓地未成→，区没开成\n年内添了→群里新添了\n至岁末共有→年底数了下，一共\n本年相继取得→今年连开了这几个区，\n共派出→一共派了\n本年→今年\n年末→年底\n存粮→库存\n口粮短缺→口粮还差\n迁入→新来的有\n迁出→走了\n撤出事由为→问为啥撤的看这里，"],
	"face_voice":["(･ω･)","分行","顺叙","{自称}ノ　{正文}","(≧▽≦) 这就拍张合照！","(｡•́︿•̀｡) ……",
		"本年取得→新地图点亮啦　☆\n派去→ε=ε=┌(・ω・)┘ 出发队 ×\n年末在册→年底集合！点名 ×\n外出探路折损→探路队少了\n至岁末，在册→年底再数一遍 ×\n本年往→今年往这边走 ➜\n拓地未成→　× 没开成\n年内添了→( ´ ▽ ｀)ﾉ 新面孔 ×\n至岁末共有→年底排排站 ×\n本年相继取得→☆ 新地图连着亮了！\n共派出→出发队 ×\n探索→探路队出发 ➜\n未成→　× 没走通\n在册人数由→点名　\n减至→ ↘ \n受阻→碰壁 (×_×)\n取得此地→点亮这里 ☆\n前后有过→中途摔了\n次失利→跤\n年末人口已增至→年底集合！排排站 ×\n超过以往各年→合照又得往后退啦\n年都有新地入册→年，每年亮一块新地图 ☆\n撤出→收队，离开\n再度成为无主之地→又没人占啦 (´･_･`)\n研究连续→研究进度条，盯了\n年没有进展。→年…… (⊙_⊙) 没动？！"]
}


static func preset(skill):
	var v = BASE[skill]
	return {"format":FORMAT,"speaker":v[0],"rhythm":v[1],"focus":v[2],"frame":v[3],"up":v[4],"down":v[5],"words":v[6]}


static func problem(p):
	if not p is Dictionary or p.size()!=8 or p.get("format")!=FORMAT: return "无法识别正文文风版本"
	if p.get("rhythm") not in RHYTHMS or p.get("focus") not in FOCUS: return "请选择句式与关注点"
	for key in LIMITS:
		if not p.get(key) is String or p[key].length()>LIMITS[key]: return "文风字段缺失或过长"
		if key not in ["words","frame"] and p[key].strip_escapes()!=p[key]: return "短语请写在一行"
		if "〔" in p[key] or "〕" in p[key] or "\r" in p[key] or "\n\n" in p[key]: return "请勿插入出处编号或空段"
	if not p.speaker.strip_edges(): return "请填写自称"
	var frame = p.frame.replace("{正文}","").replace("{自称}","")
	if p.frame.count("{正文}")!=1 or "{" in frame or "}" in frame: return "外框须有一个 {正文}，也可用 {自称}"
	for key in ["speaker","up","down"]:
		var plain = p[key] if key=="speaker" else p[key].replace("{自称}","")
		if "{" in plain or "}" in plain: return "短语只支持 {自称}，自称本身不能含花括号"
	var seen = {}
	for line in p.words.split("\n",false):
		var pair = line.split("→",true,1)
		if line.count("→")!=1 or pair.size()!=2 or not pair[0].strip_edges() or not pair[1].strip_edges() or "{" in line.replace("{自称}","") or "}" in line.replace("{自称}",""):
			return "每行写一组「原词→新说法」"
		if seen.has(pair[0]): return "重复原词 · "+pair[0]
		seen[pair[0]] = true
	return ""


static func assign(country,work):
	country.national_pen = work.skill
	country.erase("pen_profile")
	if work.has("profile"): country.pen_profile = work.profile.duplicate(true)


static func _lexicon(p):
	var lexicon = {"，":{"连写":"，","短句":"。","分项":"　／　","分行":"\n"}[p.rhythm]}
	for line in p.words.split("\n",false):
		var pair = line.split("→",true,1)
		lexicon[pair[0]] = pair[1].replace("{自称}",p.speaker)
	return lexicon


static func _sentence(phrase,lexicon):
	var pattern = phrase.pattern
	var line = ""
	var pos = 0
	for token in Style.rx(r"\{([^{}]+)\}").search_all(pattern):
		var key = token.get_string(1)
		if not phrase.values.has(key): return ""
		var part = pattern.substr(pos,token.get_start()-pos)
		line += Style.replace_words(part,lexicon)+str(phrase.values[key])
		pos = token.get_end()
	return line+Style.replace_words(pattern.substr(pos),lexicon)


static func _wrap(p,body,pattern):
	var question = ""
	match p.focus:
		"先问人数":
			if "人" in pattern: question = "到底多少人？"
		"先问去处":
			if Style.rx("地点|新地|region|旧地").search(pattern): question = "说的是哪儿？"
		"先问缘由":
			if "reason" in pattern or "缘由" in pattern: question = "怎么回事？"
		"先问结果": question = "后来呢？"
	if question: body = question+"　"+body
	var mood = ""
	if Style.rx("折损|不继|短缺|灾情|饥荒|未成|撤出|减少|不足|中断|失利|损失").search(pattern): mood = p.down
	elif Style.rx("新生|添了|取得|增长|增加|增至|达标|改良|多存|收成").search(pattern): mood = p.up
	if mood: body += mood.replace("{自称}",p.speaker)
	return p.frame.strip_edges().replace("{自称}",p.speaker).replace("{正文}",body)


static func annual(p,row):
	var phrase = row.facts.get("句式")
	if not phrase or row.has("entity_story") or row.get("observation"): return ""
	var pattern = phrase.pattern
	# 只移动完整的年末人数分句，保留原词组和待填的事实。
	if p.focus=="先报人数":
		var total = Style.rx(r"[。，]((?:至岁末，)?[^。，{}]*\{人数\}人)。$").search(pattern)
		if total: pattern = total.get_string(1)+"。"+pattern.left(total.get_start())+"。"
	var body = _sentence(phrase.merged({"pattern":pattern},true),_lexicon(p))
	if not body: return ""
	# 同一笔损失的参与者句已经给出人数，保留后面的年末点算。
	var packet = row.facts.get("传稿")
	if packet and row.facts.get("史事")=="scout_loss" and packet.species.keep and "。" in phrase.pattern:
		var quote = "".join(packet.species.keep.map(func(s): return s.text))
		if packet.species.text.begins_with(quote):
			var tail = phrase.duplicate()
			tail.pattern = phrase.pattern.split("。",true,1)[1]
			var count = _sentence(tail,_lexicon(p))
			body = count+quote if pattern!=phrase.pattern else quote+count
	var text = _wrap(p,body,phrase.pattern)
	return text if text.length()<=4800 else ""


# 国史沿用整篇译笔的段落和叙事结构。沿用同一份用词，避免叠两层楼号。
static func history(p,skill,row,text):
	if skill not in BASE or row.has("entity_story") or row.get("observation"): return text
	if row.kind!="国史长篇" and not row.facts.has("段落"): return text
	var base = preset(skill)
	var changes = _lexicon(p)
	# 整卷已经由长篇译笔改写过。再次套默认战报词表会把“一共派出去”拆成“一一共派了去”。
	if row.kind=="国史长篇":
		var original = _lexicon(base.merged({"speaker":p.speaker},true))
		for key in changes.keys():
			if changes[key]==original.get(key): changes.erase(key)
	# 译笔已有自己的断句；港志中战报的量词“人→口”不能拆改国史里的“人口”。
	if p.rhythm==base.rhythm: changes.erase("，")
	if changes.get("人")=="口": changes.erase("人")
	# 先隔离引文、地名、数字和时间。不能在实录词组内部命中玩家词表。
	var protected = {}
	for key in ["初地","首地","连地","连首","连尾","边地","初返地","终地","终撤"]:
		for place in str(row.facts.get(key,"")).split("、",false): protected[place] = true
	for change in row.facts.get("换地",[]):
		for key in ["离","入"]: protected[change[key]] = true
	for quote in row.facts.get("种族句列表",[]): protected[quote.text] = true
	for section in row.facts.get("段落",[]):
		for item in section:
			if item.topic=="species": protected[item.text] = item.text
			if item.topic=="receipts":
				# 实录合段后纪年可缩为“次年”，账目、引号和自定义名称整句保留。
				protected[item.text.substr(item.text.find("，")+1)] = true
			for value in item.get("phrase",{}).get("values",{}).values():
				if value: protected[value] = value
			for key in ["region","target"]:
				if item.get(key): protected[item[key]] = item[key]
	for number in Style.rx(r"\d+(?:\.\d+)?|[零〇一二三四五六七八九十百千万亿两]+").search_all(text):
		protected[number.get_string()] = true
	var frame = p.frame if p.frame!=base.frame else "{正文}"
	if p.speaker!=base.speaker:
		if base.speaker in text:
			changes[base.speaker] = p.speaker
		elif frame=="{正文}":
			frame = "{自称}　{正文}"
	if changes: text = _outside_facts(text,changes,protected)
	var custom = p.merged({"frame":frame,"focus":p.focus if p.focus!=base.focus else "顺叙",
		"up":p.up if p.up!=base.up else "","down":p.down if p.down!=base.down else ""},true)
	return _wrap(custom,text,row.text)


static func _outside_facts(text,changes,protected):
	var mask = PackedByteArray()
	mask.resize(text.length())
	for value in protected:
		var token = str(value)
		if not token: continue
		var start = text.find(token)
		while start>=0:
			for i in range(start,start+token.length()): mask[i] = 1
			start = text.find(token,start+1)
	var result = ""
	var pos = 0
	while pos<text.length():
		var end = pos+1
		while end<text.length() and mask[end]==mask[pos]: end += 1
		var part = text.substr(pos,end-pos)
		result += part if mask[pos] else Style.replace_words(part,changes)
		pos = end
	return result
