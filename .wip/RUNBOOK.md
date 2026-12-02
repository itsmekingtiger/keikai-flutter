# STOPPED BY THE USER ON 2026-12-02 ("무기한 중지", indefinite stop)

Do NOT resume this work, launch workflows or schedule anything unless the user asks for it in a new message.
The scheduled resume (trig_017g1CvqKXh5pJZSw4ovyZ7e) was deleted. main = 832c511 is complete and verified as
it stands; the unfinished groups and the plan below are kept only so that the work can be picked up if asked.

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

Landed on main (all three stages done): motion-core (14), scroll (6), flex (5 fixes + 2 repairs),
pressable (8), hud-readouts (10), theme-app (4), painting (15), and on 11-30 effects (6), grid (6),
hud-panel (13), ctl-plates (9), tokens-colors (4), screen-split (14), text-frame (5, attack found nothing), hud-matrix-log (12), ctl-choice (15 + 2 by hand), box-layers (3);
goldens regenerated after each batch.

Not landed, in WORK and in `$O/fixes` (state at 12-02 09:45 UTC; NO workflow is running, see section 12):

| group | files | snapshots | done | next |
| --- | --- | --- | --- | --- |
| hud-alarms | lib/src/hud/annunciator, consensus, mode_strip, emergency | 01-09 | fix cut off by the usage limit: findings 219, 220, 223, 224, 225, 227, 222, 226, 228 have a snapshot, 221 has none, no report | fix (finish: 221, whole-suite run, report), attack, repair |
| ctl-slider | lib/src/controls/slider.dart | 01-08 | fix cut off: all seven findings (246-252) have a snapshot, no report; unfinished test work kept in `$O/partial/ctl-slider-fix/` | fix (finish: read the patch, report), attack, repair |
| ctl-feedback | lib/src/controls/progress, scan, divider, skeleton, empty | none | - | fix, attack, repair |

WORK equals the last snapshot of every file of these groups (their 102 tests pass); everything else in WORK equals main.
Pending by hand: text-frame finding 132 (`$N/tf/pending-132`, see 11.2 and follow-ups 11).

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

  11. Feet of KkRadar, KkTrace, KkWaterfall: in bundle.css `.kk-wgt-foot` (400, line 1641) sits with the widget
      frame that Radar (1715) and Waterfall (1802) use, `.kk-chart__legend` (500, line 2056) belongs to
      TimeSeries/BarChart. KkChartFrame gives all of them 500. Decide together with pending-132 (the charts
      sheet goldens change if they go to 400).
- 14:52 UTC: wip/review-state = 6b1a076 (screen-split 01-14, text-frame 01-05, hud-matrix-log 01-09, ctl-choice
  01-09, pending text-frame-132). Waiter brrlwsvnd exits when repair:screen-split is done; next self check-in
  trig_01FqL7CQk2szhvi1uD2SNkaB at 15:47 UTC.

### 11.3 screen-split landed (replayed 14:55 UTC)

- Commits 5e051d2 .. 9f03328 (01-14) plus one goldens commit (layout_sheet x2: divider 213.6 -> 214 and
  91.2 -> 91, labels move with it). Old goldens in `N/gold-before-1130c`.
- The repair could not repair problems 1 and 2 of the attack inside split.dart and screen.dart; it documented
  and pinned them. Follow-up group "least-extent fill" (run when flex.dart is free, i.e. after the flex repair):
  12. The stretch must stay a least extent (an exact one makes the pane a relayout boundary and the split or
      screen no longer grows with its content). So what fills must fill a least extent that has no limit:
      - lib/src/hud/fill_column.dart:112: hand the body max(0, constraints.minHeight - used) as least height
        when the height is not tight.
      - lib/src/layout/flex.dart:495 (boundedMain): share minMain - allocated - gaps among flexible children
        when the main axis has a minimum and no limit.
      - lib/src/shell/sheet.dart:187: pin at constraints.minHeight when minHeight > 0 and no height limit.
      - lib/src/charts/plot.dart:823, lib/src/table/frame.dart:202, lib/src/table/band.dart:457 decide on
        hasTightHeight too.
      - _KkFillScroll in screen.dart hands nav and side KkBox(minHeight: region): with the change a spacer
        column pushes with scrollNav left on as well.
      - Update together: tests 'what takes up spare room only at an exact extent keeps its own size in the
        stretched pane' (split_test.dart:804), 'without a height limit a spacer shares nothing out and a sheet
        has its foot row under its body' (screen_test.dart:340), `expect(rectOf(tester, 'bottom').top, 48 + 56)`
        (screen_test.dart:279), docs of KkSplit, KkScreen, scrollNav, scrollSide. The growth tests
        (split_test.dart:761, screen_test.dart:406) must keep passing.
  13. flex.dart:544-558 lays stretch children out again at an exact cross size: KkRow(cross: stretch) with two
      KkExpanded children in a vertical scroll view, one child growing 100 -> 500 leaves the row at 300 (same
      growth defect as findings 111/114). Check whether the flex attack reports it.
  14. Small: a double tap on the KkSplit handle sets initialRatio also where the divider cannot move; the
      handle's own 1px line is not snapped to device pixels; the pixel-scale rule is copied from
      RenderKkGrid._pixelScale (a shared helper belongs to another file); a test that pumps a RawView with
      wrapWithView: false must be the last group of its file (grid_test.dart has one in the middle).
