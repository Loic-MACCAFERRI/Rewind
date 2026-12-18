# Rewind Runner: a base for the lore

This file has two parts:

1. **What the game already says.** The facts the game shows today, through its names,
   colours, places and rules. The lore must not contradict these.
2. **A proposed story** built on those facts. Everything there is a suggestion: keep,
   change or drop any of it.

At the end there's a list of open questions, and some ideas for showing the story
without cutscenes.

---

## 1. What already exists

### The hero
- **Tick**: a small robot (`Tick.glb`). He can **rewind time by three seconds**, and
  the rewind needs to recharge after use.
- When he dies, he **comes apart** into pieces, and rewinding **flies the pieces back
  together**.
- After a boss throws him, he picks himself up and **dusts himself off**.

### The rules of time (the colour code)
| Colour | What it means in the game |
|---|---|
| **Blue** | things that move: lifts, ferries, boxes, doors, plates (their joints glow) |
| **Orange** | fragile ground: it crumbles, and in World 2 it grows back by itself |
| **Gold** | **time-immune**: gold things ignore your rewind (gold doors, boxes, lifts, sweepers, blocks) |
| **Teal** | blocks that blink in and out of existence |
| **Green** | spring pads |
| **Red** | danger: sweepers, spikes, patrols |
| **Purple ring** | the exit portal at the end of each level |

- **Bosses are time-immune**: you can't undo a hit on them, and rewinding doesn't
  move them back. The only time they wait is while Tick is dead.
- One exception: the **Sundial Sentinel's sun does rewind** with Tick.
- **So Tick beats them with the rewind**: a boss can't be rewound, but what it does
  can. The Regulator's gear spits his box out, and rewinding flies it back against the
  teeth. The Sentinel holds its sun, and rewinding drags the sun backwards. The Warden
  swallows the sunset light, and rewinding tears it back out. Every boss fight is
  "undo what the boss does".

### The six worlds: one day, in order
The skies already tell a story: the worlds run from dawn to an eclipse.

| # | World | Sky | Place (scenery) | Its new trick |
|---|---|---|---|---|
| 1 | **First Light** | dawn | a misty gorge, pines, waterfalls, **a ruined clock tower at the end of the valley** | rewind, crumbling tiles, gold |
| 2 | **High Noon** | noon | a striped sandstone canyon, cacti, **the Sundial Sentinel's arena** ahead, closer each level | lifts, tiles that regrow, plates |
| 3 | **Midnight** | night | a basalt valley, a still lake, glowing crystals, moon and stars | patrols, the long fall |
| 4 | **Clockwork** | dusk-orange | inside a giant machine: iron, molten metal, gears turning with time | belts, sweepers |
| 5 | **Skyward** | bright day | floating islands over a sea of cloud | springs, blinking blocks |
| 6 | **Eclipse** | crimson | obsidian, glowing rifts, a black moon in front of the sun | clock switches, countdowns |

- On the **world map** each world is a **floating island**, joined to the next by
  bridges of stepping stones. Walking across a bridge blends one world's light into
  the next.
- Some **level names already hint at a story**: *Clock Tower*, *Sundial*, *A full turn
  of the clock*, *Golden Gate*, *Totality*, *Penumbra*, *Zero Hour*, and *The final
  run of the night*.

### The bosses so far
- **The Regulator** (World 1). A giant clock whose **pendulum** sweeps the arena.
  - The fight takes place **inside the ruined clock tower**, the one you've been
    walking towards all through World 1.
  - Jam its three gear branches with boxes. Then it **runs down and ticks backwards**,
    its floor rebuilds, and the exit rises.
- **The Sundial Sentinel** (World 2). A stone column standing on a giant sundial; the
  **sun is its weapon**.
  - Stay in its shadow when the sun flares. Hit it by standing on the glowing hour
    plate when the shadow points at it.
  - When it's beaten, **the sun sets**.
