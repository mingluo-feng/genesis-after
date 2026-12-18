extends RefCounted
## 在两篇目标稿中同步前进。每一步匹配相同文字，或分别匹配同一个字段的值。
const VM=preload("res://text_core/pen_runtime.gd")
var vm=VM.new()
var ops=[]
var error=""
var parts=[]
var topic=""

func offer(key,a,b):
	if a==null or b==null: return
	if not (a is String or a is float or a is int) or not (b is String or b is float or b is int): return
	var x=vm.text(a)
	var y=vm.text(b)
	if x and y: ops.append([key,x,y])

func candidates(a,b,out):
	for k in a.facts:
		var x=a.facts[k]
		var y=b.facts.get(k)
		var key="f["+JSON.stringify(k)+"]"
		offer(key,x,y)
		if x is Array and y is Array and x and y and x[0] is String and y[0] is String:
			offer(key+"[0]",x[0],y[0])
			offer(key+".at(-1)",x.back(),y.back())
			for sep in ["、","→","，"," "]: offer(key+".join("+JSON.stringify(sep)+")",sep.join(x),sep.join(y))
	if a.facts.has_all(["今辖","原辖"]) and b.facts.has_all(["今辖","原辖"]):
		offer("(f.今辖-f.原辖)",a.facts.今辖-a.facts.原辖,b.facts.今辖-b.facts.原辖)
	offer("article.country",a.country,b.country)
	offer("article.text",a.text,b.text)
	var units={}
	var digits=RegEx.create_from_string("[0-9\n\r]")
	for i in out.length():
		for n in range(1,mini(16,(out.length()-i)>>1)+1):
			var s=out.substr(i,n)
			if s.strip_edges() and s==out.substr(i+n,n) and not digits.search(s): units[s]=true
	if units.size()>80:
		error="重复片段太多，请缩短样稿"
		return
	for s in units:
		for op in ops.slice(0,9):
			if op[1].is_valid_int() and op[2].is_valid_int() and int(op[1]) in range(1,81) and int(op[2]) in range(1,81):
				offer(JSON.stringify(s)+".repeat("+op[0]+")",s.repeat(int(op[1])),s.repeat(int(op[2])))

func matches(out,i,s):
	if out.substr(i,s.length())!=s: return false
	if not s.is_valid_int(): return true
	var j=i+s.length()
	return not (i and out[i-1].is_valid_int() or j<out.length() and out[j].is_valid_int())

func infer(a,b,x,y):
	error=""
	parts=[]
	ops=[]
	topic=a.topic
	if a.id==b.id or a.topic!=b.topic: return "请选择两篇不同的同题底稿"
	if not x.strip_edges() or not y.strip_edges() or maxi(x.length(),y.length())>360: return "每份译文需填写 1 到 360 字"
	candidates(a,b,x)
	if error: return error
	var layers=[]
	for n in x.length()+1: layers.append({})
	layers[0][0]={"cost":0}
	var visited=0
	for i in x.length():
		for j in layers[i]:
			if j>=y.length(): continue
			visited+=1
			if visited>3500: return "可行切分太多，请缩短样稿"
			var moves={}
			for op in ops:
				if matches(x,i,op[1]) and matches(y,j,op[2]):
					var target=Vector2i(i+op[1].length(),j+op[2].length())
					if not moves.has(target): moves[target]={"choices":[]}
					moves[target].choices.append(op[0])
			if x[i]==y[j] and not moves.has(Vector2i(i+1,j+1)): moves[Vector2i(i+1,j+1)]={"literal":x[i]}
			for end in moves:
				var part=moves[end]
				var cost=layers[i][j].cost+(10 if part.has("literal") else 8)
				if layers[end.x].has(end.y) and layers[end.x][end.y].cost<=cost: continue
				if part.has("choices") and x.substr(i,end.x-i)==y.substr(j,end.y-j): part.choices.append(JSON.stringify(x.substr(i,end.x-i)))
				layers[end.x][end.y]={"cost":cost,"part":part,"prev":Vector2i(i,j)}
	var pos=Vector2i(x.length(),y.length())
	if not layers.back().has(pos.y): return "两稿无法套用同一规则。试着保留相同句式，只改数字、地名或重复符号。"
	while pos.x:
		var step=layers[pos.x][pos.y]
		if step.part.has("literal") and parts and parts.front().has("literal"):
			parts.front().literal=step.part.literal+parts.front().literal
		else: parts.push_front(step.part)
		pos=step.prev
	return ""

func source():
	var expr=[]
	for part in parts:
		expr.append(JSON.stringify(part.literal) if part.has("literal") else part.choices[part.get("index",0)])
	return "// @name 从样稿学习 · "+topic+"\nfunction translate(article, params, memory, api) {\n  if (article.topic !== "+JSON.stringify(topic)+") return null\n  const f = article.facts\n  return \"\" + "+" + ".join(expr)+"\n}"
