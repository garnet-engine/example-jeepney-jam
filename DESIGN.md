# Jeepney Jam

Your jeepney's accelerator is stuck at full speed. Your street is barely two lanes wide. It is packed with motorbikes, tricycles, scooters, e-trikes, pedestrians and food carts. Every few metres someone raises a hand for a ride. Swing the open back of the jeepney toward them so they can dive in. Swing it out again at their stop to send them flying through their doorway. Collect ₱500 as fast as you can. Then go home and nap in the sun.

This is an arcade pickup-and-drop driving game. Steering is exaggerated and the speed is ridiculous, and everything breaks. The tone is a loud, affectionate exaggeration of Philippine streets and jeepney culture. Nothing in it should feel mean. The joke is the chaos, the bravado and the jeepney, never the people.

---

## 1. Pillars

1. **Always flat out.** There is no throttle and no brake. You can steer and you can swing the back. Every decision is made at top speed.
2. **The back of the jeepney is the tool.** Picking up, dropping off and drifting all come from one input: swinging the rear left or right.
3. **Everything reacts.** Every person, vehicle, stall and loose prop is built from pieces. Every hit sets off a big physical reaction that is easy to read.
4. **Chaos you can read.** The screen is frantic, but hailers, destinations and fare values stay readable through it.
5. **Short and replayable.** A run lasts about 3–5 minutes. Your score is your time to ₱500.

---

## 2. Core loop

```
 drive ──► spot raised hand (₱10–₱30 badge)
   ▲              │
   │              ▼
   │      swing rear toward them at the right distance
   │              │
   │     ┌────────┼──────────┐
   │   too far  in band   too close
   │   (dives    (dives    (you bowl them
   │   into      in, seat   over, −₱1)
   │   traffic)  assigned)
   │              │
   │              ▼
   │      destination doorway marked ahead
   │              │
   │              ▼
   │      inside drop zone: hold swing → angle dial
   │              │
   │      release ─► passenger launched at dial angle
   │              │
   │      ┌───────┴────────┐
   │    in the door      hits wall/obstacle
   │    coins land ₱     coins bounce off ₱0
   └──────────────┘
```

---

## 3. Controls

There are only two axes. Both work on keyboard and gamepad from day one.

| Action | Keyboard | Gamepad |
|---|---|---|
| Steer | A / D or ← / → | Left stick X |
| Swing rear left / right (hold) | Q / E or J / L | LT / RT (analog depth = swing angle) |
| Pause | Esc | Start |
| Confirm / skip | Enter / Space | A / Cross |

On iOS:
- **Steering is by tilting the device.** Hold it in landscape and roll it like a steering wheel.
  - Steering responds directly, with no deliberate lag or overshoot. Having to rotate the device is awkward enough on its own. Extra clumsiness could be added later if it turns out to be wanted.
  - Centre is calibrated at the start of each run and recalibrated from pause.
  - Settings adjust sensitivity and offer an on-screen steering slider instead of tilt, for accessibility.
- **Swing by swiping left or right anywhere on screen.**
  - A quick swipe is a flick.
  - Keeping the finger down after swiping holds the swing. That starts a drift, or opens the dial in a drop zone.
  - Lifting the finger releases the swing and launches the passenger.
  - The length of the swipe sets the swing depth.

A connected MFi or other game controller uses the gamepad mapping. macOS and iOS ship first. Linux, Windows and possibly Switch come later. Keep input behind named actions so new hosts only add bindings.

A swing means pressing in a direction and holding it. Its effect depends on how long you hold.

| Time held | Effect |
|---|---|
| 0 – 0.35 s, the **flick window** | The body yaws so the rear kicks toward the chosen side, by up to about 40°. The velocity vector stays locked to the pre-swing direction, so the jeepney keeps sliding straight while its back end sweeps the curb. This is the window for pickups. |
| > 0.35 s, the **drift** | The velocity bends toward the new heading. Rear-left means nose-right, so a left swing turns you right, away from that curb. Steering adds to the drift or catches it. Releasing snaps the rear back with a little overshoot wobble. |
| Held inside a drop zone | The angle dial opens. See §5. Releasing launches the passenger. |

Steering on its own is twitchy and fast-acting, with almost no inertia: a yaw rate of about 110°/s at full lock. The rear swing is a separate input that does not replace steering. You can steer against a swing to slide sideways down the street.

---

## 4. Picking up passengers

### Hailers
- Potential passengers stand at the road edge with one arm raised. They wave harder as you approach.
- A floating **fare badge** above them shows 1–3 ₱10 coins: ₱10, ₱20 or ₱30.
  - ₱10: destination 250–400 m ahead.
  - ₱20: 500–750 m ahead.
  - ₱30: 900–1,300 m ahead.
- A flat **dive ring** on the ground around each hailer appears once you are within about 60 m. It has a red inner disc ("too close") and a green band ("dive here"). An outer edge marks the furthest jump.

### The dive
- A hailer commits to a dive when the rear door enters their reaction cone. That happens when the door is within about 4.5 m and swinging toward them, or when it passes them during a flick.
- The dive is a ballistic leap aimed at where the rear door is predicted to be. The result depends on the door's actual distance when they leave the ground.
  - **In band, 1.2–3.2 m:** they somersault into the back. They land on a free bench seat and add their fare and destination.
  - **Too close, under 1.2 m:** the body of the jeepney hits them first. They tumble over the roof and land in traffic. −₱1, no fare.
  - **Too far, over 3.2 m:** they fall short, belly-flop into the road and bounce off something passing. No charge, no fare.
  - **Full (12/12):** they hit the crowded doorway, bounce off the passengers already hanging on, and land in traffic. No charge, no fare.
- The band sizes are first guesses for tuning. The ring shows them so the mechanic stays readable at speed.

