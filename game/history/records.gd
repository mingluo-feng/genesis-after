extends RefCounted
## 保存开局、逐年推进和分支记录。加载时由同一套国家决策重演。

const Calendar = preload("res://game/history/world_calendar.gd")
const Sim = preload("res://simulation/core/simulation.gd")
const VERSION = Sim.REGIONAL
const PREFIX = VERSION + "-" + Sim.SurfaceCycle.VERSION + "-"
const SAMPLE_PREFIX = "history-sample-"
const EXT = ".replay"
const PREVIEW_FIELDS = ["pop","food","ore","beast","rule","tech","culture","moves","ap","points","research","level"]


static func slot_key(name: String) -> String:
	return name.trim_prefix(PREFIX).trim_prefix(SAMPLE_PREFIX).trim_suffix(EXT)


static func slots(world_id=null) -> Array:
	var files = []
	for name in DirAccess.get_files_at("user://"):
		if not name.ends_with(EXT): continue
		if name.begins_with(PREFIX) or (OS.has_feature("editor") and name.begins_with(SAMPLE_PREFIX)):
			if world_id==null or slot_world(name)==world_id: files.append(name)
	# 同一秒内保存多次时，按文件名中的微秒数值取最近的一次。
	files.sort_custom(func(a,b): return slot_key(a).naturalnocasecmp_to(slot_key(b)) > 0)
	return files


# 新档首字段固定为本地世界编号。列表只读短前缀，正式加载仍核对整份回放。
static func slot_world(name):
	var file = FileAccess.open("user://"+name,FileAccess.READ)
	if not file: return ""
	file.get_line()
	var prefix = file.get_buffer(64).get_string_from_ascii()
	var marker = '{"world_id":"'
	if prefix.begins_with(marker):
		var id = prefix.substr(marker.length(),32)
		if id.length()==32 and id.is_valid_hex_number(): return id
	return ""


# 列表只读存档头，选中后再从校验过的开局快照计算日期。旧档沿用文件名中的轮次。
static func slot_date(name):
	var file = FileAccess.open("user://"+name,FileAccess.READ)
	if file:
		file.get_line()
		var bytes = file.get_buffer(256)
		var end = bytes.get_string_from_ascii().find(',"key":')
		if end>0 and bytes.get_string_from_ascii().begins_with('{"world_id":'):
			var header = JSON.parse_string(bytes.slice(0,end).get_string_from_utf8()+"}")
			if header is Dictionary and header.get("when") is String: return header.when
	return Calendar.new().date(int(slot_key(name).split("-")[-1]))


static func store(world) -> String:
	# 开发用的固定历史样例单独保存，不能混入地区世界存档。
	var prefix = PREFIX
	if OS.has_feature("editor") and world.cfg.rules_version == Sim.LEGACY:
		prefix = SAMPLE_PREFIX
	elif world.cfg.rules_version != VERSION:
		return ""
	var stamp = Time.get_datetime_string_from_system().replace(":", "-")
	var name = prefix + stamp + "-%d-%d" % [Time.get_ticks_usec(),world.turn-1] + EXT
	var path = "user://" + name
	if FileAccess.file_exists(path):
		return ""
	var file = FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not file:
		return ""
	var data = {"world_id":world.world_id}
	var calendar = Calendar.from_creation(world.creation)
	data.when = calendar.date(world.turn)+"手操中" if world.hand else calendar.date(world.turn-1)
	data.key = world.master
	data.rules = world.cfg.rules_version
	data.orders = world.commands
	data.result = fingerprint(world)
	data.civilizations = world.races
	data.order = world.order
	data.player = world.player
	data.world_setup = world.world_setup
	if world.creation: data.creation = world.creation
	data.preview = preview(world)
	var payload = JSON.stringify(data,"",false)
	file.store_line(payload.sha256_text())
	file.store_string(payload)
	file.flush()
	var error = file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(path+".tmp",path) != OK:
		return ""
	return name


static func fingerprint(world):
	var state = [world.turn,world.dice,world.journal.line,world.journal.branches,world.snapshot()]
	var setup = world.world_setup
	if world.production.standard and setup.get("production")==Sim.Production.defaults():
		setup = setup.duplicate()
		setup.erase("production")
	state.append(Sim.WorldBasis.for_hash(setup))
	if world.local_state: state.append(world.local_state)
	if world.evolution_state: state.append([world.evolution_state.used,world.commands])
	if world.player:
		state.append([world.player,world.directive,world.commands,world.journal.pending])
	return JSON.stringify(state).sha256_text()


