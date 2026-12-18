# Mashwar (مشوار)

An offline Android delivery game. Drive a motorcycle, a tuk-tuk or a microbus through
Cairo districts, take customer orders and get them delivered.

- Godot 4.7.2, GDScript, GL Compatibility renderer.
- Android 7.0 and up (API 24, target 36), arm64-v8a, landscape.
- Fully offline. The APK requests no permissions and makes no network calls.

| | |
|---|---|
| Plan | [docs/PLAN.md](docs/PLAN.md) |
| Ten phases, sub-phases and the gate at each phase end | [docs/PHASES.md](docs/PHASES.md) |
| Metro data, sources and what is not verified | [docs/METRO.md](docs/METRO.md) |
| Build and toolchain | [docs/BUILD.md](docs/BUILD.md) |
| Decisions and reasons | [docs/DECISIONS.md](docs/DECISIONS.md) |
| Asset licences | [CREDITS.md](CREDITS.md) |

## Status

Phases 1 and 2 are done. That is the playable core, a tuk-tuk in one Ain Shams block-out with
a job taken, carried and paid, a save that survives the app being killed, and then the three
vehicles with cargo: the motorcycle, the tuk-tuk and the microbus, each with its own handling,
tank and body, and the load in the back drawn on the vehicle. Phase 3, the city and the metro,
is in progress. `docs/PHASES.md` is the checklist and says, box by box, what each one ships
and what proves it.

The game is in `scripts/`, the numbers it runs on are in `data/`, and the tests that prove it
are in `tests/`. The whole suite runs headless in one command:

```
bash tests/run_all.sh
```

## What is in here

- `scripts/`: the game. The application root is `scripts/main.gd` and `scenes/main.tscn` is what
  it boots.
- `data/`: the numbers. Vehicle specs, cargo, districts, streets, the metro, shop names, locale.
- `tests/`: the headless suite. Every `*_test.gd` in it is run by `tests/run_all.sh`.
- `docs/PLAN.md`: the design and engineering plan.
- `docs/PHASES.md`: ten phases, their sub-phases, what each one ships, and what the gate at the end of each phase tests.
- `docs/METRO.md`: the three metro lines station by station, the fleet, the headways, and every number with its source or its stated assumption.
- `docs/BUILD.md`: the toolchain, installed and verified, with the commands that produce an APK.
- `docs/DECISIONS.md`: every call made, with the reason.
- `CREDITS.md`: asset licence register and the rules the pipeline follows.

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
