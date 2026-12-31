shader_type canvas_item;
// 变灰变暗：多人里出局的、没回来的人的头像（VersusFace）

void fragment() {
	COLOR.rgb = vec3(dot(COLOR.rgb, vec3(0.299, 0.587, 0.114))) * 0.55;
}
