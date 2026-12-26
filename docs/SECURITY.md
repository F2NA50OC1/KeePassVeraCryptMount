# Security policy

## Supported versions

| Version | Supported | Known problem |
|---|---|---|
| 2.0.2 (standard and update-check build) | yes | |
| 2.0.1 | no | Linux: types into VeraCrypt's messages, for example if the volume is already mounted |
| 2.0.0 | no | As 2.0.1. Windows: after a mount by the plugin, VeraCrypt does not apply its Secure Desktop setting to later mounts |
| 1.0.7 and older (original project) | no | Does not load in KeePass 2.62 |

Details: [changelog](/docs/CHANGELOG.md).

## Reporting a vulnerability

Please report security problems privately, with GitHub's form
[Report a vulnerability](https://github.com/F2NA50OC1/KeePassVeraCryptMount/security/advisories/new),
not in a public issue.

Describe the steps, the result, and the versions of the operating system, KeePass, VeraCrypt and the
plugin (standard or update-check build). **Never include real passwords, key files or databases.**
A test database and a test volume are enough to show a problem.

In scope, for example:

* any part of the password typed into a window other than VeraCrypt's password window, except for
  the known focus change under [remaining risks](/docs/SECURITY-REVIEW.md#remaining-risks);
* a value stored in an entry that adds options to VeraCrypt's command line or reaches it unchecked;
* a secret on a command line, in a log or in KeePass' configuration file;
* KeePass settings changed by the plugin that are not restored;
* a network request caused by the standard build, or by the update-check build other than KeePass
  reading [version-info.txt](/version-info.txt) during an update check;
* a release file that differs from a build of the tagged source
  ([how to compare](/README.md#build-and-verify)).

Out of scope: problems in KeePass or VeraCrypt themselves (please report them to
[KeePass](https://keepass.info) or [VeraCrypt](https://veracrypt.io)), and attacks by malware that
already runs under the same user account. It can read keystrokes and KeePass' memory.

## Update checks

Only the update-check build makes KeePass contact GitHub (`raw.githubusercontent.com`) during its
update checks. The standard build gives KeePass no address. The
[security notes](/docs/SECURITY-REVIEW.md#update-check-build) describe what a request reveals.
