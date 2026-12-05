class_name TbNativeHudSprites
extends Control
## Own renderer for copied native HUD-sheet primitives. No simulation or text synthesis.
var _resolve: Callable
var _slots := PackedInt32Array()
var _high_resolution := false
func set_high_resolution(enabled: bool) -> void:
	if enabled != _high_resolution:
		_high_resolution = enabled
		_crop_cache.clear()
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if enabled else CanvasItem.TEXTURE_FILTER_NEAREST
		queue_redraw()

var _sheet: Array[Texture2D] = []
var _rows: Array = []
var _crop_cache: Dictionary = {}
var _problems: Array[String] = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()

func clear_overlay() -> void:
	_sheet.clear()
	_slots.clear()
	_resolve = Callable()
	_rows.clear()
	_crop_cache.clear()
	_problems.clear()
	queue_redraw()

func configure_scene(scene: Dictionary, textures: Array[Texture2D], resolve: Callable) -> void:
	clear_overlay()
	_slots = scene.get("hud_sheet", PackedInt32Array())
	_resolve = resolve
	for index: int in _slots:
		if index < 0 or index >= textures.size() or textures[index] == null:
			_sheet.append(null)
		else:
			_sheet.append(_resolve.call(index, false))
	queue_redraw()

func _valid(row: Dictionary) -> bool:
	var frame: int = int(row.get("frame", -1))
	if frame < 0 or frame >= _sheet.size() or _sheet[frame] == null:
		return false
	var dimensions: Vector2 = _sheet[frame].get_size()
	return int(row.get("u", -1)) >= 0 and int(row.get("v", -1)) >= 0 and int(row.get("u", -1)) < dimensions.x and int(row.get("v", -1)) < dimensions.y and int(row.get("w", -1)) >= 0 and int(row.get("h", -1)) >= 0

func set_native_frame(overlay: Dictionary) -> void:
	_rows = overlay.get("hud_sprites", []).duplicate(true)
	_problems.clear()
	for value: Variant in _rows:
		if not value is Dictionary:
			_problems.append("invalid_hud_sprite_record")
		elif value.get("shown", false) and not _valid(value):
			_problems.append("missing_or_invalid_hud_sprite:" + str(value.get("index", -1)))
	queue_redraw()

func native_scale() -> Vector2:
	return Vector2(size.y / 384.0, size.y / 240.0)

func sprite_rect(row: Dictionary) -> Rect2:
	if not _valid(row):
		return Rect2()
	var scale_value := native_scale()
	var origin := size * 0.5 + Vector2(int(float(row.x) * scale_value.x), int(float(row.y) * scale_value.y))
	return Rect2(origin, Vector2(int(row.w) + 1, int(row.h) + 1) * scale_value)

func _crop(row: Dictionary) -> Texture2D:
	var key := "%d/%d/%d/%d/%d" % [row.frame, row.u, row.v, row.w, row.h]
	if _crop_cache.has(key):
		return _crop_cache[key]
	var frame := int(row.frame)
	var native_sheet := _sheet[frame]
	var atlas: Texture2D = _resolve.call(_slots[frame], true) if _high_resolution else native_sheet
	var scale_uv := atlas.get_size() / native_sheet.get_size()
	var origin := Vector2(int(row.u), int(row.v))
	var extent := Vector2(int(row.w) + 1, int(row.h) + 1).min(native_sheet.get_size() - origin)
	var cropped := AtlasTexture.new()
	cropped.atlas = atlas
	cropped.region = Rect2(origin * scale_uv, extent * scale_uv)
	cropped.filter_clip = true
	_crop_cache[key] = cropped
	return cropped

func covers_bottom(pixels: float) -> bool:
	var viewport_rect := Rect2(Vector2.ZERO, size)
	for value: Variant in _rows:
		if value is Dictionary and value.get("shown", false):
			var rect := sprite_rect(value)
			if rect.has_area() and rect.intersects(viewport_rect) and rect.end.y > size.y - pixels:
				return true
	return false

func metrics() -> Dictionary:
	var visible_rows: Array = []
	for row: Variant in _rows:
		if row is Dictionary and row.get("shown", false):
			visible_rows.append({"index":row.get("index", -1), "frame":row.get("frame", -1), "rect":sprite_rect(row), "valid":_valid(row)})
	return {"sheet_records":_sheet.size(), "valid_sheet_textures":_sheet.filter(func(value): return value != null).size(), "sprite_records":_rows.size(), "shown":visible_rows, "cached_crops":_crop_cache.size(), "problems":_problems.duplicate(), "scale":native_scale(), "mouse_filter":mouse_filter, "focus_mode":focus_mode}

func _draw() -> void:
	# Native ordering-table prepend: lower sprite indices are drawn last.
	for i: int in range(_rows.size() - 1, -1, -1):
		var value: Variant = _rows[i]
		if value is Dictionary and value.get("shown", false) and _valid(value):
			draw_texture_rect(_crop(value), sprite_rect(value), false)
