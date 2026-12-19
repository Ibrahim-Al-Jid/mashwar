# Mashwar (مشوار) — Game Plan

An offline Android delivery game. You drive a motorcycle, a tuk-tuk or a microbus through
Cairo districts, pick up customer orders and get them delivered. Everything runs on the
phone. No server, no account, no network at any point.

- Engine: Godot 4.7.2, GDScript, GL Compatibility renderer.
- Target: Android 7.0 (API 24) and up, arm64-v8a, landscape, immersive full screen.
- Delivery format: a signed APK.
- Repo: https://github.com/Ibrahim-Al-Jid/mashwar

This document is the design and the engineering plan. `docs/PHASES.md` holds the ten
phases and their sub-phases in build order. `docs/BUILD.md` holds the toolchain and the
exact commands that produce an APK. `docs/DECISIONS.md` records every call made while
building, with the reason, newest last.

---

## 1. What the player gets

A working shift. You start the day near your vehicle in a Cairo neighborhood, open the job
feed, take an order, drive to the shop, load the goods, drive across the district, hand
them over, get paid, and decide what to do with the money before the next order.

Nothing in the game asks the player to wait for a server, watch a timer run down for an
energy system, or buy anything. The reward for playing better is more money per hour and
access to harder, better paying districts.

## 2. Design pillars

1. **The drive is the game.** Handling has to feel different in each vehicle, and traffic
   has to be real enough that a clean line through it feels earned. If the driving is
   boring, nothing else in this plan saves it.
2. **Cairo is the map.** Not a generic grid with a skin. Narrow workshop streets in Ain
   Shams and Matariya, wide boulevards in Nasr City, villa blocks and trees in Heliopolis,
   tight one-ways downtown. Signage in Arabic, shops that look like shops, people on the
   pavement.
3. **Small stakes, short sessions.** A shift is five to eight real minutes. A phone game is
   played in gaps. Every session has to end in a payout and a save.
4. **Offline is a feature, not a limitation.** No permissions, no accounts, no ads, no
   telemetry. The APK asks for nothing.

## 3. Minute to minute

1. **Job feed.** Three to five open orders near you. Each card shows the customer, cargo
   type, distance, payout, time limit and required cargo slots. Orders you cannot carry
   are greyed out with the reason.
2. **Accept and drive to pickup.** A marker and a distance readout. Pickup is a 8 m zone;
   stop inside it, hold for 1.5 s, cargo loads. Microbus loading takes longer per slot,
   which is the price of carrying more.
3. **Drive to drop-off.** Cargo is now a physical thing you are responsible for. Every
   hard hit costs value. Fragile cargo (glass, electronics, food trays) costs more per hit.
4. **Hand over.** Stop in the zone, unload, payout screen: base fee, distance, time bonus,
   damage deduction, fuel spent. Cash in, next order.
5. **Between orders.** Refuel, repair, upgrade, or take a second order before the first
   timer runs out if the vehicle can carry both.

Failure states are soft: a late delivery pays less, a wrecked cargo pays almost nothing.
You never lose the run, you lose the margin.

## 4. The three vehicles

They differ in what they can carry, how they handle, and what streets they fit down.

| | Motorcycle | Tuk-tuk | Microbus |
|---|---|---|---|
| Top speed | 85 km/h | 55 km/h | 75 km/h |
| 0 to 40 km/h | 3.2 s | 6.0 s | 7.5 s |
| Yaw rate at low speed | 2.6 rad/s | 2.0 rad/s | 1.1 rad/s |
| Lateral grip | 0.90 | 0.80 | 0.94 |
| Collision half-width | 0.45 m | 0.75 m | 1.05 m |
| Collision half-length | 1.05 m | 1.35 m | 2.60 m |
| Cargo slots | 1 | 3 | 6 |
| Fragile cargo multiplier | 1.6 | 1.3 | 0.8 |
| Fuel | 3.5 L/100 km | 5.5 L/100 km | 12.0 L/100 km |
| Body strength | 55 | 80 | 140 |
| Fits alleys under 3 m | yes | no | no |
| Fits alleys 3 to 4 m | yes | yes | no |
| Purchase price | 6,000 EGP | start vehicle | 26,000 EGP |

What each one actually feels like:

- **Motorcycle.** Fast, twitchy, leans into turns, small enough to thread between two
  stopped cars and to take the narrow cuts. One slot only, and fragile cargo hates it.
  Cheapest to run, so the money per hour is good if you do not crash.
- **Tuk-tuk.** The start vehicle. Slow to build speed, short wheelbase so it turns inside
  its own length, body rolls and the load shifts in the back. Three slots makes it the
  bread and butter of short dense-district work. Cannot take the wide boulevard lanes at
  speed without feeling like it will tip.
- **Microbus.** Heavy. Braking distance is double the tuk-tuk's, and a full load adds
  15 percent to it. Wide, so tight alleys are simply closed to it, but it swallows six
  slots or six passengers, keeps fragile cargo safe, and its top speed makes the long
  Nasr City and Heliopolis runs worth it.

Load affects physics: mass scales acceleration and braking, and cargo shifting is a
per-vehicle lateral wobble term.

## 5. The city

The city is one world at one scale. Every station on the three lines has a published latitude
and longitude, and those coordinates are projected once, at one game metre for every five real
metres, onto a single ground plane. Nothing is evenly spaced: the gap between two stations
keeps its real proportion to the rest of its line, so Line 1's 44 km is 8.8 km of world, Line
2's 21.6 km is 4.3 km, and the corridor fits in about 4 by 3 km. A station gap averages 247 m
on Line 1, which is 20 to 25 seconds of driving in a tuk-tuk. The districts are placed by
their own stations, which is what puts the corridor through the neighbourhoods it really
crosses, a district is 260 m to 1 km across, and a position belongs to the district whose
stations are nearest to it.

### 5.1 Districts

The world is one road graph. Each district is generated around its own stations, placed where
they are, and every district is joined to the rest by a main-street connector, so a job can
start in one neighbourhood and end in another and the drive between them is real. Where two
districts would build the same ground, the block belongs to the district whose stations are
nearer.


Every district the three lines run through is a data file, not hand-placed geometry: 56 profiles
today, 55 of them station districts, one for each district the metro reaches. The unlock order is
the order the metro reaches them, because a district is worth unlocking when its line arrives.
`scripts/dev/derive_district.py` is the only thing that writes a station profile, and
`data/districts/README.md` lists the keys a profile carries and what each one decides. The seven
below are the ones this plan briefs in full; the other 49 carry the same keys, authored from
their own place on their own line.

| District | Feel | Metro | Block size | Street width | Density | Unlock |
|---|---|---|---|---|---|---|
| Ain Shams | dense low-rise, workshops | Line 1: Ain Shams | 40 to 70 m | 7 to 10 m | high | start |
| Matariya | market streets, mixed use | Line 1: El-Matareyya | 45 to 80 m | 8 to 12 m | high | rep 20 |
| El Marg and New El Marg | palms, smallholdings, low brick houses | Line 1: El Marg, New El Marg | 40 to 90 m | 6 to 12 m | high | rep 30 |
| Shubra | very dense, narrow alleys | Line 2: Shubra Al Khaimah to Rod El-Farag | 30 to 55 m | 5 to 8 m | extreme | rep 50 |
| Downtown | old buildings, one-ways, crowds | Lines 1, 2 and 3 | 35 to 60 m | 6 to 9 m | very high | rep 70 |
| Heliopolis | villas, trees, tram corridor | Line 3: Al-Ahram to El Nozha | 60 to 110 m | 10 to 16 m | low | rep 85 |
| Nasr City | wide blocks, long boulevards | Line 3: Stadium EM to Adly Mansour | 90 to 160 m | 14 to 22 m | medium | rep 100 |

### 5.2 How a district is generated

Deterministic from one seed per save file, so the world is the same every time you open
the game.

1. **Superblock split.** Start from the district rectangle. Split recursively, alternating
   axis, with a size bias so blocks come out long and thin like real Cairo blocks.
2. **Roads.** Each split line becomes a road with a width drawn from the district range.
   Roads carry lanes, direction, a sidewalk width, and a junction record where they meet.
3. **Lots.** Each block is subdivided into lots with setbacks. Some blocks are reserved as
   plazas, markets, workshops, petrol stations, schools or mosques before lots are placed.
4. **Buildings.** Each lot picks an archetype (walk-up, shopfront block, workshop, villa,
   tower) and a height from the district profile, then a facade palette and a shop sign.
5. **Dressing.** Awnings, AC units, water tanks, satellite dishes, crates, parked vehicles,
   palm trees where the district calls for them.
6. **Anchors.** Shops (pickup), homes and offices (drop-off), petrol stations, and the
   player's garage are tagged during generation, so jobs always point at real places.

The ground is one flat plane, and a vehicle's height is not a gameplay variable: it is
pinned to road height every physics step, and the save file stores only the two ground
coordinates. Without that, a vehicle shoved inside a building collider could be pushed
down through the road, where the whole world sits above the camera and nothing brings it
back; and because the bad height was saved, the next launch started underground.

