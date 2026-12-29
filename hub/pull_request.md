Title: Add Transport Constructor Guard widget

Adds a widget that lets a light transport carry the constructor it guards between queued jobs, when that is faster than
walking. It changes the right click of light transports on own constructors from load to guard; a constant at the top of
the file turns that off.

**AI disclosure:** the code, tests and documentation were written with Claude Code (Claude Opus 5.6), directed by me. The
cover is a cropped screenshot of my own, no AI media.

**Tested automatically** in the headless engine with all three factions, on three maps, and with the tractor beam option:
queues survive the flight, work is not interrupted, transports that die or are taken back, forests, unreachable jobs.

**Tested by me in game:** TODO: what you tried, on which map, and a screenshot or recording.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
