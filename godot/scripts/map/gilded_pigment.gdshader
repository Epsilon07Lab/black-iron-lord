shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// GLB 中的顶点色是线性颜料。UV.x 标识材质，UV.y 记录局部活动范围。
// INSTANCE_CUSTOM.rgb 仅给战袍、旗面和盾徽染色，a 标记选中军团。
uniform int season = 0;
varying vec3 pigment;
varying vec3 surface;
varying vec3 object_point;
varying float foil;
varying float sparkle;

void vertex() {
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float t = TIME;
	float phase = dot(MODEL_MATRIX[3].xz, vec2(1.43, 0.78));
	float motion = UV.y;
	if (motion > 0.0 && motion < 1.5) {
		// 同一张旗上的纹章、金边与底布共用位移，靠旗杆一侧固定。
		float flutter = sin(2.8 * t + phase - 6.7 * motion);
		v.z += 0.030 * motion * flutter;
		v.y += 0.012 * motion * sin(t * 2.8 - 6.7 * motion + phase + 0.8);
	} else if (abs(motion - 2.0) < 0.1) {
		float a = t * 0.72 + phase;
		mat2 rot = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec2 hub = vec2(0.0, 0.479);
		v.xy = hub + rot * (v.xy - hub);
		n.xy = rot * n.xy;
	} else if (abs(motion - 3.0) < 0.1) {
		v.y += 0.014 * sin(t * 1.9 + phase);
	} else if (abs(motion - 4.0) < 0.1) {
		v.x += 0.018 * sin(2.2 * t + phase + 6.0 * v.z + 3.0 * v.x) * smoothstep(0.02, 0.09, v.y);
	} else if (abs(motion - 5.0) < 0.1) {
		v.y += 0.078 * sin(3.1 * t + phase) * smoothstep(0.12, 0.51, abs(v.z));
	} else if (abs(motion - 6.0) < 0.1) {
		v.z += 0.033 * sin(t * 1.35 + phase + v.x * 7.0);
	}
	VERTEX = v;
	object_point = v;
	surface = normalize(MODEL_NORMAL_MATRIX * n);
	int tag = int(round(UV.x));
	foil = tag == 1 ? 1.0 : 0.0;
	sparkle = tag == 8 ? 1.0 : 0.0;
	vec3 c = 1.055 * pow(max(COLOR.rgb, vec3(0.0005)), vec3(1.0 / 2.4)) - 0.055;
	if (tag == 3) {
		c = INSTANCE_CUSTOM.rgb * clamp(c.r * 1.29, 0.57, 1.16);
	} else if (tag == 4 || tag == 10 || tag == 11 || tag == 12) {
		if (season == 0 && tag == 11) { c = vec3(1.0, 0.79, 0.73); }
		if (season == 0 && tag == 4) { c *= vec3(1.07, 1.12, 0.95); }
		if (season == 2 && tag == 4) {
			c = mix(c, vec3(0.86, 0.44, 0.09) * (0.53 + c.g), 0.52 + 0.20 * sin(phase + v.x * 2.0));
		}
		if (season == 3) { c = mix(c, vec3(0.91, 0.91, 0.85), 0.49 + 0.32 * surface.y); }
	} else if (tag == 6) {
		if (season == 0) { c = mix(c, c * vec3(0.94, 1.06, 1.23), 0.65); }
		if (season == 2) { c *= vec3(1.12, 1.0, 0.89); }
		if (season == 3) { c = mix(c, vec3(0.91, 0.88, 0.80), 0.73); }
	} else if (season == 3 && (tag == 5 || tag == 7 || tag == 9)) {
		c = mix(c, vec3(0.97, 0.96, 0.89), 0.86 * smoothstep(0.22, 0.86, surface.y));
	}
	if (tag == 1) { c = mix(c, vec3(1.0, 0.96, 0.60), 0.41 * INSTANCE_CUSTOM.a); }
	pigment = c;
}

void fragment() {
	vec3 n = normalize(surface);
	vec3 eye = normalize(INV_VIEW_MATRIX[2].xyz);
	if (dot(n, eye) < 0.0) { n = -n; }
	vec3 sun = normalize(vec3(-0.62, 1.0, 0.46));
	float light = dot(n, sun);
	// 三层蛋彩洗染。向下的切面带赭色，迎光面保留羊皮纸的暖白。
	vec3 wash = mix(vec3(0.65, 0.51, 0.44), vec3(0.90, 0.83, 0.74), smoothstep(-0.38, 0.12, light));
	wash = mix(wash, vec3(1.055, 1.044, 0.99), smoothstep(0.26, 0.59, light));
	vec3 col = pigment * wash;
	float tooth = fract(sin(dot(floor(object_point * 175.0), vec3(11.47, 27.53, 35.72))) * 3475.47);
	if (foil > 0.5) {
		float angle = dot(n, normalize(sun + eye));
		float leaf = 0.5 + 0.5 * sin(angle * 18.1 + object_point.x * 6.1 + object_point.y * 1.9 + tooth * 0.7);
		vec3 gold = mix(vec3(0.91, 0.49, 0.085), vec3(1.0, 0.963, 0.62), leaf);
		col = mix(col, gold, 0.63);
	}
	col += (tooth - 0.5) * 0.046;
	col = mix(col, pigment * 1.11, sparkle * 0.74);
	col = mix(col * vec3(0.46, 0.28, 0.20), col, smoothstep(0.014, 0.20, dot(n, eye)));
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
}
