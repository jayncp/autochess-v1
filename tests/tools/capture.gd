extends SceneTree
## 界面截图：把各界面截到指定目录，用来对照样稿、给用户看。需要窗口（不能 --headless）。
## 用法：just shots <输出目录> [宽度] [高度] [安全区]，默认 1920 × 1080，手机用 2376（宽度超过 2100 时按手机画）；更高的屏幕比如 1920 × 1200（16:10）、1920 × 1440（4:3）。
## 按手机画时按样稿的数模拟安全区（左右 132、底部 50，SafeArea.simulated），第四个参数给 nosafe 不模拟；*_safe 几页把安全区外画成斜纹。
## 截图分成几组（_initialize 里的表，按表里的先后截），环境变量 SHOTS 给了组名时只截那一组（改哪块界面时看得快）：
## pages 主菜单和首次打开的对话框、主题控件、图鉴、闯关、科研模式、战斗、设置（capture_pages.gd）；tutorial 教学关 tut_*（capture_pages.gd）；cards 卡牌一览 cards_*（capture_cards.gd）；
## shop 商店 shop_*（capture_shop.gd）；adventure 冒险的一局 adv_*、solo 单人模式的选择框 solo_*（capture_adventure.gd）；
## foe 备战页面收起商店后的对方一排 adv_foe_*（capture_adventure.gd）；
## events 特殊事件和额外的天赋（capture_events.gd）；records 对局记录和调试工具（capture_records.gd）；
## versus_lobby、versus_online、versus_build、versus_more、versus_auction、versus_battle、versus_records 多人的入口和房间、线上联机、备战页、别的、拍卖、战斗和名次表、对局记录（capture_versus.gd，名字和样稿 mockups/versus/ 的截图对应）。
## 设置、存档和对局记录用截图专用的临时目录（user://capture_<进程号>/），不读写玩家的存档

const TestFiles := preload("res://tests/test_files.gd")
const CapturePages := preload("res://tests/tools/capture_pages.gd")
const CaptureCards := preload("res://tests/tools/capture_cards.gd")
const CaptureShop := preload("res://tests/tools/capture_shop.gd")
const CaptureAdventure := preload("res://tests/tools/capture_adventure.gd")
const CaptureEvents := preload("res://tests/tools/capture_events.gd")
const CaptureVersus := preload("res://tests/tools/capture_versus.gd")
const CaptureRecords := preload("res://tests/tools/capture_records.gd")

var out: String
## 截图画在这个固定大小的视口里（宽 × 高），和窗口、屏幕大小无关
var view := SubViewport.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "/tmp/autochess_shots"
	var width := int(args[1]) if args.size() > 1 else 1920
	var height := int(args[2]) if args.size() > 2 else 1080
	DirAccess.make_dir_recursive_absolute(out)
	# 设置、进度、一局的存档、对局记录都用这个进程自己的临时目录（user://capture_<进程号>/），截完删掉
	TestFiles.reset("capture")
	GameSettings.path = TestFiles.path("settings.cfg", "capture")
	SaveData.path = TestFiles.path("save.json", "capture")
	RunSave.path = TestFiles.path("run.json", "capture")
	RunRecord.dir = TestFiles.path("records/adventure", "capture")
	VersusSave.path = TestFiles.path("versus.json", "capture")
	VersusRecord.dir = TestFiles.path("records/versus", "capture")
	VersusSession.online = false  # 不占本机的端口
	# 首次打开的对话框不在启动时弹（主菜单那一步自己打开它截图），免得挡住从主菜单进各页面
	GameSettings.hide_welcome = true
	# 收起商店后显示用"商店和对手"（*_collapsed、adv_foe_* 那些），别的两种由截它们的那一步自己换
	GameSettings.collapsed_view = "foe"
	GameSettings.save()
	# 手机宽度（2376）按手机的样子画：细看面板、菜单项更大，按钮的点击范围扩到 110
	global_var.touch = width > 2100
	if global_var.touch and not (args.size() > 3 and args[3] == "nosafe"):
		SafeArea.simulated = SafeArea.MOCKUP
	view.size = Vector2i(width, height)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	await _frames(3)

	var manager: Node = load("res://scenes/app/scene_manager.tscn").instantiate()
	view.add_child(manager)
	await _frames(5)
	# 各组的对象先存下来（Callable 不留住对象）
	var pages := CapturePages.new(self)
	var cards := CaptureCards.new(self)
	var shop := CaptureShop.new(self)
	var adventure := CaptureAdventure.new(self)
	var events := CaptureEvents.new(self)
	var records := CaptureRecords.new(self)
	var versus := CaptureVersus.new(self)
	# 截图的组和先后：[组名, 截图的那一步（都接场景管理器）]
	var steps := [
		["pages", pages.menu],
		["pages", pages.kit],
		["cards", cards.run],
		["pages", pages.screens],
		["tutorial", pages.tutorial],
		["shop", shop.run],
		["adventure", adventure.run],
		["solo", adventure.solo],
		["foe", adventure.foe_strip],
		["events", events.run],
		["records", records.run],
		["versus_lobby", versus.lobby],
		["versus_online", versus.online],
		["versus_build", versus.build],
		["versus_more", versus.others],
		["versus_auction", versus.auction],
		["versus_battle", versus.battle],
		["versus_records", versus.records],
		["pages", pages.settings],
	]
	var only := OS.get_environment("SHOTS")
	for step in steps:
		if only in ["", step[0]]:
			await step[1].call(manager)
	manager.free()
	TestFiles.remove("capture")
	quit()


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("截图 ", name)


## 带安全区标注的一页：安全区外画成斜纹（只在模拟了安全区时）
func safe_shot(page: Control, name: String) -> void:
	if SafeArea.simulated.is_empty():
		return
	var overlay := SafeArea.overlay(page)
	await _frames(3)
	await shot(name)
	overlay.free()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
