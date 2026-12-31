class_name RecordShare
## 分享一个对局记录的文件：单人一局的页面（RecordPage）、多人的名次表（VersusResult）共用。
## Android 调系统的分享，别的平台打开文件夹并选中它；分享不了时说一句。


## "分享"按钮：盖在 page 上，file.call() 是点的时候那个文件的路径
static func button(page: Control, file: Callable, size: Vector2, font_size: int) -> UiButton:
	var made := UiButton.make("ui.records.share", &"", size, font_size)
	made.name = "Share"
	made.icon = preload("res://assets/ui/icons/share.png")
	made.touch_hit = true
	made.focus_mode = Control.FOCUS_NONE
	made.pressed.connect(func(): share(page, file.call()))
	return made


static func share(page: Control, path: String) -> void:
	if OS.get_name() == "Android":
		if not _share_android(ProjectSettings.globalize_path(path)):
			Dialog.notice(page, UiLabel.translate("ui.dialog.hint"), UiLabel.translate("ui.records.share_failed"))
		return
	OS.shell_show_in_file_manager(ProjectSettings.globalize_path(path))


## Android：用系统的分享发这个文件（经过 FileProvider 给一个 content:// 地址）。Godot 没有现成的接口，用 JavaClassWrapper 调；
## 哪一步拿不到（没有 AndroidRuntime、FileProvider 没配）就返回 false。还没在真机上试过
static func _share_android(file_path: String) -> bool:
	if not Engine.has_singleton("AndroidRuntime"):
		return false
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	var provider = JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	var intent_class = JavaClassWrapper.wrap("android.content.Intent")
	if activity == null or provider == null or intent_class == null:
		return false
	var file = JavaClassWrapper.wrap("java.io.File").File(file_path)
	var uri = provider.getUriForFile(activity, activity.getPackageName() + ".fileprovider", file)
	if uri == null:
		return false
	var intent = intent_class.Intent()
	intent.setAction(intent_class.ACTION_SEND)
	intent.setType("application/gzip")
	intent.putExtra(intent_class.EXTRA_STREAM, uri)
	intent.addFlags(intent_class.FLAG_GRANT_READ_URI_PERMISSION)
	activity.startActivity(intent_class.createChooser(intent, UiLabel.translate("ui.records.share")))
	return true
