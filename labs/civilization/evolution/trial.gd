extends SceneTree
## 独立试跑。可在 -- 后传入一份编辑过的 JSON 路径，始终从同一初值分叉。
const Lab = preload("res://simulation/evolution/district.gd")
const PackIO = preload("res://simulation/evolution/pack_io.gd")
const ROOT = "res://labs/civilization/"

func _initialize():
	var args = OS.get_cmdline_user_args()
	var path = args[0] if args else ROOT + "evolution/example.json"
	var parsed = PackIO.load_pack(path)
	if not parsed.ok:
		printerr(path+" · "+parsed.error)
		quit(1)
		return
	var state = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"case.json"))
	var plan = Lab.prepare(state,parsed.pack)
	if not plan.ok:
		printerr(plan.error)
		quit(1)
		return
	var change = {"kind":"ownership","tile":"a","from":"tuomatou","to":"leviathan"}
	var changed = Lab.Population.run(state,{"changes":[change]})
	if not changed.ok:
		printerr(changed.error)
		quit(1)
		return
	var off = parsed.pack.duplicate(true)
	for group in off.groups: off.groups[group] = false
	print("第一年 · 三次独立对照 · 各地显示收成 / 需粮")
	if not _show("全部关闭",state,Lab.prepare(state,off)) or not _show("当前配置",state,plan) \
			or not _show("a 地易主",changed.state,plan):
		quit(1)
		return
	for count in [1,2]:
		var move = Lab.move(state,plan,{"from":"b","to":"c","species":"group_a","count":count})
		var text = "准许" if move.ok else move.error
		if not move.ok and not move.requests:
			printerr(text)
			quit(1)
			return
		for request in move.requests: text += " · " + request.trait_id + " / " + request.rule
		print("甲族 b → c 申请 %d 人 · %s" % [count,text])
	print("EVOLUTION TRIAL PASS")
	quit()


func _show(label,state,plan):
	var result = Lab.economy(state,plan)
	if not result.ok:
		printerr(result.error)
		return false
	var summary = []
	for tid in ["a","b","c"]:
		var row = result.tiles[tid]
		summary.append("%s %d / %d" % [tid,row.harvest,row.need])
	print(label + "    " + "    ".join(summary))
	for r in result.requests:
		if r.target[0] != "a": continue
		print("  %s · %s / %s  %s %+d 个百分点" % [r.host[1],r.trait_id,r.rule,
			"产出率" if r.port == "yield_percent" else "本族需粮",r.requested])
	return true
