extends Label
## The host advertises actions per character. Each screen spells them with its own bindings.
const Bindings := preload("res://remaster/settings_panel.gd")
var _has_hint := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	offset_top = -105
	offset_bottom = -48
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", 20)
	add_theme_constant_override("outline_size", 5)
	add_theme_color_override("font_outline_color", Color("#1a2025"))
	hide()

func clear_hint(views) -> void:
	if _has_hint:
		for controller in 2:
			views.set_player_hint(controller, "")
		_has_hint = false
	hide()

func present(game, frame: Dictionary) -> void:
	var actions: Dictionary = frame.get("bench_actions", {})
	var views = game.remaster_views
	if actions.is_empty() or game.simulation_paused or not game._gameplay_input_allowed():
		clear_hint(views)
		return
	var guest: bool = game._playing_from_host
	var coop: bool = game.cooperative and not guest
	var two_local: bool = coop and game.remaster_link.role == ""
	var split: bool = two_local and views.is_personal_view()
	var english := str(game.scene_info.get("language", "RU")) == "EN"
	var lines := PackedStringArray()
	for controller in (2 if two_local else 1):
		var actor: int = controller if coop else (1 if guest else int(frame.get("focus", 0)))
		var verb := str(actions.get(actor, ""))
		var hint := ""
		if verb in ["stand","sit"]:
			var input = game.remaster_input
			var keys := PackedStringArray()
			for device: String in ["keyboard_mouse","gamepad"]:
				if device == "keyboard_mouse" and not input.keyboard_for[controller]: continue
				if device == "gamepad" and input._pad_for(controller,coop) < 0: continue
				for event: InputEvent in input.get_bindings(controller, device, "circle"):
					if event != null:
						keys.append(Bindings.describe_binding(event, english))
						break
			if not keys.is_empty():
				var action := ("Stand up" if english else "Встать") if verb=="stand" else ("Sit down" if english else "Сесть")
				hint = " / ".join(keys) + "  ·  " + action
				if two_local:
					var name_tag := ("Bugs" if english else "Багз") if actor==0 else ("Taz" if english else "Таз")
					hint = name_tag + "   " + hint
				lines.append(hint)
		views.set_player_hint(controller, hint if split else "")
	_has_hint = true
	text = "\n".join(lines)
	visible = not split and not text.is_empty()
