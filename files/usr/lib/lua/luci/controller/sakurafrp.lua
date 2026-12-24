module("luci.controller.sakurafrp", package.seeall)

function index()
	if not nixio.fs.access("/etc/config/sakurafrp") then
		return
	end
	local page = entry({"admin", "services", "sakurafrp"}, cbi("sakurafrp"), _("SakuraFrp 内网穿透"), 60)
	page.dependent = true
end
