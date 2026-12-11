shader_type canvas_item;
render_mode blend_premul_alpha;
// 觉醒牌的流金蒙版（CardFace 用，docs/design/art-direction.md 3.7，样稿 awaken.html）：盖在卡图上，边框、文字和面板画在它上面。
// - 偏暖的金色：一层淡金（正常混合），卡图和背景都偏暖、变浅；
// - 框内一圈淡金光（叠加）；
// - 一片很淡的斜向柔光，约 8 秒来回移动一次（叠加）；
// - 金色光点慢慢往上飘，只在卡图那一段（叠加）。
// 正常混合和叠加放在一次里画：输出是预乘的颜色，叠加的部分不带不透明度。
// 静止时（截图）也认得出：淡金、金光是不动的。最后乘上传进来的 COLOR（拖动的影子、压暗的牌跟着变）。

uniform vec2 size;          // 像素
uniform vec2 card = vec2(300.0, 420.0); // 缩放 1 时的大小（完整卡 300×420，紧凑卡 300×300）
uniform float radius = 16.0; // 圆角，缩放 1

const vec3 WARM_LIGHT = vec3(1.0, 0.89, 0.58);
const vec3 WARM_DEEP = vec3(1.0, 0.68, 0.22);
const vec3 GLOW = vec3(1.0, 0.73, 0.24);
const vec3 GLOSS = vec3(1.0, 0.97, 0.87);
const float GLOSS_PERIOD = 8.0;
const float SPARK_PERIOD = 5.0;
const vec2 SPARK_TILE = vec2(300.0, 280.0);

// 圆角矩形里到边的距离（里面为正）
float inside(vec2 u) {
	vec2 q = abs(u - card * 0.5) - (card * 0.5 - radius);
	return -(length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius);
}

// 一个光点：core 以内全亮，到 fade 淡出；unit 是一个像素合多少单位，太小的点至少留一个像素宽的边
float spark(vec2 u, vec2 at, float core, float fade, float unit) {
	float d = length(u - at);
	return 1.0 - smoothstep(core, max(fade, core + unit), d);
}

void fragment() {
	vec4 tint = COLOR;
	vec2 u = UV * card;
	float unit = card.x / size.x;
	float d = inside(u);
	float cover = clamp(d / unit + 0.5, 0.0, 1.0);
	// 偏暖的金色：从左上的浅金斜到中间偏深的金，再回到浅金
	float t = clamp(dot(u / card - 0.5, normalize(vec2(0.34, 0.94))) + 0.5, 0.0, 1.0);
	vec3 wash = mix(WARM_LIGHT, WARM_DEEP, 1.0 - abs(t - 0.5) * 2.0);
	float wash_alpha = 0.24;
	// 框内一圈淡金光
	vec3 light = GLOW * 0.55 * exp(-max(d - 3.0, 0.0) / 9.0);
	// 斜向柔光：一条很宽的淡光带，来回移动
	float shift = -0.44 * card.x * cos(TIME * 6.2831853 / GLOSS_PERIOD);
	vec2 dir = normalize(vec2(0.906, 0.423));
	float span = 2.0 * card.x * 0.906 + card.y * 0.423;
	float g = 0.5 + dot(u - card * 0.5 - vec2(shift, 0.0), dir) / span;
	float band = 1.0 - smoothstep(0.0, 0.18, abs(g - 0.5));
	light += GLOSS * 0.16 * band * band;
	// 光点：一块 300×280 的图案往上飘，只在卡图那一段（上 15%–55% 全亮，到 0 和 70% 淡出）
	vec2 s = mod(u + vec2(0.0, fract(TIME / SPARK_PERIOD) * SPARK_TILE.y), SPARK_TILE);
	float sparks = spark(s, vec2(0.18, 0.22) * SPARK_TILE, 1.5, 3.0, unit)
		+ spark(s, vec2(0.72, 0.12) * SPARK_TILE, 1.2, 2.5, unit)
		+ spark(s, vec2(0.40, 0.58) * SPARK_TILE, 1.2, 2.5, unit)
		+ spark(s, vec2(0.85, 0.46) * SPARK_TILE, 1.5, 3.0, unit)
		+ spark(s, vec2(0.62, 0.90) * SPARK_TILE, 1.5, 3.0, unit);
	float y = u.y / card.y;
	float band_y = smoothstep(0.0, 0.15, y) * (1.0 - smoothstep(0.55, 0.7, y));
	light += vec3(1.0, 0.93, 0.7) * 0.65 * sparks * band_y;
	vec3 rgb = (wash * wash_alpha + light) * cover;
	COLOR = vec4(rgb * tint.rgb * tint.a, wash_alpha * cover * tint.a);
}
