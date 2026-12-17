extends Control
## 主菜单：左侧标题和六项文字按钮：单人模式（弹出单人模式的选择框：冒险、闯关、对局记录，SoloSelect）、多人模式（还没做，灰着）、
## 科研模式、图鉴、设置、退出游戏（先确认一次）。
## 启动后第一次进主菜单时（greet）：弹首次打开的对话框（WelcomeDialog，选过"不再弹出"的不弹）；读存档遇到问题（用备份恢复、
## 进度重置、存档来自更新版本）时弹一次通知，盖在它上面。

signal to_single_mode
signal to_test_mode
signal to_book_mode
signal to_settings


## 启动后第一次进主菜单（SceneManager 调一次）：从别的页面回主菜单不再弹
func greet() -> void:
	if not GameSettings.hide_welcome:
		WelcomeDialog.open(self)
	if SaveData.notice:
		Dialog.notice(self, tr("ui.dialog.hint"), tr(SaveData.notice))
		SaveData.notice = ""


func _on_single_mode_pressed() -> void:
	to_single_mode.emit()


func _on_test_mode_pressed() -> void:
	to_test_mode.emit()


func _on_book_mode_pressed() -> void:
	to_book_mode.emit()


func _on_settings_pressed() -> void:
	to_settings.emit()


## 退出游戏：先确认一次（"退出游戏？"，确定、取消），确定了才退出
func ask_quit() -> Dialog:
	var dialog := Dialog.confirm(self, tr("ui.menu.quit_title"), "")
	dialog.closed.connect(func(ok: bool):
		if ok:
			get_tree().quit())
	return dialog
