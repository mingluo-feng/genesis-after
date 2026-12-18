extends RefCounted
## 同一题先封定事实，再独立批读。国别只选视角，评语按价值轴与本题证据选取。
const Topics = preload("review_topics.gd")
const Perspective = preload("res://game/narrative/narrative_perspective.gd")
const READERS = ["leviathan","tuomatou","chong","niciyuan","mingmingming"]
var views = Perspective.new()
var axes = {}


func _init():
	var library = JSON.parse_string(FileAccess.get_file_as_string(Perspective.PATH))
	var error = views.configure(library)
	if error: push_error(error)
	else: axes = library.axes


static func _claim(d,axis):
	var place = d.place
	match axis:
		"burden":
			if d.has("loss"):
				return ["得地有功，仍有亏欠","%s归了众人，探路的人却没能回来。我们欠下的，拿土地抵不了。"%place]
			if d.has("settlers"):
				return ["功在安居","迁往%s的%d人若能在那里安家，这块地才算替众人挣到了。"%[place,d.settlers]]
			return ["先问谁受益","地归了众人，开拓的辛劳又分给了谁？这一笔功，我愿等他们说过话再记。"]
		"yield":
			if d.has("food"):
				return ["得地，回本待考","拓地花了%s粮。等从%s运回的粮食够抵这笔开销，再来道喜。"%[d.food,place]]
			return ["账还没齐","%s记进地册容易。连拓地的粮账都没核齐，盈亏先空着。"%place]
		"bond":
			if d.has("settlers"):
				return ["值得，旧地有了延续","%d人迁去，旧地便在%s延续下来。换了我，也愿意这样生长。"%[d.settlers,place]]
			return ["接续待考","地图伸到了%s。若新旧两地彼此隔绝，我只会多出一截断端。"%place]
		"credit":
			if d.tries>1:
				return ["末次不独占首功","%s拿下%s，我认。把前%s尝试折叠掉，头功全算给最后一趟？不认。"%[d.date,place,Topics.Synopsis._times(d.tries-1)]]
			return ["得地有据，首功待考","%s得地可以标在帖首。谁最早提议去%s，凭这条可排不出来。"%[d.date,place]]
		"ranks":
			if d.has("loss"):
				return ["胜而不全","(･_･ ) 给%s插一面旗。点名时，队里空下的位置也得留着。"%place]
			if d.tries>1: return ["再列阵有功","(･ω･)人(･ω･) 前番未成，还能再往%s。旗子就该奖给肯重新列队的人。"%place]
			return ["可记一功","(･ω･)ﾉ 走到%s，记一功。等点齐了人，再说是不是全胜。"%place]
	return []


