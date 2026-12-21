pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

/**
 * Android screen-mirroring backend for the Phone sidebar page.
 *
 * scrcpy owns the mirror window; this singleton owns adb device discovery,
 * the optional Tailscale ADB connection (default target lux-cyberverse),
 * the small ADB actions and the scrcpy app list.
 */
 Singleton {
     id: root

     readonly property string tailscaleHost: String(Config.options.sidebar.phone?.tailscaleHost ?? "lux-cyberverse").trim()
     readonly property int tailscalePort: Math.max(1, Math.min(65535, Number(Config.options.sidebar.phone?.tailscalePort ?? 5557)))
    readonly property bool tailscaleAutoConnect: Config.options.sidebar.phone?.autoConnect ?? true
    readonly property string mirrorTitle: "laugh-phone-mirror"
    readonly property int mirrorMaxSize: Math.max(0, Number(Config.options.sidebar.phone?.mirrorMaxSize ?? 1200))
    readonly property int mirrorMaxFps: Math.max(0, Number(Config.options.sidebar.phone?.mirrorMaxFps ?? 60))
    readonly property string mirrorBitRate: String(Config.options.sidebar.phone?.mirrorBitRate ?? "4M")
    readonly property bool mirrorNoAudio: Config.options.sidebar.phone?.mirrorNoAudio ?? true

    property var devices: []
    property string deviceSignature: ""
    property string selectedSerial: ""
    property string tailscaleSerial: ""
    property string resolvedTailscaleIp: ""
    property bool refreshing: false
    property bool connecting: false
    property string connectStatus: ""
    property string lastError: ""
    property bool mirrorRunning: false
    property bool started: false

    property bool batteryAvailable: false
    property int batteryLevel: -1
    property bool batteryCharging: false

    property var apps: []
    property bool appsLoading: false
    property string appsError: ""

    readonly property var selectedDevice: root.devices.find(device => device.serial === root.selectedSerial) ?? null
    readonly property int readyCount: root.devices.filter(device => device.state === "device").length
    readonly property string tailscaleTargetLabel: `${root.tailscaleHost}:${root.tailscalePort}`

    function start(): void {
        if (root.started) return;
        root.started = true;
        root.refreshDevices();
        if (root.tailscaleAutoConnect && root.tailscaleHost.length > 0)
            root.connectTailscale();
    }

    function selectDevice(serial: string): void {
        root.selectedSerial = serial;
        root.lastError = "";
        root.apps = [];
        root.appsError = "";
        root.refreshBattery();
    }

    function parseDevices(text: string): var {
        const result = [];
        const lines = String(text ?? "").split("\n");
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line.length === 0 || line.startsWith("List of devices") || line.startsWith("*"))
                continue;
            const parts = line.split(/\s+/);
            if (parts.length < 2) continue;
            const serial = parts[0];
            const state = parts[1];
            if (!["device", "offline", "unauthorized", "recovery", "sideload", "no permissions"].includes(state))
                continue;
            const fields = {};
            for (let j = 2; j < parts.length; j++) {
                const separator = parts[j].indexOf(":");
                if (separator > 0)
                    fields[parts[j].slice(0, separator)] = parts[j].slice(separator + 1);
            }
            result.push({
                serial: serial,
                state: state,
                model: String(fields.model ?? "").replace(/_/g, " "),
                product: String(fields.product ?? ""),
                device: String(fields.device ?? "")
            });
        }
        return result;
    }

    function applyDevices(text: string): void {
        const parsed = root.parseDevices(text);
        // ADB can expose one emulator under both `emulator-5556` and its
        // forwarded loopback port `127.0.0.1:5557`, plus stale offline
        // loopback transports from previous boots. Keep only usable devices
        // and collapse the emulator/loopback pair.
        const emulatorPorts = [];
        for (const device of parsed) {
            const match = /^emulator-(\d+)$/.exec(device.serial);
            if (match)
                emulatorPorts.push(Number(match[1]) + 1);
        }
        const unique = [];
        for (const device of parsed) {
            if (device.state !== "device" && device.state !== "unauthorized")
                continue;
            const loopback = /^(?:127\.0\.0\.1|localhost):(\d+)$/.exec(device.serial);
            if (loopback && emulatorPorts.includes(Number(loopback[1])))
                continue;
            if (!unique.some(existing => existing.serial === device.serial))
                unique.push(device);
        }
        const previous = root.selectedSerial;
        const signature = unique.map(device =>
            `${device.serial}:${device.state}:${device.model}:${device.product}:${device.device}`
        ).join("|");
        if (signature !== root.deviceSignature) {
            root.deviceSignature = signature;
            root.devices = unique;
        }
        if (!unique.some(device => device.serial === root.selectedSerial)) {
            const preferred = unique.find(device => device.serial === root.tailscaleSerial)
                ?? unique.find(device => device.state === "device" && device.serial.indexOf("100.") === 0)
                ?? unique.find(device => device.state === "device")
                ?? unique[0];
            root.selectedSerial = preferred?.serial ?? "";
        }
        if (root.selectedSerial !== previous || !root.batteryAvailable)
            Qt.callLater(root.refreshBattery);
    }

    function refreshDevices(): void {
        if (listProc.running) return;
        root.refreshing = true;
        listProc.exec(["adb", "devices", "-l"]);
    }

    function connectTailscale(): void {
        if (root.connecting) return;
        const host = root.tailscaleHost;
        if (host.length === 0) {
            root.connectStatus = Translation.tr("Tailscale host is empty");
            return;
        }
        root.connecting = true;
        root.lastError = "";
        root.connectStatus = Translation.tr("Resolving %1...").arg(host);
        tailscaleIpProc.targetHost = host;
        tailscaleIpProc.exec(["tailscale", "ip", "-4", host]);
    }

    function connectToAdb(host: string, ip: string): void {
        const address = (ip.length > 0 ? ip : host) + ":" + root.tailscalePort;
        root.connectStatus = Translation.tr("Connecting to %1...").arg(address);
        adbConnectProc.target = address;
        adbConnectProc.exec(["adb", "connect", address]);
    }

    function refreshBattery(): void {
        const serial = root.selectedSerial;
        if (serial.length === 0 || root.selectedDevice?.state !== "device") {
            root.batteryAvailable = false;
            root.batteryLevel = -1;
            root.batteryCharging = false;
            return;
        }
        if (batteryProc.running) return;
        batteryProc.selectedSerial = serial;
        batteryProc.exec(["adb", "-s", serial, "shell", "dumpsys", "battery"]);
    }

    function sendKey(keycode: string): void {
        const serial = root.selectedSerial;
        if (serial.length === 0 || root.selectedDevice?.state !== "device") {
            root.lastError = Translation.tr("No ADB device ready.");
            return;
        }
        if (keyProc.running) return;
        keyProc.exec(["adb", "-s", serial, "shell", "input", "keyevent", keycode]);
    }

    function wake(): void { root.sendKey("KEYCODE_WAKEUP"); }
    function home(): void { root.sendKey("KEYCODE_HOME"); }
    function back(): void { root.sendKey("KEYCODE_BACK"); }
    function volumeUp(): void { root.sendKey("KEYCODE_VOLUME_UP"); }
    function volumeDown(): void { root.sendKey("KEYCODE_VOLUME_DOWN"); }

    function loadApps(): void {
        const serial = root.selectedSerial;
        if (serial.length === 0 || root.selectedDevice?.state !== "device") {
            root.apps = [];
            root.appsError = Translation.tr("No ADB device ready.");
            return;
        }
        if (appsProc.running) return;
        root.appsLoading = true;
        root.appsError = "";
        root.apps = [];
        appsProc.exec(["timeout", "25", "scrcpy", "-s", serial, "--list-apps"]);
    }

    function parseApps(text: string): var {
        const found = [];
        const pattern = /^\s*([*\-])\s+(.+?)\s+([a-zA-Z0-9_]+\.[a-zA-Z0-9_.]+)\s*$/;
        for (const raw of String(text ?? "").split("\n")) {
            const match = pattern.exec(raw);
            if (match)
                found.push({ system: match[1] === "*", name: match[2].trim(), package: match[3].trim() });
        }
        return found.sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase()));
    }

    function appWindowTitle(pkg: string): string {
        return "laugh-phone-app-" + String(pkg).replace(/[^A-Za-z0-9_.-]/g, "_");
    }

    function launchApp(pkg: string): void {
        const serial = root.selectedSerial;
        if (serial.length === 0 || root.selectedDevice?.state !== "device") {
            root.lastError = Translation.tr("No ADB device ready.");
            return;
        }
        root.lastError = "";
        const command = [
            "scrcpy", "-s", serial,
            "--window-title=" + root.appWindowTitle(pkg),
            "--new-display=1280x960/160", "--flex-display",
            "--start-app=" + pkg
        ];
        if (root.mirrorMaxFps > 0)
            command.push("--max-fps=" + root.mirrorMaxFps);
        if (root.mirrorBitRate.length > 0)
            command.push("--video-bit-rate=" + root.mirrorBitRate);
        if (root.mirrorNoAudio)
            command.push("--no-audio");
        appProc.command = command;
        appProc.running = true;
    }

    function focusApp(pkg: string): void {
        if (!appProc.running) return;
        Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "title:^" + root.appWindowTitle(pkg) + "$"]);
    }

    function launchMirror(): void {
        if (root.mirrorRunning) {
            root.focusMirror();
            return;
        }
        let serial = root.selectedSerial;
        if (serial.length === 0)
            serial = root.devices.find(device => device.state === "device")?.serial ?? "";
        if (serial.length === 0) {
            root.lastError = Translation.tr("No ADB device ready. Connect a phone with USB or wireless debugging.");
            return;
        }
        const device = root.devices.find(item => item.serial === serial) ?? null;
        if (device !== null && device.state !== "device") {
            root.lastError = Translation.tr("Device %1 is %2, not ready.").arg(serial).arg(device.state);
            return;
        }
        root.lastError = "";
        scrcpyErr.lastStderr = "";
        const command = ["scrcpy", "--window-title=" + root.mirrorTitle, "-s", serial];
        if (root.mirrorMaxSize > 0)
            command.push("--max-size=" + root.mirrorMaxSize);
        if (root.mirrorMaxFps > 0)
            command.push("--max-fps=" + root.mirrorMaxFps);
        if (root.mirrorBitRate.length > 0)
            command.push("--video-bit-rate=" + root.mirrorBitRate);
        if (root.mirrorNoAudio)
            command.push("--no-audio");
        scrcpyProc.command = command;
        scrcpyProc.running = true;
    }

    function stopMirror(): void {
        if (scrcpyProc.running)
            scrcpyProc.signal(15);
    }

    function focusMirror(): void {
        if (!root.mirrorRunning) return;
        Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "title:^" + root.mirrorTitle + "$"]);
    }

    Process {
        id: listProc
        stdout: StdioCollector {
            onStreamFinished: root.applyDevices(this.text)
        }
        onExited: root.refreshing = false
    }

    Process {
        id: tailscaleIpProc
        property string targetHost: ""
        stdout: StdioCollector { id: tailscaleIpOut }
        onExited: (exitCode, exitStatus) => {
            const text = exitCode === 0 ? String(tailscaleIpOut.text ?? "").trim() : "";
            const ip = text.split("\n")[0].trim();
            if (ip.length > 0)
                root.resolvedTailscaleIp = ip;
            root.connectToAdb(tailscaleIpProc.targetHost, ip);
        }
    }

    Process {
        id: adbConnectProc
        property string target: ""
        stdout: StdioCollector { id: adbConnectOut }
        stderr: StdioCollector { id: adbConnectErr }
        onExited: (exitCode, exitStatus) => {
            const output = [String(adbConnectOut.text ?? ""), String(adbConnectErr.text ?? "")]
                .join("\n").trim();
            const failed = exitCode !== 0
                || /failed to connect|unable to connect|cannot connect|connection refused|no route to host|timed out/i.test(output);
            root.connecting = false;
            if (failed) {
                const detail = output.split("\n").filter(line => line.trim().length > 0).pop();
                root.connectStatus = detail && detail.length > 0
                    ? Translation.tr("Could not connect to %1: %2").arg(adbConnectProc.target).arg(detail)
                    : Translation.tr("Could not connect to %1").arg(adbConnectProc.target);
            } else {
                root.tailscaleSerial = adbConnectProc.target;
                root.selectedSerial = adbConnectProc.target;
                root.connectStatus = Translation.tr("Connected to %1").arg(adbConnectProc.target);
                root.lastError = "";
            }
            root.refreshDevices();
        }
    }

    Process {
        id: batteryProc
        property string selectedSerial: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const text = String(this.text ?? "");
                const levelMatch = /level:\s*(\d+)/.exec(text);
                const statusMatch = /status:\s*(\d+)/.exec(text);
                const presentFalse = /present:\s*false/.test(text);
                const level = levelMatch ? Number(levelMatch[1]) : -1;
                root.batteryLevel = level;
                root.batteryAvailable = !presentFalse && level >= 0 && level <= 100;
                root.batteryCharging = statusMatch
                    ? (Number(statusMatch[1]) === 2 || Number(statusMatch[1]) === 5)
                    : false;
            }
        }
    }

    Process {
        id: keyProc
    }

    Process {
        id: appsProc
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = root.parseApps(this.text);
                root.apps = parsed;
                if (parsed.length === 0)
                    root.appsError = Translation.tr("No apps returned by scrcpy.");
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.appsLoading = false;
            if (exitCode !== 0 && root.apps.length === 0)
                root.appsError = Translation.tr("Could not list apps.");
        }
    }

    Process {
        id: appProc
        command: []
        stderr: StdioCollector {
            id: appErr
            property string lastStderr: ""
            onStreamFinished: lastStderr = String(this.text ?? "").trim()
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                const detail = appErr.lastStderr.split("\n").filter(line => line.trim().length > 0).pop()
                    ?? Translation.tr("scrcpy app mode exited with code %1").arg(exitCode);
                root.lastError = detail;
            }
        }
    }

    Process {
        id: scrcpyProc
        command: []
        stderr: StdioCollector {
            id: scrcpyErr
            property string lastStderr: ""
            onStreamFinished: lastStderr = String(this.text ?? "").trim()
        }
        onRunningChanged: root.mirrorRunning = running
        onExited: (exitCode, exitStatus) => {
            root.mirrorRunning = false;
            if (exitCode !== 0) {
                const detail = scrcpyErr.lastStderr.split("\n").filter(line => line.trim().length > 0).pop()
                    ?? Translation.tr("scrcpy exited with code %1").arg(exitCode);
                root.lastError = detail;
            }
            root.refreshDevices();
        }
    }
}
