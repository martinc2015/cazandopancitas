shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 base : source_color = vec4(0.2,0.2,0.2,1.0);
uniform float rough = 0.82;
uniform float groove = 0.03;
uniform vec2 tile = vec2(1.0);
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise2(vec2 p){
	vec2 i=floor(p); vec2 f=fract(p);
	float a=hash(i), b=hash(i+vec2(1.,0.)), c=hash(i+vec2(0.,1.)), d=hash(i+vec2(1.,1.));
	vec2 u=f*f*(3.-2.*f);
	return mix(mix(a,b,u.x),mix(c,d,u.x),u.y);
}
void fragment() {
	vec3 wn = abs(normalize((INV_VIEW_MATRIX * vec4(NORMAL,0.0)).xyz));
	vec2 p = wn.y > 0.6 ? world.xz : (wn.x > wn.z ? world.zy : world.xy);
	vec2 t = p * tile;
	vec2 f = fract(t);
	vec2 edge = min(f,1.0-f);
	float seam = 1.0-smoothstep(0.0,0.028,min(edge.x,edge.y));
	float fine = mix(hash(floor(p*43.0)),hash(floor(p*137.0)),0.45);
	float coarse = noise2(p*3.7);
	float patch = hash(floor(t));
	float grain = (fine-.5)*0.18;
	float wear = (coarse-.5)*0.10;
	ALBEDO = base.rgb * (0.90 + patch*0.10 + wear + grain - seam * groove);
	ROUGHNESS = clamp(rough - fine*0.08 + seam*0.05 - wear*0.12, 0.18, 0.98);
	SPECULAR = 0.38;
	METALLIC = clamp((1.0-rough)*0.08, 0.0, 0.08);
}