### Capacity
- There are 12 seats on two inward-facing benches, six per side, as in a real jeepney. The HUD shows a 12-pip seat bar.
- When the jeepney is full, hailers' rings turn grey with a "PUNO!" ("full") stamp. They still dive if you swing at them, and they bounce off.

### Special fares
Almost every fare is an ordinary local commuter. Now and then a **special fare** hails instead. A special fare has a distinct silhouette, a fare badge with its own icon, and a condition that changes its tip.
- At most one special of each kind is on the road or on board at a time.
- One spawns roughly every 400–700 m, with weights tuned in playtesting.
- Their fares are normal: 1–3 coins.
- Their condition shows on their badge and on their row in the destination list, including any live tip value.

| Fare | Look | Condition and tip |
|---|---|---|
| **The Couple** | A big, sunburnt older white man in a loud floral shirt, cargo shorts and socks with sandals. His Filipina wife carries the handbag, holds the umbrella and visibly runs the outing. | They hail side by side, under one badge with a heart linking them, and both dive in on the same pass. **If both board, each pays their fare + 50%.** If only one boards, that one sulks on a bench making a phone call. They take up a seat and pay **nothing** on delivery. The other one is left shaking a fist at the roadside. Both must be in the band, and two seats must be free. They share a destination and are launched together, holding hands, from one dial throw. |
| **The Backpacker** | A white man in baggy elephant-print pants, a loose linen shirt, bead bracelets and barefoot sandals, with an oversized backpack and a phone held up to film everything. | Always tips **+25%**. Cheers at near misses and films the chaos. |
| **The Free Spirit** | A young white woman with dreadlocks, grungy layered clothes, a woven bag and a tattered hammock strapped to her pack. | Tips **+100%**, but **only if the jeepney hits no people** between her pickup and drop-off. That includes pedestrians, hailers and riders on a vehicle you hit. Her badge shows a peace sign. The first person you hit cracks it, she gasps, and the tip drops to 0. Hitting props and empty vehicles is fine. |
| **The Veteran** | An older American ex-military man with a high-and-tight haircut, a unit cap, aviators and a cigar. He sits ramrod straight and then leans *into* the turns. | Adds **+5% tip for every distinct object or person the jeepney hits** while he is aboard. The bonus is uncapped and his badge counts it up. Each hit still costs ₱1. On a ₱30 fare each hit pays back ₱1.50 in tip, so he makes carnage slightly profitable. He shouts encouragement at every impact. |

The special fares satirise tourist and expat archetypes through costume, props and behaviour. They are a light cast of characters, not a target. The wife in The Couple is a full character in her own right, not a punchline. The locals stay ordinary, varied commuters.

---

## 5. Dropping off passengers

### Destinations
- Each passenger gets a **destination doorway** on the side of the street ahead: a sari-sari store, a carinderia, a barbershop, a church door, an internet café or a laundry shop.
- The doorway gets a tall bobbing marker with the passenger's portrait chip and fare. An edge arrow points to it while it is off screen.
- The **drop zone** is the 25 m of road before the doorway, painted as a chevron stripe on the near lane.
- **Overshoot:** once you are 5 m past the doorway without releasing them, the passenger yells "PARA!" ("stop!") and bails out the back into traffic. No fare, no charge, and the seat is free again.
- **Replies:** as each passenger lands, they shout back in a comic speech bubble at the top of the screen, on the side of the street their stop is on, with a synthesized voice line. Thanks ("SALAMAT PO!") for a delivery, delight ("ASTIG!") for a perfect throw, a jagged angry bubble ("BWISIT!") for a wall, and "LAMPAS NA!" ("we passed it!") for an overshoot. Special fares have their own lines.

### The angle dial
1. Inside a drop zone, hold the swing toward the doorway's side.
2. A comic-style half-dial appears beside the rear of the jeepney. An arm sweeps back and forth across a range of about 120°. A **target wedge** marks the angle that would carry the passenger into the doorway, worked out from the jeepney's current position and yaw.
3. Time slows to 0.45× while the dial is open (and briefly to 0.7× for the first 0.2 s of any swing), for at most about 1.2 s of real time. The dial auto-releases at the end.
4. On release, the passenger is launched along the angle the arm was at. Their speed comes from the jeepney's speed plus the swing.
   - **Perfect, centre of the wedge:** they tumble cleanly through the door, and a "PERFECT!" stamp appears. They also pay a **₱5 tip**.
   - **Good, inside the wedge:** they get in through the door, with a clatter.
   - **Miss:** they hit the wall, a pillar, a stall, a parked trike or a power pole beside the door.
5. If more than one passenger's zone overlaps, the one whose doorway is nearest is launched first.

**You are paid only on delivery.** Boarding pays nothing. A fare and all of its tips are paid at the moment of a Perfect or Good throw, when the passenger goes through the doorway. A Miss, an overshoot or a passenger who never gets delivered pays nothing: no fare and no tips, including any tip the Veteran had built up or the Free Spirit had still intact. The fare badge and tip counters show what you *would* be paid.

The wedge narrows for longer fares, and the arm sweeps faster when you are swinging harder. Big fares are therefore worth more and also harder to land.

The launch is simulated as a real dynamic body. A successful throw gets a small trajectory assist so it always reads as going through the door.

---

## 6. Money and scoring

| Event | Pesos |
|---|---|
| Successful delivery through the door (₱10 / ₱20 / ₱30 fare) | +10 / +20 / +30 |
| Perfect delivery tip | +5 |
| Special-fare tips (§4), paid only with a successful delivery | +25% to +100% of the fare, or more |
| Hit any person, vehicle, stall or prop | −1 per distinct object, charged once per object, not per fragment |
| Boarding, missed dive, overshoot, failed throw | 0 |

