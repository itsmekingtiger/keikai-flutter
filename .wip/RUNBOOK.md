# Keikai runbook

State on 2026-11-27 09:10 UTC. Work is paused at the user's request ("finish the widget in hand, the remaining
families continue next Monday"). A scheduled task wakes this session on Monday 2026-11-30 12:05 UTC (21:05 KST).

## 1. Where things are

The generated workflow scripts and the tools have these absolute paths baked in. Recreate them exactly.

- REPO `/home/user/keikai-flutter`: git checkout of main. Only verified work goes here.
- WORK `/home/user/keikai`: plain directory, the tree the review agents edit. It is main plus the fixes of the
  groups that are not landed yet (section 4).
- BEFORE `/home/user/keikai-before`: plain copy of commit b5e6461, the state before the fix rounds. Attack agents
  diff WORK against it.
- O `/tmp/claude-0/-home-user/f20da2ea-0faa-5ffb-843b-e952279df433/scratchpad`: tools and data
  (`promote.py`, `wf/`, `fixes/`, `partial/`, `artifact-files/` with the design system files).
- N `/tmp/claude-0/-home-user-keikai-flutter/f20da2ea-0faa-5ffb-843b-e952279df433/scratchpad`: the session
  scratchpad. A Workflow `scriptPath` and the canvas `root` must be here (`N/wf`, `N/canvas`).
- Flutter 3.50.1 at `/opt/sdk/flutter` (`export PATH=/opt/sdk/flutter/bin:$PATH`). `bin/flutter` is a wrapper that
  gives every `flutter test` one of three slots with its own build directory; the real launcher is `flutter.real`.

## 2. Restore after a container loss

Everything that is not on main is on the branch `wip/review-state`: its tree is WORK, and `.wip/` holds the rest.

```bash
cd /home/user/keikai-flutter && git fetch origin wip/review-state && git fetch --unshallow origin main || true
mkdir -p /home/user/keikai && git archive origin/wip/review-state | tar -x -C /home/user/keikai
O=/tmp/claude-0/-home-user/f20da2ea-0faa-5ffb-843b-e952279df433/scratchpad
N=/tmp/claude-0/-home-user-keikai-flutter/f20da2ea-0faa-5ffb-843b-e952279df433/scratchpad
mkdir -p $O $N/wf && mv /home/user/keikai/.wip $O/wip-copy
cp -r $O/wip-copy/promote.py $O/wip-copy/wf $O/wip-copy/fixes $O/   # and wip-copy/partial if it exists
cp $O/wip-copy/RUNBOOK.md $O/wip-copy/tools/*.py $N/ && cp $O/wip-copy/wf/keikai-f*.js $N/wf/
mkdir -p /home/user/keikai-before && git archive b5e6461 | tar -x -C /home/user/keikai-before
```

- Flutter, if `/opt/sdk/flutter` is missing (this is the command that installed it in this session):
  `mkdir -p /opt/sdk && cd /opt/sdk && curl -fsSL --retry 4 --retry-delay 3 -o flutter.tar.xz https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.1-stable.tar.xz && echo "4ad17fc8462fbcef2ba19ff4a78c0a16b7147fde1add8578e267ea62cdb92678  flutter.tar.xz" | sha256sum -c - && tar -xf flutter.tar.xz && rm flutter.tar.xz && git config --global --add safe.directory /opt/sdk/flutter && /opt/sdk/flutter/bin/flutter --disable-analytics`
- Test wrapper: `mv /opt/sdk/flutter/bin/flutter /opt/sdk/flutter/bin/flutter.real`, copy
  `wip-copy/tools/flutter-wrapper.sh` to `/opt/sdk/flutter/bin/flutter` (chmod +x), then for n in 1 2 3:
  `mkdir -p /tmp/kk-flutter-slots/slot$n && echo '{"build-dir": "build/slot'$n'"}' > /tmp/kk-flutter-slots/slot$n/settings`.
