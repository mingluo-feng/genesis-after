extends RefCounted
## 发行作品的制图配方。只在制作样例时展开，世界包只带编辑器原有的地表渐变与指标。
const R = preload("res://map/real_view.gd")
const Views = preload("res://map/view_library.gd")
const Types = preload("res://simulation/tiles/tile_types.gd")

# 每一行是一份独立组合。地块标识产地，人口、源石等指标读取所选年份。
const PLATES = {
	"无名之地":[
		["源石与聚落",[["平原地块","363322","ada95e",5,"草甸"]],"源石覆盖","feature/originium","3e2649","ff416e",100,92,"highlight"],
		["河谷人烟",[["河谷地块","216976","65f4dc",6,"纯色"],["平原地块","90723a","f3cc77",4,"草甸"]],"地区人口","people","100f20","ffe375",300,74],
		["山林交界",[["山地地块","765955","e3c890",4,"岩纹"],["森林地块","136967","49e8aa",9,"草甸"]]]],
	"月影之森":[
		["魔力产地 · 林与原",[["微光原","925ad3","ec9bf0",8,"草甸"],["月影林","5435a1","92eaff",12,"细雪"]]],
		["月影林 · 月精灵",[["月影林","216382","56dddc",6,"草甸"]],"月精灵占比","species/8b6481f74be2aa09e479fa7f2314301b/share","232445","f9f1a8",100,81],
		["落星岭 · 夜魇",[["落星岭","ac537d","ffd597",5,"细雪"]],"夜魇占比","species/17f7a13d05cb4cd0513fcfaddae8cc11/share","231b45","f091ff",100,80]],
	"云海洞天":[
		["灵气产地 · 山与泽",[["云泽原","54775a","d4f5b1",9,"草甸"],["灵脉山","228788","74f8f1",7,"岩纹"]]],
		["丹草林 · 草木精怪",[["丹草林","c93341","ffc75e",7,"草甸"]],"草木精怪占比","species/bfe13eb6686219e5c37d94feacb95498/share","172d40","8dffbf",50,82],
		["龙涎滩 · 鲛人",[["龙涎滩","2978aa","82faf5",5,"纯色"]],"鲛人占比","species/f6b37a256c041e656d9196961df1699b/share","1c2849","ffbce3",80,85]],
	"熔火原野":[
		["熔河与黑曜岭",[["黑曜岭","292031","837585",4,"岩纹"],["熔岩河","ed3512","ffdf5d",5,"纯色"]]],
		["烬麦原 · 灰裔",[["烬麦原","af611b","ffd36a",7,"草甸"]],"灰裔占比","species/29f16e745deb391490a9a8b551ffb163/share","2b1421","fffa9c",100,84],
		["琉晶林 · 晶灵",[["琉晶林","5844ae","92f3e3",6,"细雪"]],"晶灵占比","species/e6709ada6cb93e933eab9ac945d530ea/share","24152c","bdfaff",100,84]],
	"铜海机境":[
		["集电原与冷凝谷",[["集电原","a75819","ffdf58",3,"纯色"],["冷凝谷","08649b","38edff",3,"纯色"]]],
		["赤铜岭 · 铸造者",[["赤铜岭","923325","ff9961",4,"岩纹"]],"铸造者占比","species/c23a1d269c2ba1e20880f5fcb9f57f4d/share","111832","fff19a",100,86],
		["冷凝谷 · 液态机械",[["冷凝谷","1355b2","45f8fa",5,"纯色"]],"液态机械占比","species/9ef274d42158575b714551cd0c31aaf1/share","181531","eb9bff",100,85]]
}

static func make(title,plan):
	var library = {"view":{},"metric":{}}
	for plate in PLATES[title]:
		var view = Views.defaults()
		view.merge({"mask":false,"strength":35,"entities":false,"labels":false,"landmarks":false,
			"draws":[],"visibility":{"textures":100,"fields":0,"vegetation":0,"pools":0,"rivers":0,"settlements":0,"activity":0}},true)
		if title=="无名之地":
			view.visibility.rivers = 80
			view.visibility.settlements = 85 if plate[0]!="山林交界" else 0
			view.visibility["features"] = 100 if plate[0]=="源石与聚落" else 0
		for ink in plate[1]:
			var key = Types.identity(ink[0])
			assert(plan.generator.types.has(key),ink[0])
			var layer = R.gradient_layer()
			layer.name = ink[0].trim_suffix("地块")+" · 地貌着色"
			layer.gradient.types = [key]
			layer.gradient.radius = ink[3]
			layer.gradient.curve = "smooth" if title=="铜海机境" else "patch"
			layer.gradient.amount = .28
			layer.gradient.scale = 7
			layer.band.merge({"texture":ink[4],"base":ink[1],"tint":ink[2],"mix":.9,"low":.35,"high":1.},true)
			layer.opacity = .54 if plate.size()==2 else .44
			view.draws.append(layer)
		if plate.size()>2:
			# 配方引用世界内的种族编号。种族特性变动后，重新取本次开局使用的来源。
			var source = plate[3]
			if source.begins_with("species/"):
				var id = source.get_slice("/",1)
				source = "species/"+plan.world_species[id].source+"/share"
			var row = Views.Metrics.preset(source)
			row.merge({"low":plate[4],"high":plate[5],"end":plate[6],"opacity":plate[7]},true)
			if plate.size()>8: row.curve = plate[8]
			view.rows.append(row)
			library.metric[plate[2]] = row.duplicate(true)
		view.stack = Views.Settings.stack_for(view)
		library.view[plate[0]] = view
	assert(Views.valid_local(library))
	return library
