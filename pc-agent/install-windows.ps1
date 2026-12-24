# ==============================================================================
# 远程关机 Agent (Windows) - 配合路由器 remote-pc / 樱花frp 使用
#
# 用法 (右键"使用 PowerShell 运行"或在 PowerShell 中执行):
#   .\install-windows.ps1 -Action Install    一键安装(生成密钥 + 开机自启 + 立即启动)
#   .\install-windows.ps1 -Action Uninstall  卸载
#   .\install-windows.ps1 -Action Status     查看状态与密钥
#   .\install-windows.ps1 -Action Run        前台运行(一般无需手动执行)
#
# 说明: 使用 TcpListener 实现, 无需管理员权限、无需配置 URL ACL。
#       仅接受带正确 token 的 /shutdown 请求, 收到后 5 秒后关机。
# ==============================================================================
param(
    [ValidateSet('Run', 'Install', 'Uninstall', 'Status')]
    [string]$Action = 'Install',
    [int]$Port = 18080
)

$TaskName  = 'RemotePcShutdownAgent'
$ConfigDir = Join-Path $env:LOCALAPPDATA 'RemotePcAgent'
$ConfigFile = Join-Path $ConfigDir 'config.json'
$ScriptPath = $PSCommandPath

function Read-Config {
    if (Test-Path $ConfigFile) {
        try { return (Get-Content $ConfigFile -Raw | ConvertFrom-Json) } catch {}
    }
    return $null
}

function New-RandomToken {
    $chars = (48..57) + (65..90) + (97..122)
    return -join ($chars | Get-Random -Count 28 | ForEach-Object { [char]$_ })
}

function Save-Config($token, $port) {
    New-Item -ItemType Directory -Force -Path $ConfigDir | Out-Null
    @{ token = $token; port = $port } | ConvertTo-Json | Set-Content $ConfigFile -Encoding UTF8
}

if ($Action -eq 'Install') {
    $cfg = Read-Config
    if ($cfg -and $cfg.token) {
        $token = $cfg.token
    } else {
        $token = New-RandomToken
    }
    Save-Config $token $Port

    $arg = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ScriptPath`" -Action Run"
    $taskAction = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg
    $trigger = New-ScheduledTaskTrigger -AtLogOn
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName $TaskName -Action $taskAction `
        -Trigger $trigger -Settings $settings -Force | Out-Null
    Start-ScheduledTask -TaskName $TaskName

    Write-Host "====================================================" -ForegroundColor Green
    Write-Host " 远程关机 Agent 已安装并启动" -ForegroundColor Green
    Write-Host "====================================================" -ForegroundColor Green
    Write-Host " 监听端口 : $Port"
    Write-Host " 访问密钥 : $token"
    Write-Host ""
    Write-Host "请将下面两项填入路由器 LuCI「服务 -> 远程开关电脑」:" -ForegroundColor Yellow
    Write-Host "   Agent 地址 : 本机局域网 IP (如 192.168.6.100)"
    Write-Host "   Agent 端口 : $Port"
    Write-Host "   密钥       : $token"
    Write-Host ""
    Write-Host "配置信息保存在: $ConfigFile"
    Write-Host "本机 MAC 地址 (用于 WOL 开机):"
    Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and $_.MacAddress } |
        Select-Object Name, MacAddress | Format-Table -AutoSize | Out-String | Write-Host
    exit 0
}

if ($Action -eq 'Uninstall') {
    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item $ConfigFile -Force -ErrorAction SilentlyContinue
    Write-Host "已卸载远程关机 Agent。" -ForegroundColor Yellow
    exit 0
}

if ($Action -eq 'Status') {
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    $cfg = Read-Config
    if ($task) { Write-Host "计划任务: $($task.State)" } else { Write-Host "计划任务: 未安装" }
    if ($cfg) {
        Write-Host "监听端口: $($cfg.port)"
        Write-Host "访问密钥: $($cfg.token)"
    } else {
        Write-Host "配置: 未找到"
    }
    $listening = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
    if ($listening) { Write-Host "端口状态: 监听中" -ForegroundColor Green }
    else { Write-Host "端口状态: 未监听" -ForegroundColor Red }
    exit 0
}

# ------------------------- Run: 常驻监听 -------------------------
$cfg = Read-Config
if (-not $cfg -or -not $cfg.token) {
    Write-Error "未找到配置, 请先执行 -Action Install"
    exit 1
}
$token = $cfg.token
$listenPort = [int]$cfg.port
if ($Port -ne 18080) { $listenPort = $Port }

$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $listenPort)
$listener.Start()
Write-Host "RemotePcShutdownAgent listening on 0.0.0.0:$listenPort"

while ($true) {
    try {
        $client = $listener.AcceptTcpClient()
        $stream = $client.GetStream()
        $buffer = New-Object byte[] 4096
        $read = $stream.Read($buffer, 0, $buffer.Length)
        $req = [System.Text.Encoding]::ASCII.GetString($buffer, 0, $read)
        $firstLine = ($req -split "`r?`n")[0]

        $valid = $false
        if ($firstLine -match '^GET\s+/shutdown\?token=([^\s&]+)') {
            if ($Matches[1] -eq $token) { $valid = $true }
        }

        $body = if ($valid) { 'OK' } else { 'FORBIDDEN' }
        $status = if ($valid) { '200 OK' } else { '403 Forbidden' }
        $resp = "HTTP/1.1 $status`r`nContent-Type: text/plain; charset=utf-8`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n$body"
        $outBytes = [System.Text.Encoding]::ASCII.GetBytes($resp)
        $stream.Write($outBytes, 0, $outBytes.Length)
        $stream.Flush()
        $client.Close()

        if ($valid) {
            Write-Host "$(Get-Date): 收到合法关机指令, 5 秒后关机"
            Start-Sleep -Milliseconds 300
            & shutdown /s /t 5 /f
        } else {
            Write-Host "$(Get-Date): 拒绝非法请求"
        }
    } catch {
        Write-Host "$(Get-Date): 请求处理异常: $_"
    }
}
