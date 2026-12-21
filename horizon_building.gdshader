shader_type spatial;
render_mode cull_back;

varying vec3 district_position;
varying vec3 facade_normal;
varying vec3 district_tint;

void vertex() {
	district_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facade_normal = NORMAL;
	district_tint = COLOR.rgb;
}

void fragment() {
	float horizontal = abs(facade_normal.z) > 0.5 ? district_position.x : district_position.z;
	vec2 level = vec2(horizontal / 2.58, district_position.y / 3.32);
	vec2 cell = floor(level);
	vec2 pane = abs(fract(level) - vec2(0.5, 0.52));
	vec2 soft_edge = clamp(fwidth(level) * 0.75, vec2(0.017), vec2(0.16));
	vec2 mask = 1.0 - smoothstep(vec2(0.28, 0.27) - soft_edge, vec2(0.28, 0.27) + soft_edge, pane);
	float wall = (1.0 - step(0.5, abs(facade_normal.y))) * step(2.0, district_position.y);
	float windows = mask.x * mask.y * wall;
	float room = fract(dot(cell, vec2(0.75487766, 0.56984029)) + floor(district_position.x * 0.09) * 0.41421356);
	vec3 glass = mix(vec3(0.11, 0.16, 0.24), vec3(0.38, 0.45, 0.51), step(0.80, room));
	vec3 stone = mix(vec3(0.28, 0.34, 0.42), district_tint, 0.45) * 0.75;
	ALBEDO = mix(stone, glass, windows * 0.79);
	EMISSION = vec3(0.075, 0.092, 0.101) * windows * step(0.86, room);
	ROUGHNESS = 0.93;
}
