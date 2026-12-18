extends SceneTree
const Core=preload("res://text_core/engine.gd")

func _init():
	var lib=JSON.parse_string(FileAccess.get_file_as_string("res://data/translators.json"))
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://labs/translator/samples/archive.json"))
	var hashes=JSON.parse_string(FileAccess.get_file_as_string("res://labs/translator/samples/checks.json"))
	var groups={}
	for c in data.cards:
		var key=c.world+"/"+c.country+"/"+c.kind
		if not groups.has(key): groups[key]=[]
		groups[key].append(c)
	for g in groups.values():
		g.sort_custom(func(a,b): return a.year<b.year or a.year==b.year and a.id<b.id)
	var failed=0
	for i in hashes.size():
		var tr=Core.new(lib.pens[i] if i<6 else lib.blind[i-6])
		if tr.error:
			print(i," ",tr.error)
			failed+=1
			continue
		var out=[]
		out.resize(data.cards.size())
		var errs=0
		for g in groups.values():
			var hist=[]
			for c in g:
				var r=tr.step(c,hist,3,i>=6)
				out[int(c.id)]=r.text
				if r.error:
					if errs==0: print("error ",c.id," ",r.error)
					errs+=1
		var actual="\n\n---\n".join(out).sha256_text()
		var ok=actual==hashes[i]
		print(i," ",tr.pen.title," ",ok," errors ",errs)
		if not ok or errs:
			failed+=1
			print("expected ",hashes[i]," actual ",actual)
	quit(failed)
