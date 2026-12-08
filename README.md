# Mashwar (مشوار)

An offline Android delivery game. Drive a motorcycle, a tuk-tuk or a microbus through
Cairo districts, take customer orders and get them delivered.

- Godot 4.7.2, GDScript, GL Compatibility renderer.
- Android 7.0 and up (API 24, target 36), arm64-v8a, landscape.
- Fully offline. The APK requests no permissions and makes no network calls.

| | |
|---|---|
| Plan | [docs/PLAN.md](docs/PLAN.md) |
| Ten phases and sub-phases | [docs/PHASES.md](docs/PHASES.md) |
| Build and toolchain | [docs/BUILD.md](docs/BUILD.md) |
| Decisions and reasons | [docs/DECISIONS.md](docs/DECISIONS.md) |
| Asset licences | [CREDITS.md](CREDITS.md) |

## Status

Phase 1, playable core. See [docs/PHASES.md](docs/PHASES.md) for the live checklist.

## Running it

Desktop, for development:

```
godot --path . # or open project.godot in the editor
```

Android APK:

```
scripts/build_android.sh
```

The script needs `GODOT_BIN`, `JAVA_HOME` and `ANDROID_HOME` set. `docs/BUILD.md` has the
full setup, including how the SDK, JDK and export templates were installed.

## Controls

| Action | Keyboard | Touch |
|---|---|---|
| Accelerate | W / Up | right pedal |
| Brake and reverse | S / Down | left pedal |
| Steer | A / D | two buttons |
| Handbrake | Space | small button |
| Pause | Esc | top right |

## Layout

```
scripts/core/      game state, save, balance, quality
scripts/world/     city generation, road graph, chunks, dressing
scripts/vehicles/  arcade controller, specs, cargo, camera
scripts/jobs/      job model and job lifecycle
scripts/agents/    traffic and pedestrians
scripts/ui/        HUD, garage, map, summary, settings
data/              districts, vehicle specs, cargo, shop names, locale
tests/             headless suite
docs/              plan, phases, build, decisions
```

## Licence

Code is MIT, see [LICENSE](LICENSE). Art, audio and fonts keep their own licences, listed
in [CREDITS.md](CREDITS.md).

---

# مشوار

لعبة توصيل أندرويد أوفلاين بالكامل. تسوق موتوسيكل أو توك توك أو ميكروباص في أحياء القاهرة،
تاخد طلبات العملاء وتوصّلها. كل حاجة على التليفون: مفيش سيرفر، مفيش نت، ومفيش أي صلاحيات
مطلوبة في الـAPK.

- المحرك: Godot 4.7.2، لغة GDScript، رندر GL Compatibility.
- أندرويد 7 وأحدث، arm64-v8a، أفقي.
- المخرَج النهائي: ملف APK موقّع.

الخطة الكاملة في [docs/PLAN.md](docs/PLAN.md)، والعشر مراحل وتقسيماتها في
[docs/PHASES.md](docs/PHASES.md). طريقة البناء في [docs/BUILD.md](docs/BUILD.md).
