# Build, releases and traps

What the build environment is, what was installed to it, the exact commands that produce an APK,
the rule the version numbers follow, every release so far, and the traps that cost a run.
Everything below was run, not assumed.

## What is installed

| Piece | Version | Where |
|---|---|---|
| Godot | 4.7.2 stable, official linux.x86_64 | `~/tools/godot/` |
| JDK | Temurin 17.0.21+2 | `~/tools/jdk-17.0.21.1+2/` |
| Android SDK | command-line tools, platform-tools, build-tools 36.0.0, platform android-36 | `~/tools/android-sdk/` |
| Export templates | 4.7.2.stable (android_debug.apk, android_release.apk) | `~/.local/share/godot/export_templates/4.7.2.stable/` |
| Signing key | 0.8.0 release keystore, PKCS12, not in the repo | `~/keys/mashwar-release-0.8.0.keystore` |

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

`scripts/build_android.sh` wraps this, fills the keystore into a temporary copy of
`export_presets.cfg`, exports, then verifies.

## Verifying a build

```bash
$ANDROID_HOME/build-tools/36.0.0/apksigner verify --print-certs build/mashwar.apk
$ANDROID_HOME/build-tools/36.0.0/aapt2 dump badging build/mashwar.apk
```

Every build is checked this way before it is published: the signature verifies, the manifest
declares no permission at all, and the package, version, minimum and target SDK and the ABI are
read off the APK rather than off the project file. The one thing this machine cannot check is that
the APK installs and runs: there is no device and no usable emulator here, so the install, the
frame rate and the feel are the owner's.

## Probe result, 8 Dec 2026

A bare Godot project was exported with this toolchain to prove the pipeline before any game code
existed:

- APK written, 26.4 MB.
- `apksigner verify` passed. Signer: `CN=Mashwar, OU=Games, O=Ibrahim-Al-Jid, L=Cairo, C=EG`.
- `aapt2 dump badging`: package `com.ibrahim.probe`, versionCode 1, minSdk 24,
  targetSdk 36, compileSdk 36, and no `uses-permission` lines at all.

## The version rule

- **The minor number is the highest phase the release closes.** 0.4.0 closed phases 1 to 4; 0.6.0
  closed phases 5 and 6; 0.8.0 closes 7 and 8. A build from the middle of a phase is not released.
- **The patch number is for fixes inside a phase**, and never adds a feature: 0.1.1 was phase 1
  with the audit fixes.
- **versionCode goes up on every release** so a new build installs over the one before it. One
  exception is recorded rather than tidied away: the 0.3.0 pre-release and 0.4.0 both shipped
  code 4, because 0.4.0 re-cut the same tree as a full release. From 0.6.0 the code is the phase
  number.
- **Every release is tagged**, and its body says what a player would notice or what was fixed, in
  plain language, not a changelog of commits. The 0.3.0 tag was named `v0.3.0-phase3`; from 0.4.0
  the tag is the version.

The version is set in `export_presets.cfg` (`version/name`, `version/code`), so the APK, the tag
and the release page agree without anyone typing the number twice.

## Releases

| Version | Code | Date | Phase closed | Tag commit |
|---|---|---|---|---|
| 0.1.0 | 1 | 8 Dec 2026 | 1 | `37f18ee` |
| 0.1.1 | 2 | 8 Dec 2026 | 1, with the audit fixes | `053d54e` |
| 0.2.0 | 3 | 8 Dec 2026 | 2 | `f4f7302` |
| 0.3.0 | 4 | 9 Dec 2026 | 3, as a pre-release | `ccef530` |
| 0.4.0 | 4 | 18 Dec 2026 | 1 to 4 | `9b48910` |
| 0.5.0 | 5 | 19 Dec 2026 | 5 and 6, published and withdrawn | `0828e04` |
| 0.6.0 | 6 | 19 Dec 2026 | 5 and 6 | `ecc81de` |
| 0.8.0 | 8 | 19 Dec 2026 | 7 and 8 | `aac3dcd` |

