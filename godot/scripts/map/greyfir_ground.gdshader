shader_type canvas_item;
render_mode unshaded;

uniform sampler2D paper : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ground : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D felt : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D cells : filter_nearest, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 first_cell;
uniform vec2 origin;
uniform vec2 span;
uniform vec2 pivot;
uniform vec2 pixels;
uniform float blend;
uniform vec3 season;

const float SQRT3 = 1.73205081;
const vec2 ATLAS = vec2(1040.0, 960.0);

// 只上传已探索陆地。R 为地形，G 为实时视野，不含军团、归属等情报。
vec2 read_cell(vec2 qr) {
	ivec2 p = ivec2(qr - first_cell);
	ivec2 dims = textureSize(cells, 0);
	if (any(lessThan(p, ivec2(0))) || any(greaterThanEqual(p, dims))) {
		return vec2(0.0);
	}
	vec2 data = texelFetch(cells, p, 0).rg;
	return vec2(round(data.x * 255.0), data.y);
}

vec2 center(vec2 qr) {
	return vec2((qr.x + qr.y * 0.5) * SQRT3, qr.y * 1.5);
}

// 取没有预绘山峰、树木、道路、投影的纸面，地貌由独立图层绘制。
vec3 tile_color(vec2 info, vec2 qr, vec2 delta, float reveal, float lod, vec2 wash) {
	int kind = int(info.x);
	if (kind == 5) {
		vec2 uv = (vec2(383.0, 720.0) + delta * 54.0) / ATLAS;
		vec3 fields = textureLod(paper, uv, lod).rgb;
		if (reveal > 0.0) {
			fields = mix(fields, textureLod(ground, uv, lod).rgb, reveal);
		}
		return fields * season;
	}
	vec3 tint = vec3(1.0);
	if (kind == 2) { tint = vec3(0.65, 0.78, 0.69); }
	if (kind == 3) { tint = vec3(0.88, 0.84, 0.91); }
	if (kind == 4) { tint = vec3(0.85, 0.84, 0.71); }
	if (kind == 6) { tint = vec3(1.0, 0.87, 0.62); }
	if (kind == 7) { tint = vec3(0.82, 0.94, 1.0); }
	if (kind == 8 || kind == 9) { tint = vec3(0.79, 0.91, 0.85); }
	vec2 flip = sign(fract(qr * vec2(0.23, 0.37)) - 0.49);
	vec2 uv = (vec2(763.0, 449.0) + flip * delta * 25.0) / ATLAS;
	vec3 art = textureLod(paper, uv, lod).rgb;
	tint *= mix(vec3(1.0), vec3(0.88, 0.908, 0.81), reveal);
	return art * (tint + wash.x * vec3(0.15, 0.11, 0.10) + wash.y * 0.08) * season;
}

void fragment() {
	vec2 world = origin + UV * span;
	vec2 axial = vec2(world.x / SQRT3 - world.y / 3.0, world.y * 2.0 / 3.0);
	// 格心构成等边三角网。相邻三角形共用两个格心，第三个格心在共享边上权重恒为零。
	vec2 cell = floor(axial);
	vec2 f = fract(axial);
	vec2 a = cell + vec2(step(1.0, f.x + f.y));
	vec2 b = cell + vec2(1.0, 0.0);
	vec2 c = cell + vec2(0.0, 1.0);
	vec2 da = world - center(a);
	vec2 db = world - center(b);
	vec2 dc = world - center(c);
	vec2 ta = read_cell(a);
	vec2 tb = read_cell(b);
	vec2 tc = read_cell(c);
	vec2 noise = texture(grain, world * 0.137).rg - vec2(0.5);
	vec2 warp = noise * 0.14 + (texture(grain, world * 0.57).ba - vec2(0.5)) * 0.075;
	vec3 distances = vec3(length(da + warp), length(db + warp), length(dc + warp));
	vec3 weights = (1.0 - smoothstep(vec3(0.24), vec3(1.33), distances)) * step(vec3(0.5), vec3(ta.x, tb.x, tc.x));
	weights *= mix(vec3(1.0), weights, vec3(equal(vec3(ta.x, tb.x, tc.x), vec3(5.0))));
	float sum = dot(weights, vec3(1.0));
	vec3 result = texture(felt, UV).rgb;
	float ab = dot(da, da);
	float bb = dot(db, db);
	float cb = dot(dc, dc);
	vec2 nearest = ab <= min(bb, cb) ? ta : (bb <= cb ? tb : tc);
	if (nearest.x > 0.0 && sum > 0.0) {
		vec2 d = UV * pixels - pivot;
		vec2 far_corner = max(abs(pivot), abs(pixels - pivot));
		far_corner.y /= 0.72;
		float soft = min(pixels.x, pixels.y) * 0.09;
		float edge = blend * (length(far_corner) + soft + 1.0);
		float reveal = nearest.y * smoothstep(0.0, soft, edge - length(d / vec2(1.0, 0.72)));
		float lod = max(0.0, log2(170.0 * span.y / pixels.y));
		vec3 color = vec3(0.0);
		if (weights.x > 0.0) { color += weights.x * tile_color(ta, a, da, reveal, lod, noise); }
		if (weights.y > 0.0) { color += weights.y * tile_color(tb, b, db, reveal, lod, noise); }
		if (weights.z > 0.0) { color += weights.z * tile_color(tc, c, dc, reveal, lod, noise); }
		result = color / sum;
	}
	COLOR = vec4(result, 1.0);
}
