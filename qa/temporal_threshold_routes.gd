extends SceneTree
## Native directional-input walk from Granny's lawn to each effect plane.
const Game = preload("res://reference/main.tscn")
const Thresholds = preload("res://remaster/visuals/temporal_thresholds.gd")
const ROUTES := {
	"VI":[Vector2(16,-5), Vector2(17.9,-3.8),Vector2(20,-1.8),Vector2(21.4,.12),Vector2(21.61,1.50),Vector2(21.48,2.82),Vector2(21.45,3.74),Vector2(21.45,4.68)],
	"TR":[Vector2(15,-6),Vector2(13,-5),Vector2(11,-3.4),Vector2(9.35,-2.45),Vector2(8.6,-3.10),Vector2(7.91,-4.25)],
	"AR":[Vector2(15,-8.5),Vector2(15,-10.1),Vector2(13,-11.8),Vector2(10.5,-12.6),Vector2(8.5,-12.8),Vector2(7.5,-13.45)],
	"AZ":[Vector2(18,-5),Vector2(20.7,-4.45),Vector2(23,-4.95),Vector2(24.1,-6.45),Vector2(24.2,-8.88),Vector2(25.4,-8.99)]}
var game
var out := OS.get_environment("TB_SURFACE_OUT")
func _initialize() -> void: run.call_deferred()

func steer(frame: Dictionary, goal: Vector2) -> int:
	var p: Vector3=frame.actors[frame.focus].position
	var delta:=goal-Vector2(p.x,p.z)
	var heading: Vector3=frame.camera.look-frame.camera.eye
	var forward:=Vector2(heading.x,heading.z)
	var along:=delta.dot(forward)
	var side:=-delta.cross(forward)
	var pad:=0
	if absf(along)>.414*absf(side): pad|=0x1000 if along>0 else 0x4000
	if absf(side)>.414*absf(along): pad|=0x2000 if side>0 else 0x8000
	return pad

func run() -> void:
	game=Game.instantiate()
	game.auto_start=false
	game.native_audio_enabled=false
	game.automatic_simulation=false
	root.add_child(game)
	var report:={}
	for s: Dictionary in Thresholds.SEAMS:
		if not game.start_level("GRANNY","RU"):quit(1);return
		var f: Dictionary=game.last_frame
		var way:=0
		var route: Array=ROUTES[s.era]
		var reached:=false
		var trace:=[]
		var inward:Vector2=s.inward.normalized()
		var foot:=Vector2(s.foot.x,s.foot.z)
		var seen_near_front:=false
		for n in 1000:
			var p: Vector3=f.actors[f.focus].position
			var q:=Vector2(p.x,p.z)
			var near:bool=q.distance_to(foot)<s.size.x*.48
			var dist:=inward.dot(q-foot)
			if dist<-.12 and near: seen_near_front=true
			if seen_near_front and dist>.13 and near:
				trace.append([n,p.x,p.y,p.z,way])
				reached=true
				break
			if n%65==0:trace.append([n,p.x,p.y,p.z,way])
			var pad:=0
			if n<160:
				if n%18==1:
					game.request_speech_skip()
					pad=0x40
			else:
				if q.distance_to(route[way])<.30 and way+1<route.size():way+=1
				pad=steer(f,route[way])
				if n%59==31:pad|=0x40
			f=game.bridge.step(pad,0)
		report[s.era]={"crossed":reached,"trace":trace}
	var file:=FileAccess.open(out.path_join("routes.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	var ok:=true
	for r: Dictionary in report.values():ok=ok and bool(r.crossed)
	print("Native threshold walks ",ok)
	game.free()
	await process_frame
	quit(0 if ok else 1)
