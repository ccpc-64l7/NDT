#Requires -Version 5.1
<#
.SYNOPSIS
   Network Diagnostics Toolkit

.DESCRIPTION
    Interactive CLI menu for:
      • Local/External IP & LAN Discovery
      • Active Listening Ports (TCP/UDP)
      • Network Diagnostics, Traceroute & DNS Benchmarking
      • Network Stack Repair (Winsock, DNS, IP)
      • System Proxy Verifier
      • Full Diagnostic Bundle Export (Plaintext TXT)
      • Ookla Speedtest CLI Integration

.PARAMETER ProxyCheck
    Run the proxy verifier once and exit. Exit 0 means the probe page came
    back as expected. Exit 1 means it did not.

.NOTES
    Compat  : PowerShell 5.1+ | Windows 10 / Windows 11
    Version : 2.0
#>
param(
    [switch]$ProxyCheck
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'SilentlyContinue'

# Global state for exporting
$script:ReportData = @{
    Timestamp = Get-Date -Format "yyyy-MM-ddTHH:mm:ssZ"
    Local = $null
    External = $null
    Diagnostics = $null
}

# ═══════════════════════════════════════════════════════════════════
#  UI HELPERS
# ═══════════════════════════════════════════════════════════════════

function Write-Header {
    Clear-Host
    $banner = @"

  ╔══════════════════════════════════════════════════════╗
  ║            NDT Network Diagnostics Toolkit ·         ║
  ╚══════════════════════════════════════════════════════╝
                     · VERSION 2.0 ·
"@
    Write-Host $banner -ForegroundColor Cyan
}

function Write-Section([string]$Title) {
    $pad = [math]::Max(2, 50 - $Title.Length - 4)
    Write-Host ""
    Write-Host ("  ┤ " + $Title + " ├" + ("─" * $pad)) -ForegroundColor DarkCyan
}

function Write-KV([string]$Key, [string]$Val, [ConsoleColor]$Color = 'Green') {
    if (-not [string]::IsNullOrWhiteSpace($Val)) {
        Write-Host ("    {0,-15}: " -f $Key) -NoNewline -ForegroundColor DarkGray
        Write-Host $Val -ForegroundColor $Color
    }
}

function Write-Warn([string]$Msg)  { Write-Host "  [!] $Msg" -ForegroundColor Yellow }
function Write-Err([string]$Msg)   { Write-Host "  [✗] $Msg" -ForegroundColor Red    }
function Write-Ok([string]$Msg)    { Write-Host "  [✓] $Msg" -ForegroundColor Green  }
function Write-Info([string]$Msg)  { Write-Host "  [i] $Msg" -ForegroundColor DarkGray }

function Pause-Return {
    Write-Host "`n  Press Enter to return to menu..." -ForegroundColor DarkGray
    $null = Read-Host
}

function Test-IsAdmin {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# ═══════════════════════════════════════════════════════════════════
#  CORE IP & DNS
# ═══════════════════════════════════════════════════════════════════

function Get-LocalIP {
    Write-Section "Local Network Interfaces"
    $activeAdapters = Get-NetAdapter | Where-Object Status -eq 'Up'
    
    try {
        $route = Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' | Where-Object { $_.NextHop -ne '0.0.0.0' } | Sort-Object RouteMetric | Select-Object -First 1

        if ($route) {
            $addr = Get-NetIPAddress -InterfaceIndex $route.ifIndex -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '169.254.*' } | Select-Object -First 1
            $nic = $activeAdapters | Where-Object ifIndex -eq $route.ifIndex
            $dns = Get-DnsClientServerAddress -InterfaceIndex $route.ifIndex -AddressFamily IPv4 | Select-Object -ExpandProperty ServerAddresses

            if ($addr) {
                Write-Host "`n  ★ Primary Route" -ForegroundColor Cyan
                Write-KV "IP Address" $addr.IPAddress
                Write-KV "Subnet Prefix" "/$($addr.PrefixLength)" 'DarkGreen'
                Write-KV "Gateway" $route.NextHop 'DarkGreen'
                if ($dns) { Write-KV "DNS Servers" ($dns -join ", ") 'DarkGreen' }
                if ($nic) {
                    Write-KV "Adapter Name" $nic.Name 'DarkGreen'
                    Write-KV "Link Speed" $nic.LinkSpeed 'DarkGreen'
                }
            }
        }
    } catch { Write-Warn "Could not determine primary route." }

    Write-Host "`n  Active IPv4 Interfaces:" -ForegroundColor DarkGray
    $allIPs = Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' }
    if ($allIPs) {
        Write-Host ("    {0,-28} {1,-18} {2}" -f "Adapter","IP Address","Prefix") -ForegroundColor DarkGray
        Write-Host ("    " + "─" * 54) -ForegroundColor DarkGray
        foreach ($a in $allIPs) {
            $nic = $activeAdapters | Where-Object ifIndex -eq $a.InterfaceIndex
            $name = if ($nic) { $nic.Name } else { "idx:$($a.InterfaceIndex)" }
            Write-Host ("    {0,-28} {1,-18} /{2}" -f $name, $a.IPAddress, $a.PrefixLength) -ForegroundColor White
        }
    }
}

function Get-ExternalIP {
    Write-Section "External / Public IP"
    $services = @('https://ipinfo.io/ip', 'https://api.ipify.org', 'https://icanhazip.com')
    Write-Host "  Querying public IP..." -ForegroundColor DarkGray
    $ip = $null

    foreach ($svc in $services) {
        try {
            $r = (Invoke-RestMethod -Uri $svc -TimeoutSec 5 -UseBasicParsing).Trim()
            if ($r -match '^\d{1,3}(\.\d{1,3}){3}$') { $ip = $r; break }
        } catch {}
    }

    if ($ip) {
        Write-KV "Public IP" $ip "Cyan"
        try {
            $geo = Invoke-RestMethod -Uri "https://ipinfo.io/$ip/json" -TimeoutSec 5 -UseBasicParsing
            Write-KV "City/Region" "$($geo.city), $($geo.region)" 'DarkGreen'
            Write-KV "ISP / Org" $geo.org 'DarkGreen'
        } catch { Write-Info "Geo lookup unavailable." }
    } else { Write-Err "Could not reach public IP service." }
    return $ip
}

# ═══════════════════════════════════════════════════════════════════
#  ADVANCED DIAGNOSTICS & TOOLS
# ═══════════════════════════════════════════════════════════════════

function Test-NetworkHealth {
    Write-Section "Internet Reachability Test"
    
    # Gateway Ping
    $gateway = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Sort-Object RouteMetric | Select -First 1).NextHop
    if ($gateway) {
        Write-Info "Pinging Gateway ($gateway)..."
        $pingGW = Test-Connection -ComputerName $gateway -Count 4 -ErrorAction SilentlyContinue
        if ($pingGW) { Write-Ok "Gateway is reachable" } else { Write-Err "Gateway is UNREACHABLE" }
    }

    # Public ICMP & DNS
    if (Test-NetConnection -ComputerName "1.1.1.1" -InformationLevel Quiet -WarningAction SilentlyContinue) { Write-Ok "External ICMP (1.1.1.1) OK" } else { Write-Err "External ICMP Failed" }
    if (Test-NetConnection -ComputerName "google.com" -Port 443 -InformationLevel Quiet -WarningAction SilentlyContinue) { Write-Ok "DNS & HTTPS (google.com:443) OK" } else { Write-Err "DNS/HTTPS Failed" }
}

