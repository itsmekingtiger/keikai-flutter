export const meta = {
  name: 'keikai-find',
  description: 'Reviewers read keikai source files completely and prove defects with throwaway tests',
  whenToUse: 'Find real defects in a set of keikai source files; the findings feed the keikai-fix workflow',
  phases: [{ title: 'Find', detail: 'one reviewer per target reads the files and proves defects with throwaway tests' }],
}

const FINDINGS = {
  type: 'object',
  properties: {
    findings: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          file: { type: 'string', description: 'path relative to the package root' },
          line: { type: 'integer' },
          title: { type: 'string' },
          severity: { type: 'string', enum: ['high', 'medium', 'low'] },
          category: { type: 'string', enum: ['logic', 'framework', 'fidelity', 'edge-case', 'accessibility'] },
          explanation: { type: 'string' },
          evidence: { type: 'string', description: 'failing test output or the exact lines and a concrete failing input' },
          suggestedFix: { type: 'string' },
        },
        required: ['file', 'title', 'severity', 'category', 'explanation', 'evidence', 'suggestedFix'],
      },
    },
  },
  required: ['findings'],
}

const a = {
 "root": "/home/user/keikai",
 "tokens": "/tmp/claude-0/-home-user/f20da2ea-0faa-5ffb-843b-e952279df433/scratchpad/artifact-files/bbbfd26b-8116-409a-b21c-e4cda4178056/project/tokens.json",
 "css": "/tmp/claude-0/-home-user/f20da2ea-0faa-5ffb-843b-e952279df433/scratchpad/artifact-files/bbbfd26b-8116-409a-b21c-e4cda4178056/project/components/bundle.css",
 "readme": "/tmp/claude-0/-home-user/f20da2ea-0faa-5ffb-843b-e952279df433/scratchpad/artifact-files/bbbfd26b-8116-409a-b21c-e4cda4178056/project/README.md",
 "importNote": "keikai.dart exports every finished family: foundation, layout, controls, inputs, shell, hud, charts and diagram. Other agents may be fixing defects in the files you review, or in files they depend on: judge what is on disk when you read it.",
 "targets": [
  {
   "key": "hud-panel",
   "files": [
    "lib/src/hud/panel.dart",
    "lib/src/hud/fill_column.dart",
    "lib/src/hud/hug.dart",
    "lib/src/hud/state_word.dart",
    "lib/src/hud/heading.dart"
   ],
   "focus": "KkPanel against bundle.css .kk-panel (lines 190-287) and its entrance (lines 1916-1923) and running hazard (1925-1932): 1px line border, bg-100, corner brackets, the 32px head band, the code block with the chamfer-lg slant, title sizes (cjk 21px/1, en 11px 700 .14em), meta, body padding 16 and flush, spine (24px column, 14px display, .12em), collapse toggle and its keyboard / semantics, the quiet and active variants, critical (alert frame + glow + 48px running hazard) and offline (dashed, greyscale body) levels, entrance timings (wipe .42s steps(7), head grow .3s steps(6) +.1s, body flicker .5s steps(10) +.3s, stagger 60ms) and behaviour with motion off; layout in a tight grid cell, in a scroll view, with no code / no title / very long title / zero size; the helper render objects in fill_column.dart and hug.dart as correct RenderBoxes; KkHeading against .kk-heading (2494-2501)."
  },
  {
   "key": "hud-matrix-log",
   "files": [
    "lib/src/hud/hex_matrix.dart",
    "lib/src/hud/data_log.dart",
    "lib/src/hud/sequence.dart"
   ],
   "focus": "KkHexMatrix against .kk-hexes / .kk-hex (512-550) and the entrance (1902, 1939): cell 64 x 73.92, gap 4, odd-row offset of half a cell plus half a gap, row overlap of -25% of the height plus gap * 0.866, the 2px hexagon frame, critical / offline / void cells, hit testing inside the hexagon only, hover and tap callbacks, wrapping to the width, the custom render object's layout / intrinsics / hit test, pop-in timing (.32s steps(4), 22ms apart). KkDataLog against .kk-log (552-599) and the new-row motion (1901, 1938): 24px header, rows min 26px on a 96 / 60 / 92 / 1fr grid, critical rows on alert-deep, hover, max height scrolling, auto-scroll to the newest (ScrollController lifecycle, scrolling after layout), detection of newly added entries when the list is replaced or prepended, the 1s steps(10) row-in animation. KkSequence against .kk-seq (1736-1800): the 22 / 16 / 1fr / auto / auto grid, min row height 40, the 2px rail (cut at the first and last step, signal for done steps), each status look (done, active with blinking core, pending, failed, skipped), the progress bar value, tap callbacks and keyboard."
  },
  {
   "key": "hud-alarms",
   "files": [
    "lib/src/hud/annunciator.dart",
    "lib/src/hud/consensus.dart",
    "lib/src/hud/mode_strip.dart",
    "lib/src/hud/emergency.dart"
   ],
   "focus": "KkAnnunciator against .kk-ann (2417-2445): grid columns, 3px gaps and padding, tile min height 68, each state (normal, alarm flashing every .5s, ack steady, rtn with a blinking 2px inset border at 1.2s, test), the state machine helpers (acknowledged / cleared / reset), which states call back, arrow-key navigation and focus, semantics. KkConsensus against .kk-vote (2447-2469): voter columns, the 4px top border by vote, verdict sizes, fault hatch, the result band colours and blink while waiting, and the result maths (resultOf / quorumFor) for every combination: all go, any nogo, waiting, faults, quorum larger than the voter count, zero voters. KkModeStrip against .kk-mode (2471-2492): arrow shape (12px heads, first step without a notch), 54px height, 2px gaps, past / current / target (blinking at .6s) / future looks, tap and keyboard. KkEmergency against .kk-emer (2503-2542): veil, hazard bands, marquees, the plate (strobe 1s, rings, glow), sizes inline versus full screen, showKkEmergency (route, dismissal rules, focus, semantics), behaviour on small screens (does the plate overflow?)."
  },
  {
   "key": "ctl-plates",
   "files": [
    "lib/src/controls/control_style.dart",
    "lib/src/controls/button.dart",
    "lib/src/controls/icon_button.dart",
    "lib/src/controls/badge.dart",
    "lib/src/controls/fab.dart",
    "lib/src/controls/status_tag.dart",
    "lib/src/controls/kbd.dart"
   ],
   "focus": "KkButton against bundle.css .kk-btn (lines 601-650, 670-676): heights 28 / 36 / 48, padding, 15px label 700 .08em caps (13 for sm, 18 for lg), the plate shape (chamfer-md top-left and bottom-right; a 1px edge plate with the fill inset by 1px), each variant's edge / fill / ink in rest, hover, pressed (translateY 1px) and disabled, the primary hover glow, the focus ring (2px, 2px away), icon spacing, cjk word (14px display), loading state, expand; KkIconButton against .kk-iconbtn (678-718): 24 / 32 / 40, chamfer-sm top-left only, plain / outline / filled / tonal, toggled look, disabled, badge position (top -5, right -7), the spin (0.6s steps(8), one turn per trigger change); KkBadge against .kk-badge (720-738): min 16x16, 4px padding, 10px mono 600, top-right cut 4px, dot 8x8, anchor offsets (top -6, right -8), count formatting over max; KkFab against .kk-fab (740-778): hexagon 56x64, sm 40x46, extended 48 high with chamfer-lg plate, danger, hover glow, pressed; KkStatusTag against .kk-tag (323-342): 22 / 28 high, 8 / 12 padding, 12 / 15px label 700 .12em, 1px currentColor border, solid variant, glyph 12 / 14, cjk part; KkKbd against .kk-kbd (657-668). Also: semantics (button role, enabled, label), keyboard activation, behaviour inside unbounded and zero-size parents, very long labels, KkStateOverride leaking state to nested controls."
  },
  {
   "key": "ctl-choice",
   "files": [
    "lib/src/controls/segmented.dart",
    "lib/src/controls/chip.dart",
    "lib/src/controls/checkbox.dart",
    "lib/src/controls/radio.dart",
    "lib/src/controls/switch.dart",
    "lib/src/controls/option_label.dart"
   ],
   "focus": "KkSegmented against .kk-seg (780-816): 1px ink-faint frame, 30px buttons, padding 0 12 0 10, 13px label 700 .1em, the 12px lamp slot with an 8px square lamp, separators (1px line, 7px inset) hidden next to a selected segment, the 2px bg-000 separator between two adjacent selected segments, hover, disabled, single versus multi selection logic, arrow / Home / End keys skipping disabled segments and wrapping, focus handling as one tab stop, semantics (selected / checked); KkChip against .kk-chip (818-858): 28 high, 12 padding, 13px label 600 .08em, assist icon in signal, filter lamp 10px and pressed look, suggestion dashed, input chip with a 20x20 remove button and its own focus, disabled; KkCheckbox against .kk-check (860-908): 16px box, tick / dash, tri-state cycle order, error, disabled, label; KkRadioGroup against .kk-radio (910-922): hexagon mark, column / row wrap layout with gaps 8 / (8, 16), selection by equality including null values, arrow keys, disabled options; KkSwitch against .kk-switch (924-945): 24 high track, cells min 34 wide with 6px padding, 11px mono 700 .06em, off cell bg-300 + ink, on cell signal + on-fill, disabled looks, semantics toggled."
  },
  {
   "key": "ctl-slider",
   "files": [
    "lib/src/controls/slider.dart"
   ],
   "focus": "KkSlider against .kk-slider (947-997): head (cjk 14 + en 11 600 .14em, value 18px mono 500 + small unit), the 22px hit row with an 8px track of 6-on / 2-off segments (signal for the filled part, signal-dim for the rest), the 8x22 thumb in ink with a 2px bg-000 outline turning signal on hover, marks row (first left-aligned, last right-aligned, others centred, 10px mono). The value maths: valueAt for a pointer position (thumb width accounted for at both ends), snap to divisions, clamping, min == max, min > max, non-finite values, a value outside the range; drag and tap; keys (arrows, PageUp / PageDown, Home / End) with and without divisions; onChangeStart / onChangeEnd pairing in every path including a cancelled gesture and disposal mid-drag; a controlled slider whose owner rejects the change; disabled; semantics (value, increase / decrease actions); layout in unbounded width. Reported by the author of an app built on the package, to be verified: pressing the track does not give the slider the keyboard focus, so the arrow keys do nothing after a press."
  },
  {
   "key": "ctl-feedback",
   "files": [
    "lib/src/controls/progress.dart",
    "lib/src/controls/scan.dart",
    "lib/src/controls/divider.dart",
    "lib/src/controls/skeleton.dart",
    "lib/src/controls/empty.dart"
   ],
   "focus": "KkProgress against .kk-progress (1289-1313) and the transition (1940): head, 6px bar of 6-on / 2-off segments, the lit width rounded DOWN to the 8px pitch (round(down, value*100%, 8px)), level colours, the 0.45s steps(9) transition on value change, the indeterminate bar (25% wide, translateX from -100% to 400% in 1.6s steps(20)), reduced-motion fallback (static at 150%), values outside 0..1, NaN; KkRing against .kk-ring (1314-1325): track and fill stroke 4, the arc maths (start angle, direction, full circle at 1.0), centred 13px mono text, indeterminate rotation 1.2s steps(24); KkScanBar / kkScanOffset maths and ticker lifecycle; KkDivider against .kk-divider (1559-1568): label parts, the ticks variant (6px high, 1px ticks every 8px over a baseline), vertical variant (1px, min height 16); KkSkeleton against .kk-skel (2391-2395): 10px lines on bg-200 with a 25% signal-dim block scanning in 1.4s steps(14), block variant; KkEmpty against .kk-empty (2396-2415): min height 168, 24 padding, dashed ink-faint border on bg-000, cjk 36px, en 13px .2em, sub 11px/1.5 mono, the 160px bar, the nosignal variant (solid offline border, cjk flicker 2.4s steps(12) infinite) and its noise overlay; all of them with motion off and in both themes. Reported by an app author, to be verified: KkProgress cannot switch off its 0.45s chase, and a value that is updated faster than that used to leave the bar behind its number (KkSteppedValue has since been changed to keep its clock when it is retargeted: check that the bar now reaches the latest value)."
  }
 ]
}
const root = a.root