The flat ₱1 charge is deliberate. A hit costs almost nothing, but not nothing, which gives the game its flippant disregard for life and property. Hitting lots of things is expected and part of the fun. The charge is a running joke on the HUD more than a deterrent: each hit flicks a little "−₱1" off the total. Collisions really cost you indirectly, through lost timing and missed fares.

Percentage tips are paid in whole pesos, rounded to the nearest peso with halves rounded up. The ₱5 Perfect tip stacks with any special-fare tip.

- The run ends the moment the total reaches **₱500**. You need about 22–30 deliveries, depending on your mix of fares. (The goal was ₱1,000; it was halved after playtesting because runs ran long.)
- The total can **go negative**. It shows in red as *UTANG* ("debt"). That lets a reckless driver dig a hole they have to climb out of.
- **Score is elapsed time.** The results card shows:
  - time
  - deliveries
  - perfect throws
  - dives missed
  - passengers bowled over
  - objects smashed
  - total pesos spent on damage
  - medal: Gold / Silver / Bronze / *Pasado* ("passed") against time targets set in playtesting
  - special fares delivered, and the tips they paid
  - personal best for the difficulty, saved locally in the same way as the existing examples' settings

### Comic coin panel
- Every launch opens a tilted comic panel in the bottom-right corner, lasting about 1.6 s. It has a halftone background, a thick ink border and a slight shake.
- Inside, coins tumble toward the driver's **wooden coin organiser**, the stepped tray found on every jeepney dashboard.
- On success, the coins drop into their slots with a "KA-CHING!" and the total ticks up.
- On failure, the coins bounce off the rim and scatter out of the frame with a "TOINK".
- The coins are real 2D physics (`garnet-physics`) inside a `Viewport`, composited as a HUD layer. If you deliver passengers quickly in a row, the panels stack slightly, like a cascade of comic pages.

---

## 7. The world

### Street generation
Everything is generated procedurally so every run is different and unpredictable. That includes the road and the buildings, props, people, vehicles and vendors along it. A run seed makes a run reproducible.

**Road.** The road is an infinite **centreline spline** generated in about 40 m segments.
- A slow "mood" walk alternates between **straight stretches**, 80–250 m long with only gentle drift, and **windy stretches**, 60–200 m of linked bends with randomised curvature, direction and tightness.
- Windiness rises gradually with distance travelled, then eases off so the player gets breathers.
- Curvature is limited by how fast the jeepney can turn at top speed while drifting, so every bend can be driven.
- Width varies smoothly between about 9 and 12 m. The narrowest squeezes only happen on straights.
- Road width, curvature range and stretch lengths are tuning parameters exposed in one table.
- Road surface, curb, gutter and broken sidewalk are lofted along the spline. Lane markings and texture detail adapt to the local width.

**Set-pieces.** Set-pieces are scattered along the road with weighted probabilities and spacing rules:
- bridge over an estero (canal)
- intersection with cross traffic
- basketball-court plaza
- fiesta stretch with banderitas (bunting) and a band
- school zone with a crossing guard
- roundabout with a statue
- market row
- trike terminal

**Frontage.** Building frontage fills both sides from a grammar that varies:
- lot width and storeys
- materials: concrete, corrugated iron, wood or painted block
- awnings, balconies and window grilles
- signage text and colour
- door placement
- clutter, such as water tanks, satellite dishes, plants and laundry

Each building contributes zero or more **doorways** that can be used as destinations.

**People, vehicles and vendors** are assembled from part catalogues with a random body, clothing, colour and props. No two need look alike.

**Placement in each segment:**
- hailers
- destination doorways
- vendors with crowds
- walkers
- parked vehicles
- oncoming and same-direction traffic
- overhead clutter

**Streaming.** Segments are generated about 300 m ahead of you and dropped about 60 m behind. Their entities, meshes and bodies go back to pools.

**Destinations** are always **ahead on the route**, so you never have to navigate a map.

**Walls and buildings are solid.** Hitting a building at speed bounces the jeepney off at an angle with sparks and a scrape. You lose speed briefly, and it recovers fully within about 0.8 s. You never stop.

### Set dressing, every chunk dense
- Low concrete and corrugated-iron shopfronts with painted signs: SARI-SARI, VULCANIZING, LOAD NA DITO ("buy phone credit here"), BIGASAN (rice shop), FOTOCOPY.
- Laundry on lines across the street, tarpaulin banners, potted plants, plastic chairs, gas canisters.
- Barangay-hall (village-hall) arches, stray chickens and aspin (street) dogs that dodge almost every time.
- **Spaghetti power lines** and tangled cables between leaning poles, with transformer cans.
- Basketball hoops nailed to poles. Rubber tyres on corrugated roofs.

### Difficulty
There are two difficulty levels, chosen on the title screen. They use the **same road width and generator**. Only the traffic flow changes.

| Level | Traffic | Feel |
|---|---|---|
| **One-Way** (normal) | All moving traffic travels in your direction. Parked vehicles still line the curbs. | The whole width is effectively one lane going your way. There is room to dodge, since you only ever overtake. |
| **Two-Way** (hard) | Same-direction and oncoming traffic | Half the road is coming at you. You will hit things often, and dodging well is the skill that separates good times from great ones. |

Personal best times and medals are recorded separately for each level.

### Always a way through
A run with no hits at all must be possible, if very hard. The street is planned for it:
- **Clear pickups and drop-offs.** Hailers and drop-off doorways are planned with the street, one segment ahead of anything being placed. Nothing parks along the curb where the rear swings out (12 m before a hailer to 8 m after; the whole drop zone to 5 m past the door), and no stall, prop or bystander stands on the pavement the passenger crosses. Only these planned doorways become destinations.
- **No closed road.** Each moving vehicle predicts where it will meet the jeepney. If at that point the other traffic would leave less than a 3.6 m gap, or it would sit where the rear is about to swing for a pickup or drop-off, it pulls in to its curb. Oncoming traffic that still can't leave room stops and waits; same-direction traffic eases off.
- **Traffic edges aside.** Vehicles near the jeepney steer for the nearest line that misses its body, swung-out rear included, but at only 1.5 m/s sideways. A jeepney closing fast still catches them, so they stay obstacles while the middle of the road tends to open up.

