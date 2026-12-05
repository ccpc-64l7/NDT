# Security

NDT is a local diagnostic menu. It can reset the network stack and write a text log of the machine. Report a vulnerability in private.

## Supported versions

| Version | Supported |
| --- | --- |
| 2.0 | Yes |
| 000.172 beta and older | No |

Security fixes go to the `NDT` branch and to a new release when the script itself changes. PowerShell 5.1 and PowerShell 7 on Windows 10 and Windows 11 are the hosts we test.

## Reporting

Do not open a public GitHub issue for a vulnerability.

Email NDTsoftware@ccpcrepair.com with:

* The NDT version and the SHA-256 of `NDT.ps1`, if you have them.
* What goes wrong, and the smallest steps that show it.
* Logs with addresses, names, and credentials removed.

We will answer and coordinate a fix. After the fix is in a release, we will credit you in the release notes if you want credit.

The current 2.0 file report is linked from `README.md`. A VirusTotal result is not a promise that the script is safe.