# 各题的短评按价值轴索引。共同纪事单列，避免五遍复述。
const COMMENTS = {
	"lost":{
		"burden":["亏欠在先","探路折损了{loss}。凭什么要探路的人替众人担险？这笔交代，国史还欠着。"],
		"yield":["折本","人手已经折了进去。没有能带回港的收获作凭，我先把这趟记在亏账上。"],
		"bond":["有伤当记","塔在这里感到了疼。图上纵然一寸未改，我也已经少了一部分。"],
		"credit":["未成也要留名","探往{place}这一条得留在原处。若有人接着去，别让后来者领走开路的名分。"],
		"ranks":["先点缺员","(･_･ ) 探路成败可以再议。点名时空下的位置，今天就得记。"]},
	"survey":{
		"burden":["知路有益","把探明的路告诉后来的人，才算和众人分享了这趟辛苦。"],
		"yield":["有路可算","知道了去处，便能估下一趟的本钱。离收账还早。"],
		"bond":["初有感知","我已经能看见{place}，还不能说那里已同我连在一起。"],
		"credit":["探明有功","探明{place}的日期值得置顶。以后谁得了地，也不能顺手改了这一条的署名。"],
		"ranks":["前队有功","(･ω･)ﾉ 探明去处，后队便有了方向。这一功归前队。"]},
	"attempt":{
		"burden":["不宜归咎","事情没办成，凭这一条就要出力的人领过，未免太轻巧。"],
		"yield":["再试须另算","这一趟没办成。再付一趟本钱，总得先说清这回有何不同。"],
		"bond":["尚未接通","我向{place}伸了一回手。这一笔只能记到指尖，不能替我把两端连上。"],
		"credit":["保留前稿","没成也有日期。这条要留，否则后来者很容易就成了第一个。"],
		"ranks":["不轻言辱","(･_･ ) 一次未成，不能就此判全队失了荣誉。"]},
	"retreat":{
		"burden":["人先于地","若撤出能保全当地居民，我宁肯让地册薄一页。"],
		"yield":["止损待核","省下的维持费用和放弃的出产，两边都得落账。"],
		"bond":["先查去向","失去一地已是割裂。居民还能不能同旧地相接，才是我最想追记的事。"],
		"credit":["不抹前功","撤出的日期可以补，早先开拓的署名不能删。"],
		"ranks":["撤出未必失荣","(･ω･) 若能整队而返，这面旗仍该留着。"]},
	"birth":{
		"burden":["添丁可喜","多了孩子是喜事。养育的担子若只落在一户，众人就不该抢着把它算作国功。"],
		"yield":["来岁要添口粮","新生儿眼下先要吃饭。把这笔直接算成来年的劳力，账就做早了。"],
		"bond":["已有延续","我在新生的{people}身上又续了一段。要论兴盛，还得看他们往后的日子。"],
		"credit":["喜事不急着记功","新生这一条可贺。谁要拿去给某项政令报功，请把凭据一并贴来。"],
		"ranks":["应当迎新","(･ω･)人(･ω･) 给新来者留好位置。要说全队壮大了，还得再点一遍名。"]},
	"vital":{
		"burden":["不可相抵","{people}的遭际要逐笔读。只给一个增减的总数，谁受了损就看不见了。"],
		"yield":["生计待查","要断兴衰，还得把人口簿与各地的口粮账合起来看。"],
		"bond":["先记断处","有一处断了，我便感到那里的缺口。别处纵有新生，也不能替它接上。"],
		"credit":["分笔存档","{people}的每笔变化都有自己的日期。合成一句盛衰，反倒遮了原委。"],
		"ranks":["须逐一核名","(･_･ ) 只报队伍长短，怕是连谁离了队都说不清。"]},
	"fall":{
		"burden":["国尽，人事未尽","国号可以写到这里。那{count}人往后由谁照应，值得另起一页。"],
		"yield":["还缺生计一账","国账结了，{count}人明早还要吃饭。口粮从何而来，得往下查。"],
		"bond":["仍须续记","塔若散了，我便要循着这{count}人的去向，找还有哪些联系留了下来。"],
		"credit":["末篇须留索引","把{count}人的转归接在末篇。往后查旧籍，总该有个去处。"],
		"ranks":["散阵仍要点名","(･_･ ) 旗可以收。{count}人一个个记清去向，才准合卷。"]},
	"land":{
		"burden":["须问当地人","要说这番变化好不好，该先听听靠这片地过日子的人怎么说。"],
		"yield":["地账要对粮账","地上变了多少，得和收成放在一起看。还得留意明年这块地能不能照样养人。"],
		"bond":["一地牵连四邻","这地方的一点变化，邻近各处或许也会感到。只读一地，我不敢断定得失。"],
		"credit":["不急于署名","地上有变化，这条存档。谁要来领功，得把自己做过的事也贴出来。"],
		"ranks":["先看能否通行","(･ω･)ﾉ 最后一排也能跟得上，这片地才算走得好。"]},
	"study":{
		"burden":["所学要能共享","肯花工夫求知是好事。若只有少数人能用上，众人的辛劳还没有得到回报。"],
		"yield":["暂记在本钱里","研究有了进益，这笔本钱值得留。哪天能省下一船粮，再来记收益。"],
		"bond":["接得上才算长进","我看重的是这一年的所得，能不能成为下一年接着往前走的起点。"],
		"credit":["累积也有功","每次进展的日期都该保留。以后有人先发成果，别把前面的积累一笔删了。"],
		"ranks":["累功当记","(･ω･)ﾉ 走在前头探清一步，后面就少摸索一步。这个功该记。"]},
	"work":{
		"burden":["受益待核","肯下功夫，值得记。可谁出了力，又是谁先得了好处，这两笔还得对读。"],
		"yield":["先记投入","费了工夫可以入账。要说划算，还得见到多收了多少，或省下了多少。"],
		"bond":["尚须传续","一处懂得了办法，别处也能接着用，我才算真正学会。"],
		"credit":["先后有别","起头、改进、推行各有各的功。谁也别凭最后一条独占署名。"],
		"ranks":["有备可嘉","(･ω･)ﾉ 整备有功。真到全队用得上，还得另记一功。"]},
	"adoption":{
		"burden":["施行只是起点","农法走出了纸面。如今该问，田里出力的人能分到几成好处？"],
		"yield":["等收成","新法已经用上了。等粮食入仓，扣去多花的本钱，再来贺喜。"],
		"bond":["学以致用","从懂得新法到动手施行，这一段终于接通了。"],
		"credit":["两笔功劳","改良有改良的日期，施行有施行的日期。两处署名都得留。"],
		"ranks":["可记实功","(･ω･)ﾉ 法子已经用起来了。这回的功，比纸上列阵更实在。"]},
	"founded":{
		"burden":["立国须有公约","定了都，便该说清大家享有什么，又各自承担什么。"],
		"yield":["先看过冬","立国有了日子。能不能撑到下一季收成，才是头一笔大账。"],
		"bond":["有了起点","有一处能让我说出自己从哪里来，便值得记在卷首。"],
		"credit":["首篇有据","日后无论怎样改名，立国这一条都该留在帖首。"],
		"ranks":["初次列阵","(･ω･)人(･ω･) 第一回点名的地方，值得把旗立起来。"]},
	"famine":{
		"burden":["先问谁挨饿","要论救济得失，先看粮食到了最缺粮的人手里没有。"],
		"yield":["储备当查","出了饥荒，须把上季留下的余粮和这季缺的口粮对起来看。"],
		"bond":["全体有伤","饥饿落在一处，我全身都该有知觉。先追查哪一处能接济。"],
		"credit":["灾情须存原记","以后纵有救济之功，饥荒这一条也不能被新帖盖过去。"],
		"ranks":["救急为先","(･_･ ) 先给饿着的队员分粮。这个时候，队形可以等。"]}
}