function Get-LanDiscovery {
    Write-Section "LAN Discovery (ARP Table)"
    arp -a
}

function Get-ListeningPorts {
    Write-Section "TCP Listening Ports"
    Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue |
        Select-Object LocalAddress, LocalPort, @{Name='Process';Expression={(Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).ProcessName}} |
        Sort-Object LocalPort | Format-Table -AutoSize

    Write-Section "UDP Endpoints"
    Get-NetUDPEndpoint -ErrorAction SilentlyContinue |
        Select-Object LocalAddress, LocalPort, @{Name='Process';Expression={(Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).ProcessName}} |
        Sort-Object LocalPort | Format-Table -AutoSize
}

function Invoke-DnsBenchmark {
    Write-Section "DNS Resolvers Benchmark"
    $servers = @('1.1.1.1', '1.0.0.1', '8.8.8.8', '8.8.4.4', '9.9.9.9', '208.67.222.222')
    $results = @()

    Write-Info "Testing standard resolvers..."
    $pinger = New-Object System.Net.NetworkInformation.Ping

    foreach ($s in $servers) {
        $times = [System.Collections.Generic.List[long]]::new()
        for ($i = 0; $i -lt 3; $i++) {
            try {
                $reply = $pinger.Send($s, 2000)
                if ($reply.Status -eq 'Success') { $times.Add($reply.RoundtripTime) }
            } catch {}
        }
        if ($times.Count -gt 0) {
            $avg = [math]::Round(($times | Measure-Object -Average).Average, 2)
            $results += [pscustomobject]@{ Server = $s; LatencyMs = $avg }
        }
    }

    if ($results) {
        $sorted = $results | Sort-Object LatencyMs
        $sorted | Format-Table -AutoSize
        Write-Ok "Fastest Responder: $($sorted[0].Server) at $($sorted[0].LatencyMs) ms"
    } else {
        Write-Warn "No resolvers responded. Check connectivity."
    }
}

