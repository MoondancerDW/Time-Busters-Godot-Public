extends RefCounted
## Cut a convex painted aperture into the render copy of a native wall triangle.
## The stock faces stay available for the original cameras, collisions and classic mode.
const ProfilesFile := "res://remaster/visuals/aperture_profiles.json"
const EPS := 0.000001
var profiles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProfilesFile))
var _shapes := {}
const StainedWindow := preload("res://remaster/visuals/stained_window.gd")
const ApertureDirections := preload("res://remaster/visuals/aperture_directions.gd")

func handles_actor(key: String) -> bool:
	return profiles.has(key) and profiles[key].get("actor_window",false)


func build(data: Dictionary, key: String) -> Dictionary:
	if not profiles.has(key) or data.uvs.size() != data.vertices.size() or data.colors.size() != data.vertices.size():
		return {}
	var variant: Dictionary = profiles[key]
	var p: Dictionary = profiles[variant.variant_of] if variant.has("variant_of") else variant
	if p.has("panel"): return StainedWindow.build(data,p.panel)
	if not _shapes.has(key):
		_shapes[key] = _perimeter(p)
	var rim: PackedVector2Array = _shapes[key]
	var result := {"vertices":PackedVector3Array(), "uvs":PackedVector2Array(), "colors":PackedColorArray(), "indices":PackedInt32Array()}
	var changed := false
	var eye_anchors := {}
	var outfall_axes := _bank_outfalls(result,data,float(p.depth)) if p.get("turf_bank",false) else {}
	var directions := ApertureDirections.build(data, p.get("vertical", false))
	for i in range(0, data.indices.size(), 3):
		var face := PackedInt32Array([data.indices[i],data.indices[i+1],data.indices[i+2]])
		var uv := PackedVector2Array([data.uvs[face[0]],data.uvs[face[1]],data.uvs[face[2]]])
		var denominator: float = (uv[1]-uv[0]).cross(uv[2]-uv[0])
		if absf(denominator) < EPS:
			for k in 3:
				_emit(result,data.vertices[face[k]],uv[k],data.colors[face[k]])
			continue
		var a: Vector3 = data.vertices[face[0]]
		var b: Vector3 = data.vertices[face[1]]
		var c: Vector3 = data.vertices[face[2]]
		var axes := PackedVector3Array([directions[i], directions[i+1], directions[i+2]])
		if outfall_axes.has(i):
			axes.fill(outfall_axes[i])
		var depth: float = p.depth
		var inside := uv
		var surround: Array[PackedVector2Array] = []
		for j in rim.size():
			var next := (j+1)%rim.size()
			var piece := _clip(inside,rim[j],rim[next],false)
			if piece.size() >= 3: surround.append(piece)
			inside = _clip(inside,rim[j],rim[next],true)
			if inside.size() < 3: break
		var mapped := func(v: Vector2, offset: float, tint: float, sample_uv: Vector2):
			var tb := (v-uv[0]).cross(uv[2]-uv[0])/denominator
			var tc := (uv[1]-uv[0]).cross(v-uv[0])/denominator
			var ta := 1.0-tb-tc
			var col: Color = data.colors[face[0]]*ta+data.colors[face[1]]*tb+data.colors[face[2]]*tc
			var alpha := col.a
			col *= tint
			col.a = alpha
			# Barycentric extrusion is linear along each original shared edge.
			var inset := axes[0]*ta + axes[1]*tb + axes[2]*tc
			_emit(result,a*ta+b*tb+c*tc+inset*offset,sample_uv,col)
		# Project proud timber or stone trim onto this source face, including triangles outside the leaf.
		for rib: Array in p.get("surround_ribs", []):
			_glazing_bar(rib, uv, 0.0, mapped)
		if inside.size() < 3 or absf(_area(inside)) < EPS:
			for v: Vector2 in uv: mapped.call(v,0.0,1.0,v)
			continue
		changed = true
		for region in surround:
			_polygon(region,0.0,1.0,mapped)
		var drain := String(p.name).ends_with("outfall")
		if p.has("eyes"):
			_clean_eye_back(inside, p.eyes, depth, mapped)
			_find_eyes(eye_anchors, p, uv, denominator, a, b, c, axes)
		else:
			_polygon(inside,depth,0.11 if drain else 0.81,mapped)
		for rib: Array in p.get("ribs",[]):
			_glazing_bar(rib,inside,depth,mapped)
		var bounds: Array = p.bounds
		var center := Vector2((bounds[0]+bounds[1])*0.5,(bounds[2]+bounds[3])*0.5)
		# Only perimeter edges form walls. Triangle diagonals and shared UV tile edges stay open.
		for j in inside.size():
			var u := inside[j]
			var v := inside[(j+1)%inside.size()]
			if u.distance_squared_to(v) < EPS*EPS: continue
			# The stock drain face ends at the waterline before UV=1. Join the actual
			# clipped bottom edge to its recessed cap, including shortened UV islands.
			var bed := drain and absf(u.y-v.y) < EPS and minf(u.y,v.y) > float(p.shoulder)
			if not bed and (not _on_perimeter(u,v,rim) or _open_side(u,v,p)): continue
			var steps := PackedFloat32Array([0.0,0.12,0.18,0.49,0.52,0.78,1.0]) if drain else PackedFloat32Array([0.0,0.13,1.0])
			for k in range(steps.size()-1):
				var t := steps[k]
				var t2 := steps[k+1]
				# Reversed edge order faces the void. Cap sends near-black back, lip remains readable.
				for vt: Vector3 in [Vector3(u.x,u.y,t),Vector3(v.x,v.y,t),Vector3(v.x,v.y,t2),
						Vector3(u.x,u.y,t),Vector3(v.x,v.y,t2),Vector3(u.x,u.y,t2)]:
					var at := Vector2(vt.x,vt.y)
					var strip := at+(at-center)*(0.16 if drain else 0.08)*(1.0+vt.z)
					var shade := lerpf(0.87,0.22 if drain else 0.58,vt.z)
					if bed:
						strip = Vector2(lerpf(float(bounds[0])-0.041,float(bounds[0])-0.007,vt.z), lerpf(0.77,0.96,at.x))
						shade *= 0.68
					if drain and k in [1,3]: shade *= 0.52
					mapped.call(at,depth*vt.z,shade,strip)
	if not eye_anchors.is_empty():
		result.eye_anchors = eye_anchors.values()
	return result if changed else {}

