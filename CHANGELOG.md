# Changelog

## [0.1.0] - 2026-12-26

Vostop is a Linux system monitor with three starting layouts: Task Manager,
Activity Monitor and System Monitor. You can mix any layout with any theme
and edit all 23 QML widgets. Open **Settings > Widgets** to make a personal
copy in QML Playground, or use your own editor.

For build instructions and customization examples, see the
[v0.1.0 guide](https://github.com/alexindigo/vostop/blob/v0.1.0/README.md).

### 2026-12-26

#### Fix

Process actions now use both PID and start time, so the confirmation stays
tied to the process you chose. Vostop clears the previous file list when
selection changes and keeps the last known details when a process exits.
Saved settings apply before collection starts, including Pause and the
polling interval. Keyboard navigation follows the new list immediately
after filtering or sorting. Focused details stay visible as data arrives.

- Keep keyboard navigation and focused details current (`67fc523`).
- Connect process controls to topqml's identity API and improve startup, charts and error panels (`0ee092c`).

#### Build

Vostop requires Qt 6.10 and topqml 0.3.0 for the process identity API.
The Arch Linux workflow builds against an installed copy of topqml.
It compares the installed resources with the sources, lints the QML
and runs the native and offscreen suites.

- Require topqml 0.3.0 and pin the matching revision in CI (`287a1d7`).
- Add continuous integration for pull requests and master (`5f9d63a`).

### 2026-12-25

#### Fix

Personal widgets now reload when a directory link changes. Page actions
and monitor readings stay consistent during reloads.

- Follow changes to intermediate directory links (`60efd00`).
- Keep widget reloads, page actions and readings in sync (`a0de779`).

#### Feature

Start with Task Manager, Activity Monitor or System Monitor, then choose
the theme and layout independently. The 23 QML widgets accept personal
overrides under `~/.config/vostop/`. Edit them in QML Playground or use
your own editor. Vostop watches for changes and keeps personal copies
separate from the installed files.

- Add the widget catalogue, three presets, settings and live editing (`3d3e453`).

### 2026-09-26

#### Feature

Network panels can show multiple interfaces at once. The active-interface
filter belongs to Vostop, so it can decide which interfaces to display.

- Filter active interfaces from `NetIfacesModel` (`da93e7b`).

#### Refactor

Vostop now reads system data through the separately installed topqml
library. The application no longer builds a private copy of the collectors.

- Link to topqml and remove the embedded backend (`e9f5707`).

### 2026-09-24

#### Feature

Disk and network cards put throughput and capacity alongside the other
resource readings. Network data now includes link speed.

- Add disk and network cards and standardize the meters (`c2698c5`).
- Expose link speed to QML (`371cd0d`).

### 2026-09-23

#### Feature

The performance view gained GPU statistics. Separate value and unit
columns keep readings aligned as numbers change.

- Add GPU readings and ring meters (`93e18ad`).

### 2026-09-19

#### Fix

Stat rows gained more room for their values. The meter colors follow the
palette so the numbers stay readable against the fill.

- Use neutral meter colors (`e01d971`).
- Enlarge row text and simplify stat boxes (`b4607fd`).
- Align meter padding and shrink headings (`0be801a`).

#### Feature

The memory panel shows sizes and percentages together. Row meters evolved
from individual bars to segmented indicators behind the values.

- Draw segmented meters (`3c873cf`).
- Fill the row behind each value (`f2f4fd2`).
- Add percentage meters to stat rows (`db0c1f0`).
- Format memory sizes and percentages (`e4b9236`).
- Replace the totals box with memory readings (`bc0daf3`).

### 2026-09-15

#### Fix

CPU and memory gauges share a width even when their labels differ. Header
values use the same font weight as their captions.

- Match header and caption weights (`6151ce1`).
- Share gauge card widths (`fbeba58`).

#### Feature

Current values moved into the headers to leave the charts clear. The
gauge area expands to accommodate more CPU cores.

- Adapt gauge width to core count and move values to headers (`f72bcf7`).

### 2026-09-14

#### Fix

The equalizer now lights up in proportion to actual usage. Layout fixes
separate adjacent columns and keep stat rows above the status bar.

- Correct the lit fraction (`c2d5176`).
- Restore wide dash stacks (`0570c54`).
- Keep stat rows clear of the status bar (`f6c5bd3`).
- Align columns to the grid (`db414a5`).
- Separate adjacent dashes (`70af252`).

#### Feature

The CPU and memory charts gained a shared accent and a more even split
between panels. The equalizer design progressed from narrow lines through
dot columns to stacks of dashes.

- Fit labels and draw dash stacks (`f1a6890`).
- Add dot columns and self-fitting labels (`4448d3f`).
- Split the chart bands evenly (`8269618`).
- Use the system accent for CPU and memory charts (`1e3b4c5`).

### 2026-09-13

#### Feature

The performance panel pairs per-core activity with CPU and memory
history. Simpler chart backgrounds and consistent gaps make the traces
easier to compare.

- Add CPU and memory equalizers and remove chart shadows (`b300367`).
- Show per-core gauges and remove chart fills (`fa08db8`).
- Simplify headers and follow desktop theme settings (`491f08e`).
- Add the Task Manager-style performance panel (`4e93a9f`).

### 2026-09-12

#### Fix

QML now uses the intended shared singleton instances. The window and
grid no longer both add space at the same boundary.

- Assign each layout gap to one component (`af51307`).
- Use the singleton factories (`7cb6225`).

### 2026-09-07

#### Fix

Invalid layout entries now keep enough space to display their errors.
Process filtering uses Qt's replacement for the deprecated filter API.

- Supply layout defaults for invalid nodes (`5b4c6ea`).
- Update filter change notifications (`4bcd22f`).

#### Feature

Layout files can arrange built-in panels and load personal replacements.
A panel that fails to load shows an error in its own slot.

- Load personal panels and show errors inline (`6332e9a`).
- Add the layout engine and built-in panels (`6d61399`).

### 2026-09-06

#### Performance

The GPU scan reads detailed information only for graphics descriptors.
Separate measurements expose the cost of each collection step.

- Limit fdinfo reads to DRM descriptors (`c68843a`).
- Add collection toggles and separate timing measurements (`836813b`).

### 2026-09-05

#### Feature

The first Qt Quick dashboard combined system readings with a grouped
process table. Keyboard navigation and saved preferences made it possible
to return to the same view between sessions.

- Add settings, themes, grouping and keyboard navigation (`cc5eeb0`).
- Show GPU and sensor readings (`a95d406`).
- Show disk and network activity (`f9981f1`).
- List processes and their I/O (`42f9d2c`).
- Show CPU and memory readings (`de9d78b`).
- Create the Qt Quick dashboard (`a103656`).
