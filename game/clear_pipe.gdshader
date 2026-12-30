shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
// A clear pipe drawn in crayon: outlines and highlights, see-through middle.

uniform vec3 outline : source_color = vec3(0.36, 0.55, 0.78);
uniform vec3 highlight : source_color = vec3(1.0, 1.0, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float wax = grain(vec2(UV.x * 60.0, UV.y * 9.0)) * 0.6 + grain(vec2(UV.x * 140.0, UV.y * 45.0)) * 0.4;
	float edge = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float line = smoothstep(0.62, 0.85, edge + (wax - 0.5) * 0.2);
	float shine = smoothstep(0.05, 0.02, abs(UV.x - 0.17 + (wax - 0.5) * 0.02)) * step(0.3, wax);
	ALBEDO = mix(highlight, outline, line);
	ALPHA = max(max(line * (0.55 + 0.45 * wax), shine * 0.7), 0.1);
}