# The original inlet is a painted trapezoid. Cinematic variants reuse it on
# a shallow lawn with empty space behind its upper edge. Give each connected
# inlet one tunnel axis and a closed, turf-covered bank around the lining.
func _bank_outfalls(out: Dictionary, data: Dictionary, depth: float) -> Dictionary:
	var vertices: PackedVector3Array = data.vertices
	var indices: PackedInt32Array = data.indices
	var uvs: PackedVector2Array = data.uvs
	var incident := {}
	for i in range(0,indices.size(),3):
		for k in 3:
			var v := indices[i+k]
			if not incident.has(v): incident[v] = []
			incident[v].append(i)
	var axes := {}
	for i in range(0,indices.size(),3):
		if axes.has(i): continue
		var pending: Array[int] = [i]
		var component := {}
		var outer := {}
		var sum := Vector3.ZERO
		var bed_y := INF
		while not pending.is_empty():
			var f: int = pending.pop_back()
			if component.has(f): continue
			component[f] = true
			var a := vertices[indices[f]]
			var b := vertices[indices[f+1]]
			var c := vertices[indices[f+2]]
			sum += (b-a).cross(c-a)
			for k in 3:
				var v := indices[f+k]
				var w := indices[f+(k+1)%3]
				bed_y = minf(bed_y,vertices[v].y)
				var edge := Vector2i(mini(v,w),maxi(v,w))
				if outer.has(edge): outer.erase(edge)
				else: outer[edge] = Vector2i(v,w)
				for other: int in incident[v]:
					if not component.has(other): pending.append(other)
		var axis := Vector3(sum.x,0.0,sum.z).normalized()
		if axis.length_squared()<.5: continue
		for f: int in component: axes[f] = axis
		# Continue the top and sides of the stock mouth over the uncut bank.
		# The last strip slopes below the surrounding lawn behind the cap.
		for edge: Vector2i in outer.values():
			if minf(uvs[edge.x].y,uvs[edge.y].y)>.8: continue
			for band in 2:
				var front := depth*float(band)
				var back := depth if band==0 else depth*1.65
				for corner: Vector2i in [Vector2i(edge.y,0),Vector2i(edge.x,0),Vector2i(edge.x,1),
						Vector2i(edge.y,0),Vector2i(edge.x,1),Vector2i(edge.y,1)]:
					var v := corner.x
					var distance := back if corner.y==1 else front
					var point := vertices[v]+axis*distance
					if band==1 and corner.y==1: point.y=bed_y-.07
					var sample_uv := Vector2(lerpf(.82,.97,uvs[v].x),lerpf(.15,.71,distance/(depth*1.65)))
					_emit(out,point,sample_uv,data.colors[v])
	return axes