### 5.3 Street anatomy

A street is not one flat strip. Every street is built from the same cross-section, in this
order across its width, and every number in it is data in `data/streets/classes.json`:

1. **Carriageway**, in the middle, carrying the traffic. Two-way with a centre line on main
   and collector streets, one-way where the road graph says so.
2. **Bicycle lane** on both sides, between the carriageway and the parking bays.
3. **Parking bays** at the kerb, marked and 6 m long, where cars stand rather than random
   parked geometry.
4. **Sidewalk** on both sides, behind the kerb, in front of the buildings, with people walking
   along it.
5. **Building frontage**: doors, shopfronts and driveways that open onto the sidewalk, and the
   alleys narrower than streets that feed into it.

| Class | Total width | Carriageway | Bicycle lane each side | Parking each side | Sidewalk each side |
| Main | 12 m and up | width less 6.8 m | 0.7 m | 1.3 m | 1.4 m |
| Collector | 9 to 12 m | width less 4.6 m | none | 1.1 m | 1.2 m |
| Local | 6.5 to 9 m | width less 2.0 m | none | none | 1.0 m |
| Alley | under 6.5 m | width less 1.4 m | none | none | 0.7 m |

The total width is the width the road graph carries, so the cross-section, the block inset,
the sidewalk and the width the microbus refuses all come from one number. A 5 m alley leaves
a 3.6 m carriageway, which is under the 4 m a microbus needs and over the 2 m a tuk-tuk needs,
which is exactly how the alleys of Shubra work. A 13 m main street, which is what Downtown's
widest street is, leaves a 6.2 m carriageway with a centre line, bicycle lanes and marked bays
down both sides.

Where a road crosses the metro on its viaduct, it crosses on a bridge: a deck, abutments and
the clearance under it, so the crossing reads as a crossing rather than two things
intersecting.

### 5.4 Streaming on a phone

The city is cut into 64 m chunks. Each chunk owns its geometry, its collision body and its
prop instances, so a chunk that streams out takes all three with it.

- Full detail ring: 3x3 chunks around the player (192 m).
- Blockout ring: 7x7 (448 m), one merged low-poly mesh, no props, no signs.
- Beyond that: fog to a 480 m far plane, saturating at 98 per cent of the view and coloured from
  the sky's own horizon, so the edge of the world is never a visible line.
- Budget: at most one chunk built per frame, 4 ms ceiling. Chunk build work is queued by
  distance so a fast vehicle never outruns the build.
- Every box a chunk draws is committed into one MultiMesh with the colour carried per
  instance, so a chunk is one draw call.
- Signs are pooled Label3D nodes, capped at 40 visible, Arabic text shaped by Godot's
  HarfBuzz text server.

### 5.5 Traffic and people

Lane following on the road graph with simple car-following (gap to leader, brake if the
gap closes), yielding at junctions, and pedestrians on sidewalk paths that cross at
marked points. Agents spawn only inside the full detail ring and despawn behind the
player. Density per district and per hour of the in-game day, from the curve in 5.7.

### 5.6 District briefs

Each brief is the district in one paragraph: what it looks like, how wide its streets are,
which metro stops sit in it, what it trades, and therefore what a job there is worth. The
station is part of the brief, not an ornament next to it. Whatever is true of the
neighbourhood goes into the brief, and the brief is what the district data file is written
from. Each brief ends with its content list: the things that make this district itself,
against the shared catalogue in 10.2.

**El Marg and New El Marg.** Line 1: El Marg, New El Marg

Two stations, and the line ends here. New El Marg is the northern terminus; El Marg is the stop before it, and the two together are the district. Palms are the thing you see: the area is known for growing them, so the lots carry palm rows, irrigation channels and walled smallholdings between low brick houses, with unfinished red-brick upper floors on the newer blocks and a market street running off the station forecourt. Population 798,646 at the 2017 census. Design: the station forecourt is the district's front door and the tuk-tuk rank on it is where jobs start, so the stop and the neighbourhood are one place, not a marker next to a neighbourhood. The run to the centre is the longest on the map, which is exactly why the microbus pays here and the motorcycle does not: bulk produce, feed, bricks and building material, cheap per kilometre, slow to load. Palms are visible from the platform.

**Content.** Palms in rows of 4 to 8 per 100 m, irrigation channels, walled smallholdings, low
brick houses with unfinished upper floors, donkey carts, dust and sand along every kerb, a
dusty terminus forecourt with a tuk-tuk rank, a market street off it, produce and building
material in the back of pickups. Traffic police are rare here. Street cats are everywhere.

**Ain Shams.** Line 1: Ain Shams

Ezbet El-Nakhl has its own district, the next station north on Line 1, and is built as one.

Where the game starts. Workshops, small factories and repair yards behind the main street, 7 to 10 metre roads, 40 to 70 metre blocks, high traffic and no room to turn around. Cargo is machine parts, furniture, scrap and second-hand goods: heavy, awkward, and worth carrying three streets rather than three districts.

**Content.** Workshop and garage fronts with roller doors, tyres and scrap, machine parts on
the pavement, unfinished red brick and rebar overhead, tuk-tuk ranks at the main street and
the station forecourt, speed bumps on every minor street, rubbish piles, street cats, a
mosque, a school, a pharmacy, a kiosk and an ahwa per few blocks. Palms are rare: this is not
a green district.

**Matariya.** Line 1: El-Matareyya

Market streets. Mixed use, ground floors trading, upper floors living, 8 to 12 metre roads, 45 to 80 metre blocks. Produce, textiles and household goods move in small lots all day, so it is short-hop work and the tuk-tuk is the right vehicle until the motorcycle is paid for.

**Content.** A market street with awnings, stalls and produce carts, hand carts, mixed-use
buildings trading on the ground floor, textile and household goods shops, tuk-tuk ranks, the
ordinary furniture of mosque, pharmacy, kiosk and ahwa, and few palms.

**Shubra.** Line 2: Shubra Al Khaimah to Rod El-Farag

The densest district in the game. Alleys 5 to 8 metres, blocks 30 to 55 metres, traffic at its worst. Line 2's northern terminus at Shubra Al Khaimah sits across the governorate line in Qalyubia, which makes it the one station where the city on the map and the city on the sign disagree, and the game says so on the platform. Food, textiles and furniture in tiny consignments; the motorcycle and tuk-tuk own it.

**Content.** Alleys 5 to 8 m wide with laundry, dishes and water tanks overhead, balconies
almost touching across the street, a church and a mosque side by side, food, textile and
furniture shops, market stalls, dense microbus and tuk-tuk traffic, and almost no trees.

**Downtown.** Lines 1, 2 and 3: Sadat, Nasser, Attaba, Mohamed Naguib, Orabi, Al-Shohadaa, Bab El Shaariya, El-Geish

Old buildings, one-way streets 6 to 9 metres wide, and the three lines meeting in a triangle: Sadat and Nasser on Line 1, Attaba and Mohamed Naguib on Line 2, Nasser and Attaba again on Line 3. Documents, pharmacy runs, restaurant stock, hotel deliveries and anything fragile. This is where the metro earns its place in the game, because any two points here are one or two rides apart, and parking is the hard part.

**Content.** Colonial-era facades with iron balconies and tall ground floors, one-way
streets 6 to 9 m wide, crowds, hotel entrances, offices, pharmacies, banks and ATMs, traffic
police at the busiest junctions in the game, parked cars and taxis, formal planted palms, and
few tuk-tuks.

**Heliopolis.** Line 3: Al-Ahram, Haroun, Heliopolis, Alf Masken, El Shams Club, El Nozha

Villas, trees and wide streets, 10 to 16 metres, blocks 60 to 110 metres, low traffic. Long runs between pickups, so distance pays instead of volume. Fragile and premium cargo, passengers, and the old tram corridor reused as the main street. The motorcycle is quick here; the microbus makes the money on the airport-side runs.

**Content.** Villas behind walls with gardens, wide avenues with planted medians, street
trees and palms, the old tram corridor reused as the main street with rails still in the
asphalt, cafes with pavement seating, more cars than tuk-tuks.

**Nasr City.** Line 3: Stadium EM to Adly Mansour

Wide boulevards, 14 to 22 metres, blocks 90 to 160 metres, medium traffic that spikes when the stadium fills. Bulk cargo, event loads and long-distance work. Adly Mansour at the eastern end is an interchange with the light rail, so a job can begin at the very edge of the map and still be reachable without a vehicle.

**Content.** Wide boulevards with medians and street trees, office towers, malls and
government blocks, the stadium and its event crowds, microbuses and buses, and almost no
tuk-tuks.

### 5.7 The day

The game runs a real 24 hour clock. One game day is one real hour, so a game hour is two and
a half real minutes and a game minute is two and a half real seconds. That is the default. A
setting locks the clock to the device's own local time for a player who would rather the city
keep the hour their phone keeps; the clock mode is saved with the game.