const context = `Project: ${root} is a Flutter package named \`keikai\` (Flutter 3.50.1, Dart 3.14; run \`export PATH=/opt/sdk/flutter/bin:$PATH\` and \`cd ${root}\` first). It is "KEIKAI 警戒", a dark HQ/HUD design language implemented from the widgets and rendering layers up: it never imports package:flutter/material.dart or cupertino.dart. Motion is stepped (CSS steps()) with no easing; with motion off (KeikaiTheme.motionOf(context) false) every widget must show its final state. Colours come from the theme (KeikaiTheme.of(context).colors), never from literals. The design source of truth is a web design system whose files are on disk: tokens ${a.tokens}, component CSS ${a.css}, principles ${a.readme}. CSS inheritance matters when you compare sizes: body line-height is 1.55, an element with a \`font:\` shorthand sets its own.

Several other agents are editing this directory right now (other directories under lib/src, tests, example). It is a plain working directory, not a git checkout. These rules are absolute:
- Do NOT create, edit, move or delete anything except inside your own scratch directory (given below; it is git-ignored). Delete that directory before you finish.
- Do NOT run project-wide commands: no \`flutter analyze\`, no \`flutter test\` without a path, no \`flutter pub get\`, \`flutter clean\`, \`dart format\` or \`dart fix\`. You may run \`dart analyze <specific files>\` and \`flutter test <your scratch directory>\` (give test runs a generous timeout: they queue for one of three slots).
- Throwaway tests may import package:flutter_test/flutter_test.dart, Flutter framework libraries, '../../support/harness.dart' (helpers loadKkFonts, pumpKk, kkHarness; motion is off in the harness unless \`motion: true\`; with motion on, pump explicit durations and never call pumpAndSettle) and package:keikai/keikai.dart. ${a.importNote}
- Files may change under you (another agent may be fixing bugs in them). Always judge the content that is on disk now.`

