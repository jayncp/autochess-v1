class_name RelayWait
extends Node
## 线上的房间要等服务答应了才建好（创建房间、继续上次的房间）：盖一层"连接中"、能取消；建好了发 opened（把 session 交出去），没成发 failed。
## 完了自己删掉。

signal opened(session: VersusSession)
signal failed(error: String)

var _session: VersusSession
var _layer: Control


static func open(parent: Control, session: VersusSession) -> RelayWait:
	var wait := RelayWait.new()
	wait.name = "RelayWait"
	wait._session = session
	parent.add_child(wait)
	wait.add_child(session)
	wait._layer = NetHint.reconnecting(parent, "ui.versus.connecting", wait._cancel, "ui.dialog.cancel")
	session.opened.connect(wait._on_opened)
	session.gave_up.connect(wait._on_failed)
	return wait


func _on_opened() -> void:
	var ready_ := _session
	ready_.opened.disconnect(_on_opened)
	ready_.gave_up.disconnect(_on_failed)
	remove_child(ready_)
	_done()
	opened.emit(ready_)


func _on_failed(error: String) -> void:
	_session.queue_free()
	_done()
	failed.emit(error)


func _cancel() -> void:
	_session.leave()
	_done()


func _done() -> void:
	_layer.queue_free()
	queue_free()
