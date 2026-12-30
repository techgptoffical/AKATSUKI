class_name Net
extends RefCounted
## One web request at a time, each on its own thread. The app itself never waits for a thread that is still talking to a service:
## a stopped or late request is told to quit and left behind. (Godot's own HTTPRequest joins its thread when it is cancelled or times out,
## and then the whole app stands still until the service answers.)
class Job extends RefCounted:
	var quit := false
	var out := []
static var _all := []             # [thread, job] still running
static var _over := false

static func fetch(url: String, heads: PackedStringArray, method := HTTPClient.METHOD_GET, body := PackedByteArray(), secs := 40.0, most := 24 << 20, gone := Callable()) -> Array:
	## [result, code, headers, body] with the result codes of HTTPRequest, or [] when `gone` said that nobody wants the answer any more. Follows no redirects.
	_reap(); var j := Job.new(); var t := Thread.new(); var tree := Engine.get_main_loop() as SceneTree; _over = false
	if t.start(_work.bind(j, url, heads, method, body, secs, most)) != OK: return [HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray()]
	_all.append([t, j]); var late := Time.get_ticks_msec() + int(secs * 1000.0) + 1500
	while t.is_alive():
		if gone.is_valid() and gone.call(): j.quit = true; return []
		if Time.get_ticks_msec() > late: j.quit = true; return [HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray()]        # stuck where it cannot look at the clock
		await tree.process_frame
	_reap(); return j.out

static func _reap() -> void:
	## Only threads that have already ended are joined.
	for i in range(_all.size() - 1, -1, -1): if not _all[i][0].is_alive(): _all[i][0].wait_to_finish(); _all.remove_at(i)
static func close() -> void:
	## At the end of the app: everyone gets a moment to leave.
	_over = true; var end := Time.get_ticks_msec() + 1500
	while not _all.is_empty() and Time.get_ticks_msec() < end: _reap(); OS.delay_msec(5)

static func parts(url: String) -> Array:
	## [encrypted, host, port, path]
	var tls := url.begins_with("https://"); var r := url.get_slice("://", 1); var cut := r.length()
	for c in ["/", "?", "#"]: var i := r.find(c); if i >= 0: cut = mini(cut, i)
	var host := r.left(cut); var path := r.substr(cut).get_slice("#", 0); var port := 443 if tls else 80
	if ":" in host: port = host.get_slice(":", 1).to_int(); host = host.get_slice(":", 0)
	return [tls, host, port, path if path.begins_with("/") else "/" + path]

static func _work(j: Job, url: String, heads: PackedStringArray, method: int, body: PackedByteArray, secs: float, most: int) -> void:
	var no := PackedStringArray(); var end := Time.get_ticks_msec() + int(secs * 1000.0); var p := parts(url); var c := HTTPClient.new(); c.blocking_mode_enabled = false; c.read_chunk_size = 1 << 16
	var fail := func(r: int) -> void: j.out = [r, 0, no, PackedByteArray()]; c.close()
	if c.connect_to_host(p[1], p[2], TLSOptions.client() if p[0] else null) != OK: fail.call(HTTPRequest.RESULT_CANT_CONNECT); return
	var asked := false; var code := 0; var back := no; var got := PackedByteArray()
	while true:
		if j.quit or _over: c.close(); return
		if Time.get_ticks_msec() > end: fail.call(HTTPRequest.RESULT_TIMEOUT); return
		c.poll()
		match c.get_status():
			HTTPClient.STATUS_CANT_RESOLVE: fail.call(HTTPRequest.RESULT_CANT_RESOLVE); return
			HTTPClient.STATUS_CANT_CONNECT: fail.call(HTTPRequest.RESULT_CANT_CONNECT); return
			HTTPClient.STATUS_TLS_HANDSHAKE_ERROR: fail.call(HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR); return
			HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_DISCONNECTED:
				if code == 0: fail.call(HTTPRequest.RESULT_CONNECTION_ERROR); return
				break
			HTTPClient.STATUS_CONNECTED:
				if asked:
					if code == 0: code = c.get_response_code(); back = c.get_response_headers()              # an answer without a body
					break
				asked = true
				if c.request_raw(method, p[3], heads, body) != OK: fail.call(HTTPRequest.RESULT_REQUEST_FAILED); return
				continue
			HTTPClient.STATUS_BODY:
				if code == 0: code = c.get_response_code(); back = c.get_response_headers()
				var b := c.read_response_body_chunk()
				if not b.is_empty():
					got.append_array(b)
					if got.size() > most: fail.call(HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED); return
					continue
		OS.delay_msec(4)
	c.close()
	for h in back: if h.to_lower().begins_with("content-encoding:") and "gzip" in h.to_lower() and not got.is_empty():
		got = got.decompress_dynamic(most, FileAccess.COMPRESSION_GZIP)
		if got.is_empty(): fail.call(HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED); return
	j.out = [HTTPRequest.RESULT_SUCCESS, code, back, got]
