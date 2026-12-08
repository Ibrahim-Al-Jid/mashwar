# Decisions

Every call made while building, newest last, with the reason. This file exists so the
owner can disagree with a decision and see exactly what it costs to change.

## D-001 Engine: Godot 4.7.2 with GDScript

Chosen over Unity and over a hand-rolled native stack. Reasons: no licence seat or account
needed to build, a headless export that works in this build environment, an APK that stays
small, and full source access. GDScript rather than C# because it keeps the APK free of the
.NET runtime and the build free of a second toolchain.

Cost: Godot's mobile 3D performance is below Unity's on the same hardware. The art and
scene budgets in docs/PLAN.md section 10 are set to live inside that.

## D-002 Renderer: GL Compatibility

Runs on the widest set of Android GPUs, and the art direction does not need Forward+.
The mobile renderer stays available as a later quality option if a device class earns it.

## D-003 Vehicle physics: kinematic arcade controller, not rigid-body wheels

A wheel-by-wheel rigid simulation costs more CPU and is harder to tune to a specific feel
per vehicle. A kinematic controller with ten numbers per vehicle is deterministic, cheap,
and lets the motorcycle, tuk-tuk and microbus feel different with data, not code.

## D-004 Offline enforced by the manifest

No INTERNET permission at all. This is stronger than "we do not call the network": the OS
refuses the socket. It also removes any doubt for the player.

## D-005 Art direction: stylized semi-realistic, budgeted for a mid-range phone

Real proportions and real light, stylized in detail level and material set. No cel shading.
Hero vehicles are hand-authored because the player looks at them all session; traffic
vehicles and props stay kit-level.

## D-006 Assets: licensed and CC0 packs only, never extracted from commercial games

Unpacking a shipped game and reusing its files is infringement and breaks store terms, so
the pipeline does not do it. Look and feel are reproduced with licensed assets and our own
geometry. CREDITS.md is the register and the build checks it.

## D-007 One repository, module per sub-phase, no cross-module file edits

Each sub-phase owns its files and talks through a named interface. This is what keeps a
ten phase build from turning into one tangle.