- **The other four** (all built; see each one below):
  - the **Night Warden** (Midnight)
  - the **Foreman** (Clockwork)
  - the **Stormcaller** (Skyward)
  - the **Echo** (Eclipse)

---

## 2. A proposed story

### The premise, in one paragraph
The world runs on **one great clock**, and each **hour of the day** is a land with a
**Keeper** who turns it. The clock was winding down to the last night, and one day
someone turned it backwards until it broke (secretly the Keeper of Dawn, to stop the
end; see "The break" below): the day **shattered into pieces** that drifted apart (the
floating islands of the map). The Keepers **made their hours gold**, which is to say
outside of time, and stopped answering to the clock. Since then the hours no longer follow one another: each piece of
the day is stuck in its own hour. **Tick**, a little maintenance robot built to keep the clock wound, wakes up at
the bottom of the gorge with a **three-second spring** in his chest. He sets off to
wind the day back together, one hour at a time.

### Why the rules work the way they do
| What the game does | Why, in the story |
|---|---|
| Tick rewinds 3 seconds, then recharges | A **splinter of the Great Clock's spring** is lodged in his chest: three seconds of time, wound tight. It has to wind itself up again. |
| Gold ignores the rewind | **Gold is "sunmetal"**: matter that has been taken out of time. That's what the Keepers did to themselves, and it's why their hits can't be undone. |
| Blue things move | They're the clock's **own machinery**: lifts and ferries still run on its last ticks. |
| Orange tiles crumble, and some regrow | Ground that has **worn thin from time running wrong**. At High Noon the hours loop, so it grows back. |
| Teal blocks blink | Pieces of the world that are **only half in the present**, flickering between moments. |
| Dying, and pulling yourself back together | Tick isn't killed. He's **knocked out of time**, and the spring pulls him back. |
| Checkpoints | Places where the clock **still keeps time**: safe moments. |
| The purple exit ring | An **hour gate**: a door to the next moment. |

### Tick's backstory (now told in the game, by the second cutscene)
- **The Keeper of Dawn built him**, long ago, to look after the Great Clock: oil its
  gears, wind its springs, keep its smallest clocks on time.
