pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.sidebarLeft.phone

/**
 * Phone tab for the left sidebar: device header, ADB actions, contacts/apps
 * shortcuts, notification empty state, notification footer, and the scrcpy
 * mirror feature card, laid out like the reference Immaterial Impulse tab.
 */
Item {
    id: root
    property real padding: 8
    property bool rosterOpen: false
    property string subPage: ""
    property bool pageActive: false
    property string toastMessage: ""

    readonly property var device: PhoneMirror.selectedDevice
    readonly property bool deviceReady: root.device?.state === "device"
    readonly property bool mirrorRunning: PhoneMirror.mirrorRunning
    readonly property bool online: root.deviceReady
    readonly property string displayName: {
        if (root.device)
            return root.device.model || root.device.serial;
        if (PhoneMirror.connecting)
            return PhoneMirror.tailscaleHost;
        if (PhoneMirror.tailscaleHost.length > 0)
            return PhoneMirror.tailscaleHost;
        return Translation.tr("No device");
    }
    readonly property string connectionLabel: {
        if (!root.device) {
            if (PhoneMirror.connecting) return Translation.tr("Connecting...");
            return "";
        }
        if (root.device.state !== "device") return root.device.state;
        if (root.device.serial.startsWith("100.")) return Translation.tr("Tailscale");
        if (root.device.serial.startsWith("emulator-") || root.device.serial.startsWith("127.0.0.1"))
            return Translation.tr("Emulator");
        return Translation.tr("ADB");
    }
    readonly property string connectionIcon: {
        if (!root.device || root.device.state !== "device") return "wifi_off";
        if (root.device.serial.startsWith("100.")) return "hub";
        if (root.device.serial.startsWith("emulator-") || root.device.serial.startsWith("127.0.0.1")) return "computer";
        return "usb";
    }

    function showToast(message: string): void {
        if (!message) return;
        root.toastMessage = message;
        toastTimer.restart();
    }

    function openSubPage(id: string): void {
        root.subPage = id;
    }

    Component.onCompleted: {
        PhoneMirror.start();
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape && root.subPage !== "") {
            root.subPage = "";
            event.accepted = true;
        }
    }

    Timer {
        interval: Config.options.sidebar.phone.refreshInterval
        repeat: true
        running: root.visible && root.pageActive
        onTriggered: {
            PhoneMirror.refreshDevices();
            if (root.deviceReady)
                PhoneMirror.refreshBattery();
        }
    }

    Timer {
        id: toastTimer
        interval: 2400
    }

    // ---- main tab ----
    Flickable {
        id: mainFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: Math.max(mainColumn.implicitHeight + root.padding * 2, height)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        visible: root.subPage === ""
        enabled: root.subPage === ""

        ColumnLayout {
            id: mainColumn
            x: root.padding
            y: root.padding
            width: mainFlick.width - root.padding * 2
            height: Math.max(implicitHeight, mainFlick.height - root.padding * 2)
            spacing: 8

        // Header: device chip + connection pill + battery pill
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            RippleButton {
                id: deviceChip
                implicitWidth: 175
                implicitHeight: 36
                buttonRadius: Appearance.rounding.full
                colBackground: Appearance.colors.colSecondaryContainer
                colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                colRipple: Appearance.colors.colSecondaryContainerActive
                enabled: PhoneMirror.devices.length > 0 || PhoneMirror.tailscaleHost.length > 0
                onClicked: root.rosterOpen = !root.rosterOpen
                contentItem: RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 10
                        rightMargin: 8
                    }
                    spacing: 6
                    MaterialSymbol {
                        text: "smartphone"
                        iconSize: Appearance.font.pixelSize.large
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.displayName
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnSecondaryContainer
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                    MaterialSymbol {
                        visible: PhoneMirror.devices.length > 0 || PhoneMirror.tailscaleHost.length > 0
                        text: root.rosterOpen ? "expand_less" : "expand_more"
                        iconSize: Appearance.font.pixelSize.large
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                }
            }

            RowLayout {
                visible: root.device !== null && root.connectionLabel.length > 0
                spacing: 4
                MaterialSymbol {
                    text: root.connectionIcon
                    iconSize: Appearance.font.pixelSize.large
                    color: Appearance.colors.colOnSurfaceVariant
                }
                StyledText {
                    text: root.connectionLabel
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }

            RowLayout {
                visible: PhoneMirror.batteryAvailable
                spacing: 3
                MaterialSymbol {
                    text: PhoneMirror.batteryCharging ? "battery_charging_full" : "battery_full"
                    iconSize: Appearance.font.pixelSize.large
                    color: Appearance.colors.colOnSurfaceVariant
                }
                StyledText {
                    text: `${PhoneMirror.batteryLevel}%`
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }

            Item { Layout.fillWidth: true }
        }

        // Device roster / Tailscale target connect row
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5
            visible: root.rosterOpen

            Repeater {
                model: PhoneMirror.devices
                delegate: DeviceRow {
                    required property var modelData
                    Layout.fillWidth: true
                    device: modelData
                    onClicked: {
                        PhoneMirror.selectDevice(modelData.serial);
                        root.rosterOpen = false;
                    }
                }
            }

            RippleButton {
                Layout.fillWidth: true
                implicitHeight: 48
                buttonRadius: Appearance.rounding.normal
                colBackground: Appearance.colors.colLayer2
                colBackgroundHover: Appearance.colors.colLayer2Hover
                colRipple: Appearance.colors.colLayer2Active
                onClicked: PhoneMirror.connectTailscale()
                contentItem: RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 10
                    MaterialSymbol {
                        text: "hub"
                        iconSize: Appearance.font.pixelSize.huge
                        color: Appearance.colors.colPrimary
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        StyledText {
                            Layout.fillWidth: true
                            text: PhoneMirror.tailscaleTargetLabel
                            font.pixelSize: Appearance.font.pixelSize.normal
                            color: Appearance.colors.colOnLayer2
                            elide: Text.ElideRight
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: PhoneMirror.connectStatus.length > 0
                                ? PhoneMirror.connectStatus
                                : Translation.tr("Connect over Tailscale")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                            elide: Text.ElideRight
                        }
                    }
                    MaterialSymbol {
                        visible: PhoneMirror.connecting
                        text: "hourglass_top"
                        iconSize: Appearance.font.pixelSize.large
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }

        // Six round action buttons
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8

            PhoneActionButton {
                glyph: "light_mode"
                label: Translation.tr("Wake phone")
                enabled: root.deviceReady
                onClicked: PhoneMirror.wake()
            }
            PhoneActionButton {
                glyph: "home"
                label: Translation.tr("Home")
                enabled: root.deviceReady
                onClicked: PhoneMirror.home()
            }
            PhoneActionButton {
                glyph: "arrow_back"
                label: Translation.tr("Back")
                enabled: root.deviceReady
                onClicked: PhoneMirror.back()
            }
            PhoneActionButton {
                glyph: "volume_up"
                label: Translation.tr("Volume up")
                enabled: root.deviceReady
                onClicked: PhoneMirror.volumeUp()
            }
            PhoneActionButton {
                glyph: "volume_down"
                label: Translation.tr("Volume down")
                enabled: root.deviceReady
                onClicked: PhoneMirror.volumeDown()
            }
            PhoneActionButton {
                glyph: "refresh"
                label: Translation.tr("Refresh ADB devices")
                onClicked: PhoneMirror.refreshDevices()
            }
        }

        // Contacts / Android Apps navigation cards
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            NavCard {
                Layout.fillWidth: true
                glyph: "contacts"
                title: Translation.tr("Contacts")
                subtitle: PhoneConnect.available ? Translation.tr("Via KDE Connect") : Translation.tr("No contacts backend")
                glyphBackground: Appearance.colors.colPrimaryContainer
                glyphColor: Appearance.colors.colOnPrimaryContainer
                onClicked: root.openSubPage("contacts")
            }
            NavCard {
                Layout.fillWidth: true
                glyph: "apps"
                title: Translation.tr("Android Apps")
                subtitle: root.deviceReady
                    ? Translation.tr("scrcpy App Mode")
                    : Translation.tr("No ADB device")
                glyphBackground: Appearance.colors.colSecondaryContainer
                glyphColor: Appearance.colors.colOnSecondaryContainer
                onClicked: root.openSubPage("apps")
            }
            NavCard {
                Layout.fillWidth: true
                glyph: "qr_code_2"
                title: Translation.tr("Pair over Wi-Fi")
                subtitle: Translation.tr("ADB wireless pairing")
                glyphBackground: Appearance.colors.colTertiaryContainer
                glyphColor: Appearance.colors.colOnTertiaryContainer
                onClicked: root.openSubPage("adbPair")
            }
        }

        // Notification empty state
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: 140
            Layout.minimumHeight: 90

            PhoneNotificationList {
                anchors.fill: parent
            }
        }

        // Notification footer strip
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            RippleButton {
                implicitWidth: 36
                implicitHeight: 36
                buttonRadius: Appearance.rounding.full
                colBackground: Appearance.colors.colLayer3
                colBackgroundHover: Appearance.colors.colLayer3Hover
                colRipple: Appearance.colors.colLayer3Active
                onClicked: PhoneMirror.refreshDevices()
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    text: "sync"
                    iconSize: Appearance.font.pixelSize.large
                    color: Appearance.colors.colOnLayer3
                }
                StyledToolTip {
                    text: Translation.tr("Refresh devices")
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 36
                radius: Appearance.rounding.full
                color: Appearance.colors.colLayer3

                StyledText {
                    anchors.centerIn: parent
                    text: PhoneNotifications.count > 0 ? Translation.tr("%1 phone notifications").arg(PhoneNotifications.count) : Translation.tr("No phone notifications")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer3
                    elide: Text.ElideRight
                }
            }

            RippleButton {
                implicitWidth: 36
                implicitHeight: 36
                enabled: false
                buttonRadius: Appearance.rounding.full
                colBackground: Appearance.colors.colLayer3
                colBackgroundHover: Appearance.colors.colLayer3Hover
                colRipple: Appearance.colors.colLayer3Active
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    text: "delete_sweep"
                    iconSize: Appearance.font.pixelSize.large
                    color: Appearance.colors.colSubtext
                }
            }
        }

        // Bottom feature cards: mirror / webcam / microphone
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            PhoneFeatureCard {
                id: mirrorCard
                Layout.fillWidth: true
                iconName: "smart_display"
                iconShape: MaterialShape.Shape.Cookie9Sided
                cardState: root.mirrorRunning
                    ? "active"
                    : (root.deviceReady ? "ready" : "offline")
                title: root.mirrorRunning
                    ? Translation.tr("scrcpy Mirror")
                    : (root.deviceReady ? Translation.tr("Open scrcpy Mirror") : Translation.tr("scrcpy Mirror"))
                subtitle: {
                    if (root.mirrorRunning) return Translation.tr("Mirror is running · click to focus its window");
                    if (PhoneMirror.lastError.length > 0) return PhoneMirror.lastError;
                    if (root.deviceReady) return Translation.tr("Opens a floating window for the selected phone");
                    return Translation.tr("No device over ADB · turn on USB or wireless debugging");
                }
                detailLine: root.mirrorRunning && PhoneMirror.selectedSerial.length > 0
                    ? `${PhoneMirror.selectedSerial} · active`
                    : ""
                lastError: root.mirrorRunning ? PhoneMirror.lastError : ""
                inlineActions: [
                    {
                        icon: "center_focus_strong",
                        label: Translation.tr("Focus the mirror window"),
                        action: () => PhoneMirror.focusMirror()
                    }
                ]
                onClicked: PhoneMirror.launchMirror()
                onStopClicked: PhoneMirror.stopMirror()
            }

            PhoneFeatureCard {
                Layout.fillWidth: true
                iconName: "videocam"
                iconShape: MaterialShape.Shape.Cookie7Sided
                cardState: PhoneCamera.active ? "active" : (PhoneCamera.available && PhoneCamera.deviceReachable ? "ready" : "unavailable")
                title: Translation.tr("Phone Webcam")
                subtitle: PhoneCamera.active
                    ? Translation.tr("Webcam is live · click to manage")
                    : (PhoneCamera.available
                        ? (PhoneCamera.deviceReachable ? Translation.tr("scrcpy camera · click to open") : Translation.tr("No paired phone reachable"))
                        : Translation.tr("Install scrcpy + android-tools (or droidcam-cli)"))
                onClicked: root.openSubPage("webcam")
            }

            PhoneFeatureCard {
                Layout.fillWidth: true
                iconName: "mic"
                iconShape: MaterialShape.Shape.Sunny
                cardState: PhoneMic.active ? "active" : (PhoneMic.available && PhoneMic.deviceReachable ? "ready" : "unavailable")
                title: Translation.tr("Phone Microphone")
                subtitle: PhoneMic.active
                    ? Translation.tr("Microphone is live · click to manage")
                    : (PhoneMic.available
                        ? (PhoneMic.deviceReachable ? Translation.tr("scrcpy microphone · click to open") : Translation.tr("No paired phone reachable"))
                        : Translation.tr("Install scrcpy + android-tools (or droidcam-cli)"))
                onClicked: root.openSubPage("mic")
            }
        }
        }
    }

    // ---- sub-pages (Contacts / Apps / Mic / Webcam / Pair) ----
    Item {
        anchors.fill: parent
        visible: root.subPage !== ""
        z: 10

        ColumnLayout {
            anchors {
                fill: parent
                margins: root.padding
            }
            spacing: 8

            // Custard phone sub-pages, loaded on demand (own header/back).
            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                source: root.subPage === "contacts" ? "phone/PhoneContactsPage.qml"
                    : root.subPage === "apps" ? "phone/PhoneAppsPage.qml"
                    : root.subPage === "mic" ? "phone/PhoneMicPage.qml"
                    : root.subPage === "webcam" ? "phone/PhoneWebcamPage.qml"
                    : ""
                onLoaded: {
                    if (item && item.back)
                        item.back.connect(() => root.subPage = "");
                    if (item && "overlayHost" in item)
                        item.overlayHost = root;
                }
            }

            PhoneSubPage {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.subPage === "adbPair"
                title: Translation.tr("Pair over Wi-Fi")
                onBack: root.subPage = ""

                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: pairPanel.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    PhoneAdbPairPanel {
                        id: pairPanel
                        width: parent.width
                    }
                }
            }
        }
    }

    // ---- toast ----
    Rectangle {
        id: toast
        z: 20
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: 12
        readonly property real maxWidth: root.width - 20
        implicitWidth: Math.min(toastText.implicitWidth + 28, toast.maxWidth)
        implicitHeight: 34
        radius: Appearance.rounding.full
        color: Appearance.colors.colPrimaryContainer
        opacity: toastTimer.running ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }

        StyledText {
            id: toastText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, toast.maxWidth - 28)
            text: root.toastMessage
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnPrimaryContainer
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }

    component DeviceRow: RippleButton {
        id: row
        property var device: null
        readonly property bool ready: row.device?.state === "device"
        readonly property bool selected: PhoneMirror.selectedSerial === (row.device?.serial ?? "")

        implicitHeight: 50
        horizontalPadding: 12
        verticalPadding: 8
        buttonRadius: Appearance.rounding.normal
        colBackground: row.selected ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer2
        colBackgroundHover: row.selected ? Appearance.colors.colPrimaryContainerHover : Appearance.colors.colLayer2Hover
        colRipple: row.selected ? Appearance.colors.colPrimaryContainerActive : Appearance.colors.colLayer2Active
        pointingHandCursor: true

        contentItem: RowLayout {
            anchors {
                fill: parent
                leftMargin: row.horizontalPadding
                rightMargin: row.horizontalPadding
            }
            spacing: 10

            MaterialSymbol {
                text: row.device?.serial.startsWith("100.") ? "hub" : "smartphone"
                iconSize: Appearance.font.pixelSize.huge
                color: row.ready
                    ? (row.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer2)
                    : Appearance.colors.colSubtext
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                StyledText {
                    Layout.fillWidth: true
                    text: row.device?.model || row.device?.serial || ""
                    font.pixelSize: Appearance.font.pixelSize.normal
                    color: row.ready
                        ? (row.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer2)
                        : Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    text: `${row.device?.serial ?? ""} · ${row.device?.state ?? ""}`
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: row.selected
                        ? Appearance.colors.colOnPrimaryContainer
                        : Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
            }
            MaterialSymbol {
                visible: row.selected
                text: "check_circle"
                fill: 1
                iconSize: Appearance.font.pixelSize.large
                color: Appearance.colors.colOnPrimaryContainer
            }
        }
    }

    component NavCard: RippleButton {
        id: card
        property string glyph
        property string title
        property string subtitle
        property color glyphBackground: Appearance.colors.colPrimaryContainer
        property color glyphColor: Appearance.colors.colOnPrimaryContainer

        implicitHeight: 58
        buttonRadius: Appearance.rounding.normal
        colBackground: Appearance.colors.colLayer3
        colBackgroundHover: Appearance.colors.colLayer3Hover
        colRipple: Appearance.colors.colLayer3Active

        contentItem: RowLayout {
            anchors {
                fill: parent
                leftMargin: 12
                rightMargin: 10
            }
            spacing: 10

            Rectangle {
                implicitWidth: 34
                implicitHeight: 34
                radius: Appearance.rounding.full
                color: card.glyphBackground
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: card.glyph
                    iconSize: Appearance.font.pixelSize.larger
                    color: card.glyphColor
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    text: card.title
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer3
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    text: card.subtitle
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
            }

            MaterialSymbol {
                text: "chevron_right"
                iconSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colSubtext
            }
        }
    }

}
