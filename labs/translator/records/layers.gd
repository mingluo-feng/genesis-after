extends "res://labs/translator/records/experiment.gd"
## 研究台只管理对照、手选文风和检查明细。默认混写与正式版共用全部正文逻辑。
const Editions = preload("res://text_core/editions.gd")
var pair
var recent = []
var baseline = ""


func _init(article,entries,reader,prior=[],scene={},pages=[]):
	super(Manuscript.start(article,entries,scene),reader)
	pair = Editions.for_country(pages,reader) if pages else Editions.for_reader(reader)
	if pair and annual:
		for row in prior:
			if row.year>=neutral.base.year: break
			Editions.step(pair,row,recent)
	baseline = Editions.render(pair,Manuscript.for_pen(neutral),recent).text if pair else neutral.base.text


func run(index=-1,translated=null):
	if not translated: translated = Editions.compose(pair,self,recent,index)
	var packet = translated.packet
	var choices = _choices(index)
	return {"packet":packet,"base":packet.base.text,"species":packet.species.text,
		"direct":translated.direct,"final":translated.text,"pen":translated.pen if translated.pen else "沿用输入稿",
		"refs":packet.sources.species,"status":translated.status,"mixed":index<0,"choices":choices,
		"choice":choices.front() if choices else {},
		"checks":Manuscript.check_lines(packet,translated.direct,translated.text),
		"style_checks":Mix.check_styles(packet,translated.direct,translated.text)}
