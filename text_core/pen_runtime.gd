extends RefCounted
## 一次调用只读一份数据副本。所有操作显式列出，方法名不交给 Object.call。
var error=""
var budget=45000
var chars=0
var depth=0
var expr_depth=0
var program
var article
var recent=[]
var tags=[]
var fields={}
var hidden=false
var tool=RefCounted.new()
var memory=RefCounted.new()

func fail(s):
	if not error: error=s
	return null

func plain(x):
	return typeof(x) in [TYPE_NIL,TYPE_BOOL,TYPE_STRING,TYPE_FLOAT,TYPE_INT]

func text(x):
	if not plain(x):
		fail("需要文字或数值")
		return ""
	if x==null: return "null"
	if x is float: return String.num(x,12).trim_suffix(".0")
	return str(x)

func truth(x):
	return x is Array or x is Dictionary or not not x

func run(p,card,history,blind,params):
	program=p
	article=card
	recent=history
	hidden=blind
	var result=invoke("translate",[article,params,memory,tool])
	if result is String and result=="": return null
	if result!=null and not (result is String and result.strip_edges()!="" and result.length()<=4800): fail("正文应为最多 4800 字的文字")
	return result if not error else null

func invoke(key,args):
	if error: return null
	if not program.functions.has(key): return fail("找不到函数 "+key)
	if depth>=24: return fail("调用过深")
	var fn=program.functions[key]
	var env={}
	for i in fn[0].size(): env[fn[0][i]]=[args[i] if i<args.size() else null,false]
	depth+=1
	var signal_value=execute(fn[1],env)
	depth-=1
	return signal_value[1] if signal_value!=null and signal_value.size()>1 else null

func execute(n,env):
	budget-=1
	if budget<0: return fail("执行步数超限")
	if error or n==null: return null
	match n[0]:
		"block":
			var child=env.duplicate()
			for stmt in n[1]:
				var output=execute(stmt,child)
				if output!=null or error: return output
		"declare":
			for d in n[1]: env[d[0]]=[ev(d[1],env),n[2]]
		"if": return execute(n[2] if truth(ev(n[1],env)) else n[3],env)
		"for":
			var seq=ev(n[2],env)
			if not (seq is Array or seq is String): return fail("for of 需要列表或文字")
			for item in seq:
				var child=env.duplicate()
				child[n[1]]=[item,true]
				var r=execute(n[3],child)
				if error or (r!=null and r[0]=="break"): break
				if r!=null and r[0]=="return": return r
		"return": return ["return",ev(n[1],env)]
		"break","continue": return n
		"exec": ev(n[1],env)
	return null

func ev(n,env):
	budget-=1
	if error: return null
	if budget<0 or expr_depth>160: return fail("表达式超限")
	expr_depth+=1
	var x=eval_node(n,env)
	expr_depth-=1
	if x is String:
		chars+=x.length()
		if chars>500000 or x.length()>8192: return fail("文字过长")
	if x is float and not is_finite(x): return fail("数值无效")
	if x is Array and x.size()>256: return fail("列表过长")
	return x

func values(nodes,env):
	var args=[]
	for n in nodes:
		args.append(ev(n,env))
		if error: break
	return args

func eval_node(n,env):
	var op=n[0]
	match op:
		"lit": return n[1]
		"var":
			if not env.has(n[1]): return fail("未知变量 "+n[1])
			return env[n[1]][0]
		"array": return values(n[1],env)
		"field":
			var obj=ev(n[1],env)
			var k=text(ev(n[2],env))
			if obj==null: return fail("无法读取 "+k)
			if obj is Dictionary:
				if hidden and obj.has("events") and k in ["id","topic","facts","kind","year","country","home","world","refs"]:
					return fail("盲测未提供 "+k+"，请用 text 和 events")
				return obj.get(k)
			if obj is String or obj is Array:
				var size=obj.size() if obj is Array else obj.length()
				if k=="length": return size
				if k.is_valid_int() and int(k)>=0 and int(k)<size: return obj[int(k)]
				return null
			return fail("不可访问 "+k)
		"call":
			var target=n[1]
			var args=values(n[2],env)
			if error: return null
			if target[0]=="var": return invoke(target[1],args)
			if target[0]!="field": return fail("只支持具名函数")
			var obj=ev(target[1],env)
			var key=text(ev(target[2],env))
			return method(obj,key,args) if not error else null
		"unary":
			var x=ev(n[2],env)
			if n[1]=="!": return not truth(x)
			if n[1]=="typeof": return {TYPE_BOOL:"boolean",TYPE_STRING:"string",TYPE_NIL:"undefined",TYPE_FLOAT:"number",TYPE_INT:"number"}.get(typeof(x),"object")
			if not plain(x) or x==null or x is String and not x.is_valid_float(): return fail("需要数值")
			return -float(x) if n[1]=="-" else float(x)
		"=","+=","-=":
			if n[1][0]!="var" or not env.has(n[1][1]): return fail("只能赋值给本地变量")
			var ref=env[n[1][1]]
			if ref[1]: return fail("不能修改常量")
			var x=ev(n[2],env)
			ref[0]=x if op=="=" else binary(op[0],ref[0],x)
			return ref[0]
	var a=ev(n[1],env)
	if op=="?": return ev(n[2] if truth(a) else n[3],env)
	if op=="&&": return ev(n[2],env) if truth(a) else a
	if op=="||": return a if truth(a) else ev(n[2],env)
	if op=="??": return a if a!=null else ev(n[2],env)
	return binary(op,a,ev(n[2],env))

