extends SceneTree
## Visit statistics, real native windows, player street camera, spatial audio and an ENet guest.
const Game := preload("res://reference/main.tscn")
const Flights := preload("res://remaster/visuals/window_flights.gd")
const Link := preload("res://remaster/link_session.gd")
var out:=OS.get_environment("TB_SURFACE_OUT")
var game
var flights
var failures:Array[String]=[]
var result:Dictionary={}
var display:=DisplayServer.get_name()!="headless"
var remote_frames:Array[Dictionary]=[]

func _initialize() -> void:run.call_deferred()

func check(ok:bool,label:String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)

func stats() -> void:
	var sample:=Flights.new()
	var choices: Array=[]
	for j in 72:choices.append({"center":Vector3(j,0,0)})
	var use:=PackedInt32Array()
	use.resize(72)
	var counts:={}
	for duration in [8,30,90,300,1800]:counts[duration]=0
	var shortest:=INF
	for lap in 4000:
		sample.new_visit(lap)
		var next:=sample.remaining
		for i in sample.budget:
			for duration in counts:
				if next<=float(duration):counts[duration]+=1
			var row:=sample.choose(choices)
			use[int(row.center.x)]+=1
			shortest=minf(shortest,sample.remaining)
			next+=sample.remaining
	for k in counts:counts[k]=float(counts[k])/4000
	check(counts[8]==0.0 and counts[300]>1.45 and counts[300]<1.55 and counts[300]==counts[1800],"visit budget mean")
	check(shortest>=29.0 and use.count(0)==0,"every window eligible and ordinary interval")
	result.statistics={"visits":4000,"mean_by_seconds":counts,"min_interval":shortest,"picks_per_window":Array(use)}

func snap(name:String) -> void:
	if not display:return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(name+".jpg"),.95)

func player_camera(p:Vector3) -> void:
	# Actual street camera from the verified pad route at native tick 480.
	game._camera.global_position=Vector3(-9.35575,1.3558,2.45703)
	game._camera.look_at(p)
	game._sky.position=game._camera.position
	game._backdrop.follow()
	for c in [game._hud,game._status,game._panel_toggle,game._native_overlay,game._native_hud_sprites,game._fade]:c.hide()

func network(packet:Dictionary, sample:Dictionary) -> void:
	var host:=Link.new()
	var guest:=Link.new()
	root.add_child(host)
	root.add_child(guest)
	var port:=0
	for candidate in range(47680,47689):
		if host.host("127.0.0.1",candidate,"bat-test")==OK:
			port=candidate
			break
	check(port>0 and guest.join("127.0.0.1",port,"bat-test")==OK,"loopback peers")
	for i in 90:
		if host.verified and guest.verified:break
		await create_timer(.017).timeout
	guest.remote_frame.connect(func(_level,_lang,payload):remote_frames.append(payload))
	host.publish("TRCA01","RU",{"ok":true,"tick":420,"actors":[], "window_flight":packet})
	for i in 60:
		if not remote_frames.is_empty():break
		await create_timer(.017).timeout
	check(remote_frames.size()==1 and remote_frames[0].get("window_flight",{})==packet,"native ENet snapshot")
	if not remote_frames.is_empty():
		var copy:=Flights.new()
		copy.new_visit(7651)
		copy.receive([sample],remote_frames[0].window_flight,true)
		var id:int=copy._flock.get_instance_id() if is_instance_valid(copy._flock) else 0
		copy.receive([sample],remote_frames[0].window_flight,true)
		check(id!=0 and copy._flock.get_instance_id()==id,"single remote instance")
		var compare_bird:MeshInstance3D=copy._birds[0].bird
		var local_bird:MeshInstance3D=flights._birds[0].bird
		check(compare_bird.position.distance_squared_to(local_bird.position)<.0000001,"remote bat trajectory")
		check(copy._audio==null,"late-joining guest suppresses expired chirp")
		copy.receive([sample],{},true)
		check(copy._flock==null,"guest release")
		copy.receive([sample],packet,true)
		check(copy._flock==null,"retired remote serial stays retired")
		host.publish("GRANNY","RU",{"ok":true,"tick":0,"actors":[],"session":{"generation":2}})
		for i in 60:
			if remote_frames.size()>1:break
			await create_timer(.017).timeout
		check(remote_frames.size()==2 and not remote_frames[1].has("window_flight"),"empty network frame in new world")
		copy.new_visit(1415)
		copy.receive([],remote_frames.back().get("window_flight",{}),true)
		check(copy._flock==null and copy.launched==0,"new location stays empty")
		result.network={"transport":"ENet loopback, host publish -> guest remote_frame","age":packet.age,"replayed_node":false,"birds":flights._birds.size()}
	guest.close()
	host.close()
	guest.queue_free()
	host.queue_free()

