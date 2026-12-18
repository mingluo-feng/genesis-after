extends RefCounted

const OPTIONS={
	"Base":["沿用原稿","地方志","口述回忆","论坛闲聊","公报"],
	"Person":["随文风","我","我们","咱们","本国","种族名","自定义"],
	"Bias":["平叙","报喜","忧患","自嘲"],
	"Focus":["原有顺序","人口","粮食","疆域","研究"],
	"Special":["无","颜文字","楼层回复","段末短评","自定开场","自定收尾"]}
const FOCUS={"人口":"人口|新生|添丁|出生|年末人数|在册","粮食":"存粮|旧粮|饥荒|粮食|仓|收成|口粮","疆域":"辖地|归入|撤出|收回|拓地|接管","研究":"研究|改良|农法"}
const LOCAL={"最初只有":"初有","这年年底":"是年末","，同年":"，是年","每年都":"每岁","到了年底一核对，年年都是":"岁末在册皆为","外派记录的最后一笔是":"末次外派在","年末在册":"岁末在册"}
const SPOKEN={"最初只有":"起初就","单看人口册，有一段时间几乎看不出辖地在变。":"光看家里有多少人，哪猜得出这几年跑了多远。","这年年底":"那年到头","本年":"那年","至岁末":"等到年底","岁末仍有":"年底一数，还是","年末在册":"年底一数，有","研究接连停了":"研究一搁就是","派出一人":"派了一个人过去","年内新生一人":"家里也正好添了一口"}
const FORMAL={"最初只有":"初期登记人口为","到了年底一核对，年年都是":"经逐年核对，年末人数均为","这年年底":"截至当年年底","仍未收回":"尚未收回"}
const CONTRAST=r"(原来的|辖地从)\d+处.*(?:年年都是|年末人数始终为)\d+人|研究接连停了\d+年.*研究恢复"
static var patterns={}

static func clean(profile):
	var p={}
	for k in OPTIONS:
		p[k]=profile[k] if profile.get(k) is String and profile[k] in OPTIONS[k] else OPTIONS[k][0]
	var limits={"Self":16,"Phrase":60,"Words":320}
	for k in limits:
		var limit=limits[k]
		p[k]=profile[k].left(limit).strip_edges() if profile.get(k) is String else ""
	return p

static func rx(s):
	if not patterns.has(s): patterns[s]=RegEx.create_from_string(s)
	return patterns[s]

static func attitude(t,bias):
	var i=OPTIONS.Bias.find(bias)-1
	if i<0: return ""
	var growth=rx(r"(?:原来的|辖地从)(\d+)处(?:辖地)?(?:增至|增加到)(\d+)处").search(t)
	var hold=rx(r"(?:年年都是|年末人数始终为|岁末仍有)(\d+)人").search(t)
	if growth and hold:
		var x=growth.get_string(1)
		var y=growth.get_string(2)
		var z=hold.get_string(1)
		return ["管着的地方"+("翻了一番" if int(x)*2==int(y) else "多了%d处"%(int(y)-int(x)))+"，家里还稳稳当当地留着"+z+"个人！",y+"处地方都要照应，家里却还是那"+z+"人。","地方从"+x+"处添到"+y+"处。人呢？数了几遍，还是"+z+"个。"][i]
	var recovery=rx(r"研究接连停了(\d+)年").search(t)
	if recovery and "研究恢复" in t:
		var n=recovery.get_string(1)
		return ["停了"+n+"年的研究，终于又有了进展！","研究一停就是"+n+"年。","都说再等一年。等着等着，"+n+"年过去了。"][i]
	if rx("仓满|仓中盛不下").search(t): return ["今年的收成连仓都装不下了！","粮有了，往哪儿放？","收得太多，倒成了难处。"][i]
	if rx("没有存粮|口粮不继|饥荒").search(t): return ["先说眼下要紧的事。","下一顿从哪儿来？","这回连仓底都省得扫了。"][i]
	var loss=rx(r"(?:探路.{0,5}折损|折损了?)([一两二三四五六七八九十\d]+)人").search(t)
	if loss and i==1: return "光探路就折了"+loss.get_string(1)+"人。"
	if rx(r"新生|添了\d+人|出生").search(t): return ["家里添丁了！","往后还得多备口粮。","饭桌又得往旁边挪挪了。"][i]
	if rx("取得|收回").search(t) and not rx("未|不曾|没有|撤出").search(t): return ["地方总算拿下了！","往后拿什么守住？","往后又有得忙了。"][i]
	return ["先挑可取的地方说。","这事还得往长远看。","说起来也怪不好意思的。"][i]