static func read_slot(name):
	if not name in slots():
		return null
	var file = FileAccess.open("user://"+name,FileAccess.READ)
	if not file:
		return null
	var digest = file.get_line()
	var payload = file.get_buffer(file.get_length()-file.get_position()).get_string_from_utf8()
	if payload.sha256_text() != digest:
		return null
	var data = JSON.parse_string(payload)
	var expected = Sim.LEGACY if name.begins_with(SAMPLE_PREFIX) else VERSION
	if not data is Dictionary or data.get("rules") != expected or not valid_preview(data):
		return null
	return data


# 只供选国预览。手操期间保留本年已执行但尚未封页的行动。
static func preview(world):
	var rows = {}
	for id in world.order:
		var c = world.nations[id]
		var row = {"limit":world._cap(c),"land":c.land.duplicate(),"shares":c.shares.duplicate()}
		for key in PREVIEW_FIELDS:
			row[key] = c[key]
		for key in ["housing","abilities"]:
			if c.has(key): row[key] = c[key]
		if c.has("fell"):
			row.fell = c.fell
			row.former_capital = c.former_capital
		if c.has("awaiting"): row.awaiting = c.awaiting
		rows[id] = row
	return {"year":world.turn if world.hand else world.turn-1,"pending":world.hand != null,"countries":rows}


static func valid_preview(data):
	var p = data.get("preview")
	if not p is Dictionary or not p.get("countries") is Dictionary or not p.get("pending") is bool:
		return false
	if not p.get("year") is float and not p.get("year") is int: return false
	if not data.get("order") is Array: return false
	if data.order.is_empty():
		var setup = data.get("world_setup")
		if not setup is Dictionary or Sim.Wonders.problem(setup.get("wonders")) or not setup.wonders.definitions: return false
	var config = data.get("world_setup")
	if not config is Dictionary: return false
	var production = config.get("production",Sim.Production.defaults())
	if Sim.Production.problem(production): return false
	if config.has("basis") and Sim.WorldBasis.problem(config.basis,production): return false
	for id in data.order:
		var row = p.countries.get(id)
		if not row is Dictionary or not Sim.Economy.valid(row.get("shares"),production.rows.size()): return false
		if not row.get("land") is Array or not row.land.all(func(t): return t is String):
			return false
		if row.land.is_empty() != (row.has("fell") or row.has("awaiting")): return false
		if row.has("awaiting"):
			if row.has("fell") or not row.awaiting is String or not row.awaiting or row.get("pop")!=0: return false
			var setup = data.get("world_setup")
			if not setup is Dictionary or not setup.get("civil_laws") is Dictionary: return false
			var waiting = setup.civil_laws.get("待建国家")
			if not waiting is Array or id not in waiting: return false
		if row.has("fell"):
			if not row.get("former_capital") is String or row.former_capital.is_empty() or row.get("pop") != 0: return false
			if not (row.fell is int or row.fell is float) or row.fell < 1 or row.fell > p.year or row.fell != int(row.fell): return false
		if not row.get("abilities",{}) is Dictionary: return false
		for n in row.get("abilities",{}).values()+[row.get("housing",0)]:
			if typeof(n) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(n) or n<0 or n>100: return false
		for key in PREVIEW_FIELDS + ["limit"]:
			if not (row.get(key) is int or row.get(key) is float) or not is_finite(row[key]): return false
	return true


static func restore(name):
	var data = read_slot(name)
	if not data: return null
	return _restore(data)


# 用指令和指纹校验重建，预览不参与模拟。
static func restore_data(data):
	if not data is Dictionary or data.get("rules") != VERSION: return null
	return _restore(data)


static func _restore(data):
	var w = Sim.new(false)
	w.cfg.rules_version = data.rules
	if not data.get("key") is String or not data.get("orders") is Array:
		return null
	if not data.get("civilizations") is Dictionary or not data.get("order") is Array:
		return null
	if not w.set_world(data.get("world_setup")) or not w.configure(data.civilizations,data.order):
		return null
	if data.get("creation") is Dictionary: w.creation = data.creation.duplicate(true)
	w.world_id = data.get("world_id","")
	if not w.world_id is String or (w.world_id and (w.world_id.length()!=32 or not w.world_id.is_valid_hex_number())): return null
	w = _replay(w,data.key,data.orders,-1,data.get("player",""))
	return w if w != null and fingerprint(w) == data.get("result") else null