The sun is placed from Cairo's latitude, 30.04 north, at the declination of the equinox, so
the game's sunrise is 06:00 and its sunset is 18:00 every day and the light crosses the sky
the way it does in Cairo. A seasonal curve is a data table away if it is ever wanted.

What follows the hour:

| Hour (game) | What changes |
|---|---|
| 05:00 | the metro's first trains leave; bakeries and the market open |
| 05:40 to 06:20 | dawn: the sun comes up, the sky warms, the street lights go out |
| 06:30 to 09:30 | morning rush: traffic and people at their peak, station crowds swell |
| 09:30 to 16:00 | the working day: shops open, workshops busy, the streets at three quarters |
| 16:00 to 19:30 | evening rush: the second peak, the metro at its tightest headway |
| 17:30 to 18:40 | sunset: long shadows, the sky turns, the first shop lights come on |
| 18:20 | street lights on, headlights on, lit signs and lit windows appear |
| 21:00 to 01:00 | the night economy: cafes and restaurants full, most shops shut, traffic thinning |
| 01:00 | the metro's last trains; the system is shut until 05:00 and no two-leg job is offered |
| 01:00 to 05:00 | the quiet hours: a tenth of the traffic, few people, delivery work still pays |

The multipliers behind those rows are data: `data/time/density.json` holds the traffic and
pedestrian multiplier for each half hour, `data/time/shop_hours.json` holds opening and closing
per shop type, and the first and last trains and the headways come from section 6.4.

**Light.** One directional sun with shadows from 05:40 to 18:20, a weak moon at night, a sky
colour, an ambient colour and fog keyed to the sun's elevation, and emissive materials for
street lights, shop signs, shop interiors, vehicle headlights and lit apartment windows. A
building's windows are authored with its facade, so the night pass is data, not a rebuild.

**Night is playable, not a filter.** The job markers stay visible (unshaded, and they carry a
light), the HUD has a minimap, headlights light the road, and there is a brightness setting,
because a night street on an OLED phone in a dark room is a different problem from the same
street at noon.

**Weather.** The city gets what Cairo gets: a haze that thickens through the afternoon, dust
in the air after a windy day, and the occasional khamsin that turns the sky yellow and drops
the far ring out of sight. There is no rain (10.3).

A day joins the lifetime totals when it is summarised at the roll. The lifetime ledger folds the
day's own summary, so money is in the wallet the moment it is earned, while a day a player quits
mid-shift keeps its money and never joins the figures the stats screen counts.

### 5.8 Finding your way

- **Map screen**: one map drawn at runtime from the road graph and the metro data, pannable
  and zoomable, with districts named, the three lines in their colours, all 89 stations, and
  the player's position and heading. Opened from the HUD and from the pause menu.
- **Minimap**: the same drawing at a fixed scale in the corner of the HUD, with the pickup and
  drop markers and the next turn.
- **Route line**: the driving route to the marker drawn on the road, replanned when the player
  leaves it, with a next turn arrow and its distance.
- **Station finder**: the nearest entrance, the lines it serves and the next train, from the
  same timetable the trains use.
- Nothing here is hand-drawn. If the map and the street disagree, the map is wrong and the map
  code is fixed.

## 6. The metro

The metro is a system in the game, not scenery. The three real lines are on the real map, in
the real order, because the player uses them: a job can be written as two legs, drive to a
station, ride, drive to the drop-off, and the fare comes out of the payout.

### 6.1 The three lines

**Line 1, New El Marg to Helwan.** 35 stations, 44 km, 4.7 km of it underground. Opened 1987,
extended to New El Marg in 1999. Nine-car sets, two three-car units coupled to a third.

1. New El Marg (Northern terminus, El Marg district)
2. El Marg (El Marg, palms and low brick houses behind the station)
3. Ezbet El-Nakhl
4. Ain Shams (Ain Shams district)
5. El-Matareyya (Matariya district)
6. Helmeyet El-Zaitoun
7. Hadayeq El-Zaitoun
8. Saray El-Qobba
9. Hammamat El-Qobba
10. Kobri El-Qobba
11. Manshiet El-Sadr
12. El-Demerdash
13. Ghamra
14. Al-Shohadaa (Interchange with Line 2, and the mainline Cairo station)
15. Orabi
16. Nasser (Interchange with Line 3)
17. Sadat (Interchange with Line 2, Tahrir Square)
18. Saad Zaghloul
19. Al-Sayeda Zeinab
20. El-Malek El-Saleh
21. Mar Girgis (Coptic Cairo)
22. El-Zahraa
23. Dar El-Salam
24. Hadayek El-Maadi
25. Maadi
26. Sakanat El-Maadi
27. Tora El-Balad
28. Kozzika
29. Tura El-Esmant
30. Elmasraa
31. Hadayek Helwan
32. Wadi Hof
33. Helwan University
34. Ain Helwan
35. Helwan (Southern terminus)

**Line 2, Shubra Al Khaimah to El Monib.** 20 stations, 21.6 km, 13 km of it in tunnel.
Opened 1996, completed to El Monib in 2005. Eight-car sets. This is the line with the first
tunnel under the Nile, and its northern terminus sits in Qalyubia, across the governorate
line.

1. Shubra Al Khaimah (Northern terminus, Shubra, on the elevated approach)
2. Koliet El-Zeraa
3. Mezallat
4. Khalafawy
5. St. Teresa
6. Rod El-Farag
7. Masarra
8. El-Shohadaa (Interchange with Line 1)
9. Attaba (Interchange with Line 3)
10. Mohamed Naguib
11. Sadat (Interchange with Line 1)
12. Opera
13. Dokki
14. El Bohoth
15. Cairo University (Interchange with Line 3)
16. Faisal
17. Giza (Giza mainline station)
18. Omm El-Masryeen
19. Sakiat Mekky
20. El Monib (Southern terminus)

**Line 3, Rod El Farag and Cairo University to Adly Mansour.** 34 stations, 41.2 km. Opened
2012, latest extension May 2024. Eight-car sets, operated by RATP Dev under a 15 year
contract from 2020. The two western legs join at Kit-Kat and run at a lower frequency than
the trunk.

1. Rod El Farag Corridor (Western terminus)
2. Ring Road
3. El-Qawmia
4. El-Bohy
5. Imbaba
6. Sudan
7. Cairo University (Interchange with Line 2)
8. Boulak El Dakrour
9. Gamat El Dowal
10. Wadi El Nile
11. Tawfikia
12. Kit-Kat (Where the two western legs join)
13. Safaa Hegazy
14. Maspero
15. Nasser (Interchange with Line 1)
16. Attaba (Interchange with Line 2)
17. Bab El Shaariya
18. El-Geish
19. Abdou Pasha
20. Abbassiya
21. Fair Zone
22. Stadium EM
23. Koleyet El-Banat
24. Al-Ahram (Heliopolis)
25. Haroun
26. Heliopolis (Heliopolis)
27. Alf Masken
28. El Shams Club
29. El Nozha
30. Hesham Barakat
31. Qubaa
32. Omar Ibn El Khattab
33. Haykestep
34. Adly Mansour (Eastern terminus, interchange with the LRT)

The order, the districts and the depth of each station are data, in `data/metro/line1.json`,
`line2.json` and `line3.json`. In the world, every station of a district stands on a street
and is joined to the road graph as an entrance and a platform, and consecutive stations are
joined by track that follows the streets between them rather than cutting across blocks. A
segment carries its own depth: open track at grade, a viaduct with piers, or a tunnel with a
portal where the line goes under.

### 6.2 Interchanges

Al-Shohadaa and Sadat join Lines 1 and 2. Nasser joins Lines 1 and 3. Attaba joins Lines 2
and 3. Cairo University joins Lines 2 and 3 on the Giza side. Adly Mansour joins Line 3 to
the light rail, which is the one place a job can leave the metro network entirely.

An interchange is built as one building with one set of gates, not two stations that happen
to be near each other, because the walk between platforms is part of the journey time and
part of the fare.

### 6.3 The fleet

Four generations of stock are in service, and the game runs them as four different things you
can see and ride.

**Line 1, old stock, 5000 Series.** 140 three-car sets. No air conditioning, built on the Paris RER MS61 pattern, run as 46 nine-car trains plus two spare sets: 52 sets by Alsthom and ANF in 1980 and 1981, 42 more in 1989 assembled at SEMAF in Helwan, 30 by Mitsubishi, Kinki Sharyo and Toshiba in 1992, then 9 in 1998 and 7 in 2001.

**Line 1, air-conditioned stock, 1000 Series.** 20 sets. Hyundai Rotem, nine cars a set, ordered in December 2013 for E£2.16bn, in service from 2015.

**Line 2, 6000 Series.** An original batch of unstated size plus 4 sets. Kinki Sharyo and Toshiba, eight cars a set, delivered from 1996 through the extensions to 2005. Four more sets, 32 cars, ordered in 2010 for delivery in 2013. The size of the original batch is not published.

