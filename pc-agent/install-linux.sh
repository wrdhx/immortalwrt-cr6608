#!/bin/sh
# ==============================================================================
# 远程关机 Agent (Linux) - 配合路由器 remote-pc / 樱花frp 使用
# 用法:
#   ./install-linux.sh install    一键安装(生成密钥 + systemd 开机自启 + 启动)
#   ./install-linux.sh uninstall  卸载
#   ./install-linux.sh status     查看状态与密钥
# 依赖: python3, systemd
# ==============================================================================
set -e

PORT=18080
AGENT=/usr/local/bin/remote-pc-agent.py
SERVICE=/etc/systemd/system/remote-pc-agent.service
CONF=/etc/remote-pc-agent.conf

gen_token() {
    head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n' | cut -c1-28
}

do_install() {
    command -v python3 >/dev/null || { echo "需要 python3"; exit 1; }
    [ -f "$CONF" ] || printf 'TOKEN=%s\nPORT=%s\n' "$(gen_token)" "$PORT" > "$CONF"
    chmod 600 "$CONF"

    cat > "$AGENT" <<'PY'
import http.server, os, socketserver, subprocess

conf = {}
with open('/etc/remote-pc-agent.conf') as f:
    for line in f:
        if '=' in line:
            k, v = line.strip().split('=', 1)
            conf[k] = v
TOKEN = conf.get('TOKEN', '')
PORT = int(conf.get('PORT', '18080'))

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith('/shutdown?token=') and self.path.split('token=', 1)[1].split('&')[0] == TOKEN:
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b'OK')
            print('收到合法关机指令, 5 秒后关机', flush=True)
            subprocess.Popen(['shutdown', '-h', '+1'])
        else:
            self.send_response(403)
            self.end_headers()
            self.wfile.write(b'FORBIDDEN')
    def log_message(self, *args):
        pass

class S(socketserver.ThreadingTCPServer):
    allow_reuse_address = True

S(('0.0.0.0', PORT), H).serve_forever()
PY
    chmod 755 "$AGENT"

    cat > "$SERVICE" <<EOF
[Unit]
Description=Remote PC Shutdown Agent
After=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 $AGENT
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable --now remote-pc-agent

    echo "===================================================="
    echo " 远程关机 Agent 已安装并启动"
    echo "===================================================="
    echo " Agent 地址 : 本机局域网 IP"
    echo " Agent 端口 : $PORT"
    echo " 访问密钥   : $(grep '^TOKEN=' "$CONF" | cut -d= -f2)"
    echo " 本机 MAC   : $(cat /sys/class/net/$(ip route get 1 | awk '{print $5;exit}')/address 2>/dev/null)"
    echo ""
    echo "将以上信息填入路由器 LuCI「服务 -> 远程开关电脑」。"
}

do_uninstall() {
    systemctl disable --now remote-pc-agent 2>/dev/null || true
    rm -f "$SERVICE" "$AGENT" "$CONF"
    systemctl daemon-reload
    echo "已卸载远程关机 Agent。"
}

do_status() {
    systemctl status remote-pc-agent --no-pager || true
    echo "访问密钥: $(grep '^TOKEN=' "$CONF" 2>/dev/null | cut -d= -f2)"
}

case "$1" in
    install)   do_install ;;
    uninstall) do_uninstall ;;
    status)    do_status ;;
    *) echo "用法: $0 {install|uninstall|status}"; exit 1 ;;
esac
