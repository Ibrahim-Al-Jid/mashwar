# Phase 7 — audio: what is left, what it waits on, who owns it

The phase is defined in `docs/PHASES.md`; this file is the state of it, so the gate can be read
without asking anyone. Written on 9 December 2026 against main `c930cd1` and lane C's branch, and
it is a snapshot: when something below is finished, delete its line rather than adding a second one.

Every number here was measured by the test named beside it. Nothing in this file is an estimate.

## The six sub-phases

| Sub-phase | Code | Test | What is left | Waiting on | Owner |
| --- | --- | --- | --- | --- | --- |
| 7.1 Vehicle audio | `scripts/core/vehicle_audio.gd` | `vehicle_audio_test` 33 checks | engine, tyre, skid and horn are synthesized from `data/audio/vehicles.json`; the table names no files, so a recorded set means adding `file` keys, not dropping files in. "You can hear the load on the engine" is an ear, not a number | a device listen | lane C for the code, Ibrahim for the listen |
| 7.2 City ambience | `scripts/core/ambience.gd` | `ambience_test` 53 checks | the pack mechanism is in and proven; the five calls are silent until a recording lands, and the seven district beds are generated | the adhan decision and the bed decision, below | lane C for the code, Ibrahim for both decisions |
| 7.3 Station and train audio | `scripts/metro/train_audio.gd` | `train_audio_test` 29 checks | nothing steps the trains in the running game, so "a train can be heard approaching before it is visible" is shown by test and not in a play session. The file says so at the top of itself | the metro being driven in the live game | lane B for the metro, lane A for `main.gd` |
| 7.4 UI and feedback audio | `scripts/ui/ui_audio.gd` | `ui_audio_test` 22 checks | every event has a generated tone; `data/audio/ui.json` names eleven WAV files that are not in the tree | the eleven recordings | lane C for the code, Ibrahim for the recordings |
| 7.5 Radio and music | `scripts/ui/radio.gd` | `radio_test` 29 checks | two stations that are placeholder tones by design ("chosen to be tellable apart by ear rather than to be music"); `data/audio/radio.json` names two Ogg files | a decision on where the music comes from | lane C for the code, Ibrahim for the music |
| 7.6 Mix and mobile compression | `scripts/core/audio_director.gd` | `audio_director_test` 45 checks | five buses, the compressor and limiter on Master, ducking, and `docs/AUDIO.md` are in. The loudness target is a peak, not a loudness unit, because there is no real programme yet | a device profiler run for the 2 ms budget, and a real programme for the loudness target | lane C for the mix, Ibrahim for the phone |

211 checks across the six tests, all green on the branch.

## The gate, criterion by criterion

From `docs/PHASES.md`: every vehicle, station and action has a sound; no clipping on phone speakers;
the audio bus costs under 2 ms in the profiler; announcements and platform ambience are
distinguishable with the screen off.

| Criterion | State | What closes it |
| --- | --- | --- |
| Every vehicle, station and action has a sound | met in code: three vehicles, eleven interface events, five shopfronts, seven district beds, five calls, the train's roll, doors and chime | nothing; it is checked by the tests above |
| No clipping on phone speakers | unverified. The limiter at -1 dBFS is in the mix and tested, which is not the same thing as a phone speaker | a session on Ibrahim's phone |
| The audio bus under 2 ms in the profiler | unverified. What is measured today is the cost of the duck and release calls, not the mixer | a profiler run on the phone, recorded in `docs/PERF.md` when lane A writes it |
| Announcements and platform ambience distinguishable with the screen off | unverified, and it also needs 7.3's wiring: with nothing stepping the trains, a play session has no platform ambience to hear | the metro in the running game, then a listen |

Three of the four gate criteria need the phone. They cannot be closed from the repo, and they are
Ibrahim's to close.

## What the pack still needs

Every generated sound has a recorded one under it, and a file takes its place by being there. The
rule is `AudioDirector.pack_stream`: imported when the project has imported it, read off disk when it
has not, and the generated sound stays when there is no file.

| Family | Files | Where | State |
| --- | --- | --- | --- |
| Interface | 11 WAV | `assets/audio/ui/` | none in the tree |
| Radio | 2 Ogg | `assets/audio/radio/` | none in the tree |
| Ambience | 15 Ogg: `bed_<district>` for seven districts, `crowd`, `traffic`, `shop_<type>` for five trades, and `call` | `assets/audio/ambience/` | none in the tree |

Twenty-eight files in all. `assets/audio/` does not exist yet, and that is not an error: every
loader falls back, so the game is audible with none of them. `Ambience.pack_missing` prints the
fifteen the ambience would take; the interface and the radio name theirs in their tables.

A call can also have a recording of its own as `call_<name>.ogg`, which wins over `call.ogg`. The
dawn call is the one that wants it, because the fajr adhan carries a line the others do not.

## The three decisions

1. **The adhan.** One CC0 recording is prepared and waiting: 87 s, mono 22.05 kHz, 485 KB, complete
   and in the right order, transcribed to check it. It is Ibrahim's city and his voice, so it is not
   in the tree until he says so. One file named `call.ogg` closes the five calls at once.
2. **The seven district beds.** Generated beds stay until there is a source. A real pack means buying
   one or recording the streets; generic city loops were considered and rejected, because generic
   city noise is not Cairo and a wrong recording is worse than an honest synthesized bed that
   carries the district's own pitch. This has a price on it and it is Ibrahim's.
3. **The radio's music.** Two stations exist as tones so the feature can be used and judged. Music
   needs a licensed source or an original one, which is a decision and a cost, not a task.

## What is not an asset problem

The trains. `scripts/metro/train_audio.gd` is built and tested and says in its own header that
nothing steps the trains in the running game yet. Until something does, the platform ambience and
the announcements exist in a test and nowhere a player can stand. That is a wiring item for the
metro's owner, not a sound that is missing.

## How to check this file

```
godot --headless --path . --script res://tests/vehicle_audio_test.gd
godot --headless --path . --script res://tests/ambience_test.gd
godot --headless --path . --script res://tests/train_audio_test.gd
godot --headless --path . --script res://tests/ui_audio_test.gd
godot --headless --path . --script res://tests/radio_test.gd
godot --headless --path . --script res://tests/audio_director_test.gd
```