func binary(op,a,b):
	if error: return null
	var numbers=(a is int or a is float) and (b is int or b is float)
	if op in ["===","!=="]:
		var same=(numbers or typeof(a)==typeof(b)) and (a==b if plain(a) else is_same(a,b))
		return same if op=="===" else not same
	if op=="+" and (a is String or b is String): return text(a)+text(b)
	if not numbers and not (a is String and b is String): return fail("运算类型不符 "+op)
	match op:
		"<": return a<b
		">": return a>b
		"<=": return a<=b
		">=": return a>=b
	if not numbers: return fail("需要数值")
	match op:
		"+": return a+b
		"-": return a-b
		"*": return a*b
		"/": return float(a)/b if b!=0 else fail("除数为零")
		"%": return fmod(a,b) if b!=0 else fail("除数为零")
	return fail("未知运算 "+op)

func pick(items,key):
	if not items is Array or items.is_empty() or not key is String: return fail("pick 需要非空列表及文字标签")
	var seed=article.text if hidden else str(article.country,"|",article.world,"|",text(article.year))
	var h=7
	for c in seed+"|"+key:
		var u=c.unicode_at(0)
		h=(h*31+(u if u<65536 else 55296+((u-65536)>>10)))&0xffffffff
	return items[h%items.size()]

func method(obj,k,args):
	var a=args[0] if args.size() else null
	var b=args[1] if args.size()>1 else null
	if is_same(obj,tool):
		if k=="original": return article.text
		if k=="pick": return pick(a,b if b!=null else "")
	if is_same(obj,memory):
		match k:
			"last": return recent.back() if recent else null
			"recent":
				if a==null: return recent
				if not (a is float or a is int) or a<0 or a!=floor(a): return fail("篇数请用非负整数")
				return recent.slice(maxi(0,recent.size()-int(a)))
			"count":
				if hidden: return fail("盲测不提供题材")
				return recent.filter(func(row): return row.topic==a).size()
			"tag":
				if not a is String or a.length()>40 or tags.size()>=10: return fail("标签无效或过多")
				tags.append(a)
				return a
			"has": return recent.any(func(row): return a in row.tags)
			"get":
				if not a is String: return fail("记忆键需为文字")
				for i in range(recent.size()-1,-1,-1):
					if recent[i].fields.has(a): return recent[i].fields[a]
				return null
			"set":
				if not a is String or not a or a.length()>30 or fields.size()>=12 or not plain(b) or b==null or text(b).length()>256: return fail("记忆字段无效或过长")
				fields[a]=b
				return b
	if obj is Array and k=="join":
		var sep=text(a) if a!=null else ","
		var parts=[]
		var total=0
		for item in obj:
			var part=text(item)
			total+=part.length()+(sep.length() if parts else 0)
			if total>8192: return fail("拼接过长")
			parts.append(part)
		return sep.join(parts)
	if obj is String:
		if k=="trim": return obj.strip_edges()
		if k=="split":
			var sep=text(a)
			return Array(obj.split(sep,true,256)) if sep!="" else Array(obj.split(""))
		if k=="repeat":
			if not (a is int or a is float) or a<0 or a>512 or a!=floor(a) or a*obj.length()>8192: return fail("重复次数超限")
			return obj.repeat(int(a))
	if obj is String or obj is Array:
		if k=="includes": return text(a) in obj if obj is String else (obj.has(a) if plain(a) else fail("includes 需要基本值"))
		if k in ["at","slice"]:
			if (a!=null and not (a is float or a is int)) or (b!=null and not (b is float or b is int)): return fail("下标需为数值")
			var size=obj.size() if obj is Array else obj.length()
			var i=int(a) if a!=null else 0
			if i<0: i+=size
			if k=="at": return obj[i] if i>=0 and i<size else null
			var j=int(b) if b!=null else size
			if j<0: j+=size
			i=clampi(i,0,size)
			j=clampi(j,i,size)
			return obj.slice(i,j) if obj is Array else obj.substr(i,j-i)
	return fail("不支持方法 "+k)