function Invoke-TracerouteTask {
    Write-Section "Traceroute"
    $Target = Read-Host "  Enter Target (default: 1.1.1.1)"
    if ([string]::IsNullOrWhiteSpace($Target)) { $Target = "1.1.1.1" }
    Write-Info "Tracing route to $Target (This may take a minute)..."
    Test-NetConnection -ComputerName $Target -TraceRoute
}

function Send-WOL {
    Write-Section "Wake-on-LAN"
    $Mac = Read-Host "  Enter MAC Address (e.g., 00:11:22:33:44:55)"
    if ([string]::IsNullOrWhiteSpace($Mac)) { return }
    try {
        $MacByteArray = $Mac -split "[:-]" | ForEach-Object { [Byte] "0x$_"}
        $MagicPacket = (,0xFF * 6) + ($MacByteArray * 16)
        $UdpClient = New-Object System.Net.Sockets.UdpClient
        $UdpClient.Connect(([System.Net.IPAddress]::Broadcast),9)
        $UdpClient.Send($MagicPacket,$MagicPacket.Length) | Out-Null
        $UdpClient.Close()
        Write-Ok "Magic packet broadcasted for $Mac"
    } catch { Write-Err "Invalid MAC format." }
}

function ConvertTo-ProxyUrl {
    param([string]$Raw)
    if ([string]::IsNullOrWhiteSpace($Raw)) { return $null }
    $entry = $Raw.Trim()
    if ($entry -match '(?i)(?:^|;)\s*https?=([^;]+)') { $entry = $Matches[1].Trim() }
    elseif ($entry -match ';') { $entry = ($entry -split ';')[0].Trim() }
    if ($entry -notmatch '^[a-z][a-z0-9+.-]*://') { $entry = "http://$entry" }
    try { $uri = [Uri]$entry } catch { return $null }
    if (-not $uri.Host) { return $null }
    $builder = New-Object System.UriBuilder $uri
    $builder.UserName = ''
    $builder.Password = ''
    return $builder.Uri.GetComponents([UriComponents]::SchemeAndServer, [UriFormat]::SafeUnescaped).TrimEnd('/')
}

function Get-ProxyDisplay {
    param([string]$ProxyUrl)
    if (-not $ProxyUrl) { return 'direct' }
    try {
        $uri = [Uri]$ProxyUrl
        if ($uri.IsDefaultPort) { return $uri.Host }
        return "$($uri.Host):$($uri.Port)"
    } catch {
        return 'configured proxy'
    }
}

function Invoke-ProxyProbe {
    param([string]$ProxyUrl)
    $target = 'https://example.com/'
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $status = 0
    $body = ''
    $detail = $null
    try {
        $request = @{
            Uri                = $target
            UseBasicParsing    = $true
            TimeoutSec         = 20
            MaximumRedirection = 3
            ErrorAction        = 'Stop'
        }
        if ($ProxyUrl) { $request.Proxy = $ProxyUrl }
        $response = Invoke-WebRequest @request
        $status = [int]$response.StatusCode
        $body = [string]$response.Content
    } catch {
        $detail = $_.Exception.Message
        $webResponse = $_.Exception.Response
        if ($webResponse -and $webResponse.StatusCode) {
            $status = [int]$webResponse.StatusCode
        }
    }
    $watch.Stop()
    $snippet = (($body -replace '\s+', ' ').Trim())
    if ($snippet.Length -gt 80) { $snippet = $snippet.Substring(0, 80) }
    $expected = ($status -eq 200 -and $body -match 'Example Domain')
    [pscustomobject]@{
        Target       = $target
        Status       = $status
        Milliseconds = [int]$watch.ElapsedMilliseconds
        Expected     = [bool]$expected
        Snippet      = $snippet
        Detail       = $detail
    }
}

