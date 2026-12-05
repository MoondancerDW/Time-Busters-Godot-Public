extends SceneTree
## Replay a native walk through the snowball field to the first floe, in both graphics modes.
const Game = preload("res://reference/main.tscn")
const PATH := [Vector2(10.95,-15),Vector2(10.8,-10.5),Vector2(10,-6.2),
	Vector2(10.05,-2.2),Vector2(10.5,-.6),Vector2(10.5,1.35)]
var output:=OS.get_environment("TB_SURFACE_OUT")
func _initialize()->void:run.call_deferred()
func run()->void:
	var results:=[]
	for remastered in [false,true]:
		var g=Game.instantiate()
		g.auto_start=false;g.automatic_simulation=false;g.native_audio_enabled=false
		root.add_child(g)
		g.remaster_preferences.set_preferences({"remaster_enabled":remastered})
		if not g.start_level("VICASG04","RU"):quit(2);return
		results.append(walk(g))
		g.free()
		await process_frame
	var same:bool=results[0].trace==results[1].trace
	var passed:bool=results[0].reached and results[1].reached and same
	var file:=FileAccess.open(output.path_join("crossing-walk.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"identical_motion":same,"classic":results[0],"remaster":results[1]},"\t"))
	file.close()
	print("Native snow field to first floe: ",passed)
	quit(0 if passed else 1)

func walk(g:Node)->Dictionary:
	var f:Dictionary=g.last_frame
	var trace:=[]
	var depth:=-INF
	var way:=0
	var reached:=false
	for n in 1000:
		var p:Vector3=f.actors[f.focus].position
		var q:=Vector2(p.x,p.z)
		var delta:Vector2=PATH[way]-q
		if n%90==0:trace.append([n,p.x,p.y,p.z,way])
		if delta.length()<.34 and n>125:
			if way==PATH.size()-1:
				reached=true
				trace.append([n,p.x,p.y,p.z,way])
				break
			way+=1
			delta=PATH[way]-q
		var h:Vector3=f.camera.look-f.camera.eye
		var forward:=Vector2(h.x,h.z)
		var along:=delta.dot(forward)
		var side:=-delta.cross(forward)
		var pad:=0
		if n<125:
			if n%18==1:g.request_speech_skip();pad=0x40
		else:
			if absf(along)>.414*absf(side):pad|=0x1000 if along>0 else 0x4000
			if absf(side)>.414*absf(along):pad|=0x2000 if side>0 else 0x8000
			if n%47==1:pad|=0x40
		f=g.bridge.step(pad,0)
		depth=maxf(depth,p.z)
	return {"reached":reached,"trace":trace,"max_z":depth}
