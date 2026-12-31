class_name VersusMemoryHub
extends RefCounted
## 内存里的连接（VersusLink 的一种）：一个进程里一个房主和几个客户端。房主自己的界面走它，自动测试也用它。消息照样编成字节再解开。
## 用法：host 是房主那一头，每个客户端 join 一次拿到自己那一头；now 是现在的时刻，deliver(现在) 把到了的消息按先后送出去（路上又发的、已经到的也接着送）。
## 两头只弱引用着 hub，用的人要留着它。
## 测试用的：delay 每条消息晚多少秒到（delays 单给某个连接，INF 是一直不到、也不断开）、cut 突然断开、drop_unread 丢掉还没收的。

## 一头
class End extends VersusLink:
	var hub: WeakRef
	## 客户端那一头：自己是第几个连接；房主那一头是 -1
	var own := -1

	func _send(conn: int, bytes: PackedByteArray) -> void:
		hub.get_ref()._post(conn if own < 0 else own, own >= 0, bytes)

	func close(conn: int) -> void:
		hub.get_ref()._shut(conn if own < 0 else own, own >= 0)


var host: VersusLink
var delay := 0.0
## 连接 → 它自己的 delay
var delays := {}
## 现在的时刻：发的消息从这时起算（deliver 会拨到它的 now）
var now := 0.0
## 每发一条调一次：on_bytes.call(连接, 是不是发给房主的, 字节)（量大小、查泄露）
var on_bytes := Callable()

## 连接 → {end: 客户端那一头, open: [房主那边还开着, 客户端那边还开着]}
var _conns := {}
## 路上的：{at: 什么时候到, conn, to_host, what: 字节，或者 "opened"、"closed"}，同一个方向按发的先后
var _queue: Array = []
var _next := 1


func _init() -> void:
	host = _end(-1)


## 来一个客户端：返回它那一头（两边的"连上了"下次 deliver 时到）
func join() -> VersusLink:
	var conn := _next
	_next += 1
	var end := _end(conn)
	_conns[conn] = {"end": end, "open": [true, true]}
	_push(conn, true, "opened")
	_push(conn, false, "opened")
	return end


## 走到 until，把这之前到的都送出去
func deliver(until: float) -> void:
	now = until
	while true:
		var first := -1
		for i in _queue.size():
			if _queue[i].at <= until and (first < 0 or _queue[i].at < _queue[first].at):
				first = i
		if first < 0:
			return
		var item: Dictionary = _queue.pop_at(first)
		_dispatch(item)


## 突然断开（拔网线、程序没了）：路上的都丢掉，两边马上知道
func cut(conn: int) -> void:
	if not _conns.has(conn):
		return
	var link: Dictionary = _conns[conn]
	drop_unread(conn)
	_conns.erase(conn)
	if link.open[0] and host.closed.is_valid():
		host.closed.call(conn)
	if link.open[1] and link.end.closed.is_valid():
		link.end.closed.call(VersusLink.HOST)


## 丢掉一个连接上两个方向还没收的
func drop_unread(conn: int) -> void:
	_queue = _queue.filter(func(item): return item.conn != conn)


## 路上还有几条
func waiting() -> int:
	return _queue.size()


## 客户端那一头是第几个连接
static func conn_of(link: VersusLink) -> int:
	return link.own


func _end(own: int) -> End:
	var end := End.new()
	end.hub = weakref(self)
	end.own = own
	return end


func _post(conn: int, to_host: bool, bytes: PackedByteArray) -> void:
	if not _conns.has(conn) or not _conns[conn].open[1 if to_host else 0]:
		return
	if on_bytes.is_valid():
		on_bytes.call(conn, to_host, bytes)
	_push(conn, to_host, bytes)


## 一边断开：这边不再收发，"断开了"排在已经发出去的后面
func _shut(conn: int, by_client: bool) -> void:
	if _conns.has(conn) and _conns[conn].open[1 if by_client else 0]:
		_conns[conn].open[1 if by_client else 0] = false
		_push(conn, by_client, "closed")


func _push(conn: int, to_host: bool, what: Variant) -> void:
	var at: float = now + delays.get(conn, delay)
	for item in _queue:
		if item.conn == conn and item.to_host == to_host:
			at = maxf(at, item.at)
	_queue.append({"at": at, "conn": conn, "to_host": to_host, "what": what})


func _dispatch(item: Dictionary) -> void:
	if not _conns.has(item.conn) or not _conns[item.conn].open[0 if item.to_host else 1]:
		return
	var end: VersusLink = host if item.to_host else _conns[item.conn].end
	var from: int = item.conn if item.to_host else VersusLink.HOST
	if item.what is PackedByteArray:
		end._got(from, item.what)
		return
	if item.what == "closed":
		_conns.erase(item.conn)
	var told := end.closed if item.what == "closed" else end.opened
	if told.is_valid():
		told.call(from)
