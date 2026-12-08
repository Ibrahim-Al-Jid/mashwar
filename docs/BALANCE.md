# Balance

The numbers the economy runs on, where they come from, and what the balance pass measured.
`data/economy.json` holds every rate; `data/upgrades.json` holds the upgrade ladder. This file
is the reasoning, not a second copy of the numbers.

## What a clean hour is worth

The phase 5 gate asks for a scripted hour of clean driving inside an earnings band. The band is
800 to 1,100 EGP kept per real hour, and the target is 950.

"Kept" means the net of every delivery after fuel and damage, less the body wear the hour put on
the vehicle, less the day's garage rent. Gross pay is not the measure: it leaves out the two
sinks that arrive later, and a player watching gross would think they were earning more than
they keep.

Why those numbers:

- The hour's own sinks are a tank (104 EGP on the tuk-tuk), the wear (3 percent of a 6,000 EGP
  rebuild, so 180) and the rent (15). 300 EGP of any hour is spoken for before the player saves
  anything.
- The floor of 800 leaves 500 clear, which is the 6,000 EGP motorcycle in seven and a half clean
  hours and a full rebuild in the same. Below it a clean hour stops being progress.
- The ceiling of 1,100 puts the 26,000 EGP microbus at 24 clean hours. Above it the upgrade
  ladder is a formality and the three vehicles the game is built on arrive in one evening.
- 950 is the middle, and it is where the measured hour sits.

## What the measured hour is

`tests/economy_test.gd` drives an hour through the real job generator on the real Ain Shams
graph: the offers the game would make, in order, with the drive from the last drop to the next
pickup measured on the road graph, at 6 m/s, which is the pace the job system's own time limits
assume. It stops when the next delivery would not finish inside the hour.

The measured hour with the tuk-tuk: 19 deliveries, 19.87 km, no time bonuses, 1,137.64 EGP
gross, 14.21 of fuel, 178.39 of wear, 15.00 of rent, 930.04 kept, which is 938 per hour. The
band is 800 to 1,100, so the hour is inside it and a percent under the target.

The same hour in the other two vehicles, for the record: the motorcycle keeps 985 (993 per hour,
cheaper fuel and a cheaper body), the microbus 659 (665 per hour, because it burns twice the
fuel and its body costs two and a half times as much to put right, and this hour's jobs are
tuk-tuk sized).

## The time bonus does not fire

The plan gives a quarter of the gross for a delivery inside 60 percent of its time limit. With
limits of the shape `distance / 6 + 40 s` and a clean run at 6 m/s, a delivery uses about 95
percent of its limit, so the bonus almost never fires: the measured hour earned none.

That is a fact about the limits, not about the bonus. A limit has to be about 1.7 times a clean
run before 60 percent of it is reachable. If 5.1 widens the limits so the bonus lands, the same
hour rises by up to a quarter, to roughly 1,220 kept, which is above the band's ceiling. The band
and the limits have to move together, and `tests/economy_test.gd` is what says so: it goes red
before the two drift apart in silence.

## The metro has to be worth its fare

A two-leg job is not automatically better than driving it. On the real network, Ain Shams to
Al-Shohadaa is ten stops, 11.035 real kilometres, 2,207 m of world. Ridden, it takes 176 seconds
and pays 62.90 EGP net after a 9 EGP fare and 3 EGP of parking. Driven, the same job takes 473
seconds and pays 58.65 net, and it is outside its own time limit: the road does not fit the
clock.

A short job is the other way round. 600 m with the same walk to the station pays 48.7 driven and
40.7 ridden, so a fare on a short run is money thrown away. Both directions are asserted,
because a comparison that always picks the metro is not a decision.

## The sinks

- Fuel: 13 EGP a litre, charged once per delivery for the distance the vehicle actually drove,
  including the empty run to the pickup. A fill at a station restores the tank and takes no
  second payment, because the money already left delivery by delivery.
- Repairs: the share of the body that is missing, times a full rebuild, and below 40 percent
  health the bill climbs by up to 35 percent more, so a wrecked tuk-tuk is 8,100 EGP.
- Rent: 15 EGP a day, charged once per shift.
- Tow: 30 EGP and a quarter of an hour of game time.
- Upgrades: 34,100 EGP for all four at level three on one vehicle, about 36 clean hours at the
  band's target. The first engine tune is 1,200, an hour and a half of driving.

## What the numbers are measured against

- `tests/economy_test.gd`: the formula by hand, the bonus edges, the damage share, the repair
  curve, the tank and the rent, and the scripted hour.
- `tests/fares_test.gd`: the fare bands, the ride time from the published timetable, and both
  directions of the two-leg comparison.
- `tests/progression_test.gd`: reputation both ways, the gates, the shift summary against the
  wallet, and the upgrade ladder.

Everything here is measured on the build container, headless. Nothing here is a claim about how
the money feels in the hand on a phone; that is the owner's play test.
