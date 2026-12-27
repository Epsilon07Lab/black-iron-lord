shader_type canvas_item;
render_mode unshaded, blend_disabled;

// R 表示格子存在，G 表示已探索，B 表示清晰。纹理不含地形、资源、归属或军团信息。
uniform sampler2D sight : filter_nearest, repeat_disable;
uniform sampler2D mist : filter_linear_mipmap, repeat_enable;
uniform vec2 first_cell;
uniform vec2 origin;
uniform vec2 span;
uniform bool parchment;
const float SQRT3 = 1.73205081;

vec3 vision(vec2 qr) {
	ivec2 xy = ivec2(qr - first_cell);
	ivec2 dims = textureSize(sight, 0);
	if (any(lessThan(xy, ivec2(0))) || any(greaterThanEqual(xy, dims))) {
		return vec3(0.0);
	}
	return texelFetch(sight, xy, 0).rgb;
}

vec2 center(vec2 qr) {
	return vec2((qr.x + qr.y * 0.5) * SQRT3, qr.y * 1.5);
}

void fragment() {
	vec2 world = origin + UV * span;
	vec4 wash = texture(mist, world * 0.103) - 0.5;
	vec4 tooth = texture(mist, world * 0.427 + vec2(0.18, 0.36)) - 0.5;
	vec2 p = world + wash.rg * 0.39 + tooth.ba * 0.147;
	vec2 axial = vec2(p.x / SQRT3 - p.y / 3.0, p.y * 2.0 / 3.0);
	vec2 cell = floor(axial);
	vec2 f = fract(axial);
	vec2 a = cell + vec2(step(1.0, f.x + f.y));
	vec2 b = cell + vec2(1.0, 0.0);
	vec2 c = cell + vec2(0.0, 1.0);
	// 半径小于等边三角形的高，跨边时不共享的第三个格心权重已经归零。
	vec3 distances = vec3(distance(p, center(a)), distance(p, center(b)), distance(p, center(c)));
	vec3 weights = 1.0 - smoothstep(vec3(0.10), vec3(1.49), distances);
	vec3 v = vision(a) * weights.x + vision(b) * weights.y + vision(c) * weights.z;
	float on_board = smoothstep(0.02, 0.32, v.r / max(dot(weights, vec3(1.0)), 0.001));
	vec2 sightline = clamp(v.gb / max(v.r, 0.001), vec2(0.0), vec2(1.0));
	float fog = 1.0 - smoothstep(0.02, 0.98, sightline.y);
	float uncharted = 1.0 - smoothstep(0.08, 0.91, sightline.x);
	float bank = 4.0 * fog * (1.0 - fog);
	float fleck = wash.b * 0.16 + wash.a * 0.12 + tooth.g * 0.082;
	vec3 shadow = parchment ? vec3(0.196, 0.225, 0.237) : vec3(0.096, 0.144, 0.19);
	vec3 milk = parchment ? vec3(0.924, 0.853, 0.696) : vec3(0.658, 0.716, 0.737);
	vec3 haze = mix(shadow, milk, clamp(0.10 + fleck + 0.58 * bank, 0.0, 0.88));
	vec3 blank = parchment ? vec3(0.59, 0.504, 0.371) : vec3(0.129, 0.183, 0.238);
	blank += fleck * 0.58 + 0.032 * wash.r;
	float opacity = clamp(fog * (0.378 + fleck * 0.53) + bank * 0.131, 0.0, 1.0);
	// 由灰青薄雾过渡到留白。使用直通的颜色和透明度，地图合成时再混合一次。
	COLOR = vec4(mix(haze, blank, uncharted), mix(opacity, parchment ? 0.83 : 1.0, uncharted) * on_board);
}
