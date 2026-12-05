extends "res://remaster/checks/network_process_peer.gd"
## Compare the same native ticks across two live engines. The only scheduling
## shortcut is reducing the wait for the first eligible window after both connect.

var samples := {}
var guest_samples: Array[Dictionary]=[]
var had_audio := false
var active_id := 0
var cleaned := false
const LOCAL_SFX := "TimeBusters Local SFX"
var local_meter: AudioEffectCapture
var local_peak := 0.0
var sample_energy := 0.0
var frame_count := 0
var source_ids := {}
var announced := false

func attach_meter() -> void:
	var bus := AudioServer.get_bus_index(LOCAL_SFX)
	if not _expect(bus >= 0, "local spatial bus exists before flight"): return
	_expect(AudioServer.get_bus_send(bus)=="Master", "spatial bus bypasses transmitted audio")
	local_meter=AudioEffectCapture.new()
	local_meter.buffer_length=.5
	AudioServer.add_bus_effect(bus,local_meter)

func drain_meter() -> void:
	if local_meter==null:return
	var frames:=local_meter.get_frames_available()
	if frames<1:return
	for pair:Vector2 in local_meter.get_buffer(frames):
		local_peak=maxf(local_peak,maxf(absf(pair.x),absf(pair.y)))
		sample_energy+=pair.length_squared()
	frame_count+=frames

func finish_meter() -> void:
	drain_meter()
	if local_meter==null:return
	var bus:=AudioServer.get_bus_index(LOCAL_SFX)
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus,i)==local_meter:
			AudioServer.remove_bus_effect(bus,i)
			break
	metrics["local_peak"]=local_peak
	metrics["local_rms"]=sqrt(sample_energy/maxi(1,frame_count*2))
	metrics["local_pcm_frames"]=frame_count
	metrics["distinct_spatial_players"]=source_ids.size()
	_expect(source_ids.size()==1, "one and only one spatial source per listener")
	_expect(local_peak>.00005, "spatial signal at player listener")
	local_meter=null

func sample(frame:Dictionary) -> Dictionary:
	var flight=game.remaster_window_eyes.flights
	var packet:Dictionary=frame.get("window_flight",{})
	if packet.is_empty() or not is_instance_valid(flight._flock):
		return {}
	var birds:Array=[]
	for row:Dictionary in flight._birds:
		var bird:MeshInstance3D=row.bird
		birds.append(_position_array(bird.global_position))
	return {"serial":packet.serial,"origin":_position_array(packet.origin),"seed":packet.seed,
		"age":packet.age,"tick":frame.tick,"birds":birds}

func track_audio_and_instance() -> void:
	drain_meter()
	var flight=game.remaster_window_eyes.flights
	if is_instance_valid(flight._audio):
		source_ids[flight._audio.get_instance_id()]=true
		metrics["source_to_camera_m"]=flight._flock.global_position.distance_to(game._camera.global_position)
		had_audio = had_audio or (flight._audio.get_parent()==flight._flock and flight._audio.stream!=null and flight._audio.bus==LOCAL_SFX)
	if is_instance_valid(flight._flock):
		if active_id==0: active_id=flight._flock.get_instance_id()
		elif active_id!=flight._flock.get_instance_id(): _expect(false,"duplicate flock")
	elif active_id!=0 and flight._audio==null:
		cleaned=true

func toward(frame:Dictionary, actor:int, destination:Vector2)->int:
	var p:Vector3=frame.actors[actor].position
	var delta:=destination-Vector2(p.x,p.z)
	var h:Vector3=frame.camera.look-frame.camera.eye
	var ahead:=delta.dot(Vector2(h.x,h.z))
	var side:=-delta.cross(Vector2(h.x,h.z))
	var pad:=0
	if absf(ahead)>.414*absf(side):pad|=0x1000 if ahead>0 else 0x4000
	if absf(side)>.414*absf(ahead):pad|=0x2000 if side>0 else 0x8000
	return pad

