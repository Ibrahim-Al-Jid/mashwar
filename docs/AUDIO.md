## The mix

Five buses: `Master`, `Music`, `UI`, `Engine`, `Ambience`. Every part sends to `Master`, which carries a compressor (threshold -18 dB, ratio 3:1, attack 6 ms, release 120 ms) and a hard limiter (ceiling -1 dBFS). `scripts/core/audio_director.gd` builds them and nothing else does; `AudioDirector.ensure()` is idempotent and safe to call from anything that is about to make a sound.

| Bus | Trim | What plays on it |
| --- | --- | --- |
| Music | -6 dB | the radio, whose own -8 dB puts a station 14 dB down |
| UI | -2 dB | every interface sound, four voices |
| Engine | -3 dB | engine, tyre, skid, horn (7.1, not built yet) |
| Ambience | -9 dB | district beds, positional traffic and crowd, platforms (7.2, 7.3, not built yet) |

## The loudness target

A peak, not a loudness unit: nothing leaves `Master` above -1 dBFS, which is what keeps a phone speaker inside the format when a payout lands on a horn on top of a radio station. A loudness unit needs an analyser over a real programme of sound and there is no programme until 6.1's files land; the trims above are the mix until then.

## Ducking

`AudioDirector.duck(bus, db, seconds)` steps a bus back and lifts it itself; overlapping ducks keep the deeper one and the later one owns the release. Interface sounds that must be heard - payout, delivery, error, purchase - duck `Music` by 6 dB for 1.2 s. The engine's duck is not wired: it belongs in `scripts/core/vehicle_audio.gd` (7.1), driven by speed and load.

## Compression

The pack is in `assets/audio/`, built by `tools/audio_pack.py` from CC0 sources listed with URL and licence in `data/audio/pack.json` (the source of truth for every file, its measured peak and loudness, and which files are stand-ins). Long loops are Ogg Vorbis and one-shots are 16-bit PCM WAV: Godot 4.7.2 refuses IMA ADPCM WAV at import and at load, so ADPCM is not used. Loops are levelled to about -26 dBFS A-weighted and the decoded peak stays under -1.5 dBFS. Sources are freesound CC0 previews (mp3), re-encoded, not originals. Every file is flagged `stand_in` in pack.json where the sound is not Cairo-specific (traffic, roll, doors, tuk-tuk and microbus engines, horns, both radio stations, and the district beds, which are matched by character not neighbourhood). `call.ogg` and `call_<name>.ogg` (the adhan) are not supplied: that is Ibrahim's decision. vehicle_audio.gd and train_audio.gd do not load pack files yet and still synthesise.

## The pack

The city's sound comes from a pack when one is dropped in, and from generated beds when one is not. A pack lives in the pack directory and supplies bed_<district>.ogg for each district, crowd.ogg, traffic.ogg, shop_<family>.ogg for the five shopfront families (food, talk, retail, quiet, service), and call.ogg for the five calls. Every kind of shop the street paints maps to a family in data/audio/ambience.json, so a pack records five shopfronts rather than twenty-six, and a kind nobody has authored plays the unlisted row and is named in Ambience.unlisted_shopfronts. A file that arrives replaces the one stream it names and leaves the rest generated, which the audio fixtures check. Ambience.pack_missing lists every file a full pack would supply and this build does not have.


## Wiring: what main.gd calls

None of these nodes is in the running game yet (no file outside the audio files references them). Each is a node the caller adds to the tree; every call below is public, and each part has a test that drives it and prints what the audio path did.

| Part | Add | Call | Proof test |
| --- | --- | --- | --- |
| Mix | nothing | `AudioDirector.ensure()` once, before the first voice | `audio_director_test` |
| Horn | `VehicleAudio.new()`, `load_table()`, `setup(vehicle)` | `set_horn_held(bool)` every frame from a key (proposed: H) or a touch button. It sounds on the press, not again while held, and is cut on release. `horn()` is the one-shot call. `horn_starts` and `is_horn_sounding()` read back. | `vehicle_horn_audio_test` |
| Engine, per kind | the same node | nothing: `_process` reads `vehicle.speed`, `throttle` and `load_fraction`. The kind comes from `vehicle.spec.id`. | `vehicle_engine_audio_test`, `vehicle_audio_test` |
| Ambience | `Ambience.new()`, `load_table()`, `setup(city_life, player_node)` | nothing per frame. `pass_at(pos, loud)` for a one-off passer-by. `set_enabled(bool)`. | `ambience_test` |
| Train | `TrainAudio.new()`, `setup(metro_service, listener_node, station_position_callable)` | nothing per frame, but the metro has to be stepped for a train to be heard. `platform.ogg` has no voice yet. | `train_audio_test` |
| UI | `UiAudio.new()`, `load_table()` | `play("accept")` and the other events in `data/audio/ui.json` | `ui_audio_test` |
| Radio | `Radio` node, `load_stations()`, `adopt(settings)` | `cycle()` from the button | `radio_test` |

The horn files are three separate stand-ins (see `data/audio/pack.json`), one per vehicle kind.
