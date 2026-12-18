extends "res://tests/environment_baseline.gd"
const Metrics = preload("res://map/metric_sources.gd")
const GOLDEN = {
	"normal":"88b31f49819146d5808d7ada631ba5fe6e0123ee200d1235f09ec6e81880ce7f",
	"legacy":"a2badcbb1a385a96141c726391b4372f02666448bdb6311998a7e0cb72b29afc",
	"small":"79926f921749742feed8c922cbc1fcf4df088e1c3c1d5457a712d73bf01e1167",
	"traits":"41123aab14d60c348249961cb8cc6b52092ed034b4b6f4002dbef550a7434230"
}


func _initialize():
	for key in GOLDEN:
		var w = _sample(key)
		var frames = []
		var t = w.capital_site(w.order[0])
		for year in 4:
			if year: w.step()
			var page = w.history.back()
			var stamp = Records.fingerprint(w)
			frames.append([JSON.stringify(page).sha256_text(),stamp])
			var obs = Types.inspect(w,page,t)
			var s = page.get("surface",{}).get(t)
			assert(obs.current.year==year)
			assert(obs.source.id==w.world_setup.regions.get("biomes",{}).get("sites",{}).get(t,""))
			for field in obs.current.values:
				assert(obs.current.values[field]==Metrics._tile(field,page.tiles[t],s,year))
			if not year or key=="legacy": assert(obs.current.values.rain==null)
			obs.current.values.water = -99
			if obs.has("near"): obs.near.clear()
			assert(stamp==Records.fingerprint(w))
		assert(JSON.stringify(frames).sha256_text()==GOLDEN[key],key)
		print("MATCH ",key)
	if "restore" in OS.get_cmdline_user_args():
		var slots = Records.slots()
		assert(slots.size()==4)
		for slot in slots: assert(Records.restore(slot))
	print("ENVIRONMENT READINGS PASS")
	quit()
