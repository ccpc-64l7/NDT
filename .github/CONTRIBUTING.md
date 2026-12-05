# Contributing to NDT

NDT 2.0 is a Windows network menu in `NDT.ps1`. Small Python helpers live in `scripts/`. Pull requests and issues are welcome. Read the [Code of Conduct](CODE_OF_CONDUCT.md) before you post.

## What belongs here

* A bug in a menu item, including item 11, the proxy verifier.
* A repair or diagnostic that a technician can run on a machine they administer.
* A correction to the readme, the release hash, or these docs.

Do not send secrets, customer dumps, or a raw diagnostic bundle. Use private addresses such as `192.168.0.1` or `10.0.0.1` in examples.

## Run it

PowerShell 5.1 and PowerShell 7 both work on Windows 10 and Windows 11.

```powershell
.\NDT.ps1
.\NDT.ps1 -ProxyCheck
```

`-ProxyCheck` exits 0 when `https://example.com/` returns HTTP 200 and the Example Domain page. It exits 1 otherwise.

## Pull request

1. Fork the repository and branch from `NDT`.
2. Change `NDT.ps1` for menu behavior. Put a helper script under `scripts/` when PowerShell is the wrong tool.
3. Test the menu item you touched, or run `.\NDT.ps1 -ProxyCheck` if you touched the proxy check.
4. Confirm the commit has no `.log`, `.zip` bundle, or API key.
5. Open the pull request against `NDT`. Say what changed, why, and how you tested it.

If you change `NDT.ps1` for a release, update the SHA-256 line in `README.md` with `python scripts/update_release_hash.py`. Do not commit a hash for a file you did not just hash.
