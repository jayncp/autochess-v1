class_name Dissolve
## 烧散（dissolve.gdshader）：要烧掉的东西放进一个 CanvasGroup，整组画完后按着色器输出（先变灰 grey，再按噪声镂空 progress，
## 两个都是 0 → 1）。战斗里阵亡的卡、选天赋时删掉的天赋卡都用。噪声共用一张。

const SHADER := preload("res://scenes/battle/fx/dissolve.gdshader")

static var _noise: ImageTexture


## 一个套着烧散材质的 CanvasGroup（四周留 margin 给光晕、阴影）；调 group.material 的 grey、progress
static func group(margin := 60.0) -> CanvasGroup:
	if not _noise:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.02
		noise.fractal_octaves = 3
		_noise = ImageTexture.create_from_image(noise.get_seamless_image(256, 256))
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("noise", _noise)
	var canvas_group := CanvasGroup.new()
	canvas_group.fit_margin = margin
	canvas_group.clear_margin = margin
	canvas_group.material = material
	return canvas_group
