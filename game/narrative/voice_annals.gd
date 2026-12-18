extends RefCounted
## 国史题记以本篇发生的结果为锚点，允许引用更早的记录。
const Voice = preload("res://game/narrative/voice_pack.gd")
const Preferences = preload("res://simulation/countries/civilizations.gd").PREFERENCES


static func _candidate(best,pack,rank,topic,data,first,last):
	if best.get("rank",0) >= rank:
		return
	data.topic = topic
	var text = Voice.pick(pack,"annals",data,last.id+"#"+topic)
	if text.is_empty():
		return
	best.rank = rank
	best.topic = topic
	best.text = text
	best.sources = [first,last] if first.id != last.id else [last]


static func inscription(pages,cid,start,stop,pack):
	var best = {}
	if not pack or pack.schema == 1:
		return best
	var founding = pages[0][cid][0]
	var origin = founding.data.terrain
	if start == 0:
		_candidate(best,pack,1,"found",founding.data.duplicate(),founding,founding)
	var failures = {}
	var choices = {}
	var stalled = null
	var first_gain = true
	var discovery = null
	for n in range(1,stop+1):
		for e in pages[n][cid]:
			var d = e.data
			match e.kind:
				"expand":
					if d.success and n >= start and choices.has(d.region):
						var scout = choices[d.region]
						for key in Preferences:
							var effect = scout.evidence.traits.get(key)
							if effect and effect.changed:
								_candidate(best,pack,4.5,"route",{"start":scout.round,"year":n,
									"years":n-scout.round,"region":d.region,"terrain":d.terrain,
									"preference":Preferences[key],"alternative":effect.without},scout,e)
					if first_gain and d.success:
						first_gain = false
						if n >= start:
							_candidate(best,pack,2,"frontier",{"year":n,"origin":origin,
								"region":d.region,"terrain":d.terrain},founding,e)
				"explore":
					choices[d.region] = e
					if not d.success:
						failures[d.region] = e
					elif failures.has(d.region):
						var prior = failures[d.region]
						failures.erase(d.region)
						if n >= start and n > prior.round:
							_candidate(best,pack,4,"retry",{"start":prior.round,"year":n,
								"years":n-prior.round,"terrain":d.terrain,"region":d.region},prior,e)
				"discovery":
					discovery = e
				"effective":
					if n >= start and discovery and discovery.id == e.source:
						_candidate(best,pack,3,"effective",{"start":discovery.round,
							"year":n,"level":d.level},discovery,e)
				"settlement":
					if not stalled and d.before.pop > 0 and d.get("field_share",d.shares[0]) == 100 and d.harvest == 0 and d.idle > 0:
						stalled = e
				"famine":
					if n < start or d.after != 0:
						continue
					if stalled and stalled.round < n:
						_candidate(best,pack,6,"fallow",{"start":stalled.round,"year":n,
							"years":n-stalled.round,"short":d.short},stalled,e)
					_candidate(best,pack,5,"last",{"origin":origin,"pop":founding.data.pop,
						"year":n,"short":d.short},founding,e)
	return best
