extends RefCounted
const Case = preload("res://tests/world_basis.gd")
const Sim = Case.Sim
const Model = Case.Model
const T = Model.Templates
const Index = preload("res://simulation/decision/catalog.gd")
const Records = Case.Records


static func harbor(pack=Model.defaults(),laws={}):
	var w = Case.make(pack,laws)
	var c = w.nations.tuomatou
	var home = c.land.front()
	var sites = w.near[home].filter(func(t):return not w.geography.is_water(t)).slice(0,2)
	assert(sites.size()==2 and c.pop==300)
	for t in sites:
		c.explored[t] = 1
		var tile = w.local_state.tiles[t]
		tile.land = tile.land.duplicate(true)
		tile.land.food_capacity = 500 if t==sites.front() else 10
		tile.land.yield_percent = 400
		tile.land_state.soil = 100
	var origin = w.local_state.tiles[home]
	origin.land = origin.land.duplicate(true)
	origin.land.food_capacity = 180
	origin.food = 3
	w.Regional.sync(w.local_state,c,w)
	return w


static func workshop():
	var pack = Model.defaults()
	for id in ["custom_a","custom_b"]:
		pack.stores[id] = Model.store_row("潮露" if id=="custom_a" else "盐晶")
	pack.stores.custom_a.change = "1"
	pack.stores.custom_b.start = 100
	pack.templates.clear()
	for id in ["act_a","act_b"]:
		var a = T.row("expand")
		a.name = "签约" if id=="act_a" else "划界"
		a.mode = "always"
		a.explored = false
		a.costs = {}
		pack.templates[id] = a
	var config = {"version":"supply-1","mode":"apply","relations":{"lease":"使用权"},
		"needs":{"custom_a":20},"recipes":{"mill":{"input":"custom_b","output":"custom_a",
		"workers":1,"yield":2,"scope":"lease","sites":[]}},
		"operations":{"act_a":["right/lease"],"act_b":["owner"]}}
	return [pack,config]