func movie(site:Dictionary, flight_seed:int) -> void:
	if not display:return
	var directory:=out.path_join("movie")
	DirAccess.make_dir_recursive_absolute(directory)
	var base:Vector3=site.center
	var facing:Vector3=site.outward
	var right:Vector3=Vector3.UP.cross(facing)
	var eye:Vector3=base+facing*3.24+right*.96-Vector3.UP*.68
	game._camera.position=eye
	game._sky.position=eye
	game._backdrop.follow()
	flights.new_visit(1024)
	flights.launch(site,1,flight_seed,0.0,false)
	for i in 144:
		var t:=float(i)/25.0-.72
		flights._flock.visible=t>=0 and t<flights.DURATION
		var height:=maxf(0.0,t-.28)
		var follow:=base+Vector3.UP*(.06+minf(.55*height*height,6.65))+facing*minf(.48*height,1.4)
		game._camera.look_at(follow)
		game.remaster_window_eyes.set_review_time(3.0+float(i)/25.0)
		flights.pose(maxf(0.0,t))
		await process_frame
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		image.save_jpg(directory.path_join("%04d.jpg"%i),.95)
	flights.stop_flight()

func run() -> void:
	root.size=Vector2i(1440,900)
	root.content_scale_size=Vector2i.ZERO
	stats()
	game=Game.instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game.remaster_preferences.set_preferences({"remaster_enabled":true,"show_performance":false})
	flights=game.remaster_window_eyes.flights
	var regions:={}
	for level in ["TRQ02","TRR01","CCTRIN01","GRANNY","TRCA01"]:
		check(game.start_level(level,"RU"),"level "+level)
		regions[level]=game.remaster_window_eyes.pairs.size()
	check(regions=={"TRCA01":72,"TRQ02":45,"TRR01":43,"CCTRIN01":12,"GRANNY":0},"native window anchors")
	result.regions=regions
	var anchors:Array=game.remaster_window_eyes.pairs
	var closest:Dictionary={}
	var near:=INF
	for site:Dictionary in anchors:
		var d:float=site.center.distance_to(Vector3(-9.42,2.797,-1.036))
		if d<near:
			near=d
			closest=site
	player_camera(closest.center)
	var natural:Array=flights.visible_windows(game,anchors,game.last_frame)
	check(natural.has(closest),"player street line of sight")
	result.street_visible=natural.size()
	var split_second:Camera3D=game.remaster_views.camera_for(1)
	game.remaster_views.set_mode("split_side_by_side")
	game.remaster_views.present(game.last_frame,false)
	var split_first:Camera3D=game.remaster_views.camera_for(0)
	split_first.global_position=closest.center+closest.outward*.7
	split_first.look_at(split_first.position+closest.outward)
	split_second.global_position=closest.center+closest.outward*1.2
	split_second.look_at(closest.center)
	check(flights.visible_windows(game,[closest],game.last_frame).size()==1,"split second camera")
	split_second.look_at(split_second.position+closest.outward)
	check(flights.visible_windows(game,[closest],game.last_frame).is_empty(),"both split cameras away")
	result.split_second_only=true
	game.remaster_views.set_mode("single")
	player_camera(closest.center)
	await snap("street-before")
	flights.new_visit(1024)
	# Exercise the ordinary scheduler at player eye level; hold this particular window in the crop.
	game.remaster_guest_audio._begin_capture()
	var bus:=AudioServer.get_bus_index(Flights.ListenerSFX.BUS)
	var native_bus:=AudioServer.get_bus_index(Flights.ListenerSFX.NATIVE_BUS)
	check(AudioServer.get_bus_send(bus)==&"Master" and AudioServer.get_bus_send(native_bus)==&"TimeBusters Session Mix","independent local SFX routing")
	AudioServer.set_bus_mute(native_bus,true)
	AudioServer.set_bus_volume_db(native_bus,-9.5)
	Flights.ListenerSFX.sync()
	check(AudioServer.is_bus_mute(bus) and is_equal_approx(AudioServer.get_bus_volume_db(bus),-9.5),"local category mute and gain")
	AudioServer.set_bus_mute(native_bus,false)
	AudioServer.set_bus_volume_db(native_bus,0.0)
	Flights.ListenerSFX.sync()
	game.remaster_preferences.set_preferences({"master_volume":0.0})
	game.remaster_preferences.apply_visual_settings(null)
	check(AudioServer.is_bus_mute(0),"common master mutes both categories")
	game.remaster_preferences.set_preferences({"master_volume":1.0})
	game.remaster_preferences.apply_visual_settings(null)
	player_camera(closest.center)
	check(not AudioServer.is_bus_mute(0) and not AudioServer.is_bus_mute(bus),"master volume restored")
	var sent: AudioEffectCapture=game.remaster_guest_audio._capture
	sent.buffer_length=2
	var record:=AudioEffectCapture.new()
	record.buffer_length=2
	AudioServer.add_bus_effect(bus,record)
	var tick_frame:Dictionary=game.last_frame.duplicate(false)
	game.native_audio_enabled=true
	var now:=0.
	while flights.launched==0 and now<41.0:
		flights.present(game,[closest],tick_frame,now)
		now+=1.0/30.0
	check(flights.launched==1 and is_instance_valid(flights._flock),"natural scheduler emits")
	if flights.launched==1:
		check(flights._audio!=null and flights._audio.playing and flights._audio.get_parent()==flights._flock,"3D source at window")
		game._set_local_pause(true)
		var held:float=flights.remaining
		flights.present(game,[closest],tick_frame,now+90.0)
		check(is_equal_approx(held,flights.remaining) and not flights._audio.playing,"pause freezes budget and sound")
		game._set_local_pause(false)
		flights._clock=now
		var start:float=now
		for t in [.24,.68,1.15,1.85,3.20]:
			while now<start+float(t):
				flights.present(game,[closest],tick_frame,now)
				now+=1.0/30.0
			await snap("street-%03d"%roundi(t*100))
			if is_equal_approx(t,1.15):
				await network(tick_frame.window_flight,closest)
		await create_timer(.8).timeout
		var audio:=record.get_buffer(record.get_frames_available())
		var peak:=0.
		var rms:=0.
		var pcm:=PackedByteArray()
		pcm.resize(audio.size()*4)
		for i in audio.size():
			var s:=audio[i]
			peak=maxf(peak,maxf(absf(s.x),absf(s.y)))
			rms+=s.length_squared()
			pcm.encode_s16(i*4,clampi(roundi(s.x*32767),-32768,32767))
			pcm.encode_s16(i*4+2,clampi(roundi(s.y*32767),-32768,32767))
		var wave:=AudioStreamWAV.new()
		wave.format=AudioStreamWAV.FORMAT_16_BITS
		wave.stereo=true
		wave.mix_rate=roundi(AudioServer.get_mix_rate())
		wave.data=pcm
		wave.save_to_wav(out.path_join("game-window-bats.wav"))
		result.audio={"stereo_frames":audio.size(),"peak":peak,"rms":sqrt(rms/maxi(1,audio.size()*2))}
		var transmitted:=sent.get_buffer(sent.get_frames_available())
		var remote_peak:=0.0
		for sample:Vector2 in transmitted:
			remote_peak=maxf(remote_peak,maxf(absf(sample.x),absf(sample.y)))
		result.audio.host_pcm_peak=remote_peak
		result.audio.host_pcm_frames=transmitted.size()
		check(transmitted.size()>0 and remote_peak<.00001,"bat excluded from outgoing host PCM")
		check(peak>.050 and peak<.080,"player spatial mixer peak near -24 dBFS")
		var filmed_seed:int=flights._event.seed
		var budget_before:int=flights.budget
		var old_node:Node3D=flights._flock
		var old_source:AudioStreamPlayer3D=flights._audio
		game.remaster_preferences.set_preferences({"remaster_enabled":false})
		check(flights._flock==null and not old_node.visible and not old_source.playing,"classic hides and silences active flight")
		flights.present(game,[closest],tick_frame,now)
		check(not tick_frame.has("window_flight"),"classic clears outgoing host snapshot")
		game.remaster_preferences.set_preferences({"remaster_enabled":true})
		check(flights.budget==budget_before and flights.launched==1,"toggle preserves visit budget")
		await movie(closest,filmed_seed)
		game.start_level("GRANNY","RU")
		check(flights.launched==0 and flights._flock==null,"change level resets")
	AudioServer.remove_bus_effect(bus,AudioServer.get_bus_effect_count(bus)-1)
	game.remaster_guest_audio._stop_capture()
	result.failures=failures
	var file:=FileAccess.open(out.path_join("flights.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"  "))
	print("Bat flights QA ",failures)
	game.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)