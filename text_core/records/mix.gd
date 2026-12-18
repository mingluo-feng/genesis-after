extends RefCounted
## 正式国史与试写共用。叙述口吻和史事当事者分别取证，不把写史的族群写进事件。

const VOICES = {
	"tide_marks":["沿着潮痕回望，","翻过这一程水路，","循着旧航迹，","潮来潮往，","在这卷海图上，","再看下一道潮痕，"],
	"hearth_names":["翻开家谱，","炉边讲起这段往事，","老辈人说，","翻到下一页，","留给后辈的这一笔，记的是","围炉话旧，说到这里，"],
	"leaf_years":["细数年轮，","一圈年轮里，","翻看旧叶，","枝叶几度荣枯，","树影下说起往事，"],
	"grudge_book":["翻开旧账，","这一笔单列，","账上记得分明，","再核旧账，","另记一笔，"],
	"road_chant":["长歌起处，","循着旧路唱下去，","歌里还唱，","走过一程，再唱一节，"],
	"home_tales":["从故乡说起，","故地的故事里，","说起那时的家园，","沿着来路回想，"],
	"birth_song":["唱起旧谣，","歌里这样唱，","再唱一段，","接着上一节，"],
	"hidden_roll":["名字就不贴了，说说那天的事。","谁写的先别问。","这条我匿名发。","名字遮好了，接着往下翻。"],
	"echo_sign":["（・_・ ）　","（・_・）／　","（ ・・）　","（・_・）…　"],
	"fallen_echo":["循着塔间的回声，","塔影下回望，","余声未尽，","且听下一声，"]
}

# 先找与本条史事相合的措辞。没有合适的词才用叙事引句。
const WORDS = {
	"tide_marks":{"定都":"国都如锚，定在","探索":"循着潮痕探索","人口已增至":"人口如涨潮般升至","新地入册":"新地添上舆图，连缀如潮痕","疆界没有再变":"疆界如停潮般未动","没有进展":"如舟搁浅，未有进展","受阻":"受阻，如舟触礁"},
	"hearth_names":{"定都":"把国都安在","在册人数":"名册上的人丁","人口已增至":"人丁已添至","前后有过":"炉边细数，前后有过","新地入册":"新地写进家乡的沿革","入了版图":"添进了故乡的版图","折损了人手":"有人没能再回到炉边"},
	"leaf_years":{"人口已增至":"人口如新枝抽长，已增至","新地入册":"新地如枝叶般添入版图","折损了人手":"有人如叶飘零，未能归来"},
	"grudge_book":{"折损了人手":"又记下一笔人命账","失利":"未销的败账","人口已增至":"账面人口已增至"},
	"hidden_roll":{"在册人数":"名册上只留了数字，人数","折损了人手":"有人没回来，名字就不贴了","年末人口已增至":"年底只报个数，已经有"}
}


static func _wording(original,voice_id,used,protected=false):
	var words = {} if protected else WORDS.get(voice_id,{})
	for word in words:
		var mark = words[word]
		if original.contains(word) and not used.has(mark):
			used[mark] = true
			var pos = original.find(word)
			return [original.left(pos)+mark+original.substr(pos+word.length()),mark]
	for lead in VOICES[voice_id]:
		if not used.has(lead):
			used[lead] = true
			return [lead+original,lead]
	# 长卷中不在相邻史事重复同一引句。
	var next = used.get(voice_id,0)
	var phrase = VOICES[voice_id][next%VOICES[voice_id].size()]
	used[voice_id] = next+1
	return [phrase+original,phrase]


static func _schedule(population,total,size):
	# 最大余数法分配整数条数，再把每族的条目均匀铺开。无文风的族群保留中性份额。
	var ids = population.keys()
	ids.sort()
	var slots = {}
	var left = size
	for sid in ids:
		@warning_ignore("integer_division")
		slots[sid] = population[sid]*size/total
		left -= slots[sid]
	ids.sort_custom(func(a,b):
		var x = population[a]*size%total
		var y = population[b]*size%total
		if x!=y: return x>y
		if population[a]!=population[b]: return population[a]>population[b]
		return a<b)
	for i in left: slots[ids[i]] += 1
	var order = []
	for sid in ids:
		for i in slots[sid]:
			order.append({"id":sid,"position":(i+0.5)/slots[sid],"weight":population[sid]})
	order.sort_custom(func(a,b):
		if a.position!=b.position: return a.position<b.position
		if a.weight!=b.weight: return a.weight>b.weight
		return a.id<b.id)
	return order


static func history(packet,population,total):
	if not total: return []
	var voices = {}
	for id in packet.facts.styles:
		for v in packet.facts.styles[id]:
			if not VOICES.has(v.trait) or not population.has(v.species): continue
			if not voices.has(v.species): voices[v.species] = v
	if voices.is_empty(): return []
	var plan = []
	var base = packet.base
	for i in base.passages.size():
		if base.has("entity_story") and base.passages[i].text==base.entity_story.base: continue
		var section = base.sections[i] if base.has("sections") else []
		var offset = 0
		for j in section.size():
			var text = section[j].text
			if not text: continue
			var passage = base.passages[i].text
			var start = passage.find(text,offset)
			# 合段时，编年史可能将绝对纪年缩为“同年”或“次年”。译笔读独立史事时仍用绝对纪年。
			if start<0 and text.contains("年，") and text.get_slice("，",0).ends_with("年"):
				for date in ["同年","次年"]:
					var short_text = date+text.substr(text.find("，"))
					start = passage.find(short_text,offset)
					if start>=0:
						text = short_text
						break
			if start<0: continue
			plan.append({"section":i,"item":j,"start":start,"original":text,"protected":section[j].topic=="receipts"})
			offset = start+text.length()
		if not offset:
			plan.append({"section":i,"item":-1,"start":0,"original":base.passages[i].text})
	var order = _schedule(population,total,plan.size())
	var used = {}
	for i in plan.size():
		var slot = plan[i]
		slot.species = order[i].id
		slot.text = slot.original
		slot.trait = ""
		slot.refs = []
		if not voices.has(slot.species): continue
		var voice = voices[slot.species]
		slot.trait = voice.trait
		slot.title = voice.title
		slot.refs = [voice.ref]
		var rewrite = _wording(slot.original,slot.trait,used,slot.get("protected",false))
		slot.text = rewrite[0]
		slot.mark = rewrite[1]
		if slot.item>=0:
			var item = base.sections[slot.section][slot.item].text
			slot.pen_text = slot.text if item==slot.original else slot.text.replace(slot.original.left(2)+"，",item.get_slice("，",0)+"，")
		if slot.text.right(1) in ["0","1","2","3","4","5","6","7","8","9"]:
			slot.text += "。"
			if slot.has("pen_text"): slot.pen_text += "。"
	return plan


static func check_styles(packet,direct,final_text):
	var checks = []
	var translated = direct.split("\n\n")
	var protected = final_text.split("\n\n")
	for slot in packet.species.plan:
		var check = {"section":slot.section,"item":slot.item,"species":slot.species,"refs":slot.refs}
		if slot.trait:
			check.mark = slot.mark
			# 只对齐同段，不能拿另一段出现的相同措辞冒充留存。
			if translated.size()==packet.base.passages.size():
				check.direct = translated[slot.section].contains(slot.mark)
			if protected.size()==packet.base.passages.size():
				check.final = protected[slot.section].contains(slot.mark)
		checks.append(check)
	return checks
