extends RefCounted
## 历史判断可改，成书时的题目、立场和原话不改。各国读同一份后来证据。
const Aftermath = preload("aftermath.gd")
const NUM = Aftermath.Book.Materials.C
const LABELS = {"keep":"维持","revise":"改判","add":"补评","wait":"存疑"}


static func _yield_view(old,s):
	var d = old.topic.details
	if s.returned and old.topic.kind=="retreat":
		return ["add","再开一账","又要在这里花本钱了。前一次撤出省下多少，不能拿这一次的收成倒算。"]
	if old.topic.kind!="claim":
		if s.gained:
			return ["revise","有了落脚处","后来果然得了地。这趟路的价值，该连着后来的落脚处再算一回。"]
		return []
	var cost = d.get("food","")
	if cost and float(cost)>0 and s.delivered>=float(cost):
		return ["revise","送达量已抵拓地粮","旧评要等粮船回来。后来外调实收%s粮，已抵当初的%s粮。别的开销还得另算。"%[NUM.num(s.delivered),cost]]
	if s.left:
		if s.returned: return ["keep","两次开支分算","再得此地，须另开一账。后来的收成，不能补作头一趟运回的粮。"]
		return ["add","撤出时结旧账","撤出前的收成归旧账。凭所见的调粮记录，尚不能说当初的开销都收了回来。"]
	if s.samples:
		var diff = s.harvest-s.consumed
		if diff>0:
			return ["add","当地有余，回本待考","当地收粮比食用多%s。只有运到别处的粮，才能抵我当初等的那笔账。"%NUM.num(diff)]
		if diff<0: return ["add","当地收不抵食","所见各年，收粮合计比食用少%s。要说回本，还得拿出别的进项。"%NUM.num(-diff)]
		return ["add","收支相当","所见各年，收粮恰够抵食用。旧账上那笔开支，还得另找着落。"]
	return []


static func _bond(s):
	if s.returned:
		if s.left: return ["revise","断而复续","撤出时，我以为这条联系断了。如今又接上了。中间那段空白，也得留在史里。"]
		return ["add","又见此地","又一次取得同一地方。中间的联系是否一直都在，我还不能断定。"]
	if s.left and s.gained:
		return ["revise","延续曾经中断","我曾以为得了地，就能一直连在一起。后来撤出，才知那话说早了。"]
	if s.samples and s.population>0:
		return ["add","有了人烟","最后一笔地册还有%d人。我能看见这地方的延续，却认不出当初的每一张面孔。"%s.population]
	if s.gained: return ["revise","已有落脚之地","那时只知道路伸向哪里，如今这一处已与旧地相接。"]
	return []


static func _land_view(v,old,s):
	var t = old.topic
	var loss = t.details.has("loss")
	var later = s.gained>old.year
	match v.axis:
		"yield": return _yield_view(old,s)
		"bond": return _bond(s)
		"burden":
			if loss:
				if s.returned: return ["keep",v.verdict,"地失了，还能再得。探路的人能回来吗？那一笔亏欠，我仍要记下。"]
				return ["keep",v.verdict,"后来这片地的得失，抵不了当年探路的折损。旧评这一句，我不删。"]
			if s.left and s.gained: return ["add","安居仍待查","后来撤出了。原先在那里安家的人去了哪里？只见地册易手，不能替他们说安稳。"]
			if s.shortage>0: return ["add","须问缺粮之家","后来当地有过缺粮。要论得地之功，先听听那些日子靠什么过活。"]
			if s.samples and s.population: return ["add","有人在此生活","地册上还有人。可只凭在册人数，谁敢说家家都安顿好了？"]
			if s.returned or later: return ["add","地有归属，人待问","后来取得了这片地。谁从中得益，仍须问当地的人。"]
		"credit":
			if s.returned: return ["add","再得另记一功","这回得地请另开一帖。旧帖的日期和署名都留着，别让后一次盖掉前一次。"]
			if s.left and s.gained: return ["keep",v.verdict,"撤出的日期补在后头。早先取得这块地的记录，不能因为撤出就删掉。"]
			if later: return ["add","前后分记","后来取得这块地，该另记一笔。先去过和后来得手，两条记录都该有位置。"]
			if s.samples: return ["keep",v.verdict,"新添的是当地的年账。谁有开拓之功，照旧查当年的记录。"]
		"ranks":
			if s.returned: return ["add","再列阵有功","(･ω･)ﾉ 旗又立起来了！这回重新列阵，另记一功。"]
			if s.left and s.gained: return ["revise","一时之胜","(･_･ ) 旗子后来收了。那一回抵达的功还在，守住这块地的功却不能一并记。"]
			if later and loss: return ["add","得地仍有缺员","(･_･ ) 旗子总算立起来了。点名时空着的位置，还是留着。"]
			if later: return ["revise","后来者有功","(･ω･)ﾉ 这回终于到了。给后来列队到此的人记功。"]
			if s.samples: return ["keep",v.verdict,"(･ω･) 新地又点过名了。后来的队伍多大，改不了当初那一回的功过。"]
	return []


const APPLIED = {
	"burden":["add","施行已见","田里已经用上了新法。谁分到了好处，仍要查。"],
	"yield":["add","再等收成","新法已经用上，下一笔该看粮仓。施行本身还抵不了本钱。"],
	"bond":["revise","学用相接","那时担心办法传不下去。如今从改良接到了施行，这一段已经接通。"],
	"credit":["keep","两笔分记","原帖记改良，新帖记施行。现在两处日期都有了，正该分开署名。"],
	"ranks":["revise","实用有功","(･ω･)ﾉ 当初记的是整备之功，如今真用上了，值得再奖一回。"]}


static func _judge(v,old,s):
	if s.applied: return APPLIED.get(v.axis,[])
	if s.samples or s.returned or s.gained>old.year or s.left>old.year: return _land_view(v,old,s)
	return []


static func read_again(old,pages,entries,branches={}):
	var s = Aftermath.trace(old,pages,entries,branches)
	if not s: return {}
	var voices = []
	for v in old.voices:
		var pair = _judge(v,old,s)
		if not pair: pair = ["wait",v.verdict,"尚无足以重断这一笔的后证，旧评暂存。"]
		voices.append({"id":v.id,"name":v.name,"axis":v.axis,"previous":v.verdict,"status":LABELS[pair[0]],
			"verdict":pair[1],"text":pair[2]})
	return Aftermath.Manuscript.lock({"schema":"record-reappraisal-1","edition":old.edition,"topic":old.topic.id,
		"country":old.country,"year":old.year,"as_of":s.as_of,"evidence":s,"voices":voices})
