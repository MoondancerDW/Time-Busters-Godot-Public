extends RefCounted
## The original camera can omit the raised stone while it is still in the widescreen frame.
## Use its native, stationary pose. The engine retains sole ownership of the controller and collision.
const SOURCE_ID := 233
const RAISED_STATE := 551
var _pose: Array=[]
var _display: Node3D

func clear() -> void:
	_pose=[]
	_display=null

func present(game, frame:Dictionary) -> void:
	if game.scene_info.get("level","")!="AZCASG05" or frame.is_empty():
		return
	var enabled:=bool(game.remaster_preferences.get_value("remaster_enabled"))
	var send_pose:bool=game.remaster_link.role=="host" and game.remaster_link.verified
	if is_instance_valid(_display):_display.hide()
	for actor:Dictionary in frame.get("actors",[]):
		if int(actor.get("source_id",-1))!=SOURCE_ID or int(actor.get("native_behaviour",-1))!=14:
			continue
		if not actor.get("active",false) or int(actor.get("state",-1))!=RAISED_STATE:
			return
		if actor.visible:
			if _pose.is_empty():_pose=actor.meshes
			return
		if not (enabled or send_pose) or (int(actor.research_debug.f24)&4)==0:
			return
		if _pose.is_empty():
			if actor.has("temple_lift_pose"):
				_pose=actor.temple_lift_pose
			elif not game._playing_from_host and game.bridge.has_method("get_review_frame"):
				for source:Dictionary in game.bridge.call("get_review_frame").actors:
					if source.uid==actor.uid and source.visible and source.state==RAISED_STATE:
						_pose=source.meshes
						break
		if _pose.is_empty():return
		# A guest may join after the stone has left the host's original frustum.
		if send_pose:actor.temple_lift_pose=_pose
		if not enabled:return
		if not is_instance_valid(_display):
			_display=Node3D.new()
			_display.name="TempleLiftPresentation"
			game._actors.add_child(_display)
			for batch:Dictionary in _pose:
				_display.add_child(game._make_instance(batch,false))
		var layers:int=game._split_room_masks.get(1,1)
		for mesh:MeshInstance3D in _display.get_children():mesh.layers=layers
		_display.visible=game._drawn_world_zones.is_empty() or game._drawn_world_zones.has(1)
		return