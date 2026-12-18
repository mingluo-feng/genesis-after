extends RefCounted
## 模板只在新建草稿时展开。生成器和地块库各保存一份定义，不向磁盘登记模板。
const Pack = preload("res://simulation/genesis/package.gd")
const Types = preload("res://simulation/tiles/tile_types.gd")
const Groups = preload("res://map/group_plan.gd")
const Art = preload("template_art.gd")
# 分组地块的海拔或水深、湿度。生成与模拟读取地块属性，换贴图不改变这些初值。
const TERRAIN = {
	"烬麦原":[22,0],"琉晶林":[35,0],"火绒坡":[14,0],"黑曜岭":[81,0],"熔岩河":[5,0],
	"微光原":[13,55],"月影林":[23,76],"落星岭":[79,29],"月镜湖":[50,85],
	"云泽原":[14,50],"灵脉山":[75,38],"丹草林":[26,74],"龙涎滩":[5,90],"镜湖":[38,86],
	"集电原":[16,38],"赤铜岭":[60,26],"冷凝谷":[8,72]
}
const STARTS = {
	"熔火原野":{"seed":"河谷原野","theme":"熔岩","description":"熔岩斜穿黑曜岭下的原野。烬麦和火绒靠地热生长，晶林在灰烬中结晶。",
		"landscape":preload("rift_template.gd"),
		"tiles":[["平原","烬麦原","烬麦",90,6],["森林","琉晶林","琉晶",120,8],["平原","火绒坡","火绒",60,4],
			["山地","黑曜岭","曜铁",150,5],["平原","熔岩河","熔髓",240,12]]},
	"月影之森":{"theme":"奇幻","description":"月华落在林间，星砂汇聚山巅。平原与森林都能供给魔力。",
		"tiles":[["平原","微光原","魔力",60,3],["森林","月影林","魔力",300,15,{"月华":80}],["山地","落星岭","星砂",120,4]]},
	"云海洞天":{"theme":"修仙","description":"山中灵气充沛，平原灵气稀薄。丹草林里生有灵药。",
		"tiles":[["平原","云泽原","灵气",40,2],["森林","丹草林","灵药",80,5],["山地","灵脉山","灵气",500,25,{"灵石":100}]]},
	"铜海机境":{"theme":"机械","description":"集电原蓄电，赤铜岭产金属，冷凝谷为机械生命供给冷却液。",
		"tiles":[["平原","集电原","电能",250,20],["山地","赤铜岭","金属",600,0],["河谷","冷凝谷","冷却液",180,12]]}
}


# 官方作品复制时保留定义、特性和规律身份，独立新建仍使用随机 UUID。
const IDS = {
	"熔火原野": {
		"defs": {
			"烬麦": "ad555dcf-5bc3-5d1f-bd11-4a7330b818d7",
			"琉晶": "e800cd32-d2c2-57b0-95bf-d74857649ebc",
			"火绒": "3192f6e7-d8c0-55ee-8c1a-4d0d5a586dcb",
			"曜铁": "6fca4a34-95c1-5a21-a8ca-fba3700761c2",
			"熔髓": "63f3eafa-bac5-5375-aa36-b16fec2f8dfa"
		},
		"traits": {
			"烬麦原/烬麦": "43a2a394-7e66-5d13-976c-5e6234f866d7",
			"琉晶林/琉晶": "275e53f7-c619-57cf-ba3c-c6e0662cf3e8",
			"火绒坡/火绒": "c72ff2ee-48eb-547a-ae06-62a357578691",
			"黑曜岭/曜铁": "3946ca78-1807-56c5-b9e1-cfb1519a0a4f",
			"熔岩河/熔髓": "9bb1fd90-3a25-520c-bb00-55e9993f0ec0"
		},
		"rules": {
			"烬麦原": "c98a0c2f-c771-57f9-bfae-63d0a0304ee2",
			"琉晶林": "1cad28fe-f919-502a-b2c0-a0c42b764372",
			"火绒坡": "c63a5e2b-1e87-5be4-942c-3c579f1e3f44",
			"黑曜岭": "c759676b-5b2b-5199-8bc1-a1c7c8fc2574",
			"熔岩河": "b4159c56-d0c1-5fde-a189-18783b410678"
		}
	},
	"月影之森": {
		"defs": {
			"魔力": "4d3329a4-01f1-4218-9ec0-8f681438617a",
			"月华": "b6c15412-2916-4ba6-9a2f-29bf76cb45e7",
			"星砂": "0c39aada-5a7f-49f1-9702-e06e3c5a0bf0"
		},
		"traits": {
			"微光原/魔力": "f8830e20-64f5-4541-adeb-1c1f1d3fa9d6",
			"月影林/魔力": "00df93dd-63df-4113-a63d-546b21433b72",
			"月影林/月华": "a2c86792-5674-4d39-90d3-97f6048238ce",
			"落星岭/星砂": "415187b0-eb3f-44de-8002-793bf438220e"
		},
		"rules": {
			"微光原": "ff725779-441f-4c48-abc6-e79ba6fda15b",
			"月影林": "19f81542-58b8-4321-9b96-887381315555",
			"落星岭": "e23cf51c-693b-4905-918a-7e36fcd605f7"
		}
	},
	"云海洞天": {
		"defs": {
			"灵气": "d8d0d941-804d-42a4-acaa-6c10eb273667",
			"灵药": "e03d82f2-2b91-4c54-86a0-44c66a59b0dd",
			"灵石": "cea6e397-2870-4e78-9163-2cb6320617f7"
		},
		"traits": {
			"云泽原/灵气": "c12e39f3-22b5-4d83-9eb0-3f63d1207b6f",
			"丹草林/灵药": "b6c300e3-6651-459d-a5af-231390c0d70c",
			"灵脉山/灵气": "c6befcaa-bc46-4a5c-86f7-0c48031f4780",
			"灵脉山/灵石": "2d62fd42-9feb-4e46-90e3-7eb3731ff84b"
		},
		"rules": {
			"云泽原": "f30d56ca-fed8-4468-bb32-21f1f6e05dcb",
			"丹草林": "81b2bb89-b07d-4b90-967c-cd7b09105404",
			"灵脉山": "54636e67-4eff-477f-89fa-f9b224eda46d"
		}
	},
	"铜海机境": {
		"defs": {
			"电能": "36c60082-068b-4024-b3e7-baad28441414",
			"金属": "d327882f-016d-4054-914a-867b29903257",
			"冷却液": "76101928-3042-4a54-a7b4-14989a49bba6"
		},
		"traits": {
			"集电原/电能": "c19a0df9-40ce-4857-97a0-1c5f3d24f3e7",
			"赤铜岭/金属": "68c8162c-e9c3-4597-b7f6-6bea9b263bcb",
			"冷凝谷/冷却液": "466b7be0-1841-46b9-b824-d6ff97e8d210"
		},
		"rules": {
			"集电原": "870248dd-3efe-4f93-889f-628f3dd01e15",
			"冷凝谷": "1c758a16-24d3-4ea1-954a-93776db66a44"
		}
	}
}