- New API to note in the changelog: KkScreen.scrollNav / scrollSide (default true), RenderKkSplit.hasMainLimit,
  RenderKkSplit.devicePixelRatio, intrinsic sizes of RenderKkScreen.

### 11.4 15:08 UTC

- main = 093fba6: screen-split 01-14 (5e051d2..9f03328), goldens dcb918a, changelog d8bc5de, then text-frame
  01-05 (c163797..093fba6; its attack found nothing, no repair, no golden changes). Analyze clean, 2,439 tests.
- Canvas at version 15 (Layout artboard: `/_blob/e4ed901f05d693d97c3fbb487b55c23c`). WORK goldens equal REPO's.
- The text-frame attack confirms finding 132 and adds: the stylesheet has no legend rule of its own for the
  graph, sequence, radar, waterfall or trace feet, so all of them are `.kk-wgt-foot` (400); only chart legends
  (`.kk-chart__legend`) are 500. Follow-up group "foot-weight": apply `$N/tf/pending-132` (frame.dart + test),
  the plot.dart companion, and let KkRadar, KkTrace, KkWaterfall ask for 400; goldens diagram_sheet x2,
  app_diagram and charts_sheet x2 change.
- fix-7a now: lane 1 fix:box-layers (then attack, repair), lane 2 attack:flex (then repair). About 2.5 hours.
- wip/review-state refreshed after the landing (hud-matrix-log, ctl-choice, box-layers in progress).
  CHANGELOG.md is edited in REPO only: copy it to WORK after each changelog commit.

### 11.5 Check-in 15:47 UTC

- Nothing to land. Attacks done: flex (2 problems: medium regression of the finding-108 fix, pass 5 holds every
  re-stretched child to an exact size; high, older: a stretched KkExpanded child becomes a relayout boundary in
  pass 3, KkAlertBar stays 64 tall; this is follow-up 13, so the flex repair has it), ctl-choice (6: two medium
  in the new segment row of finding 241, blank labels and stale layout; chip cjk; log screen chips no longer
  announce the count; README sample switch has no accessible name; test gaps), hud-matrix-log (3: two test
  gaps, one-frame-late jump to the newest line).
- Running: fix-7a lane 1 fix:box-layers (snapshots 01-02), lane 2 repair:flex; fix-7b repair:hud-matrix-log
  (snapshot 10 so far), repair:ctl-choice (10-13 so far).
