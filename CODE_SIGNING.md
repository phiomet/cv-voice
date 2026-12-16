# Code signing policy

Free code signing provided by [SignPath.io](https://about.signpath.io), certificate by
[SignPath Foundation](https://signpath.org).

## What is signed

Only the Windows TeamSpeak 3 plugin `cv_voice_win64.dll` from the GitHub releases of this repository.
It is built from the tagged source in this repository by the GitHub Actions workflow
[`.github/workflows/plugin.yml`](.github/workflows/plugin.yml); nothing built elsewhere is signed.

## Team roles

| Role | Members |
|---|---|
| Committers and reviewers | [phiomet](https://github.com/phiomet) |
| Approvers | [phiomet](https://github.com/phiomet) |

Every signing request is approved manually by an approver. All team members use multi-factor
authentication for GitHub and SignPath.

## Privacy policy

This program will not transfer any information to other networked systems unless specifically requested
by the user or the person installing or operating it.

The plugin only opens a local WebSocket on `127.0.0.1:38110` for the FiveM resource running on the same
computer. It sends nothing to the internet itself; voice data is handled by TeamSpeak as usual.

## Third-party components

- [nlohmann/json](https://github.com/nlohmann/json), MIT license, downloaded at build time.
- [TeamSpeak 3 Client Plugin SDK](https://github.com/TeamSpeak-Systems/ts3client-pluginsdk) headers,
  downloaded at build time and not part of this repository. They describe the plugin interface of the
  TeamSpeak client; no TeamSpeak code is linked into the plugin.
