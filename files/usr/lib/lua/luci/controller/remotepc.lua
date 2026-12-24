module("luci.controller.remotepc", package.seeall)

function index()
	if not nixio.fs.access("/etc/config/remotepc") then
		return
	end
	local page = entry({"admin", "services", "remotepc"}, template("remotepc"), _("远程开关电脑"), 61)
	page.dependent = true
	entry({"admin", "services", "remotepc", "cmd"}, call("cmd"), nil).leaf = true
end

function cmd()
	local http = require "luci.http"
	local sys  = require "luci.sys"
	local op = http.formvalue("op")
	local result
	if op == "on" or op == "off" or op == "status" then
		result = sys.exec("/usr/bin/remote-pc " .. op .. " 2>&1")
	else
		result = "未知操作"
	end
	http.prepare_content("text/plain; charset=utf-8")
	http.write(result)
end