# Reuse adjacent dark texels on the backing only. Both resolution modes and
# mod textures pass through the same UVs and keep the painted frame intact.
func _clean_eye_back(inside: PackedVector2Array, eyes: Dictionary, depth: float, mapped: Callable) -> void:
	var pieces: Array[PackedVector2Array] = [inside]
	var size := float(eyes.pixels)
	for mask: Array in eyes.erase:
		var rect := PackedVector2Array([Vector2(mask[0],mask[1])/size,Vector2(mask[2],mask[1])/size,
			Vector2(mask[2],mask[3])/size,Vector2(mask[0],mask[3])/size])
		var retained: Array[PackedVector2Array] = []
		for piece in pieces:
			var masked := piece
			for j in 4:
				var edge_a := rect[j]
				var edge_b := rect[(j+1)%4]
				var outside := _clip(masked,edge_a,edge_b,false)
				if outside.size() >= 3: retained.append(outside)
				masked = _clip(masked,edge_a,edge_b,true)
				if masked.size() < 3: break
			if masked.size() >= 3:
				_polygon(masked, depth, .81, mapped, Vector2(mask[4],mask[5])/size)
		pieces = retained
	for piece in pieces: _polygon(piece,depth,.81,mapped)


func _find_eyes(found: Dictionary, p: Dictionary, uv: PackedVector2Array, denominator: float,
		a: Vector3, b: Vector3, c: Vector3, axes: PackedVector3Array) -> void:
	var du := ((b-a)*(uv[2].y-uv[0].y) - (c-a)*(uv[1].y-uv[0].y))/denominator
	var dv := ((c-a)*(uv[1].x-uv[0].x) - (b-a)*(uv[2].x-uv[0].x))/denominator
	var pixels := float(p.eyes.pixels)
	for pair: Array in p.eyes.pairs:
		var left := Vector2(pair[0],pair[1])/pixels
		var right := Vector2(pair[2],pair[3])/pixels
		var middle := (left+right)*.5
		var offset := middle-uv[0]
		var tb := offset.cross(uv[2]-uv[0])/denominator
		var tc := (uv[1]-uv[0]).cross(offset)/denominator
		if minf(tb,minf(tc,1.0-tb-tc)) < -EPS: continue
		var radius := Vector2(du.length()*pair[4],dv.length()*pair[5])/pixels
		var height := minf(minf(radius.x,radius.y)*.96, float(p.depth)*.60)
		var surface := a + du*offset.x + dv*offset.y
		var inward := (axes[0]*(1.0-tb-tc) + axes[1]*tb + axes[2]*tc).normalized()
		var center := surface + inward*minf(float(p.depth)-height*.24,height+.016)
		var separation := du*(right.x-left.x)+dv*(right.y-left.y)
		var identity := Vector3i((center*1000.0).round())
		if found.has(identity): continue
		found[identity] = {"center":center,"outward":-inward,"right":du.normalized(),"up":-dv.normalized(),
			"separation":separation*(1.14 if p.eyes.style=="casement" else 1.0),
			"radii":Vector3(radius.x,radius.y,height),"style":p.eyes.style}


func _perimeter(p: Dictionary) -> PackedVector2Array:
	var b: Array = p.bounds
	var lo := Vector2(b[0],b[2])
	var hi := Vector2(b[1],b[3])
	var mid := (lo+hi)*0.5
	var rim := PackedVector2Array()
	if p.has("outline"):
		for xy: Array in p.outline: rim.append(Vector2(xy[0],xy[1]))
	elif p.shape == "ellipse":
		for i in 20:
			var angle := TAU*i/20.0
			rim.append(mid+(hi-lo)*0.5*Vector2(cos(angle),sin(angle)))
	elif p.shape == "rect":
		rim = PackedVector2Array([lo,Vector2(hi.x,lo.y),hi,Vector2(lo.x,hi.y)])
	else:
		var shoulder := float(p.shoulder)
		for i in 13:
			var angle := PI+PI*i/12.0
			var x := cos(angle)
			var y := -pow(1.0-absf(x),0.76) if p.shape == "pointed" else sin(angle)
			rim.append(Vector2(mid.x+(hi.x-lo.x)*0.5*x,shoulder+y*(shoulder-lo.y)))
		rim.append(hi)
		rim.append(Vector2(lo.x,hi.y))
	return rim