**Line 3, 7000 Series.** 14 sets plus up to 32 sets. Kinki Sharyo and Toshiba, eight cars a set: seven sets for phase 1 and seven for phase 2. Then 32 sets, 256 cars, from Hyundai Rotem under the 2017 contract, of which 18 had been delivered by January 2022, plus 40 more trains ordered in 2022.

### 6.4 Headways and the working day

| What the game runs | Line 1 | Line 2 | Line 3 |
|---|---|---|---|
| Peak headway | 3.5 min | 2.45 min | 4:30 on the trunk, 9:00 on each west leg |
| Off-peak headway | 4.0 min | 3.0 min | 6:30 on the trunk, 13:00 on each west leg |
| First trains | 05:15 | 05:15 | 05:15 and 05:20 |
| Last trains | 01:00 | 00:00 | 23:29 to 23:33 |
| End to end | 79 min | 38 min | 58 and 60 min |
| Formation | 9 cars | 8 cars | 8 cars |
| Sets in service | 47 | 34 | 14 a branch, 28 both |
| Fleet with spares | 55 | 40 | 33 |

Every figure above is the operator's own where the operator publishes one, and each is cited
station by station in `data/time/metro_service.json`. The sources and the assumptions are in
`docs/METRO.md`, which owns them. `tests/train_test.gd` recomputes the sets a line needs from
that timetable on every run, so a headway that moves without the fleet following it fails the
suite instead of drifting here.

The round trip is two runs plus two turnarounds, the turnaround being the three minutes a set
takes to change ends at a terminus, which is what `data/metro/fleet.json` carries. The spare
ratio is 15 per cent, a planning assumption and not an operator figure.

Three shifts: early 05:00 to 13:00, late 13:00 to 21:00, night 21:00 to 01:00. Sets rotate
off at the end of a shift and the depot takes them: Line 1 at El Shohadaa and Helwan yards,
Line 2 at Shubra and El Monib, Line 3 at Adly Mansour. A train never appears or vanishes
mid-line in front of the player.

Because the fleet is finite, a delay propagates down the line instead of being absorbed,
exactly as it does in the real thing. A player who parks across a station entrance can watch
a queue of trains build up behind the one they blocked.

### 6.5 The timetable is data

`data/metro/line1.json`, `line2.json` and `line3.json` hold the station order, the segment
between each pair (length, curve, and whether it is underground, at grade or elevated), the
headway by time band, the dwell time, and the first and last departure. The timetable is
built from those files at load, so correcting a number is a data change, not a code change.

`data/metro/fleet.json` holds the four stock types, their formation, their top speed and
their acceleration, so a train that is late catches up at the rate its stock allows.

### 6.6 Stations as places, built without photographs

A station is a building. It has a name on the outside and on the platform, an enclosed
structure you can walk into, entrance and exit ticket gates, a concourse, and a platform
level, with escalators joining street, concourse and platform. An interchange is one building
with a platform level per line, passages between them, and signage that makes the change
readable; the northern termini and the stations where two lines meet get that treatment
rather than two separate sheds.

The depots are places too. Line 1's sets go to the yards at Al-Shohadaa and Helwan, Line 2's
to Shubra and El Monib, Line 3's to Adly Mansour, and those are built as depots with sheds,
sidings and stabling rather than as ordinary stations, because the player drives past them.

Trains run. Each line runs the number of sets its length, run time and headway need: about 38
nine-car trains on Line 1 at a 3.5 minute peak headway, 23 eight-car trains on Line 2 at 3
minutes, and 26 on Line 3's trunk at 4.5 minutes, with a 15 percent spare ratio. A set
arrives, stands at the platform for its dwell, and leaves; it never appears or vanishes
mid-line, and the shift change sends it to its depot.


No photograph of a Cairo station ships in the game. Every station is geometry we build
ourselves, from licensed reference.

- **A reference register.** For each of the 89 line stops, what the geometry was built from:
  the name it was derived from, its Arabic name, its coordinates and the derivation that
  produced it, held in the station's own file under `data/metro/stations/`, with the depth of
  every platform and a source URL per entry in `data/metro/station_depths.json`. No photograph
  is stored in the project and none ships in the APK: the register names what was read, and the
  geometry is ours.
- **A station kit.** About a dozen parametric parts: entrance canopy, ticket hall, stair and
  escalator run, platform slab, canopy bay, column, bench, bin, information board, line
  colour roundel, track bed, tunnel mouth. A station is an arrangement of those parts sized
  from its register entry, so El Marg and Sadat are the same kit and nothing like the same
  place.
- **Line colour does the navigation.** Each line has its own colour on the operator's network
  map, and every roundel, board and entrance sign in the game uses it, so the player learns
  the network from the street.
- A station with no reference yet is flagged as unbuilt in the register rather than quietly
  invented.

### 6.7 What is not verified

These are the holes in the metro data. Each is stated as an assumption in the game data or
left as a range, and none of them is invented.

- Line 1 headway: one source gives 2.5 minutes and the same source also gives 3.5 to 4. The
  game runs 3.5 at peak, the figure the JICA study settles on, and the 2.5 is flagged in the
  data as possible rather than used.
- Commercial speed: the 100 km/h figure is the top speed of the stock from a Wikipedia
  infobox, not the operator, and not an average with stops. The timetable uses about 40 km/h
  average, an assumption for all three lines.
- Line 2 original set count: only the eight-car formation and the 2010 order for four more
  sets are published. The original batch size is unknown.
- Line 3 length and station count: 41.2 km and 34 stations come from Wikipedia, not from the
  operator.
- Shift pattern: the operating window is published, the three shift split is our assumption.
- Per-station depth: assigned from the published totals and the governorate's classification,
  not surveyed, and the register flags the one station the sources disagree about.
- Fares: the ticket bands are the operator's own table, read in December 2026 and cited in
  `data/economy.json`; the rechargeable card the network also sells is not modelled.

Every source is listed in `docs/METRO.md`.

## 7. How it all fits: the foundation

Six systems could easily become six half-finished games. They are one system, and this is the
single thing they hang off.

**One core: the seeded city graph.** A single data structure of nodes and edges, generated
from one seed and stored in the save. Nodes are junctions, station entrances, platforms, shop
doors, home doors, petrol pumps, garage bays and loading zones. Edges are road lanes with a
width and a direction, pedestrian paths, and metro track segments.

- **Districts** are named regions of that graph with a profile attached: street widths, block
  sizes, density, palette, and which stations sit inside them. A district is not a separate
  scene file.
- **The metro** is edges and nodes on the same graph: track edges with a length and a speed
  limit, station nodes with a platform and a dwell time. The timetable is a second layer of
  times over those nodes, so a train and a tuk-tuk are both agents constrained to the same
  graph, and the fare and the travel time come from the same arithmetic the traffic uses.
- **A job** is two nodes on the graph plus a cargo and a clock. Route cost is a path over the
  graph, so the game can price a job by driving, by metro, or by both without a second
  routing system.
- **Vehicles** are physics bodies bound to road edges. **Progression** is reputation per
  district region, so unlocking a district is unlocking part of the graph, and the map screen
  is a drawing of the graph rather than a hand-made picture that can drift out of date.

One seed, one graph, one save. Everything else hangs off it, and nothing gets a second copy
of the map.

**A district exists because of its line.** The station comes first, the street that feeds it
comes second, the market or workshop cluster grows on that street, and the jobs and the cargo
type come from what that cluster trades. That is why El Marg sells bulk produce and building
material and Downtown sells documents and fragile stock, and why the district you unlock next
is the one the metro reaches next.

**A job can start at a station.** A two-leg job is written as pickup, metro leg, drop-off:
drive to El Marg station, park, ride Line 1 to Nasser, walk the last 200 metres. The payout
subtracts the fare, the clock keeps running through the ride, and the game only offers the
job if the two legs together beat driving the whole way, so the metro is a real choice and
not decoration.

## 8. Jobs, money, progression

**Order model**

```
job = {
  id, customer_name, district,
  pickup_anchor, dropoff_anchor,
  cargo_type, slots, fragility,
  distance_m, time_limit_s,
  base_fee, per_km,
  state
}
```

**Payout**

```
gross   = base_fee(cargo) + per_km * distance_km * vehicle_class_multiplier
time    = gross * 0.25 if delivered under 60 percent of the limit, else 0
damage  = gross * cargo_damage_fraction
fuel    = distance_km * fuel_per_km * fuel_price
net     = gross + time - damage - fuel
```

Base fees by cargo (EGP): parcel 25, food 30, water crates 35, gas cylinder 45,
furniture 70, electronics 90. Per km: 6 EGP. Vehicle class multiplier: motorcycle 1.0,
tuk-tuk 1.15, microbus 1.35 (bigger vehicle, bigger jobs). Fuel price 13 EGP per litre.

