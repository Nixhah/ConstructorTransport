# BARcontransai

A widget for [Beyond All Reason](https://www.beyondallreason.info/) that makes light transports useful as constructor
taxis. **Right-click a constructor** with a light transport to guard it, and the transport carries the constructor between its queued jobs.

- **Only when it pays:** it compares walking time with the whole flight, pickup and landing included. For jobs close
  together the constructor just walks.
- **Never in the way of work:** a constructor that is building, repairing or reclaiming is left alone until it is done.
- **Stays down when done:** after the last job the constructor is left on the ground, ready to be given more.
- **Assistants come along:** a constructor that guards another constructor is flown to where that one works. With a
  transport of its own it travels at the same time; otherwise the leader's transport comes back for it.
- **Good landing spots:** in build range of the job, off the spots you are about to build on, and where possible in range
  of the next job too.
- **Reaches everything:** jobs on plateaus or islands that cannot be reached on foot are flown to.
- **Forests:** it lands between the trees or in the nearest clearing. If that takes longer than walking, there is no flight.
- **You stay in charge:** any order to the transport takes it back. New orders for the constructor are followed, also in
  the air. The queue survives the flight, including orders that target a unit, which are normally lost.

Works for ground constructors, rez bots and similar builders that a light transport can lift (Stork, Hercules
and Aeolus), with the default transports and with the experimental tractor beams. Not for commanders, which
are too heavy, or for constructors of allies.

## Results

Four wind turbines in a row, bot constructor, time until everything is built, in the headless engine (All That Glitters):

| Distance between jobs | Walking | Carried |
| --- | --- | --- |
| 100 | 89 s | 89 s (no flights) |
| 350 | 121 s | 99 s |
| 700 | 159 s | 111 s |

A constructor with an assistant, three jobs 900 apart: 108 s walking, 73 s with one transport, 59 s with one each.

**Status: tested in the headless engine with the T1 constructors and light transports of all three factions, on three
maps. Not yet tested in real play.**

## Install

Copy `unit_transport_guard_constructor.lua` into `LuaUI/Widgets/` in your BAR data folder and start a game. For the Linux
flatpak that is `~/.var/app/info.beyondallreason.bar/data/LuaUI/Widgets/`. To go back, delete the file.

Then select a light transport and right-click a constructor. Without this widget a right click loads the constructor at
once, even in the middle of a job; to do that, use the load command. The guard command works as well.

Some online games do not allow widgets that control units. The widget does not load there.

## Settings

The numbers at the top of the file can be changed, such as `MIN_SAVING`, the seconds a flight has to
save. `GUARD_ON_RIGHT_CLICK = false` makes a right click load again.

## License

GPL v2 or later.
