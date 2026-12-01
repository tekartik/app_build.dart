# tekartik_app_build_demo_flutter_app

A new Flutter project.

## Build and serve the web app

The `tool` folder holds the app_build entry points. `_no_wasm` marks the non
default choices, for the build (javascript instead of wasm) and for the hosting
config (`deploy/firebase_no_wasm`, without the cross origin isolation headers,
instead of `deploy/firebase`):

- `dart run tool/app_build_serve_dhttpd.dart`: wasm build, served by dhttpd
- `dart run tool/app_build_no_wasm_serve_dhttpd.dart`: js build, served by dhttpd
- `dart run tool/app_build_serve_firebase.dart`: wasm build on the wasm hosting config
- `dart run tool/app_build_serve_firebase_no_wasm.dart`: wasm build on the no wasm hosting config
- `dart run tool/app_build_no_wasm_serve_firebase.dart`: js build on the wasm hosting config
- `dart run tool/app_build_no_wasm_serve_firebase_no_wasm.dart`: js build on the no wasm hosting config
- `dart run tool/fbm_build_menu.dart`: interactive web build menu
- `dart run tool/ffbm_build_menu.dart`: interactive firebase build/deploy menu

dhttpd always serves the cross origin isolation headers, so it has no hosting
variant.

The home page displays `debugEnvMap` so the build mode (debug/release) and
compilation target (js/wasm) can be checked at runtime.

## Desktop release

`dart run tool/desktop_release.dart` builds the app for the desktop of the
machine and packages it in `build/desktop_release/`, with
`tekartik_flutter_build`: on Windows the app folder (the Visual C++
runtime next to it), its `.zip` and its Inno Setup 7 installer; on Linux
its `.tar.gz` (with `install.sh`) and `.deb`; on macOS a `.zip` of the
`.app` and a `.dmg`. The `windows/`, `linux/` and `macos/` folders are
generated when missing (`flutter create`): the example ignores them.
`--no-build` packages the last build.

`--check` then installs what was made, starts the app for 10 s and removes
it: on Windows the installer, silently, for the user, in a temp folder
(its uninstall and start menu entries checked, nothing left after its
uninstaller); on Linux the `.deb` (`sudo apt-get`, the app under
`xvfb-run`); on macOS the `.zip` unzipped in a temp folder (its app
started) and the `.dmg` mounted (its app and its link to `/Applications`).
Meant for CI, on a machine where the demo is not installed.

The workflow `.github/workflows/demo_desktop_build.yml` of this
repository runs it on GitHub's Windows, Linux and macOS runners (by hand,
and monthly). The files made are the artifacts of the run, to check them:
at the bottom of its page (for a signed in GitHub user), deleted after 3
days (the `retention-days` input). Nothing is published: when the secret
`DESKTOP_PUBLISH` is defined, a last step runs `dart run
tekartik_flutter_build:desktop_publish`, which only lists the files a
publication would take (in the log and the summary of the run).

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