function Get-SystemProxyStatus {
    Write-Section "System Proxy Verifier"

    Write-Info "Checking Windows HTTP Proxy (WinHTTP)..."
    $winhttp = netsh winhttp show proxy | Out-String
    $winProxy = $null
    if ($winhttp -match "Direct access") {
        Write-Ok "WinHTTP: Direct access (No System Proxy)"
    } else {
        Write-Warn "WinHTTP Proxy Detected:"
        Write-Host ($winhttp.Trim() -replace '(?m)^', '    ') -ForegroundColor Yellow
        if ($winhttp -match 'Proxy Server\(s\)\s*:\s*(.+)') { $winProxy = $Matches[1].Trim() }
    }

    Write-Info "Checking User Registry (Internet Settings)..."
    $regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
    $proxyEnable = $null
    $proxyServer = $null
    $autoConfig = $null
    try {
        $settings = Get-ItemProperty -Path $regPath -ErrorAction Stop
        $enableProp = $settings.PSObject.Properties['ProxyEnable']
        $serverProp = $settings.PSObject.Properties['ProxyServer']
        $autoProp = $settings.PSObject.Properties['AutoConfigURL']
        if ($enableProp) { $proxyEnable = $enableProp.Value }
        if ($serverProp) { $proxyServer = [string]$serverProp.Value }
        if ($autoProp) { $autoConfig = [string]$autoProp.Value }
    } catch {
        Write-Info "Could not read proxy registry keys."
    }

    if ($proxyEnable -eq 1 -and $proxyServer) {
        Write-Warn "Registry Proxy is ENABLED"
        Write-KV "Proxy Server" (Get-ProxyDisplay (ConvertTo-ProxyUrl $proxyServer)) "Yellow"
    } else {
        Write-Ok "Registry Proxy: Disabled"
    }
    if ($autoConfig) {
        Write-Warn "A proxy auto-config script is set. This probe uses the explicit server, not the script."
    }

    $envProxy = $env:HTTPS_PROXY
    if (-not $envProxy) { $envProxy = $env:HTTP_PROXY }
    if ($envProxy) {
        Write-KV "Environment proxy" (Get-ProxyDisplay (ConvertTo-ProxyUrl $envProxy)) "Yellow"
    }

    $selected = $null
    $source = 'direct'
    if ($proxyEnable -eq 1 -and $proxyServer) {
        $selected = ConvertTo-ProxyUrl $proxyServer
        $source = 'registry'
    } elseif ($envProxy) {
        $selected = ConvertTo-ProxyUrl $envProxy
        $source = 'environment'
    } elseif ($winProxy) {
        $selected = ConvertTo-ProxyUrl $winProxy
        $source = 'winhttp'
    }

    if (($source -ne 'direct') -and -not $selected) {
        Write-Err "A proxy is configured, but its address could not be read."
        return $false
    }

    Write-Info "Probing https://example.com/ through $source ($(Get-ProxyDisplay $selected))..."
    $probe = Invoke-ProxyProbe -ProxyUrl $selected
    $statusText = if ($probe.Status) { [string]$probe.Status } else { 'none' }
    $statusColor = if ($probe.Status -eq 200) { 'Green' } else { 'Yellow' }
    Write-KV "HTTP status" $statusText $statusColor
    Write-KV "Elapsed" "$($probe.Milliseconds) ms"
    if ($probe.Snippet) { Write-KV "Response" $probe.Snippet "Gray" }
    if ($probe.Status -eq 407) {
        Write-Warn "The proxy asked for authentication. NDT does not send stored credentials."
    }
    if ($probe.Expected) {
        Write-Ok "Response is the expected Example Domain page."
        return $true
    }
    Write-Err "Response was not the expected Example Domain page."
    if ($probe.Detail) { Write-Info $probe.Detail }
    return $false
}

# ─── Python environment helpers ─────────────────────────────────────────────

