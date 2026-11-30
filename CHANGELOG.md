## 0.1.0

First release.

* Foundation: colour roles for the standby and alert themes, the type scale,
  measurement tokens, stepped motion, levels, 104 icons, plated shapes and
  hard-stop patterns.
* Layout system written against the rendering layer: flex with gaps, box,
  layers, wrap, the 4 / 8 / 12 / 16 / 24 column panel grid, the screen
  skeleton, split panes and breakpoints.
* Controls: buttons, icon buttons, badges, the hexagonal action button,
  segmented control, chips, checkbox, radio group, switch, slider, progress
  bar and ring, status tag, key cap, divider, skeleton and empty state.
* Inputs: text field, select, search, menus, popups, tooltips, date and time
  pickers, time range.
* Shell and overlays: command bar, tabs, nav rail and drawer, toolbar,
  breadcrumbs, dialog, side and bottom sheets, snackbars, lists, carousel.
* Instruments: panel, alert bar, readout, meter, timer, hex matrix, data log,
  sequence, annunciator, consensus, mode strip, heading, full-screen alarm.
* Charts: stat and delta, sparkline, time series, bar chart, bar list, gauge,
  donut, heatmap, status timeline, category bar, radar, waterfall, trace.
* Diagram renderer: a diagram model and text language, five layouts (layered,
  tree, radial, force, manual), three wire routers, node graph and sequence
  diagram.
* Data table: sorting, filtering, selection with bulk actions, detail rows,
  inline editing, paging, change flashes, and a standalone pager.
* `KeikaiApp`, an application root that needs neither Material nor Cupertino,
  with `KkPageRoute` and `KkPage` for both navigation styles.
* One import for a whole app: `package:keikai/keikai.dart` re-exports the
  widgets layer and the keyboard, clipboard and text-input types of the
  services layer.
* An example application, the console of a small plant, built with KEIKAI
  widgets only.
* A value that changes scrambles all of its digits; `KkMotion.scrambleScope`
  (a whole app) or `KkScramble.scope` (one value) limits the scramble to the
  digits that changed, for values that change every second.
* Sharp edges: the columns and rows of `KkGrid` are placed on whole pixels,
  on device pixels where the pixel ratio is not a whole number, and
  `KkWholeWidth` ends a plate that is as wide as its text (button, tag,
  badge, key cap) on a whole pixel.
* `KkTextScaleLimit` lets the text of a plate of fixed height grow with the
  user's text size only as far as the plate has room for it.
* A `KkButton` that is loading keeps the focus, ignores presses and is
  announced with `loadingLabel`.
* `KkScreen` and `KkSplit` follow their content where they have no limit
  across (a page that scrolls as a whole): a region or pane that is
  stretched to the largest one is then told to be at least that large, so
  content that only takes up spare room at an exact size fills it when the
  screen or the split has a limit. `KkScreen.scrollNav` and `scrollSide`,
  turned off, hand nav and side the exact height of their region on a
  screen with a height limit.
* The divider of `KkSplit` sits on a whole pixel, on device pixels where the
  pixel ratio is not a whole number. Where it cannot move, keys, slider steps
  and drags leave the ratio alone, and assistive technology is told where
  the divider is, not the share it was given.
* `KkDataLog` with `autoScroll` starts at its newest line and stays on it as
  lines arrive, placed inside the layout: no scroll is reported, so the
  scrollbar thumb stays away while the log follows, and a reader who has
  scrolled away is left where they are. Equal lines without a
  `KkLogEntry.id` count as separate lines.
* The cells of `KkHexMatrix` are taken in list order by Tab and by screen
  readers, under a semantics node of the matrix's own.
* A `KkSequence` step keeps its state and time columns when they are empty,
  so the state words of all steps line up.
* A `KkSegmented` that is too wide for its parent stays inside its frame:
  the widest segments give way and their labels are cut. In it and in
  `KkRadioGroup`, arrow keys held with Alt, Ctrl or Meta are left to the
  app, and the option a key moves to is scrolled into view.
* `KkChip.semanticLabel` replaces the words of the chip for screen readers
  instead of being read with them, and the remove button of an input chip
  stays in the chip when its words are too long.
* `KkSwitch` sets its two cell words in capitals and keeps them out of its
  accessible name, so a switch without `label` or `cjk` needs a
  `semanticLabel`; a word of your own in the lit cell is read as its value.
* The chosen option of a disabled `KkRadioGroup` keeps its signal outline.
