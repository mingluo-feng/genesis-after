extends RefCounted
## 只在展开模板时读取图集。世界、工坊作品和回放内都封存独立贴图。
const Files = preload("res://game/game_files.gd")
# 图集位置、平铺周期。
const TILES = {
	"烬麦原":[0,43],"琉晶林":[1,36],"火绒坡":[2,50],"黑曜岭":[3,47],"熔岩河":[16,55],
	"微光原":[4,47],"月影林":[5,46],"落星岭":[6,52],"月镜湖":[15,72],
	"云泽原":[7,65],"灵脉山":[8,60],"丹草林":[9,40],"龙涎滩":[10,48],"镜湖":[11,60],
	"集电原":[12,61],"赤铜岭":[13,56],"冷凝谷":[14,54]
}
static var images = {}


static func paint(tile):
	if not images:
		var sheet = Image.load_from_file(Files.path("data/world-tiles.png"))
		if not sheet or sheet.get_size()!=Vector2i(512,640): return
		for title in TILES:
			var i = TILES[title][0]
			var part = sheet.get_region(Rect2i(i%4*128,i/4*128,128,128))
			images[title] = Marshalls.raw_to_base64(part.save_png_to_buffer())
	tile.image = images[tile.name]
	tile.drawing.scale = TILES[tile.name][1]
	if tile.params.surface!="水域": tile.drawing.height = {"source":"环境·海拔","min":0,"max":100}
	tile.drawing.upright = true
	tile.drawing.strength = 100
