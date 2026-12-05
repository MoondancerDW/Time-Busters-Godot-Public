shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D mirror : filter_linear, repeat_disable;
uniform sampler2D shoreline_mask : filter_linear, repeat_disable;
uniform bool uses_shoreline_mask = false;
uniform bool force_coverage = false;
uniform float edge_height_drop = 0.0;
uniform vec2 haze_distances = vec2(0.0);
uniform vec4 haze_color : source_color = vec4(0.15,0.20,0.27,1.0);
// x/z centre, radius, and soft outer margin for an authored moving surface.
uniform vec4 authored_surface_reserve = vec4(0.0);
uniform vec4 deep_color : source_color = vec4(0.04, 0.16, 0.24, 1.0);
uniform vec4 sky_color : source_color = vec4(0.45, 0.65, 0.73, 1.0);
uniform vec4 shore_color : source_color = vec4(0.21, 0.34, 0.30, 1.0);
uniform vec4 light_color : source_color = vec4(0.94, 0.89, 0.71, 1.0);
uniform vec3 light_vector = vec3(-0.38, 0.56, 0.72);
uniform vec2 current = vec2(0.58, 0.82);
uniform vec3 camera_owner;
uniform mat4 mirror_projection;
uniform float mirror_height;
uniform bool mirror_ready = false;
uniform float phase_seconds = 0.0;
uniform float mean_height = 0.0;
uniform float wavelength = 2.0;
uniform float travel = 1.2;
uniform float amplitude = 0.058;
uniform float crest_width = 0.24;
uniform float wave_contrast = 0.47;
uniform float surface_opacity = 0.92;
uniform float reflection_factor = 0.85;
uniform float reflection_blur = 0.0;
uniform float depth_refraction = 0.23;
uniform float shore_glow = 0.31;
uniform float edge_width = 0.045;
uniform float glint_strength = 0.41;
uniform float rain_amount = 0.0;
uniform vec3 light_transition = vec3(0.0, 1.0, 1.0);
uniform vec2 light_transition_x_bounds = vec2(-100000.0, 100000.0);

varying vec3 world_position;
varying vec2 wave_position;

float border_fade(vec2 uv) {
	vec2 side = min(uv, vec2(1.0) - uv);
	return smoothstep(0.0, edge_width, min(side.x, side.y));
}

float shoreline_coverage(vec2 uv) {
	if (force_coverage) {
		return 1.0;
	}
	if (uses_shoreline_mask) {
		return textureLod(shoreline_mask, uv, 0.0).r;
	}
	return border_fade(uv);
}

vec2 wave_phases(vec2 p) {
	vec2 across = vec2(-current.y, current.x);
	float broad = dot(p, current) * wavelength - phase_seconds * travel;
	float breaking = dot(p, across * 0.78 + current * 0.46) * wavelength * 1.70
		+ phase_seconds * travel * 0.76;
	return vec2(broad, breaking);
}

float rain_hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

vec3 rain_ring(vec2 position) {
	const float density = 1.6;
	vec2 cell = floor(position * density);
	float speed = mix(0.63, 1.10, rain_hash(cell + vec2(12.8, 57.1)));
	float cycle = phase_seconds * speed + rain_hash(cell);
	float age = fract(cycle);
	float event = floor(cycle);
	vec2 seed = cell + vec2(event * 11.7, event * 17.9);
	vec2 center = vec2(rain_hash(seed + vec2(3.1, 4.4)), rain_hash(seed + vec2(8.1, 2.2)));
	center = mix(vec2(0.36), vec2(0.64), center);
	vec2 distance_from_drop = (fract(position * density) - center) / density;
	float radius = length(distance_from_drop);
	float front = age * 0.22;
	float difference = radius - front;
	float pulse = exp(-abs(difference) * 90.0);
	float fade = smoothstep(0.02, 0.16, age) * (1.0 - smoothstep(0.48, 0.91, age));
	float crisp = 1.0 - smoothstep(0.007, 0.041, fwidth(radius));
	float ring = pulse * fade * crisp * step(0.20, rain_hash(seed + vec2(1.9, 6.3)));
	vec2 outwards = distance_from_drop / max(radius, 0.008);
	return vec3(outwards * sin(difference * 122.0) * ring * 0.13, ring * 0.19);
}

