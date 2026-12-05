extends RefCounted
## Replicated positional events are mixed for the listener on each machine.
## Native SFX can be routed into the host's transmitted PCM independently.
const BUS := &"TimeBusters Local SFX"
const NATIVE_BUS := &"TimeBusters SFX"

static func sync() -> void:
	var local:=AudioServer.get_bus_index(BUS)
	if local<0:
		AudioServer.add_bus()
		local=AudioServer.bus_count-1
		AudioServer.set_bus_name(local,BUS)
		AudioServer.set_bus_send(local,&"Master")
	var native:=AudioServer.get_bus_index(NATIVE_BUS)
	if native<0:return
	var muted:=AudioServer.is_bus_mute(native)
	var gain:=AudioServer.get_bus_volume_db(native)
	if AudioServer.is_bus_mute(local)!=muted:
		AudioServer.set_bus_mute(local,muted)
	if not is_equal_approx(AudioServer.get_bus_volume_db(local),gain):
		AudioServer.set_bus_volume_db(local,gain)