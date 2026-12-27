shader_type canvas_item;
render_mode unshaded;

uniform vec2 pixels;
uniform vec2 pivot;
uniform vec2 reveal_edge;
varying vec3 dye;

void vertex() {
	dye = COLOR.rgb;
}

void fragment() {
	vec4 ink = texture(TEXTURE, UV);
	// 保留玩家朱红纹章，按阵营给其他军团的朱红衣料上色，避开甲胄、羊皮与金饰。
	if (min(dye.r, min(dye.g, dye.b)) < 0.99) {
		float red = smoothstep(0.14, 0.43, ink.r - ink.g);
		vec3 pigment = mix(dye, vec3(0.66, 0.50, 0.31), 0.12);
		ink.rgb = mix(ink.rgb, pigment * (ink.r * 1.24) + ink.b * 0.17, red);
	}
	// 与立体沙盘使用同一揭幕中心和椭圆边缘。
	vec2 d = (SCREEN_UV * pixels - pivot) / vec2(1.0, 0.72);
	ink.a *= 1.0 - smoothstep(0.0, reveal_edge.y, reveal_edge.x - length(d));
	COLOR = ink;
}