void vertex() {
	vec3 rest_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wave_position = rest_position.xz;
	vec2 phase = wave_phases(wave_position);
	float swells = sin(phase.x + sin(phase.y * 0.52) * 0.42) * 0.74 + sin(phase.y) * 0.26;
	float shore = shoreline_coverage(UV);
	VERTEX.y += amplitude * (swells * 0.5 + 0.5) * shore - edge_height_drop * (1.0 - shore);
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float view_depth(vec2 uv, mat4 inv_projection) {
	float depth = texture(scene_depth, uv).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(uv, depth) * 2.0 - 1.0;
	#else
		vec3 ndc = vec3(uv * 2.0 - 1.0, depth);
	#endif
	vec4 view = inv_projection * vec4(ndc, 1.0);
	return -view.z / max(view.w, 0.00001);
}

// Blend each tap against the sky independently, including the edges of silhouettes.
vec3 reflection_tap(vec2 uv, vec3 sky) {
	vec4 scene = texture(mirror, clamp(uv, vec2(0.001), vec2(0.999)));
	return mix(sky, scene.rgb, scene.a);
}

vec3 filtered_reflection(vec2 uv, vec3 sky) {
	vec3 center = reflection_tap(uv, sky);
	if (reflection_blur <= 0.0) {
		return center;
	}
	vec2 radius = vec2(reflection_blur) / vec2(textureSize(mirror, 0));
	vec3 ring = reflection_tap(uv + vec2(radius.x, 0.0), sky)
		+ reflection_tap(uv - vec2(radius.x, 0.0), sky)
		+ reflection_tap(uv + vec2(0.0, radius.y), sky)
		+ reflection_tap(uv - vec2(0.0, radius.y), sky);
	return center * 0.36 + ring * 0.16;
}

void fragment() {
	float coverage = shoreline_coverage(UV);
	if (authored_surface_reserve.z > 0.0) {
		float distance_to_surface = distance(wave_position, authored_surface_reserve.xy);
		coverage *= smoothstep(authored_surface_reserve.z,
			authored_surface_reserve.z + authored_surface_reserve.w, distance_to_surface);
	}
	float surface_height = force_coverage ? world_position.y : mean_height;
	if (coverage < 0.009) {
		discard;
	}
	vec2 across = vec2(-current.y, current.x);
	vec2 phases = wave_phases(wave_position);
	float swell = phases.x + sin(phases.y * 0.52) * 0.42;
	float capillary_a = dot(wave_position, current * 6.8 + across * 3.4) - phase_seconds * travel * 2.3
		+ 0.60 * sin(swell);
	float capillary_b = dot(wave_position, across * 8.1 - current * 3.7) + phase_seconds * travel * 2.7;
	float high_frequency = 1.0 - smoothstep(0.20, 1.55, max(fwidth(capillary_a), fwidth(capillary_b)));
	vec2 broad = current * cos(swell) * 0.37 + (across * 0.78 + current * 0.46) * cos(phases.y) * 0.26;
	vec2 fine = (current * cos(capillary_a) + across * cos(capillary_b)) * high_frequency * 0.13;
	vec2 slope = (broad + fine) * wave_contrast;
	vec3 rings = vec3(0.0);
	if (rain_amount > 0.0) {
		rings = rain_ring(wave_position) * rain_amount;
		slope += rings.xy;
	}
	vec3 normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 view_direction = normalize(CAMERA_POSITION_WORLD - world_position);
	float fresnel = 0.035 + 0.965 * pow(1.0 - clamp(dot(normal, view_direction), 0.0, 1.0), 4.2);
	// The profile supplies the start and end of the covered reach along Z and its light level.
	float exposure = mix(light_transition.z, 1.0, smoothstep(light_transition.x, light_transition.y, wave_position.y));
	float distance_inside_tunnel = min(wave_position.x - light_transition_x_bounds.x, light_transition_x_bounds.y - wave_position.x);
	exposure = mix(1.0, exposure, smoothstep(0.0, 0.65, distance_inside_tunnel));
	float camera_depth = surface_height - CAMERA_POSITION_WORLD.y;
	if (camera_depth > -0.012) {
		// Looking up through the surface, transmit scenery steeply and reflect
		// tinted water at shallow angles. Keep opaque objects ahead of the surface.
		float incidence = clamp(dot(-normal, view_direction), 0.0, 1.0);
		float internal_reflection = 1.0 - smoothstep(0.57, 0.74, incidence);
		vec2 warped = clamp(SCREEN_UV - slope * 0.025, vec2(0.004), vec2(0.996));
		float unobscured = step(-VERTEX.z + 0.027, view_depth(warped, INV_PROJECTION_MATRIX));
		vec3 scenery = texture(scene_color, mix(SCREEN_UV, warped, unobscured)).rgb;
		vec3 reflected_water = mix(deep_color.rgb, shore_color.rgb, 0.32);
		vec3 water_below = mix(scenery * vec3(0.72, 0.91, 0.94), reflected_water,
			0.18 + internal_reflection * 0.52);
		water_below += light_color.rgb * wave_contrast * (0.02 + 0.025 * sin(swell));
		ALBEDO = water_below * exposure;
		ALPHA = coverage * smoothstep(0.014, 0.095, camera_depth)
			* (0.38 + internal_reflection * 0.28);
	} else {
		vec3 half_dir = normalize(normalize(light_vector) + view_direction);
		float sparkle = pow(max(dot(normal, half_dir), 0.0), 62.0) * glint_strength;
		float crest = smoothstep(1.0 - crest_width, 1.0, sin(swell)) *
			(0.62 + 0.38 * high_frequency * sin(capillary_b)) * wave_contrast;
		float trough = 0.84 + (0.13 * sin(swell)) + (0.065 * sin(phases.y));
		float water_z = -VERTEX.z;
		float gap = max(0.0, view_depth(SCREEN_UV, INV_PROJECTION_MATRIX) - water_z);
		// The lower guard rejects the legacy coplanar surface and near-plane overlaps.
		float shallow = smoothstep(0.03, 0.11, gap) * (1.0 - smoothstep(0.17, 1.70, gap));
		float at_bank = smoothstep(0.025, 0.073, gap) * (1.0 - smoothstep(0.13, 0.38, gap));
		vec2 warped = clamp(SCREEN_UV + slope * 0.018, vec2(0.004), vec2(0.996));
		float unobscured = step(water_z + 0.027, view_depth(warped, INV_PROJECTION_MATRIX));
		vec3 refracted = texture(scene_color, warped).rgb;
		vec3 body = mix(deep_color.rgb * trough, shore_color.rgb, shallow * 0.58);
		body = mix(body, refracted * vec3(0.88, 0.98, 0.97), shallow * depth_refraction * unobscured);
		vec3 reflected = sky_color.rgb * (0.61 + fresnel * 0.23 + crest * 0.20);
		float compatible_view = 1.0 - smoothstep(0.25, 0.75, distance(camera_owner, CAMERA_POSITION_WORLD));
		if (mirror_ready && compatible_view > 0.0 && abs(mirror_height - mean_height) < 0.012) {
			vec4 point = mirror_projection * vec4(world_position.x, mirror_height, world_position.z, 1.0);
			if (point.w > 0.0001) {
				vec2 reflection_uv = point.xy / point.w * vec2(0.5, -0.5) + vec2(0.5) + slope * 0.066;
				vec2 margin = min(reflection_uv, vec2(1.0) - reflection_uv);
				float valid = smoothstep(0.001, 0.035, min(margin.x, margin.y));
				vec3 seen = filtered_reflection(reflection_uv, reflected);
				reflected = mix(reflected, seen, valid * compatible_view * 0.87);
			}
		}
		vec3 water = mix(body, reflected, clamp(0.18 + reflection_factor * fresnel * 0.77, 0.0, 0.97));
		water += light_color.rgb * (sparkle * exposure + crest * 0.31 + at_bank * shore_glow * (0.67 + 0.33 * sin(swell)) + rings.z);
		if (haze_distances.y > haze_distances.x) {
			float distance_to_shore = length(wave_position - CAMERA_POSITION_WORLD.xz);
			float haze = smoothstep(haze_distances.x, haze_distances.y, distance_to_shore);
			water = mix(water, haze_color.rgb, haze * .94);
		}
		ALBEDO = max(water * exposure, vec3(0.0));
		ALPHA = clamp((surface_opacity + fresnel * 0.045) * coverage, 0.0, 1.0);
	}
}

