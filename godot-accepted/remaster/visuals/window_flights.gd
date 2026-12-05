extends RefCounted
## One visit budget across every real eye window and all local/remote player cameras.
const Bat := preload("res://remaster/visuals/window_bat.gd")
const ListenerSFX := preload("res://remaster/listener_sfx.gd")
const SOUND := "res://remaster/visuals/window_bats.wav"
const DURATION := 4.35
const MAX_VIEW_DISTANCE := 16.0
var rng := RandomNumberGenerator.new()
var budget := 0
var launched := 0
var remaining := 0.0
var _last_window := Vector3.INF
var _clock := -1.0
var _age := 0.0
var _seen_remote := 0
var _event := {}
var _flock: Node3D
var _birds: Array[Dictionary] = []
var _audio: AudioStreamPlayer3D
var _bat_mesh: ArrayMesh
var _clip: AudioStreamWAV
var _resume_sound := -1.0

func _init() -> void:
	ListenerSFX.sync()

func new_visit(seed_value: int = -1) -> void:
	stop_flight()
	if seed_value<0:
		rng.randomize()
	else:
		rng.seed=seed_value
	budget=rng.randi_range(1,2)
	remaining=rng.randf_range(12.0,34.0)
	launched=0
	_seen_remote=0
	_last_window=Vector3.INF
	_clock=-1.0

func stop_flight() -> void:
	if is_instance_valid(_flock):
		_flock.hide()
		if is_instance_valid(_audio): _audio.stop()
		_flock.queue_free()
	_flock=null
	_audio=null
	_resume_sound=-1.0
	_event={}
	_birds.clear()

func set_hold(held:bool) -> void:
	if not is_instance_valid(_audio):return
	if held and _audio.playing:
		# AudioStreamPlayer3D can be waiting for its first physics mix when the player pauses.
		_resume_sound=_audio.get_playback_position()
		_audio.stop()
	elif not held and _resume_sound>=0.0:
		_audio.play(_resume_sound)
		_resume_sound=-1.0

func present(game, anchors:Array, frame:Dictionary, seconds:float, viewer:=false) -> void:
	var delta:=clampf(seconds-_clock,0.0,.25) if _clock>=0.0 else 0.0
	_clock=seconds
	if is_instance_valid(_audio) and _audio.playing: ListenerSFX.sync()
	if not viewer and not game._playing_from_host:
		frame.erase("window_flight")
	if anchors.is_empty():
		return
	if not bool(game.remaster_preferences.get_value("remaster_enabled")) or game.simulation_paused:
		return
	if not viewer and game._playing_from_host:
		receive(anchors,frame.get("window_flight",{}),game.native_audio_enabled)
		return
	if not _event.is_empty():
		_age+=delta
		if _age>=DURATION:
			stop_flight()
		else:
			pose(_age)
	if launched < budget:
		remaining-=delta
		if remaining<=0.0:
			var choices:=visible_windows(game,anchors,frame)
			if choices.is_empty():
				remaining=rng.randf_range(1.5,3.0)
			else:
				var site:Dictionary=choose(choices)
				launch(site,launched,rng.randi(),0.0,viewer or game.native_audio_enabled)
	if not _event.is_empty() and not viewer:
		frame.window_flight=_event.duplicate()
		frame.window_flight.age=_age

func choose(choices:Array) -> Dictionary:
	var available:=choices.filter(func(row):return not row.center.is_equal_approx(_last_window))
	if available.is_empty(): available=choices
	var row:Dictionary=available[rng.randi_range(0,available.size()-1)]
	launched+=1
	_last_window=row.center
	remaining=rng.randf_range(29.0,61.0)
	return row

func _view(pose3d:Transform3D,camera:Camera3D,aspect:float,mask:int) -> Dictionary:
	var tangent:=tan(deg_to_rad(camera.fov)*.5)
	var half_y:=tangent if camera.keep_aspect==Camera3D.KEEP_HEIGHT else tangent/aspect
	return {"pose":pose3d,"slope":Vector2(half_y*aspect,half_y),"layers":mask}

func visible_windows(game, anchors:Array, frame:Dictionary) -> Array:
	var cameras:Array[Camera3D]=[]
	if game.remaster_views.is_personal_view():
		cameras=[game.remaster_views.camera_for(0),game.remaster_views.camera_for(1)]
	else:
		cameras.append(game._camera)
	var views: Array[Dictionary]=[]
	for camera in cameras:
		if not is_instance_valid(camera):continue
		var size:Vector2=camera.get_viewport().get_visible_rect().size
		views.append(_view(camera.global_transform,camera,size.x/maxf(size.y,1),camera.cull_mask))
	if game.remaster_link.role=="host" and game.remaster_link.verified and not game._needs_authored_camera(frame):
		var look:Vector2=game.remaster_link.remote_look
		var remote:Transform3D=game.remaster_views.personal_transform(1,frame,look.x,look.y)
		var guest_view:=_view(remote,game._camera,16.0/9.0,0xfffff)
		guest_view.remote=true
		views.append(guest_view)
	var choices: Array=[]
	for row:Dictionary in anchors:
		var wall:MeshInstance3D=row.wall
		var origin:Vector3=row.center
		# The camera collision uses the original flat facade, so end the line test at its exterior face.
		var front:Vector3=origin+row.outward*(row.radii.z+.048)
		for view in views:
			# A guest has its own room selection, independent of visibility on the host.
			if not view.get("remote",false) and (not wall.is_visible_in_tree() or (int(view.layers)&wall.layers)==0):
				continue
			var tf:Transform3D=view.pose
			var to_eye:=tf.origin-front
			if to_eye.length_squared()>MAX_VIEW_DISTANCE*MAX_VIEW_DISTANCE or to_eye.dot(row.outward)<.02:continue
			var local:Vector3=tf.affine_inverse()*front
			if local.z>=-.04 or absf(local.x)>-local.z*view.slope.x or absf(local.y)>-local.z*view.slope.y:continue
			var clipped:Vector3=game.remaster_views._avoid_camera_wall(front,tf.origin)
			if clipped.distance_squared_to(tf.origin)>.0036:continue
			choices.append(row)
			break
	return choices

