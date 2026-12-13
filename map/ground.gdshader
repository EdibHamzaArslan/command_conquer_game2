shader_type spatial;
// The ground, darkened by the human Side's Vision (issue #15): Shroud black, Fog dim, Visible lit.

global uniform sampler2D fog_tex : filter_linear;
uniform vec4 albedo : source_color = vec4(0.36, 0.42, 0.3, 1.0);

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	ALBEDO = albedo.rgb * texture(fog_tex, world_xz / 256.0).r;
}