**Money sinks**: fuel, repairs (body health below 40 percent costs progressively more),
upgrades, vehicle purchase, garage rent per day (small, 15 EGP, keeps the pressure on).

Every rate above is data. `data/economy.json` holds the per km rate, the cargo fee table, the
vehicle class multipliers, the fuel price, the damage share, the repair curve, the rent, the tow
fee, the fare bands, the reputation weights and the district gates, each with the reasoning
beside it, plus the earnings band the balance pass is measured against. `data/upgrades.json`
holds the four upgrades, their levels and their prices.

**The band, and where it comes from.** A clean hour has to keep between 800 and 1,100 EGP, with
950 as the target, and the band is derived from what an hour costs and what the vehicles cost
rather than from what the formula happens to pay:

- About 300 EGP of any hour is spoken for before the player saves anything: a tank (104 on the
  tuk-tuk), the wear the hour puts on the body (3 per cent of a 6,000 rebuild, so 180) and the
  15 of rent.
- The floor of 800 leaves 500 clear, which is the 6,000 motorcycle in seven and a half clean
  hours, and a full rebuild in the same. Below it a clean hour stops being progress.
- The ceiling of 1,100 puts the 26,000 microbus at 24 clean hours. Above it the upgrade ladder
  is a formality and the three vehicles arrive in one evening.

"Kept" means the net of every delivery after fuel and damage, less the body wear the hour put on
the vehicle, less the day's rent. Gross is not the measure, because it leaves out the two sinks
that arrive later. The measured hour is in `docs/PERF.md`, and `tests/economy_test.gd` is what
goes red when the band and the job limits drift apart in silence.

**The time limit has to pay for the empty leg.** Delivery time runs from the moment the job is
accepted, which includes the drive to the pickup, and on sixty real offers that empty leg ran
from 0 to 994 m against a loaded leg of 363 to 1,063. So the limit is
`(loaded distance + 600 m) / 6 * 1.7`, clamped to 90 and 600 seconds: 600 m of empty leg for the
mean, a fifth of the time again for the traffic the pace does not model, and 1.7 times a clean
run. The bonus line is 0.9 of the limit rather than 0.6, because at 1.7 times a clean run a clean
run already uses about 59 per cent of it: measured over forty offers a clean run used 0.37 to
0.84, median 0.60, so at 0.6 the bonus was a coin flip on the pace alone. At 0.9 every clean run
earns it and a run that stands still for a tenth of its limit does not. The line is written beside
the number in `data/economy.json`, and `tests/job_time_test.gd` reads it from there.

**Progression**: reputation per district rises with clean deliveries and falls with
wrecks and abandoned jobs. Reputation gates districts. Money gates vehicles and upgrades
(engine, tyres, cargo rack, suspension). No XP bar, no currency the player has to buy.

**The day**: one game day is 24 game hours and one real hour (5.7). A shift is one game day,
and it ends with a summary: deliveries, distance, earned, spent, reputation change and the hour
it ended at. Job time limits are written in game minutes, so a limit reads the same whether
the clock is compressed or locked to the phone.

**Difficulty** is three presets over the same rules, so it changes pressure and never physics:

| Preset | Time limits | Damage taken | Traffic and people |
|---|---|---|---|
| Relaxed | 40 percent longer | half | two thirds |
| Standard | as written | as written | as written |
| Hard | 25 percent shorter | one and a half times | full, and a harder rush |

**Getting unstuck**: there is no state the player cannot leave. Out of fuel, the vehicle is
towed to the nearest petrol station for 30 EGP and a quarter of an hour of game time.
Wrecked, it is towed to the garage and the repair is a bill, not an end; the starter tuk-tuk is
never taken away. A job that expires costs reputation and never cash. A vehicle stuck against
geometry is reset to the nearest road node with R, and the job timer keeps running. Money
never goes below zero.

## 9. Staying offline

- No `INTERNET` permission in the Android manifest. The APK cannot open a socket even if
  someone adds code that tries.
- No account, no login, no analytics SDK, no ad SDK, no crash reporter that phones home.
- Save data is one JSON file in the app's private storage (`user://save_v1.json`), written
  atomically (temp file, then rename) with one backup slot that the previous save rolls into.
  It carries a `save_version` and a migration per version, so an old save loads into a new
  build instead of being thrown away.
- What the save holds: money, reputation per district, unlocks and upgrades, the current
  vehicle with its condition and fuel, the cargo in hand, the job and its state, the game
  clock and the clock mode, the player's position and district, the world seed, the settings
  and the lifetime stats. Nothing else: the city is regenerated from the seed, not stored.
- The clock stops while the app is backgrounded. A player who comes back to a paused job gets
  the time they left, not a job that expired in their pocket.
- A save that fails to parse falls back to the backup; if that fails too, a new game starts
  with a notice. Phase 9 hardens this and adds the safe mode screen.
- The world is generated from a seed stored in the save, so it does not need to be
  downloaded and does not change between sessions.
- All art, audio and fonts ship inside the APK.

## 10. Art and audio

**Look.** Stylized semi-realistic: real proportions, real light. Vehicles, buildings and
people keep believable scale, silhouette and material response, and the streets read as
Cairo. The stylization is in the level of detail and the material set, not in a cartoon
shader: no cel shading, no outline pass, no exaggerated proportions. Everything is
authored and budgeted for a mid-range Android phone.

Where realism is cheap and worth it: a real sun angle with warm bounce light, dust in the
air, wet-road specular after rain, emissive shop signs at night, correct wheelbases and
vehicle proportions, baked ambient occlusion in vertex colors.

Where realism costs too much on this hardware: photogrammetry, 4K textures, real-time
global illumination, screen space reflections, per-pixel subsurface scattering. Those stay
out of the plan.

Two asset classes get a closer call, with the tradeoff stated rather than a wholesale
switch:

- **Signage.** Semi-realistic, and generated rather than modelled: Arabic and English shop
  names drawn from data onto small atlas textures with weathered paint, backlit at night.
  Hand-painted signs would look better and cost days per district. Generated wins.
- **Vehicles.** The three hero vehicles are the one class worth hand-authoring, because the
  player looks at their own vehicle for the whole session and its proportions sell the
  handling. CC0 vehicle kits are usually low-poly and cartoonish, so kit chassis are used
  as a blockout reference only; the three hero bodies get real proportions and a small PBR
  material set, and every other vehicle in traffic stays a kit-level model.

**Pipeline.** glTF (`.glb`) drops into `assets/models/` with a fixed scale and pivot
convention (1 unit = 1 m, origin at the base center, forward is -Z). A `.import` profile
sets LODs and compression. Ready-made CC0 packs (Kenney, Quaternius) are the base for
vehicles, characters, city props and audio; anything the packs do not cover is built as
simple procedural geometry with vertex colors. Every asset gets an entry in `CREDITS.md`
with its license.

**Signage.** Generated in engine: Arabic and English shop names from a data list, rendered
with an OFL Arabic font (Cairo or Noto Naskh Arabic), shaped by Godot's text server.

**Audio.** Engine loops pitched by speed and load, tyre and skid, horns from traffic, the vehicle's
door and the hit itself, cargo rattle on hard hits, the player's own footsteps, district ambience,
the train's roll, doors and chime, the station's gate and ticket machine, UI clicks, two radio loops.
All CC0, all short, mono where positional, compressed for mobile.

**The mix.** Five buses — Master, Music, UI, Engine and Ambience — and every part sends to
Master, which carries a high-pass at 150 Hz, a compressor (threshold -18 dB, ratio 3:1, attack 6 ms,
release 120 ms) with 10 dB of makeup, and a hard limiter at a -1.5 dBFS ceiling. The high-pass takes
out the band a phone's own speaker cannot move, so the compressor and the limiter work on what can be
heard; the makeup is what puts the programme near the ceiling instead of 12 dB under it; and the
ceiling sits half a decibel below -1 so that the waveform between two samples stays under -1 dBTP. `scripts/core/audio_director.gd` builds them and nothing
else does; `AudioDirector.ensure()` is idempotent and safe to call from anything about to make a
sound.

| Bus | Trim | What plays on it |
|---|---|---|
| Music | -6 dB | the radio, whose own -8 dB puts a station 14 dB down |
| UI | -2 dB | every interface sound, four voices |
| Engine | -3 dB | engine, tyre, skid, horn |
| Ambience | -9 dB | district beds, positional traffic and crowd, platforms |

Ducking is a bus stepping back and lifting itself; overlapping ducks keep the deeper one and the
later one owns the release. The interface sounds that must be heard — payout, delivery, error,
purchase — duck Music by 6 dB for 1.2 s, and the engine's duck follows speed and load.

The loudness target is a true peak and not a loudness unit: nothing leaves Master above -1 dBTP,
measured four times oversampled, which is what keeps a phone speaker inside the format when a payout
lands on a horn on top of a radio station. A loudness unit needs an analyser over a real programme, and the trims above are the mix
until one exists. Long loops are Ogg Vorbis and one-shots are 16-bit PCM WAV, because the engine
refuses IMA ADPCM WAV at import and at load. Loops are levelled to about -26 dBFS A-weighted and
decode under -1.5 dBFS.