**0.8.0 is cut.** The number and the code are in the preset, so the APK, the tag and the release
page agree without anyone typing the number twice. It is signed with a new key (see below), so it
does not install over 0.6.0.

The remote carries two tags, `v0.4.0` and `v0.6.0`. The earlier releases remain on the releases
page, which names the commit each one was cut from.

**0.5.0 was published and then withdrawn.** It closed the same two phases as 0.6.0 and was cut
before the number was corrected: the release that closes phases 5 and 6 is 0.6.0, and the
withdrawn one was deleted rather than left as a second page for the same tree. Nothing was sent to
anyone between the two.

**What each release contains, in one line.** 0.1.0: one Ain Shams block-out, a tuk-tuk, one job at
a time, HUD, pause, a save that survives a kill, and a suite; buildings and vehicle are placeholder
volumes. 0.1.1: the five defects the tests could not see, fixed. 0.2.0: the motorcycle, the tuk-tuk
and the microbus with their own handling, tank and body, cargo with weight and condition, and the
load drawn on the vehicle. 0.3.0: seven districts, the road graph, streaming chunks, the three
lines with 84 stations, depots, trains to the published counts, dressing and signage, the map
screen. 0.4.0: phases 1 to 4 closed together, with the clock, traffic, crowds and the timetable.
0.6.0: phases 5 and 6 closed, with the economy, fares and progression, the station interior you can
walk through, the carriage you can ride in, the trains at their real proportions, the night lit and
the weather. 0.8.0: phases 7 and 8 closed, with the sound pack and the mix, the title screen, the
guided first delivery, the network and the journey planner reachable from the map, the accessibility
settings, and Arabic mirrored across every screen.

**Artifact numbers live on the release page**, because they change with every build of the same
tree. The one this file states is the one that was verified against the page rather than against
the build directory: 0.6.0 is 60,786,575 bytes, sha256
`6727ab5b8a28a56ac6b4a6b924c7492a3597ebbbfd461f90f06024abc79de0f5`, downloaded back from the
release and compared byte for byte. 0.8.0 is 61,336,107 bytes, sha256
`fc812d738c753634eb1da2ddcddf9657e08361db248df50d6f7ed8d3f5402112`, downloaded back from the
release, compared byte for byte, and its signature and manifest read off that downloaded file.

**The signing key changed at 0.4.0**: 0.4.0 was signed with a new release key, so it did not install
over 0.3.0 and did not carry an older save across, and the phone had to be uninstalled first. 0.6.0
is signed with the same key as 0.4.0, certificate SHA-256
`3df54b0f758fcc4859588a4376b8b2d49576fe94fdf78b15897a85772e2cd8bc`, so it installs over 0.4.0
without an uninstall and keeps its saves.

**The signing key changed again at 0.8.0, because the old one was lost.** That key existed only as
`~/keys/mashwar-release.keystore` on the build machine, and a machine reset took the file with it;
the vault held the store password and not the key, and a certificate cannot be rebuilt from its
public half. 0.8.0 is signed with a new key, same distinguished name
`CN=Mashwar, OU=Games, O=Ibrahim-Al-Jid, L=Cairo, C=EG`, certificate SHA-256
`3cff7363d6f98fecc43c3dfea00eeab52f38db92808d562a889bae1bcdd8267c`. **0.8.0 does not install over
0.6.0**: the phone has to be uninstalled first, which clears the local save, the same break as
0.3.0 to 0.4.0. This key is not kept on one machine again: the keystore file is in the owner's
Google Drive as `mashwar-release-0.8.0.keystore` (unshared, 2,698 bytes), and the store password is
the vault login `Mashwar release keystore v0.4.0`, whose name is historical and whose value is the
one this key uses. To sign on a fresh machine: copy that file back to
`~/keys/mashwar-release-0.8.0.keystore`, copy the vault password to
`~/keys/mashwar-release.pass`, and run `scripts/build_android.sh` with `MASHWAR_KEYSTORE` and
`MASHWAR_KEYSTORE_PASS_FILE` pointing at the two.

