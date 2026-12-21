shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 base : source_color = vec4(0.2,0.2,0.2,1.0);
uniform float rough = 0.82;
uniform float groove = 0.03;
uniform vec2 tile = vec2(1.0);
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
void fragment() {
	vec3 n = abs(normalize(NORMAL));
	vec3 wn = abs(normalize((INV_VIEW_MATRIX * vec4(NORMAL,0.0)).xyz));
	vec2 p = wn.y > 0.6 ? world.xz : (wn.x > wn.z ? world.zy : world.xy);
	vec2 t = p * tile;
	vec2 f = fract(t);
	vec2 edge = min(f,1.0-f);
	float seam = 1.0-smoothstep(0.0,0.022,min(edge.x,edge.y));
	float noise = mix(hash(floor(p*37.0)),hash(floor(p*130.0)),0.45);
	float patch = hash(floor(t));
	ALBEDO = base.rgb * (0.90 + patch*0.12 + noise*0.14 - seam * groove);
	ROUGHNESS = rough - noise*0.055;
	SPECULAR = 0.42;
}