function Find-Python {
    foreach ($cmd in @('python', 'python3', 'py')) {
        $c = Get-Command $cmd -ErrorAction SilentlyContinue
        if (-not $c) { continue }
        try {
            $ver = & $c.Source --version 2>&1
            if ($ver -match 'Python\s+3') { return $c.Source }
        } catch {}
    }
    return $null
}

function Ensure-PipAndDnsPython {
    param([Parameter(Mandatory)][string]$PythonBin)

    $check = & $PythonBin -c "import dns; print('ok')" 2>&1
    if ("$check".Trim() -eq 'ok') { return $true }

    Write-Warn "Python module 'dnspython' is not installed."
    $pipCheck = & $PythonBin -m pip --version 2>&1
    if ($pipCheck -notmatch 'pip') {
        Write-Err "pip is not available for this Python installation."
        return $false
    }

    Write-Host "  Install 'dnspython' now? [Y/N] " -NoNewline -ForegroundColor Cyan
    if ((Read-Host).Trim() -notmatch '^[Yy]') { return $false }

    Write-Info "Running: $PythonBin -m pip install dnspython ..."
    & $PythonBin -m pip install dnspython

    $verify = & $PythonBin -c "import dns; print('ok')" 2>&1
    if ("$verify".Trim() -eq 'ok') {
        Write-Ok "dnspython installed and verified."
        return $true
    } else {
        Write-Err "dnspython import still failing after install."
        return $false
    }
}

function Get-NDTDNSProfile {
    Write-Section "DNS OSINT Recon"
    $pyBin = Find-Python

    if (-not $pyBin) {
        Write-Err "Python 3 is not installed or not in PATH."
        return
    }

    $pyVer = (& $pyBin --version 2>&1)
    Write-Ok "Found: $pyBin  ($pyVer)"

    $ready = Ensure-PipAndDnsPython -PythonBin $pyBin
    if (-not $ready) { return }

    $scriptPath = Join-Path $PSScriptRoot "scripts\collect_dns_profile.py"
    if (-not (Test-Path $scriptPath)) {
        Write-Err "Helper script not found: $scriptPath"
        return
    }

    $domain = Read-Host "`n  Enter Target Domain (e.g., github.com)"
    if ([string]::IsNullOrWhiteSpace($domain)) { return }

    Write-Info "Querying DNS records for: $domain"
    try {
        $rawJson = & $pyBin $scriptPath --target $domain 2>&1
        $result  = $rawJson | ConvertFrom-Json

        if ($result.error) { Write-Err "DNS query error: $($result.error)"; return }

        $found = $false
        foreach ($type in 'A', 'AAAA', 'MX', 'TXT') {
            $records = $result.$type
            if ($records -and $records.Count -gt 0) {
                $found = $true
                Write-Host "`n  >>> $type RECORDS" -ForegroundColor DarkCyan
                foreach ($record in $records) { Write-Host "      $record" -ForegroundColor White }
            }
        }
        if (-not $found) { Write-Warn "No DNS records returned for: $domain" }
    } catch { Write-Err "Execution failed: $_" }
}

# ═══════════════════════════════════════════════════════════════════
#  SYSTEM REPAIR
# ═══════════════════════════════════════════════════════════════════

function Repair-Network {
    Write-Section "Network Stack Repair"
    if (-not (Test-IsAdmin)) {
        Write-Err "Administrator rights required to reset TCP/IP and Winsock."
        return
    }

    Write-Warn "This will reset all network adapters, clear DNS, and drop connections."
    $confirm = Read-Host "  Continue? [Y/N]"
    if ($confirm -notmatch '^[Yy]') { return }

    Write-Info "Flushing DNS Cache..."
    Clear-DnsClientCache
    ipconfig /flushdns | Out-Null

    Write-Info "Releasing and Renewing IP..."
    ipconfig /release | Out-Null
    ipconfig /renew | Out-Null
    ipconfig /registerdns | Out-Null

    Write-Info "Resetting Winsock and TCP/IP Stack..."
    netsh winsock reset | Out-Null
    netsh int ip reset | Out-Null

    Write-Ok "Network reset complete."
    Write-Warn "A SYSTEM REBOOT IS HIGHLY RECOMMENDED."
}

# ═══════════════════════════════════════════════════════════════════
#  SPEEDTEST 
# ═══════════════════════════════════════════════════════════════════