## What the headless suite covers before the APK is built

`bash tests/run_all.sh` runs every `tests/*_test.gd` there is, not a hand-kept list: the city
generator and router, the job loop, the save, the vehicles, the metro, the economy, the screens,
and a smoke run of the real scene that accepts a job, drives to the pickup, loads, delivers, is
paid and saves. A test passes only when it exits 0 and prints no FAIL line; a test that errors
inside `_initialize` never reaches `quit()` and hangs to its limit, which counts as a failure.

The two frame tests read `get_texture()` off the root viewport, which is null under `--headless`,
so they run under `xvfb-run` and everything else runs headless. `scripts/check_suite.sh` runs the
suite in four batches on the same rule for a lane that cannot hold the whole run in one window.
After a merge that brings in a script the editor has not imported, run
`godot --headless --path . --import` first: a missing import reads like a broken world
(`Identifier StreetNames not declared`) and is only a missing import step.

## Traps

Things that cost a round of frames, a wasted run or a wrong measurement, recorded where the next
person looks before rebuilding them.

**Export and signing.** A headless `--export-debug` writes an APK with no signature at all and
Godot still reports the export as done; `apksigner verify` on that file says "DOES NOT VERIFY,
Missing META-INF/MANIFEST.MF", and an unsigned APK installs nowhere. Signing is not implied by the
export: run the script, which signs and then verifies what it signed. A debug-signed APK is not a
substitute either, because it will not install over a release-signed one.

**Two renders of the same world inside one process are identical** even when a static tone changed
between them: the piece cache is keyed by the block, not by the palette. A measurement that
compares two builds has to run them in two processes, which is what `scripts/dev/hairline.gd`
does.

**A camera built for the wrong axis.** The seam tools placed the camera at a mouth built as
`Vector3(edge, y, slot)` for every street side, which swaps x and z on a street that runs along z,
so the camera framed the frontage instead of the seam. Two rounds of frames went to it. A street
side of 2 or 3 needs `Vector3(slot, y, edge)`; the correction is in `scripts/dev/hairline.gd`.

**A glb is not the glb a scene loads until Godot reimports it**, and a headless `--script` run does
not reimport. Frames taken straight after a build show the previous model, silently and with no
error, which is how three vehicle passes were photographed from a stale import. Run
`--headless --path . --import` after the build and before the shot, or the frame is evidence of
nothing. `tests/vehicle_model_bounds_test.gd` reads the imported resource too, so it also passes
on the old model until the reimport.

**The player's collision capsule is a body in the world even when he is in the driver's seat.** It
stood on the vehicle's own origin, so the vehicle's first three contacts every frame were with its
own driver: speed climbed, position never changed, and steering still turned the nose. From the
seat that reads as "the throttle does nothing, turning works", and every vehicle test in the suite
passed because they call `Vehicle.set_input` on a bare vehicle. `Walker._apply_mode()` switches
the shape off while he is in the vehicle, and `tests/vehicle_moves_test.gd` drives the real scene
through the on-screen pad so the path a finger takes is the path that is tested.

**A pad with one pedal for stopping cannot reverse** if the brake is checked before the throttle: a
vehicle nosed into a wall has no way back. Holding the brake at a standstill reverses; above that
it brakes.

**The map page is built from a city, not from the player.** `MapScreen.open` draws what it is
given, so the caller has to hand it his position, his heading and the marker he is driving to, or
the page is a correct map of a city with nobody in it.

**Two placeholder markers stood in the world from phase 1 to phase 6.2**: the green garage box
(`GARAGE_COLOUR` in `scripts/world/city_view.gd`) and the red station canopy slab
(`STATION_COLOUR`). Both were replaced by real buildings when 6.2 closed, and they are recorded
here because for four phases they were the reason a frame showed a coloured box where a building
belongs.
