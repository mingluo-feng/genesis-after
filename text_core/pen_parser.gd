extends RefCounted
## .pen 是受限的表达式语言。只构造语法树，不执行源文件或加载玩家脚本。
const PRECEDENCE = {"=":1,"+=":1,"-=":1,"?":2,"??":3,"||":4,"&&":5,"===":6,"!==":6,"<":7,">":7,"<=":7,">=":7,"+":8,"-":8,"*":9,"/":9,"%":9}
const TOKEN = "\\G(?:\\s+|//[^\\n]*|/\\*[\\s\\S]*?\\*/|\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'|\u0060(?:\\\\.|[^\u0060\\\\])*\u0060|[\\p{L}_$][\\p{L}_$0-9]*|\\d+(?:\\.\\d+)?|===|!==|&&|\\|\\||\\?\\?|[-+<>]=|[{}()\\[\\].,:;!?+*/%=<>-])"
var tokens=[]
var lines=[]
var pos=0
var error=""
var functions={}
var nesting=0
var options={}
var title=""
var profile={}

func parse(source):
	if not source is String or source.length()>12000:
		return fail("源文最多 12000 字")
	var regex=RegEx.create_from_string(TOKEN)
	var line=1
	var start=0
	while start<source.length():
		var m=regex.search(source,start)
		if not m or m.get_start()!=start:
			return fail("不能识别的字符，行 "+str(line))
		var tok=m.get_string()
		if tok.begins_with("//"):
			var note=tok.substr(2).strip_edges()
			if note.begins_with("@name "): title=note.substr(6).strip_edges().left(50)
			elif note.begins_with("@option "):
				var pair=note.substr(8).split("=",true,1)
				if pair.size()!=2 or not pair[0].is_valid_unicode_identifier() or pair[0].length()>16 or pair[1].length()>80 or options.has(pair[0]) or options.size()>=10:
					return fail("参数格式或长度错误，行 "+str(line))
				options[pair[0]]=pair[1].trim_suffix("\r")
			elif note.begins_with("文风设置 "):
				var parsed=JSON.new()
				if parsed.parse(note.substr(5))!=OK or not parsed.data is Dictionary:
					return fail("无法读取文风设置")
				profile=parsed.data
		elif not tok.begins_with("/*") and tok.strip_edges()!="":
			tokens.append(tok)
			lines.append(line)
		line+=tok.count("\n")
		start=m.get_end()
	tokens.append("")
	lines.append(line)
	while peek()!="":
		if eat(";"): continue
		need("function")
		var key=ident()
		if functions.has(key): return fail("同名函数 "+key)
		need("(")
		var names=[]
		while peek()!="" and peek()!=")":
			names.append(ident())
			if not eat(","): break
		need(")")
		need("{")
		var body=block()
		functions[key]=[names,body]
	if not error and not functions.has("translate"):
		fail("需要入口 translate(article, params, memory, api)")
	return error

func fail(message):
	if error=="": error="第 %d 行 · %s"%[lines[pos] if pos<lines.size() else 1,message]
	return error

func peek():
	return tokens[pos] if not error and pos<tokens.size() else ""

func take():
	var t=peek()
	if t!="": pos+=1
	return t

func eat(t):
	if peek()!=t: return false
	take()
	return true

func need(t):
	if not eat(t): fail("需要 "+t)

func ident():
	var t=take()
	if not t.is_valid_unicode_identifier(): fail("需要名称")
	return t

func block():
	var rows=[]
	while peek()!="" and peek()!="}": rows.append(statement())
	need("}")
	return ["block",rows]

func statement():
	nesting+=1
	if nesting>60: fail("语句嵌套过深")
	var node=read_statement() if not error else []
	nesting-=1
	eat(";")
	return node

func read_statement():
	if eat(";"): return ["block",[]]
	if eat("{"): return block()
	if eat("if"):
		need("(")
		var cond=expression()
		need(")")
		var yes=statement()
		return ["if",cond,yes,statement() if eat("else") else null]
	if eat("for"):
		need("(")
		if take() not in ["let","const","var"]: fail("需要 for (const x of xs)")
		var name=ident()
		need("of")
		var items=expression()
		need(")")
		return ["for",name,items,statement()]
	if peek() in ["const","let","var"]:
		var fixed=take()=="const"
		var defs=[]
		while not error:
			var key=ident()
			defs.append([key,expression() if eat("=") else ["lit",null]])
			if not eat(","): break
		return ["declare",defs,fixed]
	if peek() in ["break","continue"]: return [take()]
	if eat("return"):
		return ["return",["lit",null] if peek() in [";","}"] else expression()]
	return ["exec",expression()]

func arguments(end):
	var seq=[]
	while peek()!="" and peek()!=end:
		seq.append(expression())
		if not eat(","): break
	need(end)
	return seq

func expression(level=1):
	nesting+=1
	if nesting>60: fail("表达式嵌套过深")
	var node=atom() if not error else ["lit",null]
	var chain=0
	while not error:
		chain+=1
		if chain>110:
			fail("请拆分长表达式")
			break
		if eat("."):
			node=["field",node,["lit",ident()]]
		elif eat("["):
			node=["field",node,expression()]
			need("]")
		elif eat("("):
			node=["call",node,arguments(")")]
		else:
			var weight=PRECEDENCE.get(peek(),0)
			if weight<level: break
			var op=take()
			if op=="?":
				var yes=expression()
				need(":")
				node=["?",node,yes,expression()]
			else:
				node=[op,node,expression(weight+1)]
	nesting-=1
	return node

func atom():
	var t=take()
	if t=="(":
		var a=expression()
		need(")")
		return a
	if t=="[": return ["array",arguments("]")]
	if t in ["!","-","+","typeof"]: return ["unary",t,expression(10)]
	if t in ["true","false"]: return ["lit",t=="true"]
	if t in ["null","undefined"]: return ["lit",null]
	if t.is_valid_float(): return ["lit",float(t)]
	if t.begins_with('"') or t.begins_with("'") or t.begins_with("\u0060"):
		var content=t.substr(1,t.length()-2)
		if t.begins_with("\u0060") and "$" + "{" in content:
			var result=["lit",""]
			var pieces=content.split("$"+"{")
			result[1]=pieces[0].c_unescape()
			for i in range(1,pieces.size()):
				var part=pieces[i].split("}",true,1)
				if part.size()!=2 or nesting>40:
					fail("模板插值格式不正确")
					break
				var sub=get_script().new()
				sub.nesting=nesting
				if sub.parse("function translate(a,b,c,d){return ("+part[0]+")}"):
					fail("无效的模板表达式")
					break
				result=["+",["+",result,sub.functions.translate[1][1][0][1]],["lit",part[1].c_unescape()]]
			return result
		return ["lit",content.c_unescape()]
	if not t.is_valid_unicode_identifier(): fail("无效的表达式 "+t)
	return ["var",t]
