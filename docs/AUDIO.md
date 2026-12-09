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

Nothing is compressed yet because there are no source files. When 6.1's pack lands, long loops are imported as Ogg Vorbis and short effects as ADPCM WAV, and that convention belongs in the import pipeline (6.1) rather than here.

## The pack

The city's sound comes from a pack when one is dropped in, and from generated beds when one is not. A pack lives in the pack directory and supplies bed_<district>.ogg for each district, crowd.ogg, traffic.ogg, shop_<family>.ogg for the five shopfront families (food, talk, retail, quiet, service), and call.ogg for the five calls. Every kind of shop the street paints maps to a family in data/audio/ambience.json, so a pack records five shopfronts rather than twenty-six, and a kind nobody has authored plays the unlisted row and is named in Ambience.unlisted_shopfronts. A file that arrives replaces the one stream it names and leaves the rest generated, which the audio fixtures check. Ambience.pack_missing lists every file a full pack would supply and this build does not have.
