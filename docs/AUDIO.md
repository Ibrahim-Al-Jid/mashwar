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
