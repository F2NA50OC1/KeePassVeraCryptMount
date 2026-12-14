# Security policy

## Supported versions

| Version | Supported |
|---|---|
| 2.0.1 (standard and update-check build) | yes |
| 2.0.0 | no — update to 2.0.1 (after a mount by the plugin, VeraCrypt's Secure Desktop setting was not applied to later mounts; see [CHANGELOG.md](CHANGELOG.md)) |
| 1.0.7 and older (original project) | no — does not load in KeePass 2.62, see [CHANGELOG.md](CHANGELOG.md) |

## Update checks

Only the update-check build makes KeePass contact GitHub (`raw.githubusercontent.com`)
during update checks; the standard build gives KeePass no address. What the request
reveals and how far the version file can be trusted:
[security review](SECURITY-REVIEW.md#update-check-build).

## Reporting a vulnerability

Please report security problems privately, through this repository's **Security → Report a
vulnerability** page (GitHub private vulnerability reporting), not in a public issue.

Describe the steps taken, what happened and which versions of KeePass, VeraCrypt, Windows /
Linux and the plugin (standard or update-check build) were used. **Never include real
passwords, key files or database files** — a test database and a test volume are enough to
show a problem.

Examples of what is in scope:

* the password (or any part of it) typed into a window other than VeraCrypt's password window,
  apart from the known focus-change case described under
  [remaining risks](SECURITY-REVIEW.md#remaining-risks);
* a value stored in an entry that adds options to VeraCrypt's command line, or reaches it unchecked;
* a secret ending up on a command line, in a log or in KeePass' configuration file;
* KeePass settings changed by the plugin that are not restored;
* any network request caused by the standard build, or by the update-check build other than
  KeePass reading [version-info.txt](../version-info.txt) during an update check;
* a release file that differs from what `tools/build.sh` produces from the tagged source (for the
  `.plgx`, and the ZIP that contains one: a difference in the files stored inside; the package
  ID, file order and compression can differ between builds).

Out of scope here (please report to the right project): problems in KeePass itself
(https://keepass.info) or VeraCrypt itself (https://veracrypt.io), and attacks that need
malware already running under the same user account (it can read keystrokes and KeePass' memory).

## Password entry

[Auto-Type checks](../README.md#auto-type-and-focus-changes) reduce the risk of typing
into the wrong window. Focus can change after a check and before delivery. If any
input reaches an unexpected destination, stop, check what was exposed and report the
circumstances privately using only synthetic examples.

On Windows, unchecking Auto-Type leaves the plugin prompt on the regular desktop.
For Secure Desktop, enable "Use Secure Desktop for password entry" in VeraCrypt and start
the mount directly there. The security review describes
[both launch orders](SECURITY-REVIEW.md#why-the-launch-order-mattered) and the
[remaining risks](SECURITY-REVIEW.md#remaining-risks).