- When landing ctl-choice: the example's log screen chips and the README sample switch need the label changes
  the attack names (example/ and README.md are outside the group's files; check what the repair did).

### 11.6 hud-matrix-log landed (16:21 UTC)

- main = d92130a: hud-matrix-log 01-12 (.. 578063f), goldens (hud_sheet x2, app_procedure: state words of steps
  without a time move 12px left), changelog. Analyze clean, 2,460 tests. Canvas at version 16 (Hud
  `/_blob/810dd118597b4a6857dade22bb69f79f`, AppProcedure `/_blob/2804b87631422fdac0750a9b0d94d553`).
  WORK goldens and CHANGELOG.md synced. Old goldens in `N/gold-before-1130d`.
- From the repair, for the follow-up list:
  15. KkDataLog: a lazily built list does not measure itself again for lines that arrive outside the built
      range, so `controller.position.maxScrollExtent` stays at the old end until the view moves and
      `animateTo(maxScrollExtent)` ends at the old end (jumpTo is right). Root fix: lay the list out whenever
      its line count changes (a sliver with a version, as KkTableRowsSliver has).
  16. Design decision, not taken: the scrollbar thumb no longer shows while a log follows new lines.
- In WORK app_log fails by one pixel row at the top border of the log (60,36,20 -> 75,41,17): not from
  hud-matrix-log (REPO's app_log is unchanged after the replay); box-layers or ctl-choice is the candidate,
  check their goldensAffected when they land.
- SDK notes from the agent: RenderShrinkWrappingViewport loops on scroll offset corrections (a correcting
  sliver must end the loop itself); a SliverFixedExtentList keeps a stale scrollExtent when items are added
  outside its built range.



### 11.7 ctl-choice landed (16:32 UTC)

- main = 576baec: ctl-choice 01-15 (.. 4572429), two edits by hand outside the group (9094936 log screen chip
  name says the count, with a test in test/example/log_test.dart; fddf93d README sample switch gets cjk and
  label, README.md + test/readme_test.dart), goldens (controls_sheet x2: chosen option of the disabled radio
  group keeps the signal hexagon; checked against bundle.css 918 vs 922, specificity 0,4,0 over 0,3,0),
  changelog. Analyze clean, 2,488 tests. Canvas at version 17 (Controls
  `/_blob/21349d0796cc7133f01ae08df54c23ab`). WORK goldens, CHANGELOG, README and the example edits synced.
- From the repair, for the follow-up list:
  17. TextOverflow.ellipsis paints nothing when a one-line text has no room for one glyph plus the ellipsis
      (about 15px in the 13px label face): KkChip's label, KkOptionLabel (checkbox, radio, switch) and some
      30 other uses (button, fab, select, menu ...) go blank when held a little short. Idea: cut instead of an
      ellipsis for labels of up to three glyphs, or one small render object that falls back to a cut where
      the ellipsized line comes out empty.
  18. After any change of lib/src/widgets/pressable.dart run test/controls/selection_test.dart:
      _RenderSegmentRow asks its segments for their dry layout (a LayoutBuilder below a segment would assert).
  19. A horizontal KkScroll exactly as tall as a KkSegmented clips its focus ring (example settings/log
      screens); KkSwitch value is ignored by iOS for switch nodes (platform limit, document only).
- box-layers (fix done, attack 1 low problem, repair running): its clip fix changes charts_sheet x2,
  shell_sheet x2, table_sheet x2 and probably app_log and hud_sheet by single pixel rows (a clipped, bordered
  box no longer lets its child cover the border's half-covered inner row).

### 11.8 flex repair landed (17:24 UTC)

- main = f5c7d79: flex repair 01-02 (9d8d97e, f5c7d79), no golden changes. Analyze clean, 2,499 tests.
- What the repair did (important for what comes next): the stretch stays EXACT (so content still fills), and
  the flex asks for the baseline of every child that it measured and then gave other constraints; the
  framework hands layout marks on across relayout boundaries from a box whose baseline was asked
  (RenderBox.markNeedsLayout: `_layoutCacheStorage.clear() && parent != null` -> markParentNeedsLayout). While a
  flex is laying a child out again, flexes inside it ask all their children whose constraints differ (private
  static counter `_layingOutAgain` in flex.dart). Fuzzed: 0 stale layouts in about 90,000 changes.
- Follow-up group "stretch-follow" (layout fundamentals; attack the mechanism of flex/02 a second time there):
  20. lib/src/hud/fill_column.dart: RenderKkFillColumn answers a baseline query from the head and never asks
      the body it holds to an exact size: two KkExpanded panels in KkRow(cross: stretch) inside a KkScroll,
      body grows from 1 line to 18, row stays 186 (fresh 354). Tried fix: ask every child, return the first
      answer; whole file `N/flexfuzz/fill_column_suggested.dart` (based on the file at 16:49).
  21. lib/src/layout/split.dart: RenderKkSplit has no computeDistanceToActualBaseline, so a KkSplit as a
      stretched flex child stays stale (row 40, fresh 60): ask both panes, return null.
  22. With that mechanism KkSplit and KkScreen can stretch to an EXACT extent again and still follow their
      content: this replaces follow-up 12 (least-extent fill). The growth tests (split_test.dart:761,
      screen_test.dart:406) must keep passing; the tests and docs that pin the least extent change (see 11.3).
  23. Other multi-child boxes that give children exact sizes without asking their baseline: KkScreen, KkGrid
      cells, the table boxes, the heading's stem, hug.dart. Survey them.
  24. lib/src/layout/conveniences.dart: RenderKkAspect goes stale on its own (`c.layout(BoxConstraints.tight
      (size))` after measuring, without parentUsesSize): UnconstrainedBox > KkAspect(ratio: 2, child:
      SizedBox(width: 16, height: h)), h 10 -> 16 stays 20x10, fresh 32x16.
  25. Cost: a registered subtree hands on every layout mark. A ListView inside a box of fixed cross size that a
      flex stretched lays that flex out on every scroll tick (its scroll offset marks layout). Find a barrier:
      a viewport that is sized by its parent need not hand scroll marks on (a box above it that answers a
      baseline query without asking the viewport), and measure the cost before and after.
  26. The counter `_layingOutAgain` is private to flex.dart; boxes that lay a child out twice (fill column in a
      free width, hug.dart, heading stem, KkAspect) cannot tell the flexes inside them. Make it a shared
      package-private helper if they get the same treatment.
  27. Housekeeping: the KkAlertBar regression test sits in test/layout/flex_test.dart (group 'KkAlertBar, whose
      words are stretched between its end blocks'); it belongs in test/hud/alert_bar_test.dart.

- 17:3x UTC: fix-7a finished. find-3 launched: wf_f41b8df3-bae (task wrystpo7z).

## 12. 12-02: the usage limit stopped the workflows (read this first when resuming)

- On 11-30 about 17:30 UTC the account hit its weekly limit for the session's model ("You've hit your ... limit
  · resets Dec 7, 12pm (UTC)"). fix-7b ended with fix:hud-alarms, fix:ctl-slider and fix:ctl-feedback failed
  (their snapshots are kept, see section 4); find-3 (wf_f41b8df3-bae) lost all eight reviewers after 4 minutes:
  NOTHING of inputs and shell is reviewed yet. fix-7a had finished before.
- The worker was restarted and came back on 12-02 09:32 UTC with the container intact. Done then, without
  subagents: box-layers 01-03 landed (a19ca00, 3da4048, 0c5cc68) with one goldens commit (832c511; 18 pictures,
  seam rows and anti-aliasing noise only, old ones in `N/gold-before-1130f`). main = 832c511, analyze clean,
  2,507 tests. Canvas at version 18 (Charts 076598a8.., Diagram 6233507b.., Hud c0ec783a.., Shell 561554d6..,
  Table a8cba0e4.., AppDiagram b7b08aa2.., AppLog 3522a5a4.., AppCompact 636effa1..). WORK goldens synced.
- box-layers decisions: the hug-size rounding was tried and rejected (33 tests and 32 goldens move, 86% of the
  bordered boxes stay between pixels vertically; the fraction comes from line boxes in columns). What would fix
  the symptom is snapping the decoration rectangle at paint time (RenderKkBox.paint, RenderKkSurface): a
  decision for the painting layer, follow-up 28. Left as it is: a KkLayers with only positioned children fills
  only when both axes are bounded (follow-up 29).
- The weekly limit resets on 2026-12-07 12:00 UTC (21:00 KST). `get_session` shows `rate_limit_info`
  (status allowed / allowed_warning / rejected). The Monday run used the whole weekly allowance in about 5.5
  hours (two fix workflows, about 10.7M subagent tokens, plus this session).
- Rules for the resume:
  1. Call get_session first. Launch workflows only while `rate_limit_info.status` is "allowed"; on
     "allowed_warning" launch nothing new, let running stages finish, land what is complete, save with
     wipsave.sh and tell the user.
  2. Do not switch the subagents to another model on your own: the user chose this model for the session.
  3. Order: (a) one workflow for the three interrupted groups (regenerate with make_fix7.py-style notes:
     hud-alarms and ctl-slider restart their fix stage with the snapshots as given, ctl-feedback from scratch);
     (b) find-3 (inputs, shell); then find-4, find-5; (c) fix workflows for their findings; (d) the follow-up
     groups of 11.1-11.8 (stretch-follow first; attack flex/02 again there).
  4. After every landing: wipsave, runbook, canvas.

- 12-02 09:42 UTC: wip/review-state saved (b660e8e, then once more with this note) (hud-alarms 01-09, ctl-slider 01-08, partial/, pending/).
  A resume was scheduled for 2026-12-07 12:05 UTC and then DELETED at the user's word (12-02, see the top).