### Traffic
Vehicles appear in up to three roles, chosen when they spawn. Two-Way uses all three. One-Way uses only same-direction and parked.
- **Oncoming (Two-Way only):** they come at you in the opposite lane, sometimes drifting into yours to overtake or dodge a trike. You have to dodge them, so they are the main source of last-second swerves.
- **Same direction:** you overtake them constantly because you are always faster. They pull out, cut in and stop dead to drop passengers.
- **Parked:** at the curb, double-parked or half on the sidewalk. Riders sit on them or lean against them.

All traffic is built from parts so it can come apart.

| Type | Behaviour | Variants |
|---|---|---|
| Motorbike | Weaves between lanes, cuts in. 1–4 riders. | Rider with a box of chickens, a family of four, a delivery rider with a huge backpack, a habal-habal (motorbike taxi) with a plank of cargo |
| Tricycle (motorbike + sidecar) | Slow and overloaded. Stops anywhere. | Sidecar roof stacked with cargo, passengers on the roof, school run with eight kids |
| Scooter | Fast and erratic, swerves into gaps | Helmetless, umbrella-holding, rider on their phone |
| E-trike / e-bike | Golf-cart shaped, slow, wide | With a canopy and plastic curtains, cargo bed of water jugs |
| Pedicab / padyak (bicycle with a sidecar) | Very slow, hugs the edge | Driver sleeping in the sidecar while parked |
| Parked vehicles | Static until hit | Owner-type jeep, trike queue at a terminal |

Moving traffic follows lane splines offset from the road centreline, with simple avoidance: slow down, swerve, honk. Oncoming drivers play chicken, holding their line until the last moment, then panicking. A rider might bail sideways or wobble into the curb. Riders and cargo are separate pieces that separate on impact. A parked vehicle may pull out as you approach.

### Pedestrians
- They walk along the edges, cross without looking, stand in groups and **gather around vendors**.
- Each one is built from about 10 rigid parts: head, torso, upper and lower arms, legs, plus props such as an umbrella, phone, plastic bag, bilao (woven tray) or baby carrier.
- The variety comes from body shape, clothing, hats, hairstyles and props. Examples: school uniforms, office workers with ID lanyards, lolas (grandmothers) with umbrellas in the sun, a basketball team in jerseys, a nurse, a delivery rider on foot, a tita (auntie) with a fan.
- Near misses trigger dodges: a leap backwards, a dropped bag, a shaken fist.

### Street vendors (crowd magnets)
Each vendor has a stall made of breakable parts and draws a crowd of 3–8 people.

| Vendor | Breakable bits |
|---|---|
| Fishball cart | Wok, skewers, sauce jars, umbrella, gas canister |
| Taho vendor (silken tofu seller) | Shoulder pole, two aluminium buckets, cups |
| Isaw / BBQ grill | Grill grate, skewers, charcoal (with a spark burst), electric fan |
| Sorbetes (ice cream) cart | Painted wooden cart, three tubs, cones and scoops that fly |
| Fruit stand | Mango and banana pyramids that become dozens of bouncing fruit |
| Halo-halo stand | Glass cups, an ice-shaver wheel |
| Balut vendor | Basket of eggs (a burst of eggs) |
| Sari-sari window | Hanging sachet strips, candy jars, a soft-drink crate |

---

## 8. Collisions and destruction

**Breakable assemblies.** Every breakable object is an ECS entity tree. While the object is intact, a root entity holds a single compound body:
- **Kinematic** for anything that moves under its own control: moving traffic, walkers, vendors pushing carts, hailers.
- **Fixed or sleeping** for anything at rest: parked vehicles, stalls, props.

On a hit above a threshold impulse, the root **shatters**. Its child parts become separate dynamic bodies that inherit the root's linear and angular velocity plus an impulse from the hit.

Joints keep some sub-assemblies attached loosely, for example:
- a wheel on a revolute joint
- a sidecar on a joint that breaks
- a person's limbs on spherical joints with limits

People become **real ragdolls** of about 10 jointed bodies. They tumble over the roof, flop, slide and then blend back to an animated get-up.

**Exaggeration**
- Impulses are multiplied by about 2.5×, with extra upward lift. Hit objects arc high and spin.
- Hit stop: a 40 ms freeze plus a camera kick on every big impact.
- Impact stamps such as "BLAG!", "KRASH!" or "ARAY!" ("ouch!") pop up at the contact point.
- People tumble over the roof of the jeepney, cartwheel into traffic and land in a heap. A heap lands, slides, then gets up and shakes a fist. **No gore, no lasting injury.** They always get up.
- Stalls burst: umbrellas spin off, wheels roll away, food sprays as particles (Effekseer) and as small physics bodies.

**Chain reactions.** Flying debris and people can hit traffic. Those hits are free, since only hits from your own jeepney charge you. They set off more mayhem.

**Budget**
- At most about 350 active dynamic debris bodies.
- Debris sleeps quickly. Debris older than 6 s or more than 40 m behind fades out and returns to the pool. An object that gets up again counts as "recovered".

---

## 9. The jeepney