static func prepare_tile(tile):
	var terrain = TERRAIN[tile.name]
	tile.attributes["水深" if tile.params.surface=="水域" else "海拔"] = terrain[0]
	tile.attributes["湿度"] = terrain[1]
	Art.paint(tile)
	tile.drawing.visual = Types.Paint.Visual.create(tile.id)


static func create(defaults,title):
	var plan = defaults.duplicate(true)
	if title.is_empty():
		plan.bundled = {}
		plan.native_attributes = false
		plan.map_pending = true
		return plan
	var spec = STARTS[title]
	plan.profile = {"name":title,"description":""}
	# 改名不改变初始地图、首都位置和演化所用的种子。
	plan.key = spec.get("seed",title)
	var groups = Groups.blank()
	groups.total = int(plan.regions)
	plan.world_tiles = {}
	var bases = {}
	var ids = IDS[title]
	plan.genesis = Pack.blank()
	plan.genesis.tile_types = {}
	for tile in Types.natural(): bases[tile.name.trim_suffix("地块")] = tile
	for row in spec.tiles:
		var tile = bases[row[0]].duplicate(true)
		tile.name = row[1]
		tile.id = Types.identity(tile.name)
		prepare_tile(tile)
		var fields = {row[2]:row[3]}
		if row.size()>5: fields.merge(row[5])
		var holder = {"kind":"tile","initial":{},"traits":[]}
		plan.genesis.tile_types[tile.id] = holder
		for key in fields:
			var id = ids.defs[key]
			plan.genesis.defs[id] = {"name":key,"type":"int","base":0}
			holder.initial[id] = fields[key]
			var tid = ids.traits[tile.name+"/"+key]
			var feature = {"name":tile.name+" · "+key,"attrs":[id],"rules":[]}
			plan.genesis.traits[tid] = feature
			holder.traits.append(tid)
			if key==row[2] and row[4]>0:
				var rid = ids.rules[tile.name]
				feature.rules.append(rid)
				plan.genesis.rules[rid] = {"name":key+"补充","when":["<",["read",id],row[3]],
					"actions":[{"op":"add","attr":id,"expr":["min",row[4],["-",row[3],["read",id]]]}]}
		plan.world_tiles[tile.id] = tile
		var group = Groups.group(tile)
		group.id = tile.id.sha256_text().left(16)
		groups.rows.append(group)
	# 示例指标按模板的定义编号留在本世界，首次创建即可从「本世界」选取。
	var metrics = {}
	for id in plan.genesis.defs:
		var item = preload("res://map/map_metrics.gd").preset("attr/"+id)
		item.end = 1
		for holder in plan.genesis.tile_types.values():
			item.end = maxi(item.end,holder.initial.get(id,0))
		metrics[plan.genesis.defs[id].name] = item
	plan.local_views = {"metric":metrics}
	if spec.has("landscape"): spec.landscape.configure(plan,groups)
	plan.generator = Groups.recipe(groups,plan.world_tiles)
	plan.relief = {"partition":{"grouped":1}}
	return plan
