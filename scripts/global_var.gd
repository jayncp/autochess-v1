class_name global_var
extends RefCounted
## 场景之间共享的状态（静态变量，不需要实例）：是不是手机。战斗的阵容由开战的一方交给战斗页面（battle.gd 的 options）。

## 在电脑上按手机的样子运行（just run-phone，命令行带 --phone）：按手机操作、模拟安全区，窗口是手机的比例
static var phone_preview := "--phone" in OS.get_cmdline_user_args()

## 手机（触屏操作）：快看用长按（PC 用悬停）。项目开了"鼠标模拟触摸"，PC 上 is_touchscreen_available() 也是真，所以按平台判断
static var touch := OS.has_feature("mobile") or phone_preview