- **Shape:** a long-nose army-jeep front with a stretched passenger body. It is about 2.1 m wide and 7 m long, with a flat roof and roof rack.
- **Gaudy chrome:** multiple **chrome horse** hood ornaments, a forest of side mirrors, whip antennas with plastic streamers, and a mudflap row.
- **Paint:**
  - airbrushed side murals generated from SVG/vector art, in original designs such as a sunset with a tamaraw (a dwarf buffalo), or a fiesta
  - pinstripes and stickers
  - a hand-lettered **route signboard** ("BACLARAN–DIVISORIA"-style, but with fictional place names)
  - a name painted across the nose
  - a mirrored, bead-curtained rear entrance with a grab bar
  - running-board LED strips
- **Inside:**
  - two inward-facing padded benches
  - a dashboard altar with a Santo Niño-style figurine, rosary and fuzzy dice
  - a "God Bless Our Trip" plaque
  - the wooden coin organiser
  - a small bell cord along the ceiling
- **Driver:** visible through the windscreen. He has a towel on his shoulder, a cap and a cigarette tucked behind his ear (unlit), and his elbow is out of the window.
- **Exaggerated motion:** the body rolls up to 15° in turns, the suspension squashes on impact, and the whole chassis wobbles after a swing.

### Passengers in the back
- Every passenger on board sits visibly on a bench and reacts to the forces from the jeepney's motion: lateral g, yaw jerk and impacts.
- Calm poses: holding on, scrolling a phone, holding a chicken.
- Panic poses, by increasing force:
  1. gripping the bar
  2. arms around their neighbour
  3. half-standing
  4. legs flying out the back with both hands on the grab rail
- Sustained hard drifting keeps them at the top level. Hits jolt the whole cabin.
- Passengers riding "sabit", hanging off the rear step, also flap in the wind.
- **On the edge of danger, never over it.** Passengers swing wildly, slide down the bench and dangle out the back, and they look like they *could* fall out. They never actually do.
  - Their limbs are driven by a spring pose that follows cabin forces, while their grip point stays pinned to the grab rail or the bench.
  - Falling out could be added later as an optional rule.
- Passing coins forward ("Bayad po!", "here's my fare!") appears as a hand-to-hand pass along the bench after each pickup.

---

## 10. Camera and presentation

- **Third-person chase camera:**
  - raised about 4.5 m above the jeepney and about 9 m behind it, looking down about 18°
  - the jeepney fills the bottom-middle of the frame, with its roofline near the screen centre
  - about 60% of the frame shows the road ahead
- **Look-ahead:**
  - the camera aims into turns and pulls back slightly during drifts
  - FOV widens from 62° to 70° on long straights for a sense of speed
  - camera shake on impacts, scaled down by a setting
- **Look: cel-shaded comic book.**
  - All of the following is game-authored: custom material shaders and screen-space passes written in the example, built on general engine shading capabilities (§12).
  - **Toon lighting:**
    - two or three flat light bands per material
    - a hard-edged noon sun shadow (Shadow3D) that falls into the darkest band
    - a thin warm rim light, so silhouettes pop against busy backgrounds
  - **Ink lines:**
    - bold outer silhouettes plus interior creases, drawn by an edge pass on depth and normals
    - line weight scales with distance, so foreground objects get chunky lines and the distance stays clean
    - characters and breakables are slightly heavier than buildings
  - **Halftone dots** in shadow bands and the sky gradient, with a subtle paper grain over the frame
  - **Flat, saturated colour:**
    - a hot tropical palette
    - murals and signboards painted as flat vector art
    - no photo textures: surface detail comes from shapes, ink and the wear described below
  - **Punk, grungy wear:** almost nothing looks new. The cel look should feel scrappy and lived-in, like a photocopied punk zine, not clean and glossy.
    - **Dings and dents:** a small dent is a few vertices pushed in. A chipped corner is a bevel knocked off.
    - **Chipped paint:** shows bare metal or primer, scraped edges and rust blooms.
    - **Patches and repairs:**
      - mismatched replacement panels
      - tape, wire and zip-tie repairs
      - faded and sun-bleached patches
      - peeling stickers and posters
      - grime gathered in creases and along the bottoms of walls
    - **Wear makes the shading interesting.** Chips and bare metal get a hard specular band of their own. Dents break the flat light bands into jagged shapes. Grime darkens the shadow band. Scratches and edge wear get short, broken ink strokes. The result is lively highlights inside the flat bands.
    - **Rules for applying wear:**
      - Wear is applied procedurally to every generated object, with the amount varying per object.
      - Dings and dents are applied to the mesh geometry.
      - Chips, rust, grime, fading and scratches go in a per-object wear mask. The game's toon shader reads that mask and the ink pass uses it.
      - The jeepney is the most battered of all: chrome horses missing an ear, a cracked mirror, a mural repainted over an older one.
    - **Live damage:** collisions add fresh dings and scrapes to whatever was hit, including the jeepney. The jeepney gets steadily more beaten up over a run.
  - **Comic motion effects:**
    - action lines at the screen edges while drifting
    - motion smears on flying debris
    - "pow" bursts behind impact stamps
    - sweat drops and panic lines over passengers
  - heat shimmer in the distance and dust puffs at the wheels, both drawn as inked shapes
- **HUD:**
  - pesos (big, top centre)
  - timer (top right)
  - seat pips (top left)
  - list of the next destinations with distance bars
  - comic coin panel (bottom right)
  - all lettered in a hand-painted signboard font
- **Audio:**
  - horns, at all times and from everyone
  - tyre squeal, the diesel engine always at the limiter
  - barker call-outs of route stops
  - "PARA!", "BAYAD PO!", "ARAY!" and "PUNO NA!" ("full!") voice stings
  - vendor bells (taho "TAHOOO!")
  - a brassy, upbeat original loop with fiesta drums, which speeds up as you near ₱500

## 11. Screens

1. **Title:**
   - The jeepney is parked under a mango tree, with the signboard flipping between "START", "SETTINGS" and "EXIT".
   - START asks for the difficulty, One-Way or Two-Way, and shows the best time for each.
