shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 sun_direction = vec3(-0.91, 0.34, -0.24);
varying vec3 sky_ray;

float cloud_hash(vec2 cell) {
	vec2 p = fract(cell * vec2(0.31831, 0.36788) + 0.11) * 17.0;
	return fract(p.x * p.y * (p.x + p.y));
}

float cloud_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 fraction = fract(point);
	vec2 fade = fraction * fraction * (3.0 - 2.0 * fraction);
	float low = mix(cloud_hash(cell), cloud_hash(cell + vec2(1.0, 0.0)), fade.x);
	float high = mix(cloud_hash(cell + vec2(0.0, 1.0)), cloud_hash(cell + vec2(1.0, 1.0)), fade.x);
	return mix(low, high, fade.y);
}

void vertex() {
	sky_ray = VERTEX;
}

void fragment() {
	vec3 ray = normalize(sky_ray);
	float high_sky = smoothstep(-0.04, 0.83, ray.y);
	vec3 cool_sky = vec3(0.24, 0.34, 0.60);
	vec3 haze = vec3(0.66, 0.53, 0.57);
	vec3 sky = mix(haze, cool_sky, high_sky);
	float sun_angle = max(0.0, dot(ray, normalize(sun_direction)));
	float sunlight = pow(sun_angle, 6.5) * (1.0 - smoothstep(0.19, 0.61, ray.y));
	sky = mix(sky, vec3(1.0, 0.68, 0.31), sunlight * 0.86);

	vec2 cloud_uv = ray.xz / max(ray.y + 0.23, 0.16);
	cloud_uv *= vec2(8.0, 2.6);
	float cloud_edges = cloud_noise(cloud_uv) * 0.72 + cloud_noise(cloud_uv * 2.63 + 7.0) * 0.28;
	float cloud = smoothstep(0.57, 0.75, cloud_edges) * smoothstep(0.03, 0.18, ray.y) * (1.0 - smoothstep(0.34, 0.68, ray.y));
	vec3 cloud_color = mix(vec3(0.88, 0.58, 0.59), vec3(1.0, 0.82, 0.53), sunlight);
	sky = mix(sky, cloud_color, cloud * 0.35);

	float glare = pow(sun_angle, 92.0);
	float disk = smoothstep(0.99954, 0.99977, sun_angle);
	sky = mix(sky, vec3(1.0, 0.80, 0.46), glare * 0.74);
	ALBEDO = mix(sky, vec3(1.0, 0.99, 0.83), disk);
}