- `flutter pub get` in WORK and in REPO.
- Design system files (not on the branch; the agents' prompts point at them): read them with the Artifact tool,
  `action: read`, the design system link from the session's system prompt (id bbbfd26b-8116-409a-b21c-e4cda4178056),
  `paths: ["project/README.md", "project/tokens.json", "project/components/bundle.css"]`, and copy them to
  `$O/artifact-files/bbbfd26b-8116-409a-b21c-e4cda4178056/project/` at the same relative paths.
- Check: `flutter analyze` in WORK is clean and `flutter test` there fails only on golden images (21 on 11-27: the
  controls, hud, inputs, layout, shell and table sheets in both conditions and the 9 app goldens), because WORK
  holds visual fixes that main does not have yet.

## 3. Tools

- `python3 $O/promote.py commit "<subject>" [--body "<body>"] <paths...>`: copy WORK paths to REPO and commit.
- `promote.py show <fixes/group>`, `replay <fixes/group> <first NN not yet in REPO>` (always give NN; read the
  whole output), `drift <paths...>`, `verify` (analyze + all tests in REPO), `push` (verify, then push main).
- The tool adds the commit trailer. No model name in commit messages.
- `python3 $N/jsum.py <wf ids>`: which stages of a workflow are done. `dump_stage_results.py`: copy the results of
  the journals into `wf/stage_results.json` (edit the workflow ids in it). `waitstage.py`: wait for a stage.
  `gbands.py <dir with the old goldens>`: where regenerated goldens differ.
- Workflows are capped at 2 agents each on this machine (4 CPUs); two workflows side by side is the practical limit.

## 4. Fix pipeline: where every group stands

Each group goes fix, attack (a second agent tries to break the fixes), repair. Snapshots are in
`$O/fixes/<group>/<NN>/` (files plus message.txt), one commit each when replayed. Findings: `wf/found.json`
(ids 0-42), `found2.json` (100-137), `found3.json` (200-262). Stage results: `wf/stage_results.json`
(key `<workflow id>|<label>`), state of the stopped runs in `wf/stage_state_1127.json`.

Landed on main (all three stages done): motion-core (14), scroll (6), flex (5 fixes, attack still owed),
pressable (8), hud-readouts (10), theme-app (4), painting (15), and on 11-30 effects (6), grid (6),
hud-panel (13), ctl-plates (9), tokens-colors (4); goldens regenerated after each batch.

Not landed, in WORK and in `$O/fixes` (state at 11-30 14:50 UTC, see section 11 for the running workflows):

| group | files | snapshots | done | next |
| --- | --- | --- | --- | --- |
| screen-split | lib/src/layout/screen.dart, split.dart | 01-10 fix, 11-14+ repair | fix, attack (4 problems) | repair running in fix-7a |
| text-frame | lib/src/widgets/text.dart, frame.dart | 01-05 | fix | attack running in fix-7a, repair |
| hud-matrix-log | lib/src/hud/hex_matrix, sequence, data_log | 01-09 | fix | attack running in fix-7b, repair |
| ctl-choice | lib/src/controls/segmented, chip, radio, switch | 01-09 | fix | attack running in fix-7b, repair |

Not started: box-layers (fix-7a lane 1), hud-alarms (fix-7b lane 1), ctl-slider, ctl-feedback (fix-7b lane 2).
Owed: the attack of the five flex fixes that are on main (fix-7a lane 2, after screen-split).

Not reviewed at all: inputs, shell, charts, diagram, table. The find scripts are ready: `N/wf/keikai-find-3.js`
(inputs x4, shell x4), `keikai-find-4.js` (charts x4, diagram x4), `keikai-find-5.js` (table x3).

## 5. Monday plan

1. Restore if needed (section 2). Read `git log --oneline -30` in REPO.
2. Launch `N/wf/keikai-fix-7a.js` (effects, tokens-colors, text-frame, box-layers | grid, screen-split, flex) and
   `N/wf/keikai-fix-7b.js` (hud-panel, hud-matrix-log, hud-alarms | ctl-plates, ctl-choice, ctl-slider, ctl-feedback).
   Every group starts at its stage. They were generated by `python3 $O/wf/make_fix7.py $N/wf`; run it again if
   snapshots or stage results changed.
3. Land every group whose three stages are done (section 6). One verified push per group or batch.
4. Then the reviews of the remaining families: find-3, find-4, find-5. Save their findings with `_id` and
   `_target` (as `found3.json`), write a spec like `wf/spec6.json`, generate the fix workflow with
   `python3 $O/wf/make_fix6.py <out.js> <found.json> <spec.json>`.
5. After goldens change, refresh the canvas (section 7).
6. When everything is landed, tell the user that `wip/review-state` can be deleted. Do not delete it unasked.

## 6. Landing a group

1. `promote.py show $O/fixes/<group>`; read the repair agent's notes in the journal for decisions left to me.
2. `promote.py replay $O/fixes/<group> <first new NN>`, then `promote.py drift <the group's files>`.
3. If pixels change: copy the tracked PNGs under test/ to a scratch directory, run
   `flutter test --no-pub --update-goldens` in REPO, look at the differences (`gbands.py`, crops), commit the
   goldens as one commit that says which fixes changed what.
4. `promote.py verify`, then push main. Copy the REPO goldens into WORK afterwards.
5. `dart fix --apply --code=unnecessary_import` in REPO if analyze complains about imports after a replay.

## 7. Canvas

The Design canvas "Keikai Design Language" (link in the scheduled task's prompt and in the session summary) is at
version 14 (11-30, after the grid, panel, plate and trace glow fixes). Its sources are in `N/canvas/project` (`canvas.json` plus one `*.dc.html` per artboard, each a single
`<img src="/_blob/<id>">`). They are not on the wip branch: after a container loss read them back from the
artifact (`action: list`, `scope: files`, then `action: read` with `paths`) and copy them to `N/canvas/project`. To refresh: upload the changed goldens as assets (`asset: true`, `file_paths`),
put the new ids into the artboards, publish with `url`, `root: N/canvas`, `file_path: N/canvas/project/canvas.json`
and a `files` map of the changed artboards. Read an artboard with `action: read` first if the publish is refused.
Sheets are 2880 px wide at pixel ratio 2; the artboards are half of that. The motion artboard is an animated WebP
made by `test/example/capture_test.dart` with `--update-goldens` and `tool/assemble_frames.sh`.

## 8. Open follow-ups

- Pixel snapping (finding 24) is only done for painters and patterns. Left: KkBox hug sizes (now in the note of
  box-layers), KkChip width (65.2), flex shares of a width that does not divide, boxes under a line of text.
- KkDialog is centred on half pixels on odd window sizes (801 x 601 puts it at 140.5, 252.5): round the offset.
- From the example app: KkSlider takes no focus on press (in ctl-slider), KkPopup stays when its anchor scrolls
  away, `KkMenuAnchor(initiallyOpen: true)` grabs the focus, KkMessenger position and width, KkProgress chase,
  no banner slot in KkScreen.
- The repository has no LICENSE file; the user has to choose one.
- Old canvas assets that no artboard uses any more can be deleted if the user asks.

## 9. Rules from the user

- Commit per feature or fix, one verified push per task, to main. Never force-push, never delete, no pull requests.
- Explanations short and clear, in Korean. The user's e-mail address is private.
- Workflows were approved for this session (ultracode was on on 11-27). If it is off on Monday, ask before
  launching one.

## 10. Shas on 11-27

- main = 71bf9bb (analyze clean, 2,242 tests pass). wip/review-state = b4e6380 (two commits on top of main).
- Scheduled task for Monday: trig_01EC74uD2X8nUKYxbEGVjB9V (2026-11-30 12:05 UTC, fires into this session).
- Both fix workflows (wf_4338d661-03c, wf_7bb44fe3-8bb) are stopped; their journals cannot be resumed after a
  container loss, which is why fix-7a and fix-7b start every group at its stage from the saved results.

## 11. Monday 11-30 (resumed 12:06 UTC, container and state were intact)

- Running: fix-7a = wf_e9318727-326 (task w7zjprn23), fix-7b = wf_8b33d8cd-073 (task wsrwj2csj).
- find-3 launched at the same time was refused by the permission classifier (a third workflow side by side).
  Do not work around it: launch find-3 only when one of the two fix workflows has finished, then find-4, find-5.
- Check in about every hour: `python3 $N/jsum.py wf_e9318727-326 wf_8b33d8cd-073`, land finished groups (section 6).

### 11.1 Check-in 13:15 UTC

- Three stages done and replayed into REPO (34 commits on top of 71bf9bb, plus one changelog commit):
  effects 01-06 (attack found nothing, no repair), grid 01-06, hud-panel 01-13, ctl-plates 01-09.
  Goldens regenerated in REPO after the replay (old ones in `N/gold-before-1130`), then verify and push.
- Still running: fix-7a lane 1 tokens-colors (attack) -> text-frame -> box-layers; lane 2 screen-split (attack)
  -> flex (attack). fix-7b lane 1 hud-matrix-log (fix) -> hud-alarms; lane 2 ctl-choice (fix) -> ctl-slider
  -> ctl-feedback.
- Follow-ups that the repairs left to other files (run them as one more fix group when the files are free):
  1. `lib/src/motion/entrances.dart`: a KkOneShot below a `Visibility` that turns from hidden to shown plays
     again (read `Visibility.of(context)` in `_KkOneShotState.didChangeDependencies`), so the entrances of a
     KkPanel body replay on expand as `display: none` does on the web. Decide for KkTabView(maintainState: true)
     too. The test 'an entrance in a body that starts collapsed never jumps from nothing to done' accepts both.
  2. `lib/src/controls/status_tag.dart`: an inherited scope (outline ink, plate colour, text on the plate) that
     KkStatusTag reads when it has neither `color` nor `onColor`; KkPanel wraps `trailing` in it and `_onBand`
     goes. Tests 'status tags in the head take the ink of the band' and '... keeps everything but its colours'.
  3. `lib/src/widgets/pressable.dart`: a way to end presses in progress and build no pointer recognizers
     while keeping the focus node and the keys (KkButton then needs no IgnorePointer wrapper); a key held
     through a busy period presses again at the first repeat after it.
  4. Small notes: KkMarquee's intrinsic width is 0; a glitch in flight plays on when motion is switched off;
     the root flash of KkGlitch is painted outside the slice; `KkPanel(code: '')` draws an empty code block;
     at fractional pixel ratios KkSplit panes, table columns and line patterns snap to logical pixels.
- 13:31 UTC: pushed main = 2450738 (analyze clean, 2,370 tests pass). Canvas at version 13. WORK goldens equal
  REPO's. `bash $N/wipsave.sh <groups with snapshots that are not on main> --push` rebuilt the wip branch
  (c3d55a1: parents are the old branch head and main; tree = WORK + .wip); run it again after each landing.
- 13:41 UTC: tokens-colors landed too (attack found one weak test, repaired): main = 86bf817, 2,376 tests pass,
  charts sheet goldens regenerated, canvas at version 14.
  5. One more small note for the follow-up group: KkBox takes a negative width or height silently
     (lib/src/layout/box.dart:241), where SizedBox asserts; box-layers owns that file.
- wip/review-state = 9a996af (13:42 UTC). Next self check-in: trig_01KaxzA9A3HfGkBm2DRrFUPE at 14:43 UTC.

### 11.2 Check-in 14:44 UTC

- Nothing to land: no group finished its repair in this hour. Newly done: attack screen-split (1 medium, 3 low:
  fix 111 takes the exact cross extent from the stretched pane; no exact height without a height limit; ratio
  rewritten where the handle cannot move; divider on whole logical pixels only), fix text-frame (5 snapshots,
  no golden changes), fix hud-matrix-log (9 snapshots; goldens hud_sheet x2 and app_procedure: the state words
  of steps without a time move 12px left), fix ctl-choice (9 snapshots; goldens controls_sheet x2 from snapshot
  08 only: chosen radio of a disabled group is signal, not offline).
- Decisions waiting for the landing of these groups:
  - text-frame finding 132 was not applied because it needs lib/src/charts/plot.dart: ready in
    `$N/tf/pending-132/` (frame.dart, test, plot.dart.companion.diff, message.txt). Apply it by hand after
    text-frame has landed, both files together; goldens diagram_sheet x2 and app_diagram change (key labels in
    the feet go to weight 400). Kept on the wip branch under `.wip/pending/text-frame-132`.
  - hud-matrix-log 08 needs tokens-colors 02 (kkMix premultiplied): already on main.
  - ctl-choice 08 (finding 244, chosen radio of a disabled group keeps the signal hexagon) is the one the fix
    agent wants a second opinion on; see what the attack says. Dropping 08 is safe.
  - CHANGELOG lines to add at landing: KkDataLog with autoScroll starts at its newest line; equal id-less
    KkLogEntry lines are separate lines; KkSegmented shrinks and ellipsizes instead of overflowing;
    KkChip.semanticLabel replaces the visible words; KkSwitch labels upper-cased and a bare switch needs a
    semanticLabel; KkHexMatrix has its own semantics node.
  - Example app: log_screen.dart:187-191 chip semantic label 'Show X lines' no longer reads the count (put it
    into the label).
- More notes for the follow-up group (files of other groups):
  6. pressable.dart: a pointer press does not take the focus, so the roving focus of KkSegmented/KkRadioGroup
     can stay on another segment than the clicked one (browser focuses the clicked button).
  7. category_bar.dart:135-152: a KkSpacer in a row with gap 12 keeps title and meta 24px apart (finding 130
     pattern); other KkSpacer-in-a-gapped-row sites to check against the CSS: field.dart:47, stat.dart:198,
     progress.dart:171, slider.dart:434, date_picker.dart:337, carousel.dart:409, consensus.dart:228,
     command_bar.dart:249, toolbar.dart:56.
  8. KkTate sets glyphs 0.056em lower than a browser's vertical line (hhea ascent/descent centred, not the em
     square); correcting it moves every vertical glyph in the hud and layout goldens. Decide, do not slip in.
  9. Text drawn on a canvas by charts and diagrams may be stale after late font loads (finding 129 pattern);
     KkChartFrame label has a leading space for `cjk: ''` (plot.dart).
  10. Example: a horizontal KkScroll exactly as tall as a KkSegmented clips the focus ring; a chip whose cjk
      word alone is wider than the chip loses its remove button.
- Test-writing notes from the agents: compare painted colours with toARGB32()/isSameColorAs (Paint.color is
  single precision); `paints..rect()` checks only the first drawRect, use `..something(...)`.
- Throughput: fix-7a needs about 4 more hours (lane 1: text-frame attack, repair, box-layers x3), fix-7b about
  6 (lane 2: ctl-choice attack, repair, ctl-slider x3, ctl-feedback x3). find-3 starts when one has finished.

