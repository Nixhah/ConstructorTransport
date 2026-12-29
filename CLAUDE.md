# BARcontransai: agent instructions

## Goal

A Beyond All Reason (BAR) widget: a light transport that guards a constructor carries it between queued jobs, to minimize
travel time. The widget is `unit_transport_guard_constructor.lua`; the comment at its top explains the design.

## Rules

- **Never push** or otherwise change the remote. The user does all pushes.
- The user allows access to the BAR files outside `~/code` for this project:
  `~/.var/app/info.beyondallreason.bar`. Treat them as read only unless the user asks for an install.
- Another agent works on another BAR widget (`../areamexfix`). Do not change its files or stop its processes.
- This repo is public. Keep names, emails, replays and absolute home paths out of it.

## Facts that are easy to get wrong

- The engine clears the queue of a unit that is set down, unless `WAIT` is in front (`CUnit::DetachUnit`). BAR's
  `Preserve Commands` widget then gives back only orders with 3 or more parameters, so ours gives the full queue again a
  frame later.
- That widget first puts back the queue from takeoff, for a frame or more. Do not act on a constructor's queue until ours
  has arrived, or it is lifted again for an outdated job.
- The engine puts a plain (not internal) reclaim order in front of a build order to clear a tree or wreck.
- Right click with a transport means load in BAR. The user expects guard, so `DefaultCommand` changes it.
- Never pick up a constructor that works, nor one that has finished its last job. Do fly it *to* the last job: version 0.2
  did not, and the user reported that as a bug.
- While a leader works, the engine puts a repair order for the same building in front of its assistants' guard order.
  `leaderOf` and `readJobs` look past it. Assistants walk back to a leader that is on its way, so they are flown to its
  job only when it is there or is flown there itself.
- A transport carries only the constructor it guards. Fetching the assistants of that constructor too was built in 0.4 and
  removed at the user's request.
- Trees block landing. In a forest every simple spot near a job can be taken, so a landing spot is picked before the
  pickup is ordered; without one the constructor walks.
- `WAIT` toggles. Never give it twice before the first has arrived (`grace`).
- `Spring.TestMoveOrder` is false for everything out of sight. Landing spots are judged by slope and depth.
- `RequestPath` leads to the middle of the job, but builders stop when in range.
- With the `beta_tractorbeam` modoption (off by default) load orders are replaced by `GameCMD.TRANSPORT_LOAD_UNIT`. An
  unload inserted while the load is still queued makes the transport pick the unit up again.
- User widgets are sandboxed, and do not load with `control = true` if the game forbids unit control. Do not work around it.

## Testing

- `tools/extract_game.py .local/game '\.lua$'` extracts the installed game's Lua for reading.
- `tests/run.sh .local/out ["Map"] ["beta_tractorbeam=1;"]` runs `tests/guard_test.lua` in the real engine, about 40 s.
  Scenarios run side by side in strips of the map. Run it with and without tractor beams after every change.
  "Sky Isle v1.1.1" and "Supreme Isthmus v2.1" also cover jobs that cannot be reached on foot.
- `FACTION=cor` or `FACTION=leg` (with `"experimentallegionfaction=1;"`) tests the other sides, `SPEED=60` delays orders.
- `tests/replay.sh .local/out REPLAY.sdfz` replays a recorded match and logs what transports did. Use it when the user
  reports something from a game. Replay names are in UTC.
- `WIDGET=path` tests another version, such as one with `MIN_SAVING = -20`, which flies nearly always.
- **One engine at a time**, about 4 GB each. The script refuses to start next to another one.
- `BLOCKED` in the results means the test picked a bad spot, not that the widget failed.

## BAR widget hub

- `hub/` holds the cover, manifest, README and pull request text for `beyond-all-reason/BAR-widgets`.
  `tools/package_hub.py .local/BAR-widgets` copies them and the widget into a clone and checks them.
- For a new version raise `version` in the widget and the manifest, and `last_updated`.
- BAR's `AI_POLICY.md` requires disclosing AI-written code, testing by the user in game, and no AI-generated media.
