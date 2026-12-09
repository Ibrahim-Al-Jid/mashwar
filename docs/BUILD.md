# Build and toolchain

What the build environment is, what was installed to it, and the exact commands that
produce an APK. Everything below was run, not assumed.

## What is installed

| Piece | Version | Where |
|---|---|---|
| Godot | 4.7.2 stable, official linux.x86_64 | `~/tools/godot/` |
| JDK | Temurin 17.0.21+2 | `~/tools/jdk-17.0.21.1+2/` |
| Android SDK | command-line tools, platform-tools, build-tools 36.0.0, platform android-36 | `~/tools/android-sdk/` |
| Export templates | 4.7.2.stable (android_debug.apk, android_release.apk) | `~/.local/share/godot/export_templates/4.7.2.stable/` |
| Signing key | local release keystore, not in the repo | `~/keys/mashwar-release.keystore` |

The machine is a single core container with 2 GB of RAM. It builds fine; it cannot run an
Android emulator (no KVM, no device attached).

## One-time setup, as performed

```bash
# Godot and its Android export templates
curl -L -o godot.zip https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip
unzip -q godot.zip -d ~/tools/godot
curl -L -o templates.tpz https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz
unzip -q templates.tpz -d /tmp/tpl
mkdir -p ~/.local/share/godot/export_templates/4.7.2.stable
cp /tmp/tpl/templates/* ~/.local/share/godot/export_templates/4.7.2.stable/

# JDK 17
curl -L -o jdk17.tar.gz "https://api.adoptium.net/v3/binary/latest/17/ga/linux/x64/jdk/hotspot/normal/eclipse"
tar xzf jdk17.tar.gz -C ~/tools

# Android SDK
curl -L -o cmdline-tools.zip https://dl.google.com/android/repository/commandlinetools-linux-13114758_latest.zip
unzip -q cmdline-tools.zip -d /tmp/cmdtools
mkdir -p ~/tools/android-sdk/cmdline-tools
mv /tmp/cmdtools/cmdline-tools ~/tools/android-sdk/cmdline-tools/latest
yes | ~/tools/android-sdk/cmdline-tools/latest/bin/sdkmanager --sdk_root=$HOME/tools/android-sdk --licenses
~/tools/android-sdk/cmdline-tools/latest/bin/sdkmanager --sdk_root=$HOME/tools/android-sdk \
  "platform-tools" "build-tools;36.0.0" "platforms;android-36"

# Debug keystore for Godot's editor settings, and a release keystore for shipping builds
keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android \
  -keystore ~/.local/share/godot/keystores/debug.keystore -storepass android \
  -dname "CN=Android Debug,O=Android,C=US" -validity 9999 -deststoretype pkcs12
keytool -keyalg RSA -keysize 2048 -genkeypair -alias mashwar -keystore ~/keys/mashwar-release.keystore \
  -storepass "$(cat ~/keys/mashwar-release.pass)" -keypass "$(cat ~/keys/mashwar-release.pass)" \
  -dname "CN=Mashwar, OU=Games, O=Ibrahim-Al-Jid, L=Cairo, C=EG" -validity 10950 -deststoretype pkcs12
```

Godot needs to be told where the SDK and JDK are, in
`~/.config/godot/editor_settings-4.7.tres`:

```
export/android/java_sdk_path = "/home/sandbox/tools/jdk-17.0.21.1+2"
export/android/android_sdk_path = "/home/sandbox/tools/android-sdk"
```

## Exporting an APK

```bash
export JAVA_HOME=$HOME/tools/jdk-17.0.21.1+2
export ANDROID_HOME=$HOME/tools/android-sdk
~/tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . \
  --export-release "Android" build/mashwar.apk
```

Two things that stop an export until they are set, both found by running it:

1. Project settings need `rendering/textures/vram_compression/import_etc2_astc=true`, or
   Godot refuses with "ETC2/ASTC texture compression is required for Android export".
2. A release build needs a keystore. Without one Godot writes an unsigned APK and then
   reports the export as failed.

`scripts/build_android.sh` (added in phase 1.1) wraps this, fills the keystore into a
temporary copy of `export_presets.cfg`, exports, then verifies.

## Verifying a build

```bash
$ANDROID_HOME/build-tools/36.0.0/apksigner verify --print-certs build/mashwar.apk
$ANDROID_HOME/build-tools/36.0.0/aapt2 dump badging build/mashwar.apk
```

## Probe result, 8 Dec 2026

A bare Godot project was exported with this toolchain to prove the pipeline before any
game code exists:

- APK written, 26.4 MB.
- `apksigner verify` passed. Signer: `CN=Mashwar, OU=Games, O=Ibrahim-Al-Jid, L=Cairo, C=EG`.
- `aapt2 dump badging`: package `com.ibrahim.probe`, versionCode 1, minSdk 24,
  targetSdk 36, compileSdk 36, and no `uses-permission` lines at all.

So an APK can be produced and verified here. What cannot happen here is running it: no
Android device and no usable emulator on a single core with no KVM. Feel and frame rate
are measured on the owner's phone.

## Version numbers

The version follows the phase: phase 1 is 0.1.x, phase 2 is 0.2.x, up to 0.10.x for phase
10. The patch number is for fixes shipped inside a phase and never adds a feature. The
versionCode goes up by one on every release so a new build installs over the old one. Every
release is tagged `v0.<phase>.<patch>`, titled with the phase, and its body says what a
player would notice or what was fixed, not what commits landed.