static func _comment(topic,axis,question):
	var d = topic.details
	var kind = topic.kind
	if kind=="claim":
		var pair = _claim(d,axis)
		if pair: return pair
	if kind=="vital" and not d.losses: kind = "birth"
	if kind in ["invest","discovery","effective","plan","feedback"]: kind = "work"
	var row = COMMENTS.get(kind,{}).get(axis,[])
	if row: return [row[0],row[1].format(d)]
	return ["暂缓定论",question+" 仅凭这笔「"+topic.label+"」，此问还没有着落。"]


func compare(book,index,readers=READERS):
	if not axes or not book or index<0 or index>=book.topics.size(): return {}
	var topic = book.topics[index]
	var voices = []
	for id in readers:
		var p = views.profile(id)
		var axis = ""
		for key in axes:
			if not axis or p.weights[key]>p.weights[axis]: axis = key
		var question = p.motifs[axis][1]
		var pair = _comment(topic,axis,question)
		voices.append({"id":id,"name":p.name,"worldview":p.worldview,"axis":axis,"label":axes[axis],
			"weight":int(p.weights[axis]),"question":question,"verdict":pair[0],"text":pair[1],
			"topic":topic.id,"refs":topic.refs})
	return Topics.Manuscript.lock({"schema":"record-reviews-1","edition":book.edition,"country":book.country,
		"year":book.year,"topic":topic,"voices":voices})
