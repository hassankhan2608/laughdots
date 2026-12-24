pragma Singleton

import qs
import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property string restartShell: `
            pkill -x qs 2>/dev/null || pkill -x quickshell 2>/dev/null || true
            sleep 0.5
            setsid qs -c laugh >/tmp/qs.log 2>&1 < /dev/null &
            disown
    `

    function runSystemUpdate() {
        Quickshell.execDetached([
            "kitty", "--hold",
            "fish", "-i", "-l", "-c",
            "if type -q yay; yay -Syu --combinedupgrade=false; else if type -q paru; paru -Syu; else; sudo pacman -Syu; end"
        ])
        Qt.callLater(() => GlobalStates.settingsOpen = false)
    }

    // extra/quickshell is a prebuilt binary: paru --rebuild can't source-build it,
    // so build Arch's packaging-repo PKGBUILD locally against the installed Qt.
    function runRebuildQuickshell() {
        const rebuildScript = `
            set -e
            T=$(mktemp -d)
            trap 'rm -rf "$T"' EXIT
            git clone --depth=1 https://gitlab.archlinux.org/archlinux/packaging/packages/quickshell.git "$T/quickshell"
            cd "$T/quickshell"
            makepkg -si
            ${root.restartShell}
        `

        Quickshell.execDetached(["kitty", "--hold", "bash", "-c", rebuildScript])
        Qt.callLater(() => GlobalStates.settingsOpen = false)
    }

    // Same repo location and override as get.sh. A failed pull or install stops here,
    // before the shell is restarted.
    function runUpdateDots() {
        const updateScript = `
            set -e
            DIR="\${LAUGHDOTS_DIR:-$HOME/repos/laughdots}"
            git -C "$DIR" pull --ff-only
            "$DIR/setup" install-files
            ${root.restartShell}
        `

        Quickshell.execDetached(["kitty", "--hold", "bash", "-c", updateScript])
        Qt.callLater(() => GlobalStates.settingsOpen = false)
    }
}