The recordings themselves are in `data/audio/pack.json`, one entry per file with its source page,
its licence, what was done to it and its measured peak, built by `tools/audio_pack.py` from CC0
sources. A file that arrives replaces the one stream it names and leaves the rest generated, so
the game is audible with no pack at all.

### 10.1 Asset sources and licences

What we take, and from where:

- **CC0**: Kenney (vehicles, city props, UI, audio), Quaternius (characters, nature),
  Poly Haven (HDRI and a few textures). Take, modify, ship, no attribution required. We
  credit anyway.
- **CC-BY**: some textures and Mixamo animation clips. Usable with visible attribution in
  the in-game credits screen and in `CREDITS.md`. Mixamo has its own terms: animations may
  be baked into our characters, never redistributed as a standalone animation pack.
- **OFL**: fonts, Cairo and Noto Naskh Arabic for signage and UI.
- **Ours**: procedural geometry, generated signage, hand-authored hero vehicles, all code.

What we do not do: unpacking a shipped commercial game and pulling meshes, textures, audio
or code out of it. Technically it is often possible, and it is still copyright
infringement, it breaks the store terms, and it puts the whole project at risk the moment
the game is published. The pipeline never takes that route. If a specific look from a
specific game is the goal, we reproduce the look with licensed assets and our own geometry.

Enforcement: `CREDITS.md` carries one line per asset (file or folder, source, author,
licence, URL, what was changed), and `scripts/check_assets.sh` fails the build when a file
under `assets/` has no credits entry. Fictional shop names and no real brand marks.


The catalogue below is the demand list for the art pass: every thing a Cairo street contains,
named, with how it is made and the phase that builds it. Nothing appears in the game unless
it has a row here or in a district brief, and a district is not finished until every row of
its brief is either built or struck out with a reason. Struck out is allowed; forgotten is
not.

| Code | How the thing is made |
| --- | --- |
| **P** | Procedural. Placement, count and variation come from the district seed; the shape is a primitive or a small parametric model. |
| **O** | Our own model. Geometry authored for this game, in `assets/models/` or assembled in code. Ours to ship. |
| **L** | Licensed pack. CC0 or CC-BY, with a `CREDITS.md` entry and a file in `assets/`. Never extracted from a commercial game, never a photograph we have no rights to. |

Where a thing is both functional and visual, the phase that makes it work comes first and the
art pass that replaces the placeholder second, as in `3.8 / 6.2`.

### 10.2 What a Cairo street contains

Present in every district unless a district brief in section 5.6 says otherwise. Counts are
design budgets, not measured facts, and the point of writing them down is that the art pass
can be checked against a number instead of an impression.

#### 10.2.1 Ground and road surface

| Item | Made by | Phase | Notes |
| --- | --- | --- | --- |
| Asphalt with patch repairs, seams and colour drift | P | 3.2 / 6.2 | Three material variants, blended by noise on the seed, never a flat fill |
| Lane markings: dashed centre, solid edge, stop bars | P | 3.8 | Decals laid from the lane data, not painted into the road texture |
| Pedestrian crossings | P | 3.8 | Zebra at junctions and outside schools; pedestrians cross only here (4.3) |
| Speed bumps (matalat) | O + P | 3.8 | 1 per 80 to 120 m of minor street, full width, painted yellow and black. Functional: they slow the vehicle |
| Kerbs | P | 3.3 | 15 to 18 cm, granite grey, broken at every shop entrance and driveway |
| Pavement slabs, cracked and lifted | P + O | 3.3 / 6.2 | Slab grid with a few tilted and missing slabs per block |
| Potholes, standing water, sewage pooling | P | 6.2 | Decals with a normal map; water pools in the low corner of the block |
| Manholes and drain grates | O | 6.2 | Cast iron, at least one per block, some missing their cover |
| Sand and dust at the kerb line | P | 6.2 | A thin wedge of sand along the gutter, the single strongest "this is Egypt" cue in a road surface |
| Tyre marks and oil stains | P | 6.2 | Decals at junctions and outside workshops |

#### 10.2.2 Street furniture and the stuff of the street

| Item | Made by | Phase | Notes |
| --- | --- | --- | --- |
| Streetlights, sodium, curved arm | O | 6.2 | One per 25 to 30 m, alternating sides. Emissive at night (6.6) |
| Utility poles with sagging cable bundles | O | 6.2 | One per 35 m, cables catenary between poles, the skyline of every Cairo street |
| Traffic lights, vehicle and pedestrian heads | O | 4.2 / 6.2 | Built with the junction controller so the light the player sees is the light traffic obeys |
| Road signs: stop, no entry, one-way, speed, height limit | O | 3.8 | Arabic and English on the same plate, as the real ones are |
| Street name plates, blue with white lettering | O | 3.8 | Fictional street names, generated from the seed and stored on the graph node |
| Advertising billboards and shop banners | O | 3.8 | Fictional brands only, no real logo or mark |
| Rubbish bins and municipal skips | O / L | 6.2 | One bin per 60 m, skips at market corners |
| Rubbish piles and bags | P + O | 6.2 | Scattered at empty lots and kerb ends; the district is not clean |
| Bollards, plastic barriers, tyres used as barriers | L / O | 6.2 | |
| Minibus and bus stop shelters | O | 6.2 | Where the microbus waits, with a bench and a route board |
| Tuk-tuk rank markings and shade | O | 3.8 | At the station forecourt and the market; a shed, a bench, two waiting tuk-tuks |
| Kiosk (koshk) | O | 6.2 | Newspapers, cigarettes, drinks, phone credit; 1 per 120 m of main street |
| ATM booth and bank frontage | O | 6.2 | Downtown and Nasr City only |
| Public water cooler (sabil) and clay water jars (zeer) | O | 6.2 | Outside mosques and workshops |
| Gas cylinder stacks | O | 6.2 | Outside the shop that sells them |
| Scaffolding on unfinished buildings | O | 6.2 | Bamboo or steel, on the top floor of an unfinished block |
| Street cats | O + P | 6.2 | Ambient, non-colliding, 1 per 40 m, sit and bolt |
| Street dogs | O | 6.2 | Rare, at the edge of the district, at night |
| Pigeon coops on roofs | O | 6.2 | Downtown and Shubra rooftops |
| Café furniture: plastic chairs, tables, backgammon, shisha | O | 6.2 | Outside the ahwa, spilling onto the pavement |
| Street food carts: koshary, feteer, corn, sweet potato | O | 6.2 | The cart is a landmark people navigate by; 1 to 2 per market street |
| Tea seller with stove and glasses | O | 6.2 | On the pavement, near the rank |
| Juice stand | O | 6.2 | |
| Hand cart (karro) | O | 6.2 | Pushed by a person, moves along the pavement |
| Donkey cart | O | 6.2 | El Marg and New El Marg only |
| Market stalls with awnings | O | 6.2 | Matariya and Shubra; struck daily, so they exist by day only |

#### 10.2.3 Buildings, facades and roofs

| Item | Made by | Phase | Notes |
| --- | --- | --- | --- |
| Building archetypes: unfinished red brick, painted concrete, tiled facade, villa | O | 3.3 / 6.2 | Four archetypes minimum per district, no two adjacent lots identical (3.3 gate) |
| Exposed rebar on unfinished upper floors | O | 6.2 | The single most recognisable Cairo building detail |
| Ground-floor shopfronts with rolling shutters | O | 3.8 | Shutters up or down by time of day |
| Awnings and canvas canopies | O | 3.8 | Cloth, faded, sagging |
| Shop signs: hand-painted, lightbox, neon | O | 3.8 | Fictional names from `data/shop_names.json`; Arabic shaping matters |
| Balconies: concrete, iron, glass, enclosed with laundry | O | 3.8 | Laundry lines procedural between balconies |
| AC units, window and split, with drip stains | L / O | 3.8 | 2 to 10 per building, the drip stain under each |
| Satellite dishes | O | 3.8 | 3 to 8 per building, clustered on the roof edge and the balconies |
| Roof water tanks | O | 3.8 | One to three per building, steel or plastic |
| Rooftop sheds, storage, chicken coops | O | 6.2 | |
| Staircase doors, iron gates, intercoms, building numbers | O | 6.2 | Numbers in Arabic-Indic digits, as on the real doors |
| Graffiti, posters, pasted notices | P | 6.2 | Decals, fictional content |
| Mosque: dome, minaret, loudspeakers, green light | O | 3.3 / 6.2 | A landmark type, one or two per district |
| Church | O | 6.2 | Shubra and Downtown |
| School with wall and gate | O | 6.2 | A landmark type; children outside at the right hours (4.3) |
| Office block, government block, mall | O | 6.2 | Downtown, Nasr City |
| Petrol station: canopy, pumps, kiosk, air and water | O | 3.3 / 6.2 | Functional in phase 5: you refuel here |
| Workshop and garage: roller door, tyres, lift, scrap | O | 3.3 / 6.2 | Ain Shams and Matariya; the anchor type that makes a job pickup |
| Pharmacy with green cross | O | 3.8 | A landmark type; pharmacy runs are a Downtown cargo |
| Bakery with bread rack | O | 6.2 | |
| Villa wall, gate, garden fence | O | 6.2 | Heliopolis only |