2. **Run.**
3. **Finish:**
   - At ₱500 the jeepney skids to a stop, then the screen cuts to the driver at home.
   - He sits in a plastic lawn chair under the full sun. His shirt is rolled up over his belly, the classic hot-weather roll. His cap is tipped over his face, and he snores as his chest rises and falls.
   - Next to him stands a small folding table with a mostly empty glass and a bottle of **Alfonso** brandy. The bottle is turned so only part of its label shows: a glimpse of the crest and the edge of the lettering. People who know it will recognise it, but the label is never shown head-on.
   - Heat shimmer, a cicada drone, the jeepney parked behind him and a chicken wandering past.
   - The results card slides in as a comic panel.
4. **Pause and settings** reuse the menu patterns of the existing examples:
   - graphics
   - audio
   - camera shake
   - slow-mo (dial and flick) on or off, an accessibility option

---

## 12. Engine mapping

### Modules used

| Need | Garnet module |
|---|---|
| Entities, systems, fixed and update phases | `garnet-ecs` (World, Schedule, Systems, Actions for timed sequences such as the finish cutscene) |
| Scene graph, transforms, extraction | `garnet-scene`, `scene-data` (Transform3D) |
| 3D rendering, shadows, outlines, batched draws | `graphics` Frame3D / Shadow3D / Outline3D / DrawBatch3D, with GL, Metal or Vulkan renderers |
| Procedural meshes (bodies, wheels, carts, horses) | `Garnet::Model::Geometry` box / revolve / loft, as used by Salt Ledger |
| Rigid bodies, compound colliders, sensors, raycasts | `garnet-physics3d` (Rapier) and `physics3d-scene` (`BodyDescription`, `Simulation#bind`) |
| Coin panel physics | `garnet-physics` (2D) and `physics-scene` |
| Particles (food spray, sparks, dust, smoke) | `effekseer` and `effekseer-scene` |
| HUD, comic panels, menus | `garnet-vector`, `text` / `text-layout`, `ui`, Viewport / Clip / Mask |
| Murals, signboards, stamps | `svg` → texture |
| Sound | `audio` and `audio-scene` (positional horns and impacts) |
| Input | `garnet-input` named actions over GLFW keyboard and gamepad |

### Components (game-side)

| Component | Holds |
|---|---|
| `Jeepney` | speed, yaw, slip, swing state (flick/drift/dial), swing timer |
| `Seat`, `Passenger` | bench index, fare, destination entity, panic level |
| `Hailer` | fare, dive ring radii, state: idle → waving → diving → boarded / missed / bowled |
| `SpecialFare` | kind, partner entity (Couple), condition state, running tip percentage |
| `Doorway` | open aperture box, drop-zone length, occupied flag |
| `TrafficAgent` | lane spline, speed, avoidance state, vehicle kind |
| `Walker` | path, speed, crowd anchor, dodge cooldown |
| `VendorStall` | crowd radius, slots |
| `Breakable` | shatter threshold, part list, charged-once flag, recovery timer |
| `Debris` | age, pool id |
| `Chunk` | seed, kind, start distance, owned entities |

### Systems, in fixed-step order
1. `InputSample`
2. `JeepneyController`: arcade kinematic model, swing and drift, wall bounce via shape casts
3. `TrafficAI`
4. `CrowdAI`
5. `HailerAI` (dive commit and launch)
6. `PhysicsStep` (the bound Simulation)
7. `ContactRouter`, which turns contacts into Board / Bowl / Shatter / Charge events
8. `Shatter`
9. `Ledger` (pesos)
10. `DropDial`
11. `Ejection`
12. `DebrisRecycler`
13. `ChunkStreamer`

### Systems, in the update phase
1. `CabinPose` (passenger panic)
2. `CharacterPose` (walk and wave cycles, procedural)
3. `Camera`
4. `HUD`
5. `ComicPanel`
6. `Audio`

### Physics layers
These layers are category/mask bits.
- jeepney
- world (static)
- traffic
- people
- debris
- flying passenger
- sensors (dive cones, drop zones, doorways)

### Jeepney body
The jeepney is a **kinematic body driven by the arcade controller**, not a wheel simulation. It pushes dynamic objects and its handling stays authored. Its translation *and* yaw are set every step. Contact against static geometry is resolved by the controller with shape casts.

### Intact objects
- Moving actors are kinematic. Resting objects are fixed or sleeping, so the crowd can be large.
- Only shattered pieces, ragdolls and flying passengers are dynamic.
- Pedestrians and traffic share meshes through `DrawBatch3D` instancing, with per-instance tint for variety.

### Determinism
- `JEEPNEY_SEED` fixes the street. `JEEPNEY_DIFFICULTY` selects `one-way` or `two-way`.
- `JEEPNEY_CAPTURE` runs a scripted smoke driver through the same controls, in the style of the existing examples. It does each of these, then captures frames:
  - a pickup
  - a full-cabin bounce
  - a perfect drop and a missed drop
  - a bowled pedestrian and a stall smash
  - each special fare
  - reaching ₱500
- Unit specs cover:
  - swing timing
  - dive band classification
  - dial wedge computation
  - ledger rules (charge once, debt, tip)
  - special-fare conditions: Couple partial boarding, Free Spirit person-hit tracking, Veteran per-hit tip, rounding
  - difficulty traffic rules
  - road and segment generation: same seed gives the same road, and curvature always stays within the limit you can drift through

### Engine extensions
This game is partly a test of whether Garnet has what a real, complex game needs. When the game hits a gap, the default is to **build it into the engine module**, with specs and README coverage, rather than work around it in the example. Each gap is still judged on whether it is generally useful. A gap specific to this game stays in the example.

