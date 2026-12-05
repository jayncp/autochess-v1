class_name global_var
extends RefCounted
## 场景之间共享的状态（静态变量，不需要实例）。

## 进入战斗时双方的阵容：角色 id 和对应的装备 id（空字符串表示不带）
static var battle_card_list_1 = []
static var battle_equip_list_1 = []
static var battle_card_list_2 = []
static var battle_equip_list_2 = []

## 这场战斗来自哪个关卡（打赢了记通关）；科研模式为空
static var battle_level := ""

## 在电脑上按手机的样子运行（just run-phone，命令行带 --phone）：按手机操作、模拟安全区，窗口是手机的比例
static var phone_preview := "--phone" in OS.get_cmdline_user_args()

## 手机（触屏操作）：快看用长按（PC 用悬停）。项目开了"鼠标模拟触摸"，PC 上 is_touchscreen_available() 也是真，所以按平台判断
static var touch := OS.has_feature("mobile") or phone_preview