#### 10.2.4 Vehicles and traffic objects

| Item | Made by | Phase | Notes |
| --- | --- | --- | --- |
| Parked cars, sedan and hatchback | L / O | 4.1 / 6.3 | 1 per 12 m of kerb where parking is allowed; they are also an obstacle |
| Moving cars | L / O | 4.1 | 30 in the detail ring (phase 4 gate) |
| Microbus, generic Hiace shape | O | 6.3 | Waiting at stops, loading, cutting across lanes; a job cargo and a hazard |
| Tuk-tuk, parked and moving | O | 6.3 | Ranks at stations and markets; traffic in the dense districts |
| Motorcycle and scooter with a delivery box | O | 6.3 | Filtering between cars |
| Bicycle | O | 6.2 | Delivery boys |
| Pickup and lorry with a load | O | 6.2 | Building material, produce |
| Public bus | O | 6.2 | |
| Fuel tanker | O | 6.2 | Rare, petrol station delivery |
| Train, four generations | O | 6.5 | 5000, 1000, 6000 and 7000 Series at their real proportions |

#### 10.2.5 People

| Item | Made by | Phase | Notes |
| --- | --- | --- | --- |
| Pedestrians: men, women in hijab, women without, children, elderly | O + L animation | 4.3 / 6.3 | 60 in the detail ring; walk the pavement, cross at the crossings |
| Street vendors and tea sellers | O | 6.2 | At their carts, animated idle |
| Cart pullers | O | 6.2 | With the cart, walking |
| Traffic police, white uniform | O | 6.2 | At the two busiest junctions per district |
| Schoolchildren in groups | O | 6.2 | Morning and afternoon only |
| Station crowds | O | 4.3 | Swell before a scheduled arrival, thin after |
| Garbage collectors with a cart | O | 6.2 | Dawn hours |
| The player, as a character | O | 6.3 | Seen when out of the vehicle, at a station or a shop door |

#### 10.2.6 Metro and station content

| Item | Made by | Phase | Notes |
| --- | --- | --- | --- |
| Station entrance: canopy, stairs, signage, line colour | O, built from the station's own file | 3.6 / 6.4 | Every station has an entry in `data/metro/stations/` naming what it was derived from |
| Platform, track bed, third rail, tunnel portal, viaduct pier | O | 3.5 / 6.4 | Underground, at grade and elevated marked as such |
| Metro signage, route boards, ticket gates, turnstiles | O | 3.8 | Line colours from the operator, station names from `docs/METRO.md` |
| Station kiosks, vendors, litter, seating | O | 6.4 | |
| Trains | O | 6.5 | See 2.4 |

#### 10.2.7 Nature

| Item | Made by | Phase | Notes |
| --- | --- | --- | --- |
| Date palms | L | 3.7 / 6.2 | El Marg rows of 4 to 8 per 100 m; a few elsewhere |
| Street trees and ficus | L | 6.2 | Heliopolis and Nasr City mostly |
| Planters and window boxes | O | 6.2 | |
| Irrigation channels and smallholding plots | P | 3.3 | El Marg and New El Marg |
| Weeds and grass tufts at the kerb | P | 6.2 | |
| Birds: pigeons, kites | O | 6.2 | Ambient, no collision |

#### 10.2.8 Atmosphere

| Item | Made by | Phase | Notes |
| --- | --- | --- | --- |
| Sky, sun, day and night, fog | P | 6.6 | Noon and 22:00 must look like different games |
| Dust haze | P | 6.7 | |
| Rain and wet roads | P | 6.7 | Changes handling |
| Emissive signs at night | O + P | 6.6 | Shop signs and streetlights carry the night look |

### 10.3 Deliberately not in the game

Written down so that "we forgot" and "we decided against" are different things. This list is
part of the art direction: the things we leave out are as deliberate as the things we build.

- Real brand names, logos or shop names. Every shop and every product name is fictional.
- Real photographs of stations, streets or people. Station geometry is built from licensed
  reference, and no photograph ships in the APK.
- Political posters, party banners, campaign faces, and any security or military installation
  or checkpoint. Traffic police are in; anything political or armed is out.
- Recognisable real individuals.
- Graphic injury, blood, or dead bodies. Crashes are physical comedy and cost money.
- Anything extracted from a commercial game, in any form.
- Rain and wet roads. Cairo gets about 25 mm of rain a year, and a wet-road shader, a second
  set of road materials and a re-tuned handling model for a handful of days is a poor trade on
  the device with the least headroom. Dust, haze and the khamsin are in (5.7, 10.2.8) because
  they are the weather the city actually has.
- Multiplayer, cloud saves, accounts, leaderboards, and anything else that needs a server. The
  game is offline by design (section 9).
- Photo mode, achievements as a service, in-app purchases, and any second currency.
- A prayer time solver. The five calls happen at fixed times from a data table, so the city
  sounds right without claiming to be an astronomy instrument.

### 10.4 How the list is checked

- **Phase 3.7 and 6.2** check their work against 10.2 and the district briefs in 5.5 rather than
  against taste.
- **The phase 6 gate** requires a tick or a struck-out reason for every row of every district
  brief in 5.5, and for every row of 10.2 in at least one district.
- **`CREDITS.md`** is filled from the rows marked **L**: each one needs a register entry
  before `scripts/check_assets.sh` will let the build through.
- **A new item** found mid-build gets a row in 10.2 and a line in its district brief first, with
  its provenance and the phase that builds it, and then it gets built. The list leads, the code
  follows, and the phase entry in `docs/PHASES.md` is edited in the same commit.

### 10.5 The quality bar

This is the standard a build is judged against, not a wish list. It is checked from phase 3 on
by the tests named here, at every gate.

**Buildings read as Cairo buildings, not boxes.** Every street-facing elevation carries at
least four of: an inset window grid with at least 6 cm of reveal, balconies with railings, a
shopfront with a shutter and an awning, floor bands or a cornice, wall-mounted AC units, a
satellite dish, a laundry line, a roof water tank, a parapet, an external staircase, or a sign
band. No street frontage above 4 m may be one unbroken box. The ground floor of a street-facing
building is a shopfront unless the archetype is a walled villa or a school. Roofs carry
clutter: tanks, dishes, sheds, aerials. Windows are authored with the facade so the same
building can light up at night.

**Street furniture gets the same treatment.** A lamp post has a base, a column and a head that
lights. A sign has a face and a frame. A bin has a lid. Furniture is placed by rule rather than
scattered: at least four pieces per 100 m of street, at least two of them lit at night, and
none inside a lane, a parking bay or a doorway.

**The game stays soft.** On the reference device in section 12 it holds 30 fps, and the
per-chunk draw call, triangle and instance budgets are measured by `tests/budget_test.gd` on
every build. `scripts/dev/perf_probe.gd` records draw calls, primitives and frame time at four
viewpoints and four times of day into `docs/PERF.md`. A build that is over budget fails the
gate, and the fix is the geometry, not the budget.

## 11. Tech stack and architecture

```
res://
  project.godot
  scenes/        main.tscn, map_screen.tscn, metro_map.tscn
  scripts/
    main.gd      the application root: the world, the clock, the jobs, the audio, the screens
    core/        game_state, save_system, balance, controls, vehicle_condition, the audio nodes
    world/       city_generator, city_graph, district_spec, chunk, chunk_manager, street_section,
                 lot_builder, building_archetypes, facade, dressing, station_builder, metro_alignment
    vehicles/    vehicle, vehicle_spec, motorcycle, tuktuk, microbus, chase_camera, cargo
    life/        walker, traffic_agent, street_life, pedestrian_agent, station_crowd, home
    agents/      junction_controller, traffic_reactions, agent_pool
    time/        clock, sky, city_lights, weather
    metro/       timetable, train_service, train_agent, train_audio, metro_stock
    jobs/        job, job_system
    economy/     payout, fares, metro_ticket, earnings_sim
    progression/ reputation, shift, day_summary, lifetime, upgrades, vehicle_shop, save_v2, stats
    ui/          hud, screen_router, main_menu, pause_menu, garage_screen, job_board, map_screen,
                 metro_map, line_strip, station_finder, journey_planner, minimap, settings,
                 locale, a11y, onboarding, radio, touch_controls, ui_audio
    import/      asset_rules, asset_import
    dev/         the probes and captures: perf_probe, draw_call_probe, hour_street_shot, build_vehicles
  assets/        models/, textures/, audio/, fonts/
  data/          districts/, metro/, streets/, time/, audio/, locale/, jobs/, economy.json,
                 cargo.json, vehicle_specs.json, upgrades.json, shop_names.json
  tests/         *_test.gd, run_all.sh
  tools/         audio_pack.py
```