function Find-SpeedtestBinary {
    foreach ($name in @('speedtest','speedtest.exe')) {
        $c = Get-Command $name -ErrorAction SilentlyContinue
        if ($c) { return $c.Source }
    }
    $candidates = @("$env:ProgramFiles\Ookla\Speedtest CLI\speedtest.exe", "C:\ProgramData\chocolatey\bin\speedtest.exe", "$env:USERPROFILE\scoop\shims\speedtest.exe", "$env:LOCALAPPDATA\Microsoft\WinGet\Links\speedtest.exe")
    foreach ($p in $candidates) { if (Test-Path $p) { return $p } }
    return $null
}

function Invoke-Speedtest {
    Write-Section "Throughput Test (Ookla)"
    $bin = Find-SpeedtestBinary
    if (-not $bin) { Write-Err "Speedtest CLI not found. Please install via Winget/Choco."; return }
    Write-Info "Executing... (Auto-accepting EULA)"
    & $bin --accept-license --accept-gdpr --progress=yes
}

# ═══════════════════════════════════════════════════════════════════
#  FULL BUNDLE EXPORT (PLAINTEXT)
# ═══════════════════════════════════════════════════════════════════

function Export-DiagnosticBundle {
    Write-Section "Full Diagnostic Bundle Generator (TXT)"
    
    # Use script root, fallback to current directory if pasted into CLI
    $outputDir = if ($PSScriptRoot) { $PSScriptRoot } else { $PWD }
    $stamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
    $logPath = Join-Path $outputDir "NDT_Diagnostic_$stamp.txt"

    Write-Info "Gathering telemetry... Do not close the window."
    
    # Initialize Log
    "=== NDT DIAGNOSTIC BUNDLE ===" | Out-File -FilePath $logPath -Encoding utf8
    "Generated: $(Get-Date)" | Out-File -FilePath $logPath -Encoding utf8 -Append
    "Host: $env:COMPUTERNAME" | Out-File -FilePath $logPath -Encoding utf8 -Append
    "----------------------------------------" | Out-File -FilePath $logPath -Encoding utf8 -Append

    Write-Host "  [>] Appending IP Configuration..." -ForegroundColor DarkGray
    "`n=== IPCONFIG ===" | Out-File -FilePath $logPath -Encoding utf8 -Append
    ipconfig /all | Out-File -FilePath $logPath -Encoding utf8 -Append

    Write-Host "  [>] Appending Routing Table..." -ForegroundColor DarkGray
    "`n=== ROUTE TABLE ===" | Out-File -FilePath $logPath -Encoding utf8 -Append
    route print | Out-File -FilePath $logPath -Encoding utf8 -Append

    Write-Host "  [>] Appending ARP Table..." -ForegroundColor DarkGray
    "`n=== ARP TABLE ===" | Out-File -FilePath $logPath -Encoding utf8 -Append
    arp -a | Out-File -FilePath $logPath -Encoding utf8 -Append

    Write-Host "  [>] Appending Network Connections..." -ForegroundColor DarkGray
    "`n=== NETSTAT ===" | Out-File -FilePath $logPath -Encoding utf8 -Append
    netstat -ano | Out-File -FilePath $logPath -Encoding utf8 -Append

    Write-Host "  [>] Appending System Proxy Status..." -ForegroundColor DarkGray
    "`n=== PROXY STATUS ===" | Out-File -FilePath $logPath -Encoding utf8 -Append
    netsh winhttp show proxy | Out-File -FilePath $logPath -Encoding utf8 -Append
    
    $regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
    $proxyEnable = (Get-ItemProperty -Path $regPath -Name ProxyEnable -ErrorAction SilentlyContinue).ProxyEnable
    "Registry ProxyEnable: $proxyEnable" | Out-File -FilePath $logPath -Encoding utf8 -Append
    $proxyServer = (Get-ItemProperty -Path $regPath -Name ProxyServer -ErrorAction SilentlyContinue).ProxyServer
    "Registry ProxyServer: $proxyServer" | Out-File -FilePath $logPath -Encoding utf8 -Append

    Write-Host "  [>] Fetching External IP..." -ForegroundColor DarkGray
    $extIP = $null
    foreach ($svc in @('https://ipinfo.io/ip','https://api.ipify.org')) {
        try {
            $r = (Invoke-RestMethod -Uri $svc -TimeoutSec 5 -UseBasicParsing).Trim()
            if ($r -match '^\d{1,3}(\.\d{1,3}){3}$') { $extIP = $r; break }
        } catch {}
    }
    if ($extIP) { 
        "`n=== EXTERNAL IP ===" | Out-File -FilePath $logPath -Encoding utf8 -Append
        "External IP: $extIP" | Out-File -FilePath $logPath -Encoding utf8 -Append 
    }
    
    $bin = Find-SpeedtestBinary
    if ($bin) {
        Write-Host "  [>] Running Speedtest (This will take ~30s)..." -ForegroundColor DarkGray
        "`n=== SPEEDTEST ===" | Out-File -FilePath $logPath -Encoding utf8 -Append
        & $bin --accept-license --accept-gdpr --format=text | Out-File -FilePath $logPath -Encoding utf8 -Append
    }

    Write-Host ""
    Write-Ok "Plaintext Diagnostic Bundle safely saved to:"
    Write-Host "      $logPath" -ForegroundColor Cyan
}

