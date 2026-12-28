shader_type canvas_item;
render_mode unshaded;

uniform sampler2D paper : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D felt : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D cells : filter_nearest, repeat_disable;
uniform sampler2D allegiances : filter_nearest, repeat_disable;
uniform bool political;
uniform float board_apothem;
uniform sampler2D fibers : filter_linear, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 first_cell;
uniform vec2 field_shift;
uniform vec2 origin;
uniform vec2 span;
uniform vec2 pivot;
uniform vec2 pixels;
uniform float blend;
uniform vec2 reveal_edge;
uniform vec3 season;
uniform vec3 wheat;

const float SQRT3 = 1.73205081;
const vec2 ATLAS = vec2(1040.0, 960.0);

// 只上传已探索地形。R 为地形，G 为实时视野，B 为耕地权重，A 标记聚落旁的田地。
vec4 read_cell(vec2 qr) {
	ivec2 p = ivec2(qr - first_cell);
	ivec2 dims = textureSize(cells, 0);
	if (any(lessThan(p, ivec2(0))) || any(greaterThanEqual(p, dims))) {
		return vec4(0.0);
	}
	vec4 data = texelFetch(cells, p, 0);
	return vec4(round(data.x * 255.0), data.yzw);
}

vec2 center(vec2 qr) {
	return vec2((qr.x + qr.y * 0.5) * SQRT3, qr.y * 1.5);
}

// 按预乘颜色混合，国境外的透明格不会把邻格染黑。
vec4 country(vec2 qr) {
	ivec2 xy = ivec2(qr - first_cell);
	ivec2 dims = textureSize(allegiances, 0);
	if (any(lessThan(xy, ivec2(0))) || any(greaterThanEqual(xy, dims))) {
		return vec4(0.0);
	}
	vec4 ink = texelFetch(allegiances, xy, 0);
	return vec4(ink.rgb * ink.a, ink.a);
}

// 连续的田埂沿世界坐标展开。每组田垄只改变笔触和深浅，短边不勾线。
vec3 farmland(vec2 world, vec2 wash, float pixel, float yard) {
	vec2 p = world + field_shift;
	float u = p.x - p.y * 0.14;
	float t = p.y + 0.13 * p.x + 0.27 * sin(u * 1.27 + p.y * 0.38) + 0.064 * sin(2.42 * u - 0.60 * p.y);
	t = t * 1.32 + 0.039 * sin(p.y * 3.46 + 0.7 * u);
	float seed = fract(sin(floor(t) * 47.17) * 127.53);
	float edge = fract(t) / 1.32;
	float d = min(edge, 1.0 / 1.32 - edge);
	float ink = 1.0 - smoothstep(0.013, 0.047, pixel);
	float brush = textureLod(fibers, world * 0.23, 0.0).r - 0.5;
	float fiber = textureLod(grain, world * 1.93, 0.0).r - 0.5;
	float patchiness = sin(1.27 * u + 32.0 * seed) + wash.r * 2.1 + 0.42 * sin(t * 1.55 + u);
	float grass = smoothstep(0.35, 1.47, patchiness + 0.48 * yard);
	vec3 crop = mix(wheat, vec3(0.64, 0.66, 0.33), grass * 0.87);
	crop += (seed - 0.5) * vec3(0.17, 0.14, 0.09) + 0.10 * wash.g + 0.08 * wash.r;
	// 每块田只铺一个方向的断笔，避免纵横细线相交像布纹。
	float track = t * (11.0 + floor(seed * 4.0)) + 0.45 * sin(u * 1.9 + seed * 29.0) + wash.r * 0.39;
	float stalk = (p.x + p.y * (0.31 + 0.36 * seed) + 0.09 * wash.g) * 21.0;
	float nib = fract(mix(track, stalk, step(0.54, seed)) + fiber * 0.25 + brush * 0.05);
	float groove = 1.0 - smoothstep(0.005, 0.125 + 3.0 * pixel, abs(nib - 0.30));
	float stroke = groove * (0.15 + 0.024 * step(0.54, seed)) * smoothstep(-0.26, 0.15, 0.64 * fiber + wash.r);
	float glint = smoothstep(0.15, 0.41, fiber) * (1.0 - smoothstep(0.0, 0.26, abs(nib - 0.69)));
	crop += ink * (0.105 * glint - stroke + brush * 0.08 + fiber * 0.081) * (1.0 - 0.48 * grass);
	float worn = d + fiber * 0.018 + wash.g * 0.038;
	float bank = 1.0 - smoothstep(0.0, 0.031 + pixel, abs(worn));
	crop = mix(crop, vec3(0.34, 0.24, 0.08), bank * (0.54 + brush * 0.34));
	// 靠近聚落时沿部分田埂架起两道木栏。路口和田头留缺口，远景收起。
	float fence = smoothstep(0.05, 0.30, yard) * smoothstep(-0.17, 0.14, sin(1.33 * u + 18.0 * seed) + seed - 0.26);
	if (fence * ink > 0.0 && edge < 0.19) {
		float post = u * 5.34 + 0.11 * sin(p.x * 6.0);
		float x = abs(fract(post) - 0.5) * 0.187;
		float y = edge + wash.r * 0.026 + 0.008 * sin(post * 3.14);
		float slats = abs(abs(y - 0.063) - 0.021);
		float pen = min(slats, max(x - 0.004, abs(y - 0.062) - 0.047 - 0.009 * sin(post)));
		float wood = 1.0 - smoothstep(0.001, 0.010 + pixel * 0.39, pen);
		vec3 rail = vec3(0.33, 0.19, 0.06) + 0.19 * smoothstep(0.003, 0.013, pen) + brush * 0.12;
		crop = mix(crop, rail, wood * fence * ink);
	}
	return crop * season;
}