## One command build

```bash
./scripts/build_android.sh
```

It imports, exports a release APK, aligns it, signs it, verifies the signature, and dumps the
manifest. It fails if the APK declares any permission at all, because this game declares none.

Signing material is never in this repo. The script reads the keystore and its password file
from outside the working tree (`MASHWAR_KEYSTORE`, `MASHWAR_KEYSTORE_PASS_FILE`, and
`MASHWAR_KEY_ALIAS` override the defaults). The exported APK lands in `build/`, which is
gitignored.

Last verified build: `com.ibrahimaljid.mashwar`, version 0.1.0, minSdk 24, targetSdk 36,
arm64-v8a, 0 permissions declared, signed and `apksigner verify` clean.

## Phase 1 gate build

Built on the development machine, signed with the release key, and verified with
`apksigner verify` and `aapt2 dump badging`.

| | |
| --- | --- |
| Package | `com.ibrahimaljid.mashwar` |
| Version | 0.1.0 (versionCode 1) |
| minSdk / targetSdk | 24 / 36 |
| ABI | arm64-v8a |
| Permissions declared | 0 |
| Size | 26M (26462365 bytes) |
| SHA-256 | `4da14b6a5d6050a4f4ecbed8b637ea96e97f206dd0e583291ad30554a555f74b` |

Not verified here: that it installs and runs. There is no Android device and no emulator on
this machine, so the install, the frame rate and the feel are the owner's check. The export
also logs one warning about a missing adaptive icon (`mipmap-anydpi-v26/themed_icon.xml`);
the app falls back to the plain icon and the icon pass is in phase 8.

### What the headless suite covers before the APK is built

`./tests/run_all.sh` runs the city generator and router checks, the job loop checks, the save
checks, the vehicle checks, and a smoke run of the real scene that accepts a job, drives to
the pickup, loads, delivers, is paid, and saves.

## v0.1.1 — phase 1 with the audit fixes

Same build and signing flow, versionCode 2 so it installs over v0.1.0.

| | |
| --- | --- |
| Version | 0.1.1 (versionCode 2) |
| Permissions declared | 0 |
| ABI | arm64-v8a |
| Size | 26,466,614 bytes |
| SHA-256 | `da0823c81c574d9511127e98caca1f635fb201d2961f3e94aaa04b5ceb4a2779` |

What changed: the save is verified before it replaces a good one; the chase camera stops
short of walls; a second job can no longer replace the one in hand; the job clock freezing
in the background is now a decision rather than an accident; two fingers on one button no
longer cancel each other; money is grouped in the HUD.

## v0.2.0 — phase 2, three vehicles and cargo

Same build and signing flow, versionCode 3 so it installs over v0.1.1.

| | |
| --- | --- |
| Version | 0.2.0 (versionCode 3) |
| Permissions declared | 0 |
| ABI | arm64-v8a |
| Size | 26,492,631 bytes |
| SHA-256 | `7b03bbe8ff9331d41637a297624b08345e84ed77961a8b9542a780c3ab64afef` |

What changed for a player: three vehicles to choose from at the garage (G), each with its
own speed, tank, cargo space and appetite for a narrow street; a fuel tank that drains as
you drive, refilled by holding E at a petrol station; cargo with weight and condition, so a
full load lengthens braking and a crash can bruise fragile goods; body damage that bends
the vehicle and shows a repair quote once it is hurt; and a status line with fuel, body and
cargo condition.

Fixed since v0.1.1: a job could be offered that the vehicle had no room for (a motorcycle
offered a two-slot load), which left an offer that would not go away; and a vehicle could
be pushed under the road, where the whole world sat above the camera, with the bad height
saved so every later launch started underground.

Gate evidence: one job driven end to end in all three vehicles; 0 to 40 km/h and braking
within the spec table's tolerance for each; the microbus refuses routes narrower than its
body; the same crash costs three different amounts. Not verified here: that it installs and
runs on a phone, and the frame rate and feel are still the owner's check.

## Exporting a phase 3 build, 9 December 2026

The version follows the phase, and versionCode goes up by one on every release so a new build
installs over the old one. Phase 3 is `0.3.0` with versionCode 4, set in `export_presets.cfg`
(`version/name`, `version/code`).

```bash
scripts/build_android.sh
```

One trap, found by running this release: a headless `--export-debug` writes an APK with no
signature at all and Godot still reports the export as done. `apksigner verify` on that file says
"DOES NOT VERIFY, Missing META-INF/MANIFEST.MF", and an unsigned APK installs nowhere. Signing is
not implied by the export: run the script, which signs with `~/keys/mashwar-release.keystore` using
build-tools 36.0.0 and then verifies what it signed. A debug-signed APK is not a substitute either,
because it will not install over a release-signed one: the signature has to match the build already
on the phone.

| Piece | Value |
|---|---|
| Version | 0.3.0 (versionCode 4) |
| Signed by | `CN=Mashwar, OU=Games, O=Ibrahim-Al-Jid, L=Cairo, C=EG` |
| Toolchain | Godot 4.7.2 stable, build-tools 36.0.0, JDK 17.0.21+2 |

The artifact's size and sha256 belong on the release page rather than here, because they change
with every build of the same tree.
