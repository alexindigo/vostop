# vostop

A system monitor for Linux, built with Qt 6 and QML. It shows processor,
memory, disks, network, GPU, sensors and processes. The readings come from
[topqml](https://github.com/alexindigo/topqml).

How it looks (theme), what is on screen (layout) and how each part is drawn
(widgets) are separate files, and you can change every one of them.

## Build and install

Needs CMake 3.21, a C++20 compiler, Qt 6.10 or newer with Qt Quick and
Quick Controls, and [topqml](https://github.com/alexindigo/topqml) with
process identity support. The topqml 0.2.0 release lacks this API. Build
and install topqml from its current sources first. Tests also need Qt Test
and Quick Test.

```sh
cmake -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr/local
cmake --build build
sudo cmake --install build
vostop
```

Set the install prefix when configuring: Vostop looks for bundled files
in `<prefix>/share/vostop`. The examples below assume `/usr/local`.
For a private topqml prefix, pass `-DCMAKE_PREFIX_PATH=/path/to/prefix`
and add its `lib` to `LD_LIBRARY_PATH` and `lib/qt6/qml` to `QML_IMPORT_PATH`.

## Settings

Open **Settings** at the bottom of the window, or press Ctrl+comma.

| # | Choice | What it does |
|---|---|---|
| 1 | Starting points | Sets a theme and a layout together |
| 2 | Theme | Colors, fonts, sizes and drawing style. Never changes what is on screen |
| 3 | Colors | Follow the desktop, light or dark |
| 4 | Layout | Which panels are shown, and where |
| 5 | Widgets | Edit or reset the files that draw each part |

| # | Starting point | Theme | Layout |
|---|---|---|---|
| 1 | Task Manager | `classic` | `task-manager` |
| 2 | Activity Monitor | `graphite` | `activity-monitor` |
| 3 | System Monitor | `instrumental` | `dashboard` |

You can combine any theme with any layout. The **Automatic** layout uses your
`layout.json` when there is one, else System Monitor.

A stored choice that no longer exists stays selected as "not available" while
vostop shows a default. It works again when the file is back. Errors in your
files are listed under **Problems** in Settings.

## Your files

vostop looks in your folder first, then in the installed one. A file of yours
with the same name replaces the bundled one. Changes show up when you save.

| # | Your file | Contains |
|---|---|---|
| 1 | `~/.config/vostop/themes/<name>.json` | A theme |
| 2 | `~/.config/vostop/layouts/<name>.json` | A layout to choose in Settings |
| 3 | `~/.config/vostop/layout.json` | The layout Automatic uses |
| 4 | `~/.config/vostop/widgets/<Name>.qml` | How one kind of part is drawn |
| 5 | `~/.config/vostop/panels/<Name>.qml` | A panel that layouts can use |
| 6 | `~/.config/vostop/vostop.conf` | Your settings, written by vostop |

`$XDG_CONFIG_HOME` is used instead of `~/.config` when it is set. Names use
only letters, digits, `_` and `-`. Of files 1 to 5, vostop itself writes only
the widgets, and only when you press Edit or confirm a Reset.

## Edit a widget

This needs Atmosphera with the QML Playground plugin, version 1.0.125 or
later. Without it, edit your copy in any text editor.

1. In **Settings > Widgets**, press **Edit** beside a widget. vostop copies the
   bundled file to your widgets folder, once, and asks QML Playground to open
   the copy. A copy you already have is never overwritten.
2. Change the code. The preview in QML Playground follows your draft and shows
   sample data. The running vostop does not change yet.
3. Press **Apply to disk** in QML Playground. That writes your copy, and vostop
   redraws the widget everywhere it is used. The copy stays in use after a
   restart.

The answer appears below the widget in Settings. "Accepted" means QML
Playground took the request. If the file then cannot be opened, Atmosphera
shows a notification. When the request fails, your copy is kept and Settings
shows its path. Select and copy the path, then choose **Open a QML file** in
QML Playground, or use another editor.

**Reset** asks first, then deletes your copy and goes back to the bundled
widget. It does not erase the draft or the versions in QML Playground, and
using **Apply to disk** there later creates your copy again. A widget that is
not bundled with vostop cannot be reset.

If a widget has an error, its place shows a tile with the message until the
file is fixed or reset.

### What a widget file looks like

A widget is a plain QML item. It must not import vostop or topqml modules, so
that it also runs alone. vostop sets three properties, and their defaults only
serve the preview:

| # | Property | Contains |
|---|---|---|
| 1 | `style` | The theme as a map: every color, metric and drawing switch by name, plus `fontFamily`, `monoFamily`, `valueFamily` and `dark` |
| 2 | `modelData` | The data to show |
| 3 | `dispatch` | A function `(intent, payload)` for what the user does. It is null in a preview |

The comment at the top of each bundled widget lists its data and intents. A
small replacement for `~/.config/vostop/widgets/ValueText.qml`:

```qml
import QtQuick

Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    //? The size the widget asks for
    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight

    //? Sample values, used only when the file runs alone
    function previewStyle() {
        return { accent: "#3daee9", valueFamily: "Hack", fontValue: 22 }
    }

    function previewData() {
        return { text: "21.4 / 62.6 GiB" }
    }

    Text {
        id: label
        anchors.fill: parent
        text: root.modelData.text ?? ""
        textFormat: Text.PlainText
        color: root.style.accent
        font.family: root.style.valueFamily
        font.pixelSize: root.style.fontValue
        elide: Text.ElideRight
    }
}
```

## Make a theme

Copy a bundled theme under a new name, then change it:

```sh
mkdir -p ~/.config/vostop/themes
cp /usr/local/share/vostop/themes/graphite.json ~/.config/vostop/themes/my-graphite.json
```

In the copy, set `"id": "my-graphite"` and `"title": "My Graphite"`, then
choose it in **Settings > Theme**. The file name is what identifies a theme.
`id` is optional but should match it.

| # | Key | Contains |
|---|---|---|
| 1 | `schemaVersion` | Always `1` |
| 2 | `title` | The name in Settings |
| 3 | `systemScheme` | `os` follows the desktop, `light` stays light unless you choose dark |
| 4 | `fonts` | `body`, `mono` and `value`, each a list. The first installed font is used |
| 5 | `metrics` | Sizes in logical pixels |
| 6 | `chrome` | Drawing switches, see below |
| 7 | `colors` | `light` and `dark`, each with every color as `#rrggbb` or `#aarrggbb` |

| # | Switch | Values |
|---|---|---|
| 1 | `frame` | `card`, `groupbox` |
| 2 | `bevel` | `none`, `classic` |
| 3 | `choiceInline` | `radio`, `segmented` |
| 4 | `toggle` | `checkbox`, `switch` |
| 5 | `tabs` | `raised`, `segmented` |
| 6 | `statIndicator` | `ring`, `bar`, `swatch`, `none` |
| 7 | `chartGrid` | `cells`, `fraction`, `none` |
| 8 | `hover` | `true`, `false` |

Font sizes and the heights of controls, rows, headers and titles must be at
least 1. Other metrics can be 0 and can have fractions, such as a
`chartStroke` of 1.5. A missing or invalid value comes from the Instrumental
theme and is listed under Problems, as are unknown names inside a section. An
unknown key at the top level, or a file that is not valid JSON, makes the
theme unavailable.

## Make a layout

Save this as `~/.config/vostop/layouts/my-overview.json` and choose
`my-overview` in **Settings > Layout**:

```json
{
  "direction": "cols",
  "gap": 8,
  "children": [
    {
      "direction": "grid",
      "maxColumns": 2,
      "gap": 8,
      "grow": 0,
      "children": [
        {
          "source": "History",
          "title": "Load",
          "minWidth": 320,
          "minHeight": 180,
          "props": { "series": ["cpu", "mem"], "coreBars": true }
        },
        {
          "source": "StatList",
          "title": "Summary",
          "minWidth": 320,
          "props": { "stats": ["cpu.usage", "cpu.speed", "mem.usage", "mem.swap", "disk.usage", "net.rates"] }
        }
      ]
    },
    {
      "group": "lists",
      "pages": [
        {
          "title": "Processes",
          "onSelect": { "action": "proc.sort", "arg": "cpu" },
          "child": {
            "direction": "cols",
            "gap": 8,
            "children": [
              { "source": "ProcessToolbar", "grow": 0, "props": { "items": ["filter", "view", "pause", "endTask"] } },
              { "source": "ProcessTable", "minHeight": 240, "props": { "columns": ["name", "cpu", "memory", "user", "pid"] } },
              { "source": "ProcessDetail", "grow": 0 }
            ]
          }
        },
        { "title": "Network", "child": { "source": "IfaceList", "title": "Interfaces", "props": { "arrangement": "stacked" } } },
        { "title": "Disks", "child": { "source": "MountList", "title": "Mounts" } }
      ]
    }
  ]
}
```

A node holds one of `children`, `pages` or `source`.

| # | Key | On | Meaning |
|---|---|---|---|
| 1 | `direction` | `children` | `rows` puts them side by side, `cols` puts them below each other, `grid` wraps them |
| 2 | `maxColumns` | `grid` | Most columns, 3 by default. A cell is as wide as the largest `minWidth` needs |
| 3 | `gap` | `children` | Space between them in pixels, 0 by default |
| 4 | `grow` | any node | Share of the spare space, 1 by default. 0 keeps the natural size |
| 5 | `minWidth`, `minHeight` | any node | Least size in pixels. What does not fit the height scrolls |
| 6 | `source` | panel | Name of a panel |
| 7 | `props` | panel | Options of the panel |
| 8 | `title`, `icon` | panel | Draws a titled frame around the panel |
| 9 | `pages` | tabs | List of `title`, `child` and optional `onSelect` with `action` and `arg` |
| 10 | `group` | tabs | Name shared with a `PageTabs` panel elsewhere |
| 11 | `bar` | tabs | `none` hides the tabs above the pages, for use with `PageTabs` |
| 12 | `initialIndex` | tabs | Page to start on, counted from 0 |

A panel that cannot be found or loaded shows a tile with the reason, and the
rest of the layout keeps working.

### Panels

The comment at the top of each file in `share/vostop/panels` describes its
options.

| # | Panel | Options |
|---|---|---|
| 1 | `CpuCard`, `MemCard`, `DiskCard`, `NetCard`, `GpuCard`, `TempCard` | Complete cards with their own frame |
| 2 | `ProcessList` | Complete process card |
| 3 | `WinTmPerformance` | Complete performance page |
| 4 | `History` | `series` (`cpu`, `mem`, `swap`), `captions`, `coreBars`, `memoryBar` |
| 5 | `Meter` | `metric` (`cpu`, `mem`), `detailed`, `reading` |
| 6 | `StatList` | `stats`, `coreBars`, `maxColumns`, `emptyText` |
| 7 | `CoreBars` | `graphs`, `caption` |
| 8 | `MountList` | `visibleMounts` |
| 9 | `IfaceList` | `arrangement` (`inline`, `stacked`), `totals` |
| 10 | `GpuList` | `showNames` |
| 11 | `SensorList` | `showPower` |
| 12 | `ProcessTable` | `category` (`all`, `apps`, `background`, `system`), `columns` |
| 13 | `ProcessToolbar` | `items` (`filter`, `view`, `hideKernel`, `pause`, `info`, `endTask`) |
| 14 | `ProcessDetail` | None. Hidden until there is a selection or an action result |
| 15 | `Heading` | `title`, `subtitle` |
| 16 | `PageTabs` | `group` |
| 17 | `MenuBar` | `menus` |
| 18 | `StatusBar` | `cells`, a list of stats |

Process columns: `name`, `pid`, `cpu`, `memory`, `read`, `write`, `user`,
`threads`, `state`, `ppid`, `gpu`.

### Stats

A stat without data on this computer leaves its row out.

| # | Group | Names |
|---|---|---|
| 1 | Processor | `cpu.usage`, `cpu.speed`, `cpu.load`, `cpu.uptime`, `cpu.cores`, `cpu.handles` |
| 2 | Processes | `proc.count`, `proc.threads` |
| 3 | Memory | `mem.usage`, `mem.percent`, `mem.total`, `mem.used`, `mem.available`, `mem.cached`, `mem.free`, `mem.swap`, `mem.commit`, `mem.slab` |
| 4 | Disks | `disk.usage`, `disk.read`, `disk.write`, `disk.activity` |
| 5 | Network | `net.rates`, `net.total` |
| 6 | GPU | `gpu.usage`, `gpu.memActivity`, `gpu.memory`, `gpu.power` |
| 7 | Sensors | `sensors.cpu`, `sensors.cores`, `sensors.power` |
| 8 | Battery | `battery.charge`, `battery.power`, `battery.state` |

### Actions

For `onSelect` of a page and the items of a `MenuBar`:

| # | Action | `arg` |
|---|---|---|
| 1 | `app.preferences`, `app.quit` | None |
| 2 | `page.select` | `{"group": "lists", "index": 0}` |
| 3 | `proc.search` | None. Moves the keyboard to the process search |
| 4 | `proc.sort` | A column, or `{"key": "name", "descending": false}` |
| 5 | `proc.view` | `grouped` or `details` |
| 6 | `proc.pause`, `proc.hideKernel` | None. Each use switches it |
| 7 | `proc.info` | None. Moves the keyboard to the process details |
| 8 | `proc.endTask` | None. Asks first |
| 9 | `proc.renice` | Priority from -20 to 19 |

## Work with processes

Click a process to select it. Its details, priority and End Task then appear
where the layout has them.

| # | Control | What it does |
|---|---|---|
| 1 | Column title | Sorts by it. Press again to reverse |
| 2 | Up, Down | Select another process |
| 3 | `/` | Goes to the search, in layouts that have one |
| 4 | `k`, or End Task | Asks, then ends the selected process |
| 5 | Grouped | Lists Apps, Background and System separately. Each can be collapsed, sorted and filtered |
| 6 | Pause | Freezes list membership. If you start paused, the first scan fills the list |
| 7 | Hide kernel threads | Leaves them out of the list |
| 8 | Nice, Renice | Sets the priority. Lower numbers run first and usually need more rights |

End Task sends SIGTERM to the process you confirmed. If it is still running
after three seconds, topqml sends SIGKILL through the same Linux process
handle (pidfd). Unsaved work can be lost. If the handle cannot be opened,
the action fails. Renice checks the process identity immediately before
changing the priority. Linux only accepts a numeric PID for that last step,
so a small race remains if the PID is reused.

Open files are read when you select a process. You may lack permission to
see files opened by another user.

## Tests

```sh
cmake -B build -DBUILD_TESTING=ON
cmake --build build
ctest --test-dir build --output-on-failure
```

`ctest --test-dir build -C Live -L live` also checks live readings in a real
window. It needs a desktop session.

## License

GPL-3.0, see [LICENSE](LICENSE). Third-party code is listed in
[THIRD-PARTY-NOTICES](THIRD-PARTY-NOTICES).