These gaps are already known from the current `garnet-physics3d` API:

| Gap | Needed for | Proposed engine addition |
|---|---|---|
| Fixed joints only | Ragdolls, wheels, sidecars, hinged cart lids | Spherical and revolute joints with limits, motors or springs, and **breakable joints** (break force/torque, reported as events) |
| `kinematic_target` sets translation only | Jeepney yaw, turning traffic, walkers | Full pose kinematic targets: translation plus rotation |
| No body type switching | Turning an intact actor into dynamic pieces | Change body kind in place (kinematic → dynamic), or a documented pattern of removing and re-inserting with the same velocity |
| Linear velocity only, no impulses | Shatter kicks, exaggerated launches, tumbling spin | Apply impulse and torque impulse, set and get angular velocity, get linear velocity |
| Contacts have no position or strength | Shatter thresholds, impact stamps at the contact point, sound volume | Contact point, normal and total impulse on contact events, and an optional force-event threshold |
| No per-collider material | Bouncy fruit, heavy carts, slippery debris | Density or mass, friction and restitution on collider parts |
| No CCD | A 22 m/s jeepney against small pieces and a 0.3 m pedestrian | Continuous collision detection per body |
| No sleep or damping control | Debris settling fast, recycling pools | Linear and angular damping, gravity scale, sleep thresholds, wake and sleep calls |
| Bodies created one by one | Spawning a crowded 40 m segment, shattering into 10–20 parts | Batch insert and remove, or a cheap body pool |

**Status:** all of these physics gaps except batching are implemented in `garnet-physics3d`. They are covered by `physics3d/spec/dynamics_spec.cr`, and the scene bridge supports full-pose `KinematicTarget` and `impacts`. Batch insert and remove are deferred until profiling a streamed segment shows that creating bodies one by one is a real cost. `teleport` and `change_kind` already allow bodies to be pooled.

**Shading.** Cel shading is **not** an engine feature. The game writes it as its own shaders. The engine's job is to expose enough general shading capability that any game could write cel shading, or any other stylised look. Today `Material3D` accepts a custom `Fragment3D`: MSL, GLSL or SPIR-V that receives `worldPosition`, `worldNormal` and `texcoord` plus four float parameters. That is the starting point. These are the gaps between it and a game-authored cel look:

| Gap | Why a stylised shader needs it | Proposed general capability |
|---|---|---|
| No documented, portable way for a custom fragment to read scene lighting | Banding the sun and the lamps by hand | A stable, documented shader interface on every backend for `Environment3D` lights, ambient and fog, with a shared include/helper source |
| Shadow lookup is a backend binding detail | Putting the sun shadow into a band | A documented shadow-sampling helper for custom fragments, covering directional and bound shadows |
| Four float parameters and one material texture | Ramp textures, halftone patterns, wear masks, per-material line weight and colours | Larger per-material uniform blocks and extra texture/sampler slots on custom materials |
| Fragment-only customisation | Inverted-hull outlines, vertex wobble, squash and stretch in the shader | Optional custom **vertex** programs alongside custom fragments |
| Only a `double_sided` switch | Inverted-hull outlines | Face culling modes: back, front or none |
| `EffectChain` has fixed image effects such as tone map, colour matrix and blur, and `Outline3D` is a fixed blurred-silhouette effect | Screen-space ink lines, halftone, paper grain | **Custom screen-space shader passes** in an effect chain, over the 3D frame |
| 3D frames expose colour only to later passes | Edge detection on depth and normals | Access to the frame's **depth**, plus optional extra colour outputs (normals, material IDs or line weight) written by custom fragments and readable by later passes |
| Every custom shader is written three times: MSL, GLSL and SPIR-V | Practical authoring of several game shaders | **SPIR-V as the one shader format the engine accepts** (details below) |

**Shader format.** Custom shaders, both fragment and the new vertex programs, are supplied as one of:
- a **SPIR-V** module, so any source language that compiles to SPIR-V works: GLSL, HLSL or Slang
- **Vulkan-style GLSL 450**, which the engine compiles to SPIR-V automatically with glslang

The engine's shader build tool then translates the SPIR-V for each backend with spirv-cross: MSL for Metal and GLSL 330 / ES 3.0 for OpenGL and GLES. The Vulkan backend uses the SPIR-V directly. Translation happens at build time and is cached, never at runtime on iOS.
- The per-backend `metal:` and `glsl:` fields on `Fragment3D` stop being something authors write. They become generated outputs, kept only as an escape hatch for backend-specific code.
- The engine's lighting, shadow and fog helpers ship as a GLSL include, the same one the built-in shaders use.
- Binding layouts are defined once and remapped per backend by the tool.

**Platform gaps:**

| Gap | Needed for | Proposed engine addition |
|---|---|---|
| iOS host reports touch and controllers, but no device motion | Tilt steering | **Device motion** (gravity and attitude through CoreMotion) exposed to the iOS host and as `garnet-input` axes |
| Raw touches only | Swipe-and-hold swing | Touch gesture helpers in `garnet-input`, at least swipe with hold and release, mapped to named actions |

Other areas to watch while building, and extend if they fall short:
- `physics3d-scene`, which needs bindings for joints and impulses
- instanced draws for hundreds of characters with per-instance tint, through `DrawBatch3D`
- the cost of the ink edge pass and shadows in dense scenes, especially on iOS
- positional audio voice limits for constant horns

Each extension lands as its own engine change, ahead of the game code that uses it.

---

## 13. Build phases

0. **Engine extensions** from §12, each with specs:
   - physics: joints, full kinematic poses, impulses, contact data, materials, CCD, and sleep and damping controls
   - shading: SPIR-V shader input with automatic GLSL compilation and per-backend translation, a portable lighting and shadow interface for custom fragments, more material parameters and textures, custom vertex programs, culling modes, custom screen-space passes, and depth plus extra frame outputs
   - The game's own cel and ink shaders follow in phase 1, as example code.
   - the iOS device-motion and touch-gesture work can land just before phase 7
