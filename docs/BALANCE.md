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
- 950 is the middle, and the measured hour sits five percent above it.

## What the measured hour is

`tests/economy_test.gd` drives an hour through the real job generator on the real Ain Shams
graph: the offers the game would make, in order, with the drive from the last drop to the next
pickup measured on the road graph, at 6 m/s, which is the pace the job system's own time limits
assume. It stops when the next delivery would not finish inside the hour.

The measured hour with the tuk-tuk: 17 deliveries, 19.57 km, all 17 inside 90 percent of their
limit and so earning the time bonus, 949.79 EGP of gross, 237.48 of bonus, 13.97 of fuel, 174.53
of wear, 15.00 of rent, 983.77 kept, which is 1,014.63 per hour. The band is 800 to 1,100, so the
hour is inside it.

The cargo fees are the plan's six, and they are what hold the gross where it is: a fee table a
few pounds higher would carry the hour past the band's ceiling.

The same harness runs the hour in the other two vehicles. The motorcycle keeps more of it, on
cheaper fuel and a cheaper body; the microbus keeps less, because it burns twice the fuel and its
body costs two and a half times as much to put right, and this hour's jobs are tuk-tuk sized.

## The time limit has to pay for the empty leg

The plan gives a quarter of the gross for a delivery inside a share of its time limit, so the
limit has to be reachable by a clean run and no more. A limit built from the loaded distance
alone is not: delivery time is measured from the moment the job is accepted, which includes the
drive to the pickup. On sixty real offers the empty leg ran from 0 to 994 m, a mean of 516,
against a loaded leg of 363 to 1,063 m. A limit that leaves the empty leg out is already spent
before the cargo is aboard, and the bonus never fires.

So the limit is `(loaded distance + 600 m) / 6 * 1.7`, clamped to 90 and 600 seconds: 600 m of
empty leg for the mean, a fifth of the time again for the traffic the pace does not model, and
1.7 times a clean run.

**The bonus line is 0.9, re-derived, not the plan's 0.6.** 1.7 times a clean run means a clean
run already uses about 59 percent of the limit, and more whenever the empty leg runs longer than
the 600 m allowance. Measured over the forty offers the generator writes from the real graph, a
clean run uses **0.37 to 0.84 of its limit, median 0.60**: at the plan's 0.6 line the bonus was a
coin flip on the pace alone, nineteen of forty, and no delivery could be both clean and reliably
paid. At 0.9 every clean run earns it - seventeen of the hour's seventeen - and a run that spends
more than a tenth of the limit standing still does not. The derivation is written beside the
number in `data/economy.json` under `payout._why.time_bonus_threshold`, and
`tests/job_time_test.gd` reads the line from there rather than writing 0.6 into the test.

The band and the limits move together, and `tests/economy_test.gd` is what says so: it goes red
before the two drift apart in silence.

## The metro has to be worth its fare

A two-leg job is not automatically better than driving it. On the real network, Ain Shams to Al-
Shohadaa is ten stations, 11.035 real kilometres, 2,207 m of world, and a ticket for it is 12 EGP.
Ridden, it takes 176 seconds and pays 45.61 EGP net after the ticket and 3 EGP of parking. Driven,
the same job takes 473 seconds and pays 58.65 net, and it is outside its own time limit: the road
does not fit the clock. Riding earns less for the job and more per hour, which is the trade the
comparison exists to make.

A short job is the other way round. 600 m with the same walk to the station pays 1,545 an hour
driven against 989 an hour ridden, so a ticket on a short run is money thrown away. Both
directions are asserted, because a comparison that always picks the metro is not a decision.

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

## The card

The card is plastic, not credit: 20 EGP once and it starts empty. Top-ups go on in fives from 10
EGP, and a card holds at most 200, so it cannot become a savings account that dodges the garage
rent. Buy it, put 20 on it, and it carries two ten stop rides with 2 EGP left over.

A ride is charged at the gate out of the balance, at the fare `MetroFares` quotes, so there is
one fare table in the game and the planner and the gate cannot disagree about a price.

The fare is charged once. Because the gate takes it off the card, a two-leg job's payout carries
no fare of its own and the fare comes off the route's net: charging both would take the money
twice for one ride. The card's cash is counted where it leaves the wallet, at the window, so a
day's summary is still the change in the wallet even on a day that buys a card and tops it up.
`tests/summary_test.gd` asserts exactly that, and asserts that a summary which missed the card,
or charged the fares twice, would disagree with the wallet by the amount in question.

## What the numbers are measured against

- `tests/economy_test.gd`: the formula by hand, the bonus edges, the damage share, the repair
  curve, the tank and the rent, and the scripted hour.
- `tests/fares_test.gd`: the fare bands, the ride time from the published timetable, and both
  directions of the two-leg comparison.
- `tests/metro_card_test.gd`: buying the card, the top-up rules, the gate that refuses a ride,
  and that the card charges the fare `MetroFares` quotes for every ride length.
- `tests/progression_test.gd`: reputation both ways, the gates, the shift summary against the
  wallet, and the upgrade ladder.
- `tests/summary_test.gd`: the end of day screen against the ledger, including a day that buys
  and tops up a card.

Everything here is measured on the build container. Nothing here is a claim about how the money
feels in the hand on a phone; that is the owner's play test.