// 舆图与沙盘共用同一张纸，近看保留田埂和林缘洗色。
vec3 tile_color(int kind, vec2 qr, vec2 delta, float reveal, float lod, vec2 wash) {
	vec3 tint = vec3(1.0);
	if (kind == 2) { tint = vec3(0.72, 0.80, 0.68); }
	if (kind == 3) { tint = vec3(0.95, 0.90, 0.99); }
	if (kind == 4) { tint = vec3(0.91, 0.90, 0.78); }
	if (kind == 6) { tint = vec3(1.0, 0.87, 0.62); }
	if (kind == 7) { tint = vec3(0.82, 0.94, 1.0); }
	if (kind == 8 || kind == 9) { tint = vec3(0.79, 0.91, 0.85); }
	vec2 flip = sign(fract(qr * vec2(0.23, 0.37)) - 0.49);
	vec2 uv = (vec2(763.0, 449.0) + flip * delta * 25.0) / ATLAS;
	vec3 art = textureLod(paper, uv, lod).rgb;
	// 拉近后叠一层细纸纹，避免舆图色块里的粗纤维随镜头放大。
	art = mix(art, vec3(0.802, 0.771, 0.511), 0.32 * reveal);
	vec3 green = vec3(0.936, 0.985, 0.88);
	if (kind == 3 || kind == 5 || kind == 6 || kind == 7) { green = vec3(1.0); }
	tint *= mix(green, vec3(0.942, 0.99, 0.862), reveal);
	vec3 col = art * (tint + wash.x * vec3(0.15, 0.11, 0.10) + wash.y * 0.08);
	return col * season;
}