func _host() -> void:
	root.size=Vector2i(1440,900)
	if not _expect(game.start_level("TRCA01","RU"),"original street loaded"):return
	game._host_online(address,port,ROOM_KEY)
	var flight=game.remaster_window_eyes.flights
	var frame:Dictionary=game.last_frame
	var waypoints:=[0,0]
	var route:=[Vector2(-8,10),Vector2(-8,6),Vector2(-9.22,4.0),Vector2(-9.32,1.3),Vector2(-9.4,.2)]
	for n in range(1,481):
		var pads:=[0,0]
		if n<150:
			if n%18==1:game.request_speech_skip();pads[0]=0x40
		else:
			for player in 2:
				var p:Vector3=frame.actors[player].position
				var q:=Vector2(p.x,p.z)
				if q.distance_to(route[waypoints[player]])<.26 and waypoints[player]+1<route.size():waypoints[player]+=1
				pads[player]=toward(frame,player,route[waypoints[player]])
				if waypoints[player]>=2 and frame.actors[player].position.z<6.8:pads[player]=0
				elif n%55==19:pads[player]|=0x40
		frame=game.bridge.step(pads[0],pads[1])
	game.last_frame=frame
	game._present(frame)
	_mark("street-ready")
	if not _expect(await _wait(func():return game.remaster_link.verified,35.0),"authenticated real guest"):return
	# Send ordinary live frames until the guest has initialized the native level.
	var deadline:=Time.get_ticks_msec()+30000
	while not _has("guest-in-street") and Time.get_ticks_msec()<deadline:
		game.remaster_link.publish("TRCA01","RU",game.last_frame,str(game.scene_info.get("source_sha256","")))
		await create_timer(.045).timeout
	if not _expect(_has("guest-in-street"),"guest loaded matching street"):return
	var eligible:Array=[]
	var player:Vector3=game.last_frame.actors[0].position
	var companion:Vector3=game.last_frame.actors[1].position
	metrics["native_players"]=[_position_array(player),_position_array(companion)]
	var windows:Array=game.remaster_window_eyes.pairs.duplicate()
	windows.sort_custom(func(a,b):return maxf(a.center.distance_to(player),a.center.distance_to(companion))<maxf(b.center.distance_to(player),b.center.distance_to(companion)))
	var along:Vector3=game.last_frame.camera.eye-game.last_frame.camera.look
	for site:Dictionary in windows:
		var to_window:Vector3=site.center-(player+Vector3.UP*.56)
		var yaw:=wrapf(atan2(-to_window.x,-to_window.z)-atan2(along.x,along.z),-PI,PI)
		game._camera_offsets[0]=Vector2(yaw,.55)
		game._present(game.last_frame)
		eligible=flight.visible_windows(game,game.remaster_window_eyes.pairs,game.last_frame)
		if not eligible.is_empty():break
	if not _expect(not eligible.is_empty(),"native player camera sees an authored eye window"):return
	# Reproduce an ordinary choice close to both listeners to measure audibility.
	var guest_eye:Vector3=game.remaster_views.personal_transform(1,game.last_frame,0,0).origin
	var host_eye:Vector3=game._camera.global_position
	var shortest:=INF
	var selected:=0
	for i in eligible.size():
		var where:Vector3=eligible[i].center
		var reach:=maxf(where.distance_to(guest_eye),where.distance_to(host_eye))
		if reach<shortest:
			selected=i
			shortest=reach
	var rng:=RandomNumberGenerator.new()
	for seed_value in 1024:
		rng.seed=seed_value
		if rng.randi_range(0,eligible.size()-1)==selected:
			flight.rng.seed=seed_value
			break
	metrics["selected_listener_distance"]=shortest
	attach_meter()
	var native_bus:=AudioServer.get_bus_index("TimeBusters SFX")
	var session_bus_audio = game.remaster_guest_audio
	var sent:int=session_bus_audio.blocks_sent
	_expect(native_bus>=0 and AudioServer.get_bus_send(native_bus)=="TimeBusters Session Mix","native SFX still sends to session mix")
	_expect(AudioProbe.play_on_host(game),"host plays a real 440 Hz native SFX probe")
	metrics["level"]=_level()
	metrics["native_tick"]=_tick()
	metrics["budget"]=flight.budget
	metrics["launched_before"]=flight.launched
	metrics["listener_offsets"]=[_position_array(host_eye),_position_array(guest_eye)]
	if game.simulation_paused:game._set_local_pause(false)
	flight.remaining=0.0
	flight.present(game,game.remaster_window_eyes.pairs,game.last_frame,float(_tick())/30.0)
	if not _expect(is_instance_valid(flight._flock),"scheduler launched at original visible window"):
		_mark("launch-failed",metrics)
		return
	track_audio_and_instance()
	for n in 170:
		frame=game.advance_frame(0,0)
		track_audio_and_instance()
		var pose:=sample(frame)
		if not pose.is_empty():samples[int(pose.tick)]=pose
		if n==4 and active_id!=0 and not _has("guest-launched"):
			# Do not advance the visit clock while the second process warms its first active frame.
			# ENet can drop an unreliable frame; resend through its ordinary publish path at the same tick.
			var until := Time.get_ticks_msec()+6000
			while not _has("guest-launched") and Time.get_ticks_msec()<until:
				game.remaster_link.publish("TRCA01","RU",frame)
				await create_timer(.09).timeout
		if cleaned and _has("guest-cleaned"): break
		await create_timer(.06).timeout
	_expect(cleaned,"host released flock and 3D source")
	_expect(had_audio,"host created positional audio source")
	finish_meter()
	metrics["nonspatial_host_audio_blocks"]=int(session_bus_audio.blocks_sent)-sent
	_expect(int(metrics.nonspatial_host_audio_blocks)>0,"host continues transmitting its native mix")
	if not _expect(await _wait(func():return _has("guest-cleaned"),12.0),"guest witnessed full life cycle"):return
	# Each engine writes only its own observations. The parent compares them
	# after both Windows jobs exit, so neither engine can affect the other's samples.
	_mark("host-trajectory", {"samples":samples})
	_mark("comparison-done")

