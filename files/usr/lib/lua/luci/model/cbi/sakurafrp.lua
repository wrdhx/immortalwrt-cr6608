local sys = require "luci.sys"

local m = Map("sakurafrp", _("SakuraFrp 内网穿透"),
	_("使用樱花frp 定制版客户端。请在樱花frp 管理面板获取访问密钥与隧道 ID。"))

local s = m:section(TypedSection, "sakurafrp", _("基本设置"))
s.anonymous = true

local e = s:option(Flag, "enabled", _("启用"))
e.default = 0
e.rmempty = false

local token = s:option(Value, "token", _("访问密钥 (Token)"),
	_("在 natfrp.com 管理面板 → 用户信息 → 查看访问密钥"))
token.password = true
token.rmempty = true

local tunnels = s:option(Value, "tunnels", _("隧道 ID"),
	_("多个隧道用英文逗号分隔，例如 114514,114516；也可在面板「配置文件」处直接复制"))
tunnels.rmempty = true

local extra = s:option(Value, "extra_args", _("额外启动参数"),
	_("可选，如 --system_dns；一般留空"))
extra.rmempty = true

function m.on_after_commit(self)
	sys.call("/etc/init.d/natfrpc enable >/dev/null 2>&1")
	sys.call("/etc/init.d/natfrpc restart >/dev/null 2>&1")
end

return m
