extends RefCounted
## 随地块保存独立配方。目录只用于创建模板和主动选取预设，不参与读档和绘制。
const Files = preload("res://game/game_files.gd")
const PRESETS = {
	"草甸":"tile_adff5cae35739565b27b5660","森林":"tile_0df2b86ed0c7eb3aee3dffe5",
	"山脊":"tile_6076ae88409ce15829dd8adf","浅滩":"tile_ec090b6df367a43d2bb4548d",
	"金属":"tile_5b3e03821f320310ee6f4178","近海":"tile_aa15d92323670e41240c64dc",
	"深海":"tile_364a1d45c0e8b60be5a00fca","镜湖":"tile_8bae565b0a5b0f6931095106"
}
const COVER_INK = {"glint":"061c21","foam":"69806e","waves":1.,"froth":1.,"line_depth":2.55}
const GRID_INK = {"pin":"f5a336","seam":"38def5"}
const PATTERNS = ["草甸","林冠","岩纹","浅滩"]
const NOISE = ["斑块","脊线","格纹","关闭"]
static var catalog = {}

static func create(id):
	if not catalog:
		catalog = JSON.parse_string(FileAccess.get_file_as_string(Files.path("data/visual_presets.json")))
	return catalog.get(id,{}).duplicate(true)

static func _range(v,low=0.,high=1.):
	return typeof(v) in [TYPE_INT,TYPE_FLOAT] and v>=low and v<=high

static func _color(v):
	return v is String and v.length()==6 and Color.html_is_valid(v)

static func valid(v):
	if not v is Dictionary: return false
	if not v: return true
	if v.size()!=5 or not v.has_all(["material","noise","diffusion","permeability","field"]): return false
	if not _range(v.diffusion) or not _range(v.permeability): return false
	var n = v.noise
	if not n is Array or n.size()!=3 or n[0] not in NOISE or not _range(n[1]) or not _range(n[2],2,200): return false
	var m = v.material
	var f = v.field
	if not m is Dictionary or not m.has_all(["colors","pattern"]) or not f is Array: return false
	if not m.colors is Array or not m.colors.all(_color): return false
	var defaults = COVER_INK if m.pattern=="覆盖" else GRID_INK
	var extra = 0
	for k in defaults:
		if not m.has(k): continue
		extra += 1
		if defaults[k] is String:
			if not _color(m[k]): return false
		elif not _range(m[k],0,1000 if k=="line_depth" else 1): return false
	if m.pattern=="覆盖":
		if m.size()!=4+extra or not m.has_all(["ramp","opaque"]) or m.colors.size()!=4 or not _range(m.opaque,.01,1000): return false
		if not m.ramp is Array or m.ramp.size()!=3 or not m.ramp.all(func(x):return _range(x,0,1000)): return false
		if not (m.ramp[0]<m.ramp[1] and m.ramp[1]<m.ramp[2]): return false
		return f.size()==3 and f[0] in ["表底差","主势能"] and _range(f[1],-1000,1000) and _range(f[2],-1000,1000)
	if m.size()!=7+extra or not m.has_all(["edge","snow","frost","imprint","profile"]): return false
	if m.pattern not in PATTERNS or m.colors.size()!=2 or m.profile not in ["台地","起伏"]: return false
	if not _color(m.edge) or not _color(m.snow) or not _range(m.frost,0,1.5) or not _range(m.imprint): return false
	return f.size()==2 and f[0] in ["主势能","无"] and _range(f[1],0,2)
