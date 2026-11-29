shader_type canvas_item;
// 拖动层的压暗：整屏一层暗色，挖掉这次能放的区域（圆角矩形）。holes 是画布坐标的 (x, y, 宽, 高)

uniform vec2 size = vec2(1920.0, 1080.0);
uniform vec4 holes[32];
uniform int count = 0;
uniform float radius = 12.0;
uniform vec4 color : source_color = vec4(0.012, 0.02, 0.055, 0.5);

float rounded_box(vec2 p, vec4 r) {
	vec2 half_size = r.zw * 0.5;
	vec2 q = abs(p - r.xy - half_size) - half_size + radius;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

void fragment() {
	vec2 p = UV * size;
	float d = 1e6;
	for (int i = 0; i < count; i++) {
		d = min(d, rounded_box(p, holes[i]));
	}
	COLOR = vec4(color.rgb, color.a * smoothstep(-1.0, 1.0, d));
}
