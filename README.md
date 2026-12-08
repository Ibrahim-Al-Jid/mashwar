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

Plan stage. This repo holds the plan and nothing else: no game code has been written yet,
by design. The plan covers seven districts and the Cairo Metro as a working system, and
`docs/METRO.md` records the metro data with its sources and the numbers that could not be
verified. `docs/PHASES.md` is the checklist that starts moving once the owner says go.

## What is in here

- `docs/PLAN.md`: the design and engineering plan.
- `docs/PHASES.md`: ten phases, their sub-phases, what each one ships, and what the gate at the end of each phase tests.
- `docs/METRO.md`: the three metro lines station by station, the fleet, the headways, and every number with its source or its stated assumption.
- `docs/BUILD.md`: the toolchain, installed and verified, with the commands that produce an APK.
- `docs/DECISIONS.md`: every call made, with the reason.
- `CREDITS.md`: asset licence register and the rules the pipeline follows.

## Layout

Planned layout, created as each sub-phase lands:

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