function findPrompt(t) {
  const scratch = `${root}/test/_review/${t.key}/`
  return `${context}

Your scratch directory: ${scratch}

TASK: review these files completely, reading every line:
${t.files.map((f) => `- ${root}/${f}`).join('\n')}

What to look at hardest: ${t.focus}

Report REAL defects only:
1. Logic errors: wrong maths, off-by-one, wrong conditions, inverted or unreachable branches, state that is never reset.
2. Flutter framework misuse that throws, asserts or leaks at runtime: render-object protocol (reading size before layout, parentUsesSize, constraints handed to children, intrinsics or dry layout that disagree with performLayout, markNeedsLayout versus markNeedsPaint, hit testing through offsets and transforms, LayerHandle use, compositing bits), State lifecycle (listeners not removed, controllers / tickers / timers / text painters not disposed, setState after dispose, work in the wrong lifecycle method), InheritedWidget dependency mistakes, layout overflow or unbounded-constraint errors in ordinary parents (inside a scroll view, a row, a tight grid cell, a 0x0 box).
3. Deviations from the design system: any size, padding, gap, font, colour token, state or animation timing that disagrees with the CSS lines named above or with tokens.json.
4. Edge cases that crash or misrender: empty lists, null or empty strings, zero / negative / NaN / huge values, very long text, both themes (standby and alert).
5. Accessibility and keyboard gaps in interactive widgets (missing semantics, focus that cannot be reached or seen, callbacks unreachable by keyboard).

Prove what you can: write a focused throwaway test in your scratch directory that fails because of the defect, run it, and quote the relevant output as evidence. A finding you could not run must cite the exact lines and a concrete input that makes the code misbehave.

Do NOT report style or naming opinions, missing features, documentation wording, hypothetical concerns you could not ground in the code, or anything that would merely be cleaner.

Severity: high = wrong output or an exception in normal use; medium = wrong in a plausible edge case, or a leak; low = minor inaccuracy.

Before finishing, delete ${scratch}. Return every finding through the structured output; an empty list is a valid answer.`
}


const results = await pipeline(a.targets, (t) =>
  agent(findPrompt(t), { label: `find:${t.key}`, phase: 'Find', schema: FINDINGS }).then((r) => {
    const findings = (r && r.findings) || []
    log(`${t.key}: ${r ? findings.length + ' finding(s)' : 'the reviewer returned nothing'}`)
    return { target: t.key, files: t.files, lost: !r, findings }
  })
)

return results.filter(Boolean)