# A narrow lead bar follows the painted line on the glass. Clip it to the
# native UV triangle and to the opening so mirrored tile joins stay continuous.
func _glazing_bar(rib: Array,inside: PackedVector2Array,depth: float,mapped: Callable) -> void:
	var a := Vector2(rib[0],rib[1])
	var b := Vector2(rib[2],rib[3])
	var side := (b-a).normalized().orthogonal()
	var width := float(rib[4])
	var height := float(rib[5]) if rib.size() > 5 else minf(depth*.34,.037)
	for half in [-1,1]:
		var edge := side*width*float(half)
		var rib_poly := PackedVector2Array([a,b,b+edge,a+edge])
		if _area(rib_poly)<0: rib_poly.reverse()
		var clipped := inside
		for i in rib_poly.size():
			clipped=_clip(clipped,rib_poly[i],rib_poly[(i+1)%rib_poly.size()],true)
		if clipped.size()<3: continue
		for i in range(1,clipped.size()-1):
			for v: Vector2 in [clipped[0],clipped[i],clipped[i+1]]:
				var relief := clampf(1.0-absf((v-a).dot(side))/width,0.0,1.0)
				mapped.call(v,depth-.003-relief*height,.83+relief*.32,v)

func _clip(poly: PackedVector2Array, a: Vector2, b: Vector2, positive: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	if poly.is_empty(): return out
	var axis := b-a
	var prev := poly[-1]
	var d := axis.cross(prev-a)
	var side := d >= 0.0 if positive else d < 0.0
	for pt in poly:
		var next := axis.cross(pt-a)
		var keep := next >= 0.0 if positive else next < 0.0
		if keep != side: out.append(prev.lerp(pt, d/(d-next)))
		if keep: out.append(pt)
		prev=pt
		d=next
		side=keep
	return out

func _on_perimeter(a: Vector2,b: Vector2, rim: PackedVector2Array) -> bool:
	for j in rim.size():
		var delta := (rim[(j+1)%rim.size()]-rim[j]).normalized()
		if absf(delta.cross(a-rim[j])) < 0.00002 and absf(delta.cross(b-rim[j])) < 0.00002:
			return true
	return false

func _open_side(a: Vector2,b: Vector2,p: Dictionary) -> bool:
	var bounds: Array = p.bounds
	for edge: String in p.open_edges:
		match edge:
			"left": if is_equal_approx(a.x,bounds[0]) and is_equal_approx(b.x,bounds[0]): return true
			"right": if is_equal_approx(a.x,bounds[1]) and is_equal_approx(b.x,bounds[1]): return true
			"top": if is_equal_approx(a.y,bounds[2]) and is_equal_approx(b.y,bounds[2]): return true
			"bottom": if is_equal_approx(a.y,bounds[3]) and is_equal_approx(b.y,bounds[3]): return true
	return false

func _area(poly: PackedVector2Array) -> float:
	var total := 0.0
	for i in poly.size(): total += poly[i].cross(poly[(i+1)%poly.size()])
	return total * 0.5

func _polygon(poly: PackedVector2Array,offset: float,tint: float,mapped: Callable, sample_offset := Vector2.ZERO) -> void:
	for i in range(1,poly.size()-1):
		var u := poly[i]-poly[0]
		var v := poly[i+1]-poly[0]
		if absf(u.cross(v)) < EPS*EPS: continue
		for p: Vector2 in [poly[0],poly[i],poly[i+1]]:
			mapped.call(p,offset,tint,p+sample_offset)

func _emit(out: Dictionary,pos: Vector3,uv: Vector2,col: Color) -> void:
	out.indices.append(out.vertices.size())
	out.vertices.append(pos)
	out.uvs.append(uv)
	out.colors.append(col)