- **He had no time of his own**: only the wind-up key on his back, and whatever the
  Keeper wound into it. (That's why his chest glass is dark in the memory.)
- **The day the clock broke** (the opening cutscene), Tick was in the hall, at the
  foot of the gears, when the lamps went out. Someone was at the crank, turning the
  clock **backwards**; Tick never saw who. He ran to stop them. The big gear snapped,
  and a **splinter of the clock's spring** struck him in the chest and stayed.
- The blast threw him down into the gorge, **in pieces**. The splinter woke him: it's
  the blue glow in his chest and the hands of the little clock on it, which is to say
  his rewind meter. His pieces flew back together, the same way they do every time
  you rewind after a fall.
- **His goal**, as the narrator puts it: the Keepers had sealed their hours away in
  gold, where time couldn't touch them. The Keeper of Dawn was never seen again. Someone
  has to climb back up, mend the Great Clock, and **find out who broke it**. Tick was
  built to keep the clock wound, so off he goes.

### The break: what really happened (decided: "The last night")
The player doesn't learn this until the end. The cutscenes only show a silhouette.
- **The Great Clock was winding down.** Each day was a little shorter than the last,
  and one day the last night would fall with no dawn after it: the end of the world.
- **The Keeper of Dawn broke it on purpose**, to stop that last night from ever
  coming. It turned the whole clock backwards until the big gear snapped (that's why
  the clock runs backwards in the opening, inside and on the tower). Then the Keepers
  sealed their hours in gold, out of time, to hold the world still. The Keeper of Dawn
  **saved everyone by freezing them**: "The last night never came. But now, no hour
  could follow another."
- **It vanished.** Tick thinks his maker was lost in the blast.
- **The final boss is the Keeper of Dawn**, after the Echo. Tick reaches the top of
  the Great Clock and finds his maker, who begs him to stop: mending the clock restarts
  the countdown to the last night.
  - The Echo (the last world's boss) is made of every second Tick has rewound: Tick
    refusing to let go of his own mistakes. The Keeper is the whole world refusing to
    let go of its time. Tick has to beat the first to face the second.
  - The ending (time goes forward again, and that's fine) becomes a real choice: Tick
    restarts the clock knowing what it means.
- *Why not the first idea (a Keeper that "wanted more time than its hour could
  hold")?* Greed was too thin a reason for the one who built Tick, and it gave the
  twist away in the first minute. Two other versions were tried and dropped: "Undo"
  (the Keeper trying to rewind an accidental break: too close to the Echo) and "Wound
  too tight" (Tick broke it himself, and his memory was a cover story).

### The journey, world by world
Every boss has an introduction (a cutscene the first time its level starts), and
every world after the first opens with an arrival (the first time its first level
starts): what the last boss's defeat changed, and an hour gate setting Tick down in
the next piece of the day. The arrivals say:
- **Midnight:** beaten by its own shadow, the Sentinel lets go of the sun, and it sets
  at last. Here the moon hasn't moved since the break; the land sleeps, but something
  keeps watch.
- **Clockwork:** the Warden's lantern goes out and the dark lifts; behind it, gears.
  The gate carries Tick inside the Great Clock, where the hours are made: nobody told
  the machine it was broken, and someone deep inside still turns everything to gold.
- **Skyward:** with the Foreman's hammer broken, the clock falls quiet. The gate
  carries Tick above the clouds, where the shards of the day drift, gathered by
  something that won't let one fall.
- **Eclipse:** the Stormcaller lets go and the shards fly home; as they fall into
  place, the sun and the moon meet. Every hour Tick mended led to this moment, and
  behind him something takes a step when he does.

1. **First Light: the Regulator** (told in the game, by its cutscene).
   - Tick wakes in the gorge below the ruined clock tower: the foot of the Great Clock.
   - The Regulator is **the Great Clock's pendulum**. Its beat used to tell each hour
     when to hand over to the next.
   - When the clock broke it **lost the count**: ever since, it has beaten out one hour
     over and over, dawn and only dawn. As long as it swings, **the morning can't
     come**. That's why Tick has to stop it.
   - Like the Keepers' hours, it's **sealed in gold**, so Tick's rewind can't touch it.
     But its gears run down to the floor: jam them, and it has to stop.
   - Why it fights him: it hears Tick's spring **ticking out of step** with its beat.
   - When Tick jams it, it ticks backwards and falls quiet, and **the dawn lets go**.
   - **From First Light to High Noon** (told by the cutscene at the start of 2-1):
     the sun climbs for the first time since the break, but the whole morning flies
     past in a moment, because **its hours were lost** when the day shattered. At noon
     the sun stops again. The exit Tick took is an **hour gate** (every level's purple
     ring: a door to the next moment); it set him down in the next piece of the day
     still in one piece, High Noon. There the sun hasn't moved since the break, and
     **an hour that never ends has baked the land to sand** and dried its rivers: that's
     why it's a desert. Far down the canyon, something is holding the sun in place.
2. **High Noon: the Sundial Sentinel** (told in the game, by its cutscene).
   - The Sentinel is the gnomon of a giant sundial. It **holds the sun at noon** so its
     hour never ends: the heat, the hour plates.
   - The canyon leads to it (you see its arena getting closer).
   - When Tick beats it with its own shadow, **the sun finally sets**, and that sunset
     opens the way to Midnight.
3. **Midnight: the Night Warden** (told in the game, by its cutscene).
   - Keeper of the night, of the moon and of sleep. It **sends patrols** (the red
     creatures of 3-1) and hides the way in darkness.
   - It stands in a walled courtyard at the end of the basalt valley. Its head is a
     **lantern of moonlight**, and it sees only what that light touches: whatever it
     sees, it catches. The old pillars still throw long shadows to hide in.
   - Round the courtyard, **the Sentinel's sunset** is still glowing, caught inside
     three crystals. Night can't keep that light: carried to the Warden's feet, it
     pours into its lantern. But a crystal makes Tick shine, so no shadow hides him.
   - When the third crystal is in, the lantern fills with sunset light and **goes
     out**, the Warden sinks into the ground, and the darkness lifts a little.
4. **Clockwork: the Foreman** (told in the game, by its cutscene).
   - Inside the great clock itself, where the hours are made. The Foreman runs the
     machine: the belts, the sweepers, the molten metal.
   - It's the one that **made the gold**. Its "workers" are the gold sweepers that
     never stop.
   - A hulking iron smith with a furnace for a chest, standing at its anvil over the
     molten metal. Its **gold hammer** turns whatever it flattens into gold: a crate
     hammered flat is gold the moment the hammer lifts.
   - Gold can't go back in time. So while the hammer is still down, Tick rewinds the
     crate: it grows back, the hammer can't, and the crate cracks it from below.
   - When the hammer shatters, the Foreman has nothing left to lean on: it falls on its
     face over its own anvil, the furnace goes cold and the machine stops: the clock's hours stop being made into gold.
5. **Skyward: the Stormcaller** (told in the game, by its cutscene).
   - Above the clouds, where **the shards of the day** drift. The Stormcaller gathers
     them and holds them up in the sky with its winds (the springs, the blinking
     blocks).
   - It isn't evil. It's **trying to catch the pieces** before they fall into the
     clouds, and it can't bear to let one go. When Tick touches a shard, it snatches it
     back and throws him off the sky.
   - Rewinding carries Tick back up the way he came, straight through it, and each time
     the storm loosens its grip.
   - When it's beaten, it **opens its hands**: the shards fly home, its dark clouds turn
     white, the gold mask falls, and what's left is an ordinary cloud in the sun.
6. **Eclipse: the Echo** (told in the game, by its cutscene).
   - Here the sun and the moon meet: **noon and midnight at once**, the moment the
     clock broke (*Totality*, *Zero Hour*).
   - The **Echo is made of every second Tick has rewound**: all the moments he undid
     were left somewhere, and they've piled up into a dark copy of him.
   - It walks in his steps, three seconds behind: he's always running from what he
     just did. Each rewind only feeds it, and leaves a shade on the spot.
   - To win, Tick has to **let time run forward**, and lead it into the daylight. The
     black moon slides off the sun, hit by hit. At the end the Echo falls to its knees,
     turns from black to white in the light, gets up, looks at him, and goes up into the
     morning. It isn't killed: he stops holding on to it.
   - **The fake ending** (in the game): dawn, "The End", the credits... which jam,
     tick backwards and roll back up, as the eclipse comes back. The one who broke the
     clock by turning it backwards is still at it: on top of the Great Clock, the
     Keeper of Dawn appears in gold. "You came a long way, little one. But the Great
     Clock must never turn forward again. Come up here. I'll show you why." A beam of
     gold lifts Tick up to it.
7. **The top of the Great Clock: the Keeper of Dawn** (the final boss, in the game).
   - Tick finds his maker, who broke the clock to stop the last night, and who begs
     him not to mend it (see "The break" above).
   - The arena is the clock face itself, lying in the sky at the moment before dawn
     (the moment the Keeper is holding back). The Keeper stands on the hub, still
     sealed in gold.
   - **Decided: Tick doesn't beat his maker.** He never hits it. He **winds the clock
     forward**: three wind-up keys (like the one on his own back) round the face. The
     Keeper turns the clock back, and its hands **drag Tick back in time**, undoing the
     winding. Like the Echo, it's a fight where you let time run forward.
   - Each key wound makes the hands jump an hour forward, and the sky a little lighter.
   - The end: the hands stop. The Keeper's gold fades (it lets its hour go back into
     time), the hands tick forward, one tick at a time, and it turns to watch the sun
     come up. **The true ending**: first, still on the clock top, the Keeper turns to
     Tick: "I built you to keep this clock wound, little one. When it began to run
     down, I was afraid of the last night. So I turned it back. But a clock that runs
     down only needs winding. And you wound it, all the way up here. Come. Let's watch it together." They walk to the edge of the
     face, and it says "Good morning, Tick." "The End" comes up over the two of them,
     side by side in the sunrise, and this time the credits roll to the end.

### Keeping the story straight (decided)
A few threads run through every cutscene; new lines should keep to them.
- **The Keepers** are the keepers of the hours. Two of the bosses are Keepers: the
  Sundial Sentinel is the **Keeper of Noon**, the Night Warden the **Keeper of the
  Night**. The Keeper of Dawn is the third, waiting at the top. The other bosses are
  parts of the clock (the Regulator is its pendulum, the Foreman its smith), the sky
  (the Stormcaller) or Tick himself (the Echo). Every boss is gold, out of time.
- **Why they cling to their hours:** fear of the last night. The Sentinel holds the
  sun high, the Warden keeps everyone asleep, the Stormcaller won't let a shard fall,
  and the Keeper of Dawn turned the whole clock back.
- **The winding.** The clock was *winding down*; Tick was built *to keep it wound*;
  he carries a wind-up key on his back; the final fight is winding three keys. So the
  answer was never to turn the clock back: it only needed winding, which is Tick's job.
  That's what the Keeper admits in the true ending.
- **Where Tick goes:** the three surviving hours (dawn, noon, night), then back into
  the Great Clock's works (he had only been in its ruined foot, in World 1), up above
  the clouds where the shards drift, into the moment of the break (the eclipse), and
  out on top of the clock. The hour gates (the exit rings) carry him from one piece to
  the next, so the hours in between (morning, evening) are simply skipped: they were
  lost when the day shattered.

### What the ending could say
Tick has been **undoing his mistakes** all game. The Echo is made of those mistakes;
the Keeper of Dawn tried to undo the end of the world itself. The ending: Tick mends
the clock knowing the last night will come one day. The clock starts again, the
islands drift back together, and Tick's spring empties for good. Time only goes
forward now, **and that's fine**.

---

## 3. Open questions (yours to decide)
- ~~Who built Tick, and why only three seconds?~~ Decided: the Keeper of Dawn built
  him; the three seconds are the splinter of spring in his chest. Still open: is he one
  of many helpers, or the only one?
- ~~Why did the clock break?~~ Decided: "The last night" (above); the Keeper of Dawn
  is the final boss, after the Echo. Still open: is the Regulator (World 1's boss)
  something it left behind? (Its cutscene says only that it's sealed in gold "like the
  Keepers' hours", which leaves room for it.) ~~And how does the final fight end?~~
  Decided: Tick doesn't beat his maker, he winds the clock forward until it lets go
  (see World 7 above).
- **Is the great clock a machine, a living thing, or a god?**
- ~~Are the Keepers villains, or victims?~~ Decided: frightened, not cruel. They
  hold on to their hours out of fear of the last night (see "Keeping the story straight").
- **Does Tick speak?** A silent hero fits how he behaves now (body language: dusting
  himself off, coming apart).
- ~~The ruined tower in World 1~~ Decided by the opening: it was ruined *by* the break
  (the clock face blew apart).
- **The tone:** gentle and melancholy, or light and funny?

## 4. Ways to tell it without cutscenes (things the game can already do)
- **The level hints** (`HintTrigger`): one line of the world's voice per level, for
  example an old inscription on a stone.
- **Level and world descriptions** in the level select: half rules, half story.
- **The scenery:** each world can show the next boss's lair in the distance, as World
  2 already does with the Sentinel's arena.
- **What happens when a boss is beaten:** the Regulator ticks backwards, and the
  Sentinel's sun sets. Each defeat can show **time being released**.
- **The world map:** the bridges between islands could be rebuilt as each hour is won.