# ═══════════════════════════════════════════════════════════════════
#  MENU
# ═══════════════════════════════════════════════════════════════════

function Show-Menu {
    Write-Host "  ┌────────────────────────────────────────────────────────┐" -ForegroundColor DarkCyan
    Write-Host "  │  1  Local Network & External IP                        │" -ForegroundColor White
    Write-Host "  │  2  Internet Reachability (Gateway & DNS Check)        │" -ForegroundColor White
    Write-Host "  │  3  Active Listening Ports (TCP & UDP)                 │" -ForegroundColor White
    Write-Host "  │  4  LAN Discovery (ARP Table)                          │" -ForegroundColor White
    Write-Host "  │  5  DNS Resolver Benchmark                             │" -ForegroundColor White
    Write-Host "  │  6  Traceroute                                         │" -ForegroundColor White
    Write-Host "  │  7  Run Speedtest CLI                                  │" -ForegroundColor White
    Write-Host "  ├────────────────────────────────────────────────────────┤" -ForegroundColor DarkCyan
    Write-Host "  │  8  Wake-on-LAN (WOL) Broadcaster                      │" -ForegroundColor DarkYellow
    Write-Host "  │  9  Network Stack Repair (Reset & Flush)               │" -ForegroundColor Red
    Write-Host "  │ 10  DNS OSINT Recon Profile                            │" -ForegroundColor DarkYellow
    Write-Host "  │ 11  Proxy Verifier                                     │" -ForegroundColor DarkYellow
    Write-Host "  ├────────────────────────────────────────────────────────┤" -ForegroundColor DarkCyan
    Write-Host "  │  0  Generate Full Diagnostic Bundle (.TXT Log)         │" -ForegroundColor Cyan
    Write-Host "  │  Q  Quit NDT                                           │" -ForegroundColor DarkGray
    Write-Host "  └────────────────────────────────────────────────────────┘" -ForegroundColor DarkCyan
    Write-Host ""
    Write-Host "  ›  " -NoNewline -ForegroundColor Cyan
}

if ($ProxyCheck) {
    $passed = Get-SystemProxyStatus
    if ($passed) { exit 0 }
    exit 1
}

do {
    Write-Header
    Show-Menu
    $choice = (Read-Host).Trim().ToUpper()
    Write-Header

    switch ($choice) {
        '1'  { Get-LocalIP; $null = Get-ExternalIP }
        '2'  { Test-NetworkHealth }
        '3'  { Get-ListeningPorts }
        '4'  { Get-LanDiscovery }
        '5'  { Invoke-DnsBenchmark }
        '6'  { Invoke-TracerouteTask }
        '7'  { Invoke-Speedtest }
        '8'  { Send-WOL }
        '9'  { Repair-Network }
        '10' { Get-NDTDNSProfile }
        '11' { Get-SystemProxyStatus }
        '0'  { Export-DiagnosticBundle }
        'Q'  { break }
        default { Write-Host "  [?] Invalid selection." -ForegroundColor DarkYellow }
    }

    if ($choice -ne 'Q') { Pause-Return }

} while ($choice -ne 'Q')

Write-Host "`n  Session Terminated.`n" -ForegroundColor DarkGray