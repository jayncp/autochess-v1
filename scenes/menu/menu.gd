extends Control
## 主菜单：左侧标题和六项文字按钮：单人模式（弹出单人模式的选择框：冒险、闯关、对局记录，SoloSelect）、
## 多人模式（弹出多人的入口：名片、创建、加入、继续上次的房间，VersusLobby）、
## 科研模式、图鉴、设置、退出游戏（先确认一次）。
## 启动后第一次进主菜单时（greet）：弹首次打开的对话框（WelcomeDialog，选过"不再弹出"的不弹）；读存档遇到问题（用备份恢复、
## 进度重置、存档来自更新版本）时弹一次通知，盖在它上面。
## 右上角（别的页面放齿轮的位置）是更新公告的按钮（卷轴）：点了打开 UpdateNotesPanel；有没看过的一版时右上角一个小红点
## （UpdateNotes.has_unseen），不自动弹出。

signal to_single_mode
signal to_multi_mode
signal to_test_mode
signal to_book_mode
signal to_settings

## 红点：半径、颜色（外面一圈深色的边）
const DOT_RADIUS := 10.0
const DOT_COLOR := Color("ff4a3a")

## 右上角更新公告的按钮
var notes_button: Button


func _ready() -> void:
	notes_button = GameMenu.corner_button(self, UpdateNotesPanel.ICON, open_notes)
	notes_button.name = "UpdateNotes"
	notes_button.draw.connect(_draw_dot)


## 启动后第一次进主菜单（SceneManager 调一次）：从别的页面回主菜单不再弹
func greet() -> void:
	if not GameSettings.hide_welcome:
		WelcomeDialog.open(self)
	if SaveData.notice:
		Dialog.notice(self, tr("ui.dialog.hint"), tr(SaveData.notice))
		SaveData.notice = ""


func _on_single_mode_pressed() -> void:
	to_single_mode.emit()


func _on_multi_mode_pressed() -> void:
	to_multi_mode.emit()


func _on_test_mode_pressed() -> void:
	to_test_mode.emit()


func _on_book_mode_pressed() -> void:
	to_book_mode.emit()


func _on_settings_pressed() -> void:
	to_settings.emit()


## 更新公告：打开就算看过，红点没了
func open_notes() -> UpdateNotesPanel:
	var panel := UpdateNotesPanel.open(self)
	notes_button.queue_redraw()
	return panel


## 有没看过的一版时，按钮右上角压一个小红点
func _draw_dot() -> void:
	if not UpdateNotes.has_unseen():
		return
	var center := Vector2(notes_button.size.x - 4, 4)
	notes_button.draw_circle(center, DOT_RADIUS + 2.5, Color(0.05, 0.03, 0.05), true, -1, true)
	notes_button.draw_circle(center, DOT_RADIUS, DOT_COLOR, true, -1, true)


## 退出游戏：先确认一次（"退出游戏？"，确定、取消），确定了才退出
func ask_quit() -> Dialog:
	var dialog := Dialog.confirm(self, tr("ui.menu.quit_title"), "")
	dialog.closed.connect(func(ok: bool):
		if ok:
			get_tree().quit())
	return dialog