func observed(_scene:String,_language:String,frame:Dictionary)->void:
	track_audio_and_instance()
	var pose:=sample(frame)
	if pose.is_empty():return
	if not announced:
		announced=true
		_mark("guest-launched")
	if pose.age>.50 and pose.age<3.4 and (guest_samples.is_empty() or float(pose.age)-float(guest_samples[-1].age)>.70):
		guest_samples.append(pose)

func _guest() -> void:
	root.size=Vector2i(1440,900)
	if not _expect(await _wait(func():return _has("street-ready"),50.0),"host opened street"):return
	game.remaster_link.remote_frame.connect(observed)
	game._join_online(address,port,ROOM_KEY)
	if not _expect(await _wait(func():return game.remaster_link.verified and _level()=="TRCA01" and game.remaster_window_eyes.pairs.size()>0,30.0),"guest received native scene"):return
	attach_meter()
	_mark("guest-in-street")
	if not _expect(await _wait(func():return cleaned,38.0),"guest removed flock and sound after flight"):return
	_expect(had_audio,"guest created positional audio source")
	_expect(guest_samples.size()>=3,"guest received at least three distinct flight phases")
	metrics["sample_count"]=guest_samples.size()
	finish_meter()
	var audio=game.remaster_guest_audio
	metrics["received_host_mix_peak"]=audio.peak_played
	metrics["received_host_blocks"]=audio.blocks_played
	_expect(audio.blocks_played>0 and audio.peak_played>.008,"guest plays original host mix as well")
	_mark("guest-cleaned",{"samples":guest_samples})
	_expect(await _wait(func():return _has("comparison-done"),15.0),"host finished independent capture")