# 逐字扫描一次，优先匹配最长词。替换结果不会再次命中玩家词表。
static func replace_words(body,words):
	if not words: return body
	var keys=words.keys()
	keys.sort_custom(func(a,b): return a.length()>b.length())
	var result=PackedStringArray()
	var i=0
	var length=0
	while i<body.length():
		var part=body[i]
		var size=1
		for k in keys:
			if body[i]==k[0] and body.substr(i,k.length())==k:
				size=k.length()
				part=words[k]
				break
		length+=part.length()
		if length>10000: return " ".repeat(10001)
		result.append(part)
		i+=size
	return "".join(result)

static func render(body,pen,vm):
	var p=clean(pen.profile)
	var race=pen.title.get_slice(" · ",0)
	var who={"自定义":p.Self,"种族名":race,"随文风":{"口述回忆":"我","论坛闲聊":"咱们","公报":"本国"}.get(p.Base,"")}.get(p.Person,p.Person)
	var me=who if who else "我"
	var custom=p.Phrase.replace("{人称}",me).replace("{族名}",race)
	var words={}
	for line in p.Words.split("\n"):
		var pair=line.replace("=>","→").split("→")
		if pair.size()==2 and pair[0].strip_edges(): words[pair[0].strip_edges()]=pair[1].strip_edges()
	var heading=rx("^《[^\n]+》\n").search(body)
	var title=heading.get_string() if heading else ""
	var blocks=Array(rx("\n\n+").sub(body.substr(title.length()),"\n\n",true).split("\n\n"))
	var focus=""
	var insight=0
	for i in blocks.size():
		if not insight and rx(CONTRAST).search(blocks[i]):
			insight=i+1
		if FOCUS.has(p.Focus) and rx(FOCUS[p.Focus]).search(blocks[i]):
			focus=p.Focus
			if i: blocks.push_front(blocks.pop_at(i).trim_prefix("其中，"))
			insight=1
			break
	insight=maxi(0,insight-1)
	var stance=attitude(blocks[insight],p.Bias)
	var casual=p.Base in ["论坛闲聊","口述回忆"]
	var total=0
	for i in blocks.size():
		var t=blocks[i]
		if who: t=replace_words(t,{"我们":who,"咱们":who,"本国":who,"我":who})
		if p.Base=="地方志": t=rx(r"第(\d+)年").sub(replace_words(t,LOCAL),"$1年",true)
		elif casual:
			t=rx(r"存粮(\d+(?:\.\d+)?)[，,]存矿(\d+(?:\.\d+)?)").sub(replace_words(t,SPOKEN),"粮攒了$1份，矿还剩$2份",true)
			t=t.replace("最早归入辖下的是",me+"头一个去的是").replace("相继归入辖下","先后都归了"+me)
		elif p.Base=="公报": t=rx(r"派了(\d+)人过去").sub(replace_words(t,FORMAL),"已派驻$1人",true)
		if i==insight and stance:
			if casual and rx(CONTRAST).search(blocks[i]) and rx("原来的|辖地从").search(blocks[i]):
				t=rx(r"^光看家里有多少人[^。]*。|，原来的\d+处辖地增至\d+处|到了年底一核对，年年都是\d+人。").sub(t,"",true)
				t=t.replace("每年都派1人去新取得的地方，也恰好有1人出生。","每年都得往外派一个，家里也恰好添一个。")+stance
			else: t=stance+t
		if i==0:
			var lead=""
			match p.Base:
				"论坛闲聊": lead="还记得"+me+"刚起步那会儿吗？" if "起初就" in t else "来，说说"+me+"这边的事。"
				"口述回忆": lead=me+"记得最清楚的，"+("还是"+focus+"的事。" if focus else "是这么一件事。")
				"公报": lead="【"+me+"公报"+(" · "+focus if focus else "")+"】\n"
				"地方志": lead=who+(focus+"志" if focus else "纪事")+"\n"
				_:
					if who and who not in t: lead=who+"记下了这件事。"
			if focus and p.Base in ["论坛闲聊","沿用原稿"]: lead+="先说"+focus+"。"
			t=(custom+"\n" if p.Special=="自定开场" and custom else "")+lead+t
		match p.Special:
			"楼层回复": t=("楼主　" if not i else str(i+1)+"楼　")+t
			"颜文字":
				var sad=rx("折损|饥荒|未成|停了|撤出|不继").search(t)
				t+=" "+vm.pick(["(；_；)","(｡•́︿•̀｡)","(╥﹏╥)"] if sad else ["(｡･ω･｡)","ヽ(✿ﾟ▽ﾟ)ノ","(≧▽≦)","( •̀ ω •́ )✧"],"表情"+str(i))
			"段末短评":
				if custom: t+="\n「"+custom+"」"
			"自定收尾":
				if custom and i==blocks.size()-1: t+="\n"+custom
		blocks[i]=replace_words(t,words)
		total+=blocks[i].length()
		if total>10000: return " ".repeat(10001)
	return title+"\n\n".join(blocks)