static func branch(world, completed, stream="",keep_seat=true):
	if completed < 0 or completed >= world.history.size() or (stream != "" and not _token(stream)):
		return null
	var w = Sim.new(false)
	w.cfg.rules_version = world.cfg.rules_version
	if not w.set_world(world.world_setup) or not w.configure(world.races,world.order):
		return null
	w.creation = world.creation.duplicate(true)
	w.world_id = world.world_id
	w = _replay(w,world.master,world.commands,completed,world.player if keep_seat else "")
	if w == null or w.history.size() != completed+1 or w.history.back() != world.history[completed]:
		return null
	# 分支编号只写入新时间线的回放，不影响随机数或已经封存的页。
	_fork(w,Crypto.new().generate_random_bytes(8).hex_encode(),stream)
	return w


static func _token(value):
	if not value is String or value.length() != 16: return false
	for ch in value:
		if ch not in "0123456789abcdefABCDEF": return false
	return true


static func _fork(w,id,stream=""):
	w.journal.fork(id)
	if stream:
		w.roll_stream = stream
		w.journal.branches[id].stream = stream
		w.commands.append(["fork",id,stream])
	else:
		w.commands.append(["fork",id])


static func _replay(w,key,orders,cutoff = -1,player=""):
	w.start_recorded(key)
	if not player is String or (player and player not in w.order): return null
	for action in orders:
		if w.hand or not action is Array or action.is_empty():
			return null
		match action[0]:
			"logging":
				if w.turn-1 == cutoff: break
				if action.size()!=4 or action[1]!=w.turn or not w.set_logging_ban(action[2],action[3]): return null
			"evolution":
				if w.turn-1 == cutoff: break
				if action.size()!=3 or action[1]!=w.turn or not w.apply_evolution(action[2]).ok: return null
			"seat":
				if action.size() != 2 or action[1] not in w.order: return null
				if not w.change_player(action[1]): return null
			"hand":
				if w.turn-1 == cutoff: break
				if not w.Hand.replay(w,action): return null
			"step":
				# 同年末已有分支也要继承该分支的骰序，下一年才停止重演。
				if w.turn-1 == cutoff: break
				if action.size() != 1:
					return null
				if not w.can_advance(): return null
				w.step()
			"fork":
				if action.size() not in [2,3] or not _token(action[1]):
					return null
				if action[1] == w.journal.world or w.journal.branches.has(action[1]):
					return null
				if action.size() == 3 and not _token(action[2]): return null
				_fork(w,action[1],action[2] if action.size() == 3 else "")
			_: return null
	if cutoff >= 0:
		if player and not w.change_player(player): return null
	elif w.player != player: return null
	return w


# 原事件之前的自主决策重新计算，已执行的手操按原输入重放并锁定。
static func intervene(world,entry):
	if (entry.kind not in ["explore","expand","invest","plan"] and entry.evidence.rule!="world.action") or entry.round < 1: return null
	if world.player and world.player != entry.country: return null
	var count = 0
	var manual = 0
	var found = false
	for e in world.journal.pages[entry.round][entry.country]:
		if e.id == entry.id:
			found = true
			break
		if e.kind == "retreat": continue
		if e.evidence.rule == "policy.directive" or e.actor == "ai": count += 1
		elif e.kind in ["invest","explore","expand"] or e.evidence.rule in ["policy.mobilize","world.action"]: manual += 1
	if not found: return null
	var w = branch(world,entry.round-1,"",false)
	if not w: return null
	var earlier = []
	var own = []
	var year = 0
	for row in world.commands:
		if row[0] in ["fork","seat"]: continue
		if row[0]=="logging":
			if row[1]==entry.round and not w.set_logging_ban(row[2],row[3]): return null
			continue
		if row[0]=="evolution":
			if row[1]==entry.round and not w.apply_evolution(row[2]).ok: return null
			continue
		year += 1
		if year != entry.round: continue
		if row[0] == "hand":
			var seats = row[6].duplicate() if row.size() == 7 else []
			seats.append(row.slice(0,6))
			for seat in seats:
				if seat[1] == entry.country: own = seat
				if w.order.find(seat[1]) < w.order.find(entry.country): earlier.append(seat)
		break
	var turn = w.Hand.new()
	if not turn.begin(w,entry.country,count,earlier): return null
	if entry.actor == "player":
		if not own: return null
		for a in own[4]:
			if a[0] in ["invest","mobilize"] or w.basis.templates.has(a[0]):
				if manual == 0: break
				manual -= 1
			# 产业比例在本国行动结束时确定，不能预先应用该条记录。
			if entry.kind == "plan" and a[0] in ["shares","directive"]: continue
			if not turn.act(w,a): return null
		if manual: return null
		turn.locked = turn.actions.size()
		turn.command[3] = turn.locked
	if w.journal.serial != entry.seq-1: return null
	return w
