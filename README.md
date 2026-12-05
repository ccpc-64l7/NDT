# NDT 2.0
# Network Diagnostics Toolkit

> Version 2.0. Menu item 11 checks the configured proxy and the page that comes back.

<img width="968" height="513" alt="{E8614005-B8D2-4813-B1D9-B8F7ABCB3181}" src="https://github.com/user-attachments/assets/66cd3d7b-d8a1-42a0-bb41-59c4b5b2b10d" />

Network Diagnostics Toolkit (NDT) is an interactive PowerShell menu for system administrators, homelabbers, and field technicians. It gathers the usual Windows network checks into one CLI.

## Features

* **IP and route:** Local addresses, the default gateway, DNS resolvers, and the external address.
* **Reachability:** Gateway, external ICMP, and HTTPS/DNS, so a break in the path is obvious.
* **Ports and LAN:** Listening TCP and UDP ports with the owning process, and the ARP table.
* **Repair:** Flushes DNS, renews the address, and resets Winsock and the TCP/IP stack. This needs an administrator.
* **Diagnostic bundle:** Writes a text log of `ipconfig`, `netstat`, `arp`, the route table, and a speedtest result.
* **Speedtest:** Finds the Ookla CLI, or installs it with winget, Chocolatey, or Scoop, and runs it.
* **DNS and traceroute:** Compares public resolvers and traces a path.
* **Wake-on-LAN:** Sends a magic packet.
* **Proxy verifier:** Shows WinHTTP, the user proxy, and `HTTP_PROXY` / `HTTPS_PROXY`. It then requests `https://example.com/` through the active proxy. A pass is HTTP 200 and a body that contains `Example Domain`. Stored proxy passwords are not read or sent. A PAC script is reported and is not executed.

## Usage

```powershell
.\NDT.ps1
.\NDT.ps1 -ProxyCheck
```

Menu item 11 runs the proxy check and returns to the menu. `-ProxyCheck` runs it once and exits. Exit code 0 means the probe page came back as expected. Exit code 1 means it did not.

PowerShell 5.1 and PowerShell 7 both run this script on Windows 10 and Windows 11.

## Release check

Official SHA-256 Hash: `23dd4c6547f6a9a10d15afaed20fe237491b5cb76c4da58266574df085b0b220`

```powershell
Get-FileHash .\NDT.ps1 -Algorithm SHA256
```

VirusTotal finished the file report with 0 malicious and 0 suspicious. 62 engines returned undetected, and 11 did not support this file type.

https://www.virustotal.com/gui/file/23dd4c6547f6a9a10d15afaed20fe237491b5cb76c4da58266574df085b0b220
