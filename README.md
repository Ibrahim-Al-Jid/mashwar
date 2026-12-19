# Mashwar (مشوار)

An offline Android delivery game. Drive a motorcycle, a tuk-tuk or a microbus through Cairo
districts, take customer orders and get them delivered. Everything runs on the phone: no server, no
account, no network at any point.

- Godot 4.7.2, GDScript, GL Compatibility renderer.
- Android 7.0 and up (API 24, target 36), arm64-v8a, landscape.
- The APK requests no permissions and makes no network calls.

## Where it is

**Phases 1 to 6 are closed**, and the release that closed them is **v0.6.0**: the playable core, the
three vehicles and cargo, the city and the metro with every district the lines run through, the
clock and the traffic, the economy and the fares, and the art pass with the stations, the trains,
the night and the weather. The suite is 135 test files, run headless in one command. What is left
is phase 7 (audio), phase 8 (onboarding, Arabic layout, accessibility), phase 9 (the phone) and
phase 10 (release).

The state of every box in every phase, and the test that proves it, is in
[docs/PHASES.md](docs/PHASES.md). It is the only place progress is recorded.

## The documents

Six files, each with one job, each linking to the others.

| File | What it owns |
|---|---|
| [docs/PLAN.md](docs/PLAN.md) | What the game is and why: the player's loop, the city, the metro as a system, the economy, the art direction, the tech, and the budgets as targets |
| [docs/PHASES.md](docs/PHASES.md) | The record and the proof: ten phases, every box with its status, its done-when, the test that holds it, and the gate at each phase end |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Every call made while building, with its reason and its cost |
| [docs/METRO.md](docs/METRO.md) | The real-world numbers and their sources: the three lines, the fleet, the headways, the depths, the fares, and what is not verified |
| [docs/PERF.md](docs/PERF.md) | The measured build: the budgets, what each build measured, and what is still not measured |
| [docs/BUILD.md](docs/BUILD.md) | The toolchain, the version rule, every release, and the traps that cost a run |
| [CREDITS.md](CREDITS.md) | Every asset, its source and its licence; `scripts/check_assets.sh` enforces it |

A number lives in one file: a design target in PLAN, a real-world figure in METRO, a measurement in
PERF, a proof in PHASES, a call in DECISIONS.

## Running it

```
bash tests/run_all.sh          # every test in tests/, headless (the frame tests run under xvfb)
scripts/build_android.sh       # a signed APK, verified and manifest-checked
```

The build needs Godot 4.7.2, JDK 17 and the Android SDK; [docs/BUILD.md](docs/BUILD.md) has the
setup, the versions and the traps.

## What is in here

- `scripts/`: the game. `scripts/main.gd` is the application root and `scenes/main.tscn` is what it
  boots.
- `data/`: the numbers. Vehicle specs, cargo, districts, streets, the metro, the economy, the
  locale, the audio register.
- `tests/`: the headless suite. Every `*_test.gd` in it is run by `tests/run_all.sh`.
- `assets/`: models, textures, audio, fonts, each one credited in `CREDITS.md`.
- `docs/`: the six files above.
- `tools/`: `audio_pack.py`, which builds the sound pack and writes its register.

## Licence

Code is MIT, see [LICENSE](LICENSE). Art, audio and fonts keep their own licences, listed in
[CREDITS.md](CREDITS.md).

---

# مشوار

لعبة توصيل أندرويد أوفلاين بالكامل. تسوق موتوسيكل أو توك توك أو ميكروباص في أحياء القاهرة، تاخد
طلبات العملاء وتوصّلها. كل حاجة على التليفون: مفيش سيرفر، مفيش نت، ومفيش أي صلاحيات مطلوبة في
الـAPK.

- المحرك: Godot 4.7.2، لغة GDScript، رندر GL Compatibility.
- أندرويد 7 وأحدث، arm64-v8a، أفقي.
- المخرَج: ملف APK موقّع.

**المراحل ١ لـ٦ مقفولة**، وآخر إصدار هو **v0.6.0**. اللي فاضل: المرحلة ٧ (الصوت)، ٨ (البداية
والعربي والوصول)، ٩ (التليفون)، ١٠ (الإصدار النهائي).

الملفات الستة اللي بتوصف المشروع:

- [docs/PLAN.md](docs/PLAN.md): اللعبة إيه وليه.
- [docs/PHASES.md](docs/PHASES.md): العشر مراحل، وكل بند بحالته والاختبار اللي بيثبته.
- [docs/DECISIONS.md](docs/DECISIONS.md): كل قرار وسببه وتكلفته.
- [docs/METRO.md](docs/METRO.md): أرقام المترو ومصادرها، وإيه اللي مش متأكدين منه.
- [docs/PERF.md](docs/PERF.md): الأرقام المقاسة على البيلد.
- [docs/BUILD.md](docs/BUILD.md): البناء والإصدارات والمصايد.