1. **Road, jeepney and driving:**
   - infinite spline road generation with straight and windy stretches, plus streaming
   - the gaudy jeepney model, cel-shaded from the start, so all content is judged in the final look
   - the controller, swing flick and drift
   - chase camera and wall bounce
   - Tune road width and windiness directly in the real scene, adjusting road textures as needed.
2. **Procedural props and population:**
   - building frontage grammar, doorways and street clutter
   - part catalogues for people, vehicles and vendors
   - same-direction, oncoming and parked traffic, and both difficulty levels
   - walkers, vendors and crowds
   - Placement is tuned as content arrives.
3. **Pickups and drop-offs:**
   - hailers, the dive ring and dive classification
   - seats and capacity
   - destinations, the drop zone, dial and slow-mo, ejection
   - the ledger, the tip and the finish condition
   - special fares and their conditions
4. **Destruction:**
   - breakable assemblies, contact routing, shatter
   - ragdolls and get-up
   - debris pool and the per-object charge
   - hit stop and stamps
   - the performance budget pass
5. **Character and cabin:**
   - cabin panic poses at the edge of danger
   - murals and signboards
   - the comic coin panel
6. **Presentation:**
   - title, finish cutscene and results
   - audio and voice stings
   - difficulty select, settings and saved best time for each level
7. **iOS:**
   - iOS host, following the Signal Garden and Waystone Lab hosts
   - tilt steering with calibration
   - swipe-and-hold swing
   - the steering-slider fallback
   - controller support
   - frame budget on device
8. **Polish and verification:**
   - smoke driver and specs
   - native captures and frame timings on macOS and iOS
   - bundle and README, as for Salt Ledger and The Final Toll

---

## 14. Review: risks and opinions

- **Constant top speed in narrow streets is the make-or-break.** Without a brake, players need room to recover. They get it from:
  - very twitchy steering
  - forgiving wall bounces that never stop the jeepney
  - a light speed dip while drifting, which is the only "brake"
  - a road generator that alternates windy stretches with straights and limits curvature to what the jeepney can drift through

  Road width and windiness are the main tuning parameters, adjusted in the real scene as content arrives.
- **Pickup versus drift share one input.** Being able to flick quickly without turning, as you asked, is what makes this work. A visible flick window helps players learn the timing. The window can be an under-chassis glow that fades as it closes.
- **"Physics on everything" needs a lifecycle.** Intact objects stay kinematic or asleep until hit, debris is capped, and pieces and ragdolls are pooled. Without that, the frame rate collapses in fiesta stretches, and on iOS especially.
- **Engine extension scope.** The physics additions in §12 are a significant body of engine work on the Rapier C ABI, the Crystal API and the scene bridge. They are scheduled first so the game is built on the real API rather than on stopgaps.
- **Readability in chaos:**
  - Hailer badges, dive rings and destination markers use one consistent "fare gold" colour that is used for nothing else.
  - Debris never uses that colour.
- **Respectful exaggeration.** The comedy comes from the jeepney and the situation. Local characters are varied and dignified-silly. The special fares poke fun at foreign tourist and expat archetypes through behaviour and costume, and the wife in The Couple is a character, not a joke. Everyone gets back up.
- **The Veteran and the Free Spirit pull in opposite directions.** If both are aboard at once, the player has to choose between his bonus for hitting things and her tip for hitting no people. That is a good tension, so it is allowed on purpose.
- **Tilt steering on iOS** responds directly. It needs only a small dead-zone around centre and a fast recalibration. The slider fallback keeps the game playable for anyone who cannot tilt comfortably.
- **Real brands.** The only real brand is the partly visible Alfonso bottle on the finish screen. Everything else, including signage, route names, products and murals, is original.

---

## 15. Decisions

- **Road:** an infinite, procedurally generated road with straight and windy stretches. Everything along it is procedurally generated too. Destinations are always ahead, with no map navigation.
- **Difficulty:** two levels on the same roads. One-Way has same-direction and parked traffic. Two-Way adds oncoming traffic.
- **Special fares:** The Couple, The Backpacker, The Free Spirit and The Veteran, with the conditions in §4. Everyone else is an ordinary local.
- **Damage:** a flat ₱1 per object hit. A token punishment, chosen for its flippant tone.
- **Perfect drop:** pays a ₱5 tip, which stacks with special-fare tips.
- **Overshooting a destination:** ends that fare with no pay.
- **Pesos:** can go negative (*utang*).
- **Dial slow-mo:** time slows briefly while the dial is open, with a setting to turn it off.
- **Passengers:** they panic at the edge of danger but never fall out. Falling out may come later.
- **Ragdolls and physics gaps:** build them into the engine (§12). Missing engine features are generally candidates to be built in.
- **Finish screen:** the Alfonso bottle is turned so its label shows only partly. The driver has his shirt rolled up over his belly.
- **No grey-box prototype:** the real props, buildings and people are built directly, and placement, road width and windiness are tuned in place.
- **Look:** punk, grungy, cel-shaded comic book: toon bands, ink lines and halftone over well-worn, dinged and patched surfaces that take fresh damage as you play. All of it is game-authored shaders. The engine adds only general shading capabilities, never a cel-shading feature.
- **Payment:** fares and tips are paid only when a passenger is thrown through the destination door with a Perfect or Good throw.
- **Platforms:** macOS and iOS first. iOS uses tilt steering and swipe-and-hold swinging. Linux, Windows and possibly Switch come later.
- **Title and location:** *Jeepney Jam*, at `engine/examples/jeepney_jam/`.
