pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// One column of the keybind sheet. Binds are grouped by the prefix their
// description already carries ("Shell: Toggle bar" -> Shell), which is the
// same convention the launcher's `<` search reads, so the sheet and the
// launcher never disagree about what a bind belongs to.
Column {
    id: root
    required property string categoryName
    readonly property bool isCategorized: categoryName?.length > 0
    property int maxBindWidth: 0
    property real columnSpacing: 40
    property real titleSpacing: 7

    // Excellent symbol explanation and source:
    // http://xahlee.info/comp/unicode_computing_symbols.html
    // https://www.nerdfonts.com/cheat-sheet
    property var macSymbolMap: ({
        "Ctrl": "󰘴",
        "Alt": "󰘵",
        "Shift": "󰘶",
        "Space": "󱁐",
        "Tab": "↹",
        "Equal": "󰇼",
        "Minus": "",
        "Print": "",
        "BackSpace": "󰭜",
        "Delete": "⌦",
        "Return": "󰌑",
        "Period": ".",
        "Escape": "⎋"
      })
    property var functionSymbolMap: ({
        "F1":  "󱊫",
        "F2":  "󱊬",
        "F3":  "󱊭",
        "F4":  "󱊮",
        "F5":  "󱊯",
        "F6":  "󱊰",
        "F7":  "󱊱",
        "F8":  "󱊲",
        "F9":  "󱊳",
        "F10": "󱊴",
        "F11": "󱊵",
        "F12": "󱊶",
    })
    property var mouseSymbolMap: ({
        "mouse_up": "󱕐",
        "mouse_down": "󱕑",
        "mouse:272": "L󰍽",
        "mouse:273": "R󰍽",
        "Scroll ↑/↓": "󱕒",
        "Page_↑/↓": "⇞/⇟",
    })

    // SUPER_L/SUPER_R are the physical super key, not a second modifier: the
    // bind already names Super on its own.
    property var keyBlacklist: ["SUPER_L", "SUPER_R"]
    readonly property string superSymbol:
        (Config.options.cheatsheet.superKey ?? "").length > 0
            ? Config.options.cheatsheet.superKey : "Super"
    readonly property var keySubstitutions: Object.assign({
        "Super": root.superSymbol,
        "SUPER": root.superSymbol,
        "mouse_up": "Scroll ↓",    // ikr, weird
        "mouse_down": "Scroll ↑",  // trust me bro
        "mouse:272": "LMB",
        "mouse:273": "RMB",
        "mouse:275": "MouseBack",
        "Slash": "/",
        "Hash": "#",
        "Return": "Enter",
      },
      Config.options.cheatsheet.useMacSymbol ? root.macSymbolMap : {},
      Config.options.cheatsheet.useFnSymbol ? root.functionSymbolMap : {},
      Config.options.cheatsheet.useMouseSymbol ? root.mouseSymbolMap : {},
    )

    function modRank(mod: string): int {
        switch (mod.toUpperCase()) {
        case "CTRL": return 0;
        case "SUPER": case "SUPER_L": case "SUPER_R": return 1;
        case "SHIFT": return 2;
        case "ALT": return 3;
        default: return 4;
        }
    }

    // Natural user-facing order (Ctrl, Super, Shift, Alt) rather than the
    // order the parser happened to read the line in.
    function displayMods(bind: var): var {
        return [...(bind?.mods ?? [])]
            .filter(mod => !root.keyBlacklist.includes(mod))
            .sort((a, b) => root.modRank(a) - root.modRank(b))
            .map(mod => root.keySubstitutions[mod] ?? root.keySubstitutions[mod.toUpperCase()] ?? mod)
    }

    function modRows(bind: var): var {
        const mods = root.displayMods(bind)
        if (mods.length === 0) return []
        return Config.options.cheatsheet.splitButtons ? mods : [mods.join(" ")]
    }

    function categoryOf(bind: var): string {
        const comment = bind?.comment ?? ""
        const index = comment.indexOf(":")
        return index <= 0 ? "" : comment.substring(0, index).trim()
    }

    function containsNonFirstRepetitive(bind: var): bool {
        const key = bind?.key ?? ""
        if (key.includes("mouse") || key.toLowerCase().includes("page")) return false
        // Contains non-1 number
        if (/\d/.test(key) && !key.includes("1")) return true
        // Contains non-left direction
        if (/^(right|up|down)\b/i.test(key)) return true
        return false
    }

    function containsFirstRepetitive(bind: var): bool {
        const key = bind?.key ?? ""
        return key.includes("1") || /left/i.test(key)
    }

    function matches(bind: var): bool {
        if ((bind?.comment ?? "").length === 0) return false
        if (root.containsNonFirstRepetitive(bind)) return false
        return root.isCategorized
            ? root.categoryOf(bind) === root.categoryName
            : root.categoryOf(bind) === ""
    }

    function transformKey(key: string): string {
        if (!key) return ""
        const replaced = root.keySubstitutions[key] || key
        const denumbered = replaced.replace("1", "<Number>")
        return denumbered.replace("Left", "<Direction>")
    }

    function transformDescription(bind: var): string {
        const comment = bind?.comment ?? ""
        const category = root.categoryOf(bind)
        const escaped = category.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
        let description = category.length > 0
            ? comment.replace(new RegExp("^\\s*" + escaped + "\\s*:\\s*"), "")
            : comment
        if (!root.containsFirstRepetitive(bind)) return description
        description = description.replace("1", "<Number>")
        return description.replace(/ \b(left|right|up|down)\b/i, " <Direction>")
    }

    visible: repeater.model.length > 0
    spacing: titleSpacing

    StyledText {
        text: root.isCategorized ? root.categoryName : "Uncategorized"
        font.pixelSize: Appearance.font.pixelSize.title
    }

    Column {
        spacing: 4
        Repeater {
            id: repeater
            model: HyprlandKeybinds.flatKeybinds.filter(bind => root.matches(bind))
            delegate: BindLine {
                required property var modelData
                keyData: modelData
            }
        }
    }

    component BindLine: Row {
        id: bindLine
        required property var keyData
        readonly property var mods: root.displayMods(bindLine.keyData)
        readonly property string key: root.transformKey(bindLine.keyData.key ?? "")

        Row {
            spacing: 16
            Row {
                id: modRow
                Component.onCompleted: root.maxBindWidth = Math.max(root.maxBindWidth, implicitWidth)
                width: root.maxBindWidth
                spacing: 4
                Repeater {
                    model: root.modRows(bindLine.keyData)
                    delegate: KeyboardKey {
                        required property var modelData
                        key: modelData
                        pixelSize: Config.options.cheatsheet.fontSize.key
                    }
                }
                StyledText {
                    id: keybindPlus
                    anchors.verticalCenter: parent.verticalCenter
                    visible: bindLine.mods.length > 0 && bindLine.key.length > 0
                    text: "+"
                }
                KeyboardKey {
                    id: keybindKey
                    anchors.verticalCenter: parent.verticalCenter
                    visible: bindLine.key.length > 0
                    key: bindLine.key
                    pixelSize: Config.options.cheatsheet.fontSize.key
                    color: Appearance.colors.colOnLayer0
                }
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: commentText.implicitWidth + root.columnSpacing
                implicitHeight: commentText.implicitHeight
                StyledText {
                    id: commentText
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    font.pixelSize: Config.options.cheatsheet.fontSize.comment || Appearance.font.pixelSize.smaller
                    text: root.transformDescription(bindLine.keyData)
                }
            }
        }
    }
}