**Autoloads**: `Game` (state, money, reputation, current vehicle), `SaveSystem`,
`Jobs` (job generation and lifecycle), `Audio` (bus and one-shots).

**Vehicle physics**: a kinematic arcade controller on `CharacterBody3D`, not a rigid-body
wheel simulation. Reason: deterministic, cheap on mobile, and tunable per vehicle with
about ten numbers. Longitudinal acceleration with a falloff near top speed, quadratic
drag, speed-dependent yaw rate, lateral velocity damping for grip, reduced grip on
handbrake for drift, collision damage from relative impact speed. Every one of those
numbers is in the vehicle spec table above and in `data/vehicle_specs.json`.

**Renderer**: GL Compatibility. It runs on the widest range of Android GPUs, and the art
style does not need anything Forward+ gives. Mobile renderer stays available as a quality
option later.

**Saves**: versioned JSON, `save_version` field, a migration function per version, one
backup slot, and the field list in section 9.

**Accessibility, settings and language.** Arabic and English, Arabic by default, in
`data/locale/*.csv` with an RTL-safe layout, and no string that clips in either. Nothing
relies on colour alone: job markers carry a shape and an icon as well as a colour. Text scale
in three steps, reduced motion turns off camera shake and head bob, a flash limit covers
strobe-like effects, every sound the player is meant to act on has a subtitle or an on-screen
cue, haptics on or off, interact as a tap or a hold, left and right handed control layouts, and
a night brightness slider. Settings hold the quality tier, the clock mode, the language, the
audio buses, the controls, accessibility, and a save reset.

## 12. Performance budgets

The reference device is a mid-range Android phone of the kind this game will actually be
installed on: a Snapdragon 6-series or equivalent, 4 GB of RAM, a 1080 by 2400 screen. Every
number below is measured, on that class of phone or in the build, and a gate build is not done
until the numbers are written down.

| Metric | Budget | Measured by |
|---|---|---|
| Frame rate | 30 fps locked, a 33 ms frame | the phone |
| Frame time, 95th percentile | 40 ms or better over a ten minute drive | the phone |
| Draw calls per 64 m chunk, full detail | 12 | `tests/budget_test.gd` |
| Triangles per 64 m chunk, full detail | 120,000 | `tests/budget_test.gd` |
| Instances per chunk | 6,000 | `tests/budget_test.gd` |
| Mesh memory per chunk | 3 MB | `tests/budget_test.gd` |
| Draw calls in frame | 220 | `scripts/dev/perf_probe.gd` |
| Visible triangles in frame | 800,000 | `scripts/dev/perf_probe.gd` |
| Chunk build | 4 ms, one chunk per frame | `tests/chunk_test.gd` |
| Physics bodies awake | 40 | profiler |
| Runtime memory | 400 MB | the phone |
| Battery drain | 12 percent per hour or less | the phone, a 30 minute sample |
| APK size | 90 MB ceiling, 60 MB target | the build script |
| Cold start to menu | 6 s | the phone |

A chunk is its box layer plus one MultiMesh per surface of each shipped model it carries, and one collision body, so a chunk's draw calls are its surfaces (at most 48, D-035) and
its triangles are its instances times twelve. That is what makes the per-chunk numbers cheap to
check in a headless suite: the suite builds every chunk of the world and counts.

Quality tiers (low, medium, high) change render scale, shadow distance, prop density, traffic
count and texture size. Auto-detected on first run, changeable in settings.

**Thermal policy.** The game holds 30 fps rather than dropping frames. If the 95th percentile
frame time stays above 40 ms for ten minutes, the quality drops one tier and the HUD says so
once. The 60 fps option exists on the high tier only, because a phone that cannot hold it will
throttle and end up slower than 30.

## 13. Testing and verification

- **Headless suite** (`tests/run_tests.gd`, run with `godot --headless --script`): city
  generation determinism, road graph connectivity, payout math, save and load round trip,
  vehicle spec sanity, chunk streaming bounds.
- **Boot smoke**: run the main scene headless for 300 frames and fail on any engine error.
- **Budget check** (`tests/budget_test.gd`, headless): builds every chunk of the world and
  fails the suite when any chunk is over its draw call, triangle, instance or mesh memory
  budget. It runs on every build, not only at a gate.
- **Rendered probe** (`scripts/dev/perf_probe.gd`): boots the real scene in a window, walks
  four viewpoints at four times of day, and records draw calls, primitives and frame time into
  `docs/PERF.md`. Its geometry counts are the real ones; its frame times are software
  rendering in the build container, so they prove the counts and never stand in for the phone.
- **Build verification**: every build runs `apksigner verify` and `aapt2 dump badging`,
  and the report records package name, version, min and target SDK, permissions (must be
  empty) and APK size.
- **Device testing**: needs a real phone. Not available in the build environment, so
  device performance is measured by the owner and reported back into `docs/PERF.md`.

### 13.1 Version numbers and releases

The version number follows the phase, so anybody holding a build knows how far the game has
got without opening it.

- **The minor number is the phase.** Phase 1 shipped as 0.1.0, phase 2 ships as 0.2.0, and
  so on to 0.10.0 for phase 10. A build from the middle of a phase is not released.
- **The patch number is for fixes inside a phase.** A fix shipped to the same phase bumps
  it: the phase 1 audit fix went out as 0.1.1. A patch never adds a feature.
- **versionCode goes up by one on every release**, so a new build always installs over the
  one before it.
- **Every release is tagged `v0.<phase>.<patch>`** with the phase named in the title, and
  its body lists what a player would notice or what was fixed since the last version, in
  plain language. Not a changelog of commits.
- The same rule is written in `docs/BUILD.md`, next to the build that produces the file.

## 14. The ten phases

Each phase ends with a build you can install and play, and each phase is split into
sub-phases that build and run as they land. The build and test gate sits at the end of every
phase, and each gate says what it checks. The full list is in `docs/PHASES.md`.

1. Playable core: tuk-tuk, one district, one job loop, save.
2. Three vehicles with distinct handling and cargo.
3. The city and the metro on the map: every district the lines run through, three lines, 89
   stations, streaming, the map screen.
4. The clock, traffic, people and the timetable: the day and its light, lane AI, crowds,
   trains running to the published headways.
5. Economy, fares and progression: jobs, two-leg metro orders, upgrades, reputation, saves.
6. Art pass, including the stations and the trains: models, lighting polish, dust and haze.
7. Audio pass, including platform and train sound.
8. UI, onboarding, Arabic and English, the metro map and journey planner, settings,
   accessibility.
9. Performance and device hardening.
10. Polish, balance, QA, release build.

## 15. Risks and open decisions

- **Device performance is unmeasured until the owner installs a build.** Every budget above
  is a design target, not a measurement. Phase 9 exists to close that gap with real
  numbers from a real phone.
- **Arabic shaping on low-end GPUs.** Label3D text is cheap but not free. If the sign
  budget hurts, signs move to a baked atlas.
- **Streaming stalls at speed.** The motorcycle at 85 km/h covers 23 m/s, so a 64 m chunk
  is 2.8 s away. The one-chunk-per-frame budget has to hold or the world pops.
- **89 stations is a lot of geometry and a lot of reference work.** Phase 3 builds them
  from a kit so station 89 costs an arrangement of parts, not a new building.
- **The metro data has holes**, listed in section 6.7. The worst is the Line 1 headway, where
  two sources disagree. The timetable is data, so correcting it later is a data change, but
  the balance pass in phase 5 has to assume one of the two numbers.
- **The day at one real hour may read as too fast.** A game hour is two and a half real
  minutes, so the light visibly moves while the player drives and a shift is one real hour. If
  it feels rushed, the length of the day is one number, and the clock mode that follows the
  phone is the fallback the plan already ships.
- **The quality bar costs geometry.** Facade articulation multiplies the boxes per building by
  an order of magnitude. It is affordable because a chunk commits as one MultiMesh, and it is
  exactly what the per-chunk triangle budget watches.
- **A phone that throttles.** The thermal policy drops a quality tier instead of dropping
  frames, and it says so once rather than silently changing the game under the player.
- **Scope.** Ten phases is a lot of game. The order is chosen so that stopping after any
  phase leaves something complete and playable rather than half of two systems.

## 16. What runs where

The build environment is a Linux container with one core and 2 GB of RAM. Godot 4.7.2,
a JDK 17 and the Android SDK (build-tools 36, platform 36) are installed and the APK
export works there, verified by signature and manifest. What it cannot do is run the game
on Android hardware: there is no device and no usable emulator. So the pipeline produces
and verifies APKs, the headless suite and boot smoke test prove the code runs, and
on-device performance and feel are checked by the owner.