func receive(anchors:Array, snapshot:Dictionary, sound:bool) -> void:
	if snapshot.is_empty():
		if not _event.is_empty():stop_flight()
		return
	var serial:=int(snapshot.get("serial",0))
	var age:=float(snapshot.get("age",-1.0))
	if serial<1 or serial>2 or not is_finite(age) or age<0.0 or age>=DURATION:return
	if serial!=_seen_remote:
		if serial<_seen_remote:return
		_seen_remote=serial
		for row:Dictionary in anchors:
			if row.center.is_equal_approx(snapshot.get("origin",Vector3.INF)):
				launch(row,serial,int(snapshot.get("seed",0)),age,sound)
				break
	elif not _event.is_empty():
		_age=age
		pose(age)

func interpolate(seconds:float) -> void:
	if not _event.is_empty():
		pose(minf(DURATION,_age+clampf(seconds-_clock,0.0,.045)))

func launch(site:Dictionary, serial:int, seed_value:int, age:float, sound:bool) -> void:
	stop_flight()
	_age=age
	_event={"origin":site.center,"serial":serial,"seed":seed_value}
	var local_rng:=RandomNumberGenerator.new()
	local_rng.seed=seed_value
	_flock=Node3D.new()
	_flock.name="WindowBatFlight"
	(site.wall as Node3D).add_child(_flock)
	_flock.position=site.center
	var out:Vector3=site.outward
	var heading:=Vector3(out.x,0,out.z).normalized()
	_flock.basis=Basis(Vector3.UP.cross(heading),Vector3.UP,heading)
	if _bat_mesh==null:_bat_mesh=Bat.mesh()
	for i in local_rng.randi_range(4,7):
		var bird:=MeshInstance3D.new()
		bird.mesh=_bat_mesh
		bird.layers=site.wall.layers
		bird.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material:=ShaderMaterial.new()
		material.shader=Bat.Wings
		bird.material_override=material
		_flock.add_child(bird)
		_birds.append({"bird":bird,"mat":material,"delay":i*.083+local_rng.randf_range(0,.05),
			"w":local_rng.randf_range(16.0,23.0),"beat":local_rng.randf()*TAU,"side":local_rng.randf_range(-.72,.72),
			"speed":local_rng.randf_range(.9,1.27),"turn":local_rng.randf_range(-.32,.32),"scale":local_rng.randf_range(.69,.90)})
	pose(age)
	if sound and age<.36:
		if _clip==null:_clip=AudioStreamWAV.load_from_file(SOUND)
		if _clip!=null:
			_audio=AudioStreamPlayer3D.new()
			_audio.stream=_clip
			ListenerSFX.sync()
			_audio.bus=ListenerSFX.BUS
			_audio.unit_size=2.3
			_audio.max_distance=14.0
			_audio.volume_db=-2.0
			_audio.pitch_scale=local_rng.randf_range(.92,1.10)
			_flock.add_child(_audio)
			_audio.play(age)

func pose(age:float) -> void:
	if not is_instance_valid(_flock):return
	var layers:int=(_flock.get_parent() as MeshInstance3D).layers
	for row in _birds:
		var bird:MeshInstance3D=row.bird
		var t:float=age-row.delay
		bird.visible=t>=0.0 and t<3.82
		bird.layers=layers
		if not bird.visible:continue
		var side:float=row.side
		var speed:float=row.speed
		var curve:float=row.turn
		var phase:float=t*row.w+row.beat
		bird.position=Vector3(side*t+.075*sin(4*t+row.beat)*smoothstep(0,.65,t),.045*t+.67*t*t+.02*sin(phase),speed*(1.0-exp(-.82*t))*2.1+curve*t*t*.12)
		var velocity:=Vector3(side+.30*cos(4*t+row.beat)*smoothstep(0,.65,t),.045+1.34*t,speed*1.72*exp(-.82*t)+.24*curve*t)
		bird.basis=Basis.looking_at(velocity.normalized(),Vector3.UP,true).rotated(velocity.normalized(),.15*sin(3.1*t+row.beat)).scaled(Vector3.ONE*row.scale*lerpf(.45,1.0,smoothstep(0.0,.38,t)))
		row.mat.set_shader_parameter("phase",phase)
		row.mat.set_shader_parameter("opacity",1.0-smoothstep(2.94,3.82,t))