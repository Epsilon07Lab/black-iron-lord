shader_type canvas_item;
render_mode unshaded;

uniform vec2 pixels;
uniform vec2 pivot;
uniform vec2 reveal_edge;
varying vec4 mark;

void vertex() {
	// 顶点透明度标识实时可见性。已探索的雾区一直保留平面插画。
	mark = COLOR;
}

void fragment() {
	vec2 d = (SCREEN_UV * pixels - pivot) / vec2(1.0, 0.72);
	float reveal = mark.a * smoothstep(0.0, reveal_edge.y, reveal_edge.x - length(d));
	vec4 ink = texture(TEXTURE, UV);
	// 山脊保留墨线，山脚沿着不规则的草坡晕开，收去图集底部的齐切边。
	if (mark.z > 0.0 && mark.z < 0.5) {
		float foot = mark.z * 2.0;
		float slope = 0.017 * sin(mark.x * 24.0) + 0.009 * sin(mark.x * 59.0);
		ink.a *= 1.0 - smoothstep(foot - 0.17, foot + 0.01, mark.y + slope);
	}
	// 在同一笔触内画树根阴影，随镜头俯角保留接地感。
	vec2 root = (mark.xy - vec2(0.54, mark.z - 0.025)) * vec2(2.8, 10.0);
	float shade = step(0.5, mark.z) * 0.28 * (1.0 - smoothstep(0.25, 1.0, dot(root, root)));
	float alpha = ink.a * (1.0 - reveal);
	float shadow = shade * (1.0 - alpha) * (1.0 - reveal);
	vec3 pigment = (ink.rgb * alpha + vec3(0.14, 0.17, 0.08) * shadow) / max(alpha + shadow, 0.0001);
	COLOR = vec4(pigment, alpha + shadow);
}