// 世界坐标中的断续双笔波纹。缩远时让细线渐隐，保持海面灰青色。
vec3 sea_color(vec2 world, vec2 wash, float pixel) {
	vec2 p = world * vec2(0.60, 1.29) + 0.095 * wash;
	p.x += floor(p.y) * 0.57;
	vec2 id = floor(p);
	vec3 salt = fract(vec3(id.xyx) * vec3(0.1031, 0.11369, 0.13787));
	salt += dot(salt, salt.yzx + 19.19);
	vec3 v = fract((salt.xxy + salt.yzz) * salt.zyx);
	vec2 xy = fract(p) - 0.5;
	float x = (xy.x + (v.x - 0.5) * 0.24) * (0.98 + v.z * 0.87);
	float y = xy.y + (v.y - 0.5) * 0.45 + 0.061 * sin(x * (14.0 + v.x * 6.0) + v.z * 6.28);
	float second = abs(y - 0.080 + 0.027 * cos(x * 13.0)) + 0.008 + 0.04 * step(0.60, v.y);
	float pen = min(abs(y), second);
	float stroke = (1.0 - smoothstep(0.006, 0.033 + pixel, pen)) * (1.0 - smoothstep(0.21, 0.36, abs(x)));
	stroke *= smoothstep(0.06, 0.33, v.x) * (1.0 - smoothstep(0.02, 0.085, pixel));
	// 在旧纸底色上薄染寒海的石青和暖海的孔雀绿。纬度只取棋盘坐标。
	float latitude = world.y / max(1.0, board_apothem) + wash.x * 0.12;
	vec3 sea = vec3(0.445, 0.572, 0.558);
	if (board_apothem > 0.0) {
		sea = mix(sea, vec3(0.52, 0.633, 0.686), smoothstep(0.22, 0.88, -latitude));
		sea = mix(sea, vec3(0.426, 0.646, 0.566), smoothstep(0.22, 0.88, latitude));
	}
	sea += wash.x * 0.06 + wash.y * 0.044;
	return mix(sea, vec3(0.946, 0.877, 0.706), stroke * 0.75);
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
	vec4 ta = read_cell(a);
	vec4 tb = read_cell(b);
	vec4 tc = read_cell(c);
	vec2 noise = texture(grain, world * 0.137).rg - vec2(0.5);
	vec2 warp = noise * 0.14 + (texture(grain, world * 0.57).ba - vec2(0.5)) * 0.075;
	vec3 distances = vec3(length(da + warp), length(db + warp), length(dc + warp));
	vec3 kinds = vec3(ta.x, tb.x, tc.x);
	vec3 weights = 1.0 - smoothstep(vec3(0.15), vec3(1.41), distances);
	// 0 是棋盘外，11 为已探索海面，12 为未探索的空白纸面。
	float all_weights = dot(weights, vec3(1.0));
	weights *= step(vec3(0.5), kinds);
	float inside = dot(weights, vec3(1.0));
	weights *= 1.0 - step(vec3(11.5), kinds);
	float known = dot(weights, vec3(1.0));
	float lit = dot(weights, vec3(ta.y, tb.y, tc.y)) / max(known, 0.0001);
	vec3 ocean = step(vec3(10.5), kinds);
	float water = dot(weights, ocean);
	weights *= 1.0 - ocean;
	float sum = dot(weights, vec3(1.0));
	float pixel = span.y / pixels.y;
	// 正六边形棋盘沿外框收笔。非六边形旧地图仍沿实际存在的格子过渡。
	float board = smoothstep(0.06, 0.72, inside / max(0.0001, all_weights));
	if (board_apothem > 0.0) {
		float edge_dist = board_apothem - max(abs(world.y), dot(abs(world), vec2(0.5 * SQRT3, 0.5)));
		board = smoothstep(-pixel, 0.46 + pixel, edge_dist);
	}
	vec3 blank = vec3(0.647, 0.556, 0.404) + 0.095 * noise.x + 0.071 * noise.y;
	vec3 result = blank;
	if (known > 0.001 && board > 0.0) {
		vec2 d = UV * pixels - pivot;
		float reveal = lit * smoothstep(0.0, reveal_edge.y, reveal_edge.x - length(d / vec2(1.0, 0.72)));
		float lod = max(0.0, log2(170.0 * pixel));
		float shore = (water - sum) / max(water + sum, 0.0001);
		if (sum > 0.0001) {
			vec3 color = vec3(0.0);
			if (weights.x > 0.0) { color += weights.x * tile_color(int(ta.x), a, da, reveal, lod, noise); }
			if (weights.y > 0.0) { color += weights.y * tile_color(int(tb.x), b, db, reveal, lod, noise); }
			if (weights.z > 0.0) { color += weights.z * tile_color(int(tc.x), c, dc, reveal, lod, noise); }
			result = color / sum;
			float field = dot(weights, vec3(ta.z, tb.z, tc.z));
			if (field > 0.0) {
				float yard = dot(weights, vec3(ta.w, tb.w, tc.w));
				float cover = smoothstep(0.20, 0.66, field + noise.y * 0.30 + 0.049 * sin(world.x * 105.0 + world.y * 34.0) * (1.0 - smoothstep(0.010, 0.031, pixel)));
				float alpha = (1.0 - 0.18 * reveal) * mix(0.49, 0.80, smoothstep(9.0, 36.0, 1.0 / pixel));
				result = mix(result, farmland(world, noise, pixel, yard), cover * alpha);
			}
			if (political) {
				vec4 stain = (weights.x * country(a) + weights.y * country(b) + weights.z * country(c)) / sum;
				result = result * (1.0 - stain.a) + stain.rgb;
			}
		}
		if (water > 0.0) {
			vec3 sea = mix(sea_color(world, noise, pixel), vec3(0.218, 0.493, 0.534), 0.45 * blend);
			sea += vec3(0.116, 0.092, 0.045) * (1.0 - smoothstep(0.0, 1.0, shore));
			result = mix(result, sea, smoothstep(-0.30, 0.19, shore));
		}
		// 两侧都是已知地形时，沿混合场等值线描岸，水侧添一道象牙白浪边。
		if (abs(shore) < 0.94) {
			float aa = min(0.19, pixel * 2.0);
			float sand = 1.0 - smoothstep(0.028, 0.46, abs(shore + 0.16));
			result = mix(result, vec3(0.904, 0.766, 0.535), sand * 0.66);
			float crest = 1.0 - smoothstep(0.018, 0.109 + aa, abs(shore - 0.106));
			result = mix(result, vec3(1.0, 0.946, 0.832), crest * 0.71);
			float ink = 1.0 - smoothstep(0.008, 0.053 + aa, abs(shore));
			result = mix(result, vec3(0.33, 0.247, 0.16), ink * 0.74);
		}
		// 未探明的格子没有地形采样，只把相邻的已知颜色逐渐收回到纸面。
		result = mix(blank, result, smoothstep(0.02, 0.89, known / max(inside, 0.0001)));
	}
	// 固定纸张纤维的世界位置，缩远到不足一像素时收起，避免移动时闪烁。
	float tooth = texture(fibers, world * 0.165).r - 0.5;
	float fine = texture(fibers, world * 0.637).r - 0.5;
	tooth = mix(tooth, fine * 0.69 + tooth * 0.21, blend);
	float amount = (1.0 - smoothstep(0.019, 0.034, pixel));
	COLOR = vec4(mix(texture(felt, UV).rgb, result + tooth * 0.105 * amount, board), 1.0);
}
