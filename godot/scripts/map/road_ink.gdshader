shader_type canvas_item;
render_mode unshaded;

// 与底图共用宣纸纤维和颜料颗粒。坐标以六角格半径为单位，不随视口滚动。
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D fibers : filter_linear, repeat_enable;
uniform float radius;
uniform float winter;
uniform float autumn;
varying vec2 world;

void vertex() {
	world = VERTEX / radius;
}

void fragment() {
	bool paving = UV.x > 2.5;
	float crossway = UV.x - (paving ? 5.0 : 0.0);
	float aa = min(0.62, fwidth(crossway) * 0.48);
	float detail = 1.0 - smoothstep(0.10, 0.40, aa);
	vec2 brush = texture(grain, world * 0.38).rg - 0.5;
	float fleck = texture(grain, world * 1.93).r - 0.5;
	float tooth = texture(fibers, world * 0.165).r - 0.5;
	float dust = 0.12 * brush.x + 0.16 * fleck + 0.09 * tooth;
	float offset = abs(crossway + 0.14 * brush.y);
	float edge = offset + 0.21 * brush.x + 0.17 * fleck;
	float deck = UV.y >= 0.0 ? 1.0 : 0.0;
	vec3 pigment = COLOR.rgb;
	float opacity = COLOR.a;
	if (!paving) {
		// 坡脚的土色从路基向外散开，接近草地时透出原来的田垄。
		float bank = 1.0 - smoothstep(0.82 - aa, 1.74 + aa * 0.3, edge);
		pigment *= vec3(0.55, 0.48, 0.39);
		pigment += dust * 0.8 + winter * 0.075;
		opacity *= bank * (0.65 + 0.10 * brush.y);
	} else {
		float snow = winter * smoothstep(0.47, 1.04, edge + fleck * 0.24);
		float rut = 1.0 - smoothstep(0.025, 0.19 + aa, abs(offset - 0.51));
		float wear = (0.072 + brush.y * 0.09) * rut * detail;
		pigment += dust - wear + 0.028 * (1.0 - offset);
		pigment -= autumn * vec3(0.0, 0.037, 0.053);
		// 湿地用横铺木板，远处消隐板缝。
		float board = abs(fract(UV.y * 0.72) - 0.5);
		float gap = 1.0 - smoothstep(0.015, 0.095, board);
		pigment += deck * detail * (0.057 - gap * 0.20 - smoothstep(0.71, 0.87, offset) * 0.105);
		pigment = mix(pigment, vec3(0.89, 0.86, 0.76), snow * 0.72);
		opacity *= (1.0 - smoothstep(0.72 - aa, 1.16 + aa, edge)) * (0.90 + dust);
	}
	COLOR = vec4(pigment, opacity);
}
