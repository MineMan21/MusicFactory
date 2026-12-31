shader_type spatial;
render_mode specular_disabled, diffuse_lambert_wrap;
// The string on a string machine. It shakes most in the middle.

uniform vec3 color : source_color = vec3(0.35, 0.28, 0.42);
uniform float length_m = 2.0;
instance uniform float shake = 0.0;

void vertex() {
	VERTEX.x += cos((VERTEX.y / length_m) * PI) * sin(TIME * 95.0) * shake;
}

void fragment() {
	ALBEDO = color;
}
