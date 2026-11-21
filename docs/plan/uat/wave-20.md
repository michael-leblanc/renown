# UAT — Wave 20

Copied by the orchestrator from CLI-009's first attempt (branch `task/CLI-009`, PR #80): the console rejects a task branch that changes `docs/plan/`, so the page lives here instead of `docs/plan/uat/CLI-009.md`. Try it once CLI-009 is merged, on `main`.

## Main menu

# UAT CLI-009 — The game opens on the main menu, with working Join game and Settings panels

⏱ ~6 min · 📍 the game window (`scripts/play.sh`)

## What changed
The game now opens on the main menu; Join game connects and Settings change sound, window and motion and are remembered.

## Before you start
- Start a server: `scripts/server.sh --port=24600`
- Data: seed data is enough

## Test it
- [ ] **Run `scripts/play.sh`** → the main menu shows, no connect form
- [ ] **Click Join game** → the panel opens with 127.0.0.1 and 24600 filled in
- [ ] **Click Join** → the game scene shows; stop the server and the menu comes back on Join with a message
- [ ] **Click Address, type 10.0.0.9, in Port type 7x7** → the address changes; the port shows only 77
- [ ] **Open Settings, drag Music to 25** → the bar follows the pointer and the number reads 25
- [ ] **Click the right side of Window** → it goes to Full screen at once; click it again to go back
- [ ] **Quit, run `scripts/play.sh` again, open Settings** → Music still reads 25; Join shows Last joined 127.0.0.1 : 24600

## Try to break it
- [ ] **Join with address 192.0.2.1** → after a few seconds the panel says it could not connect; nothing crashes

## Not in this task
- Host game does nothing yet.
