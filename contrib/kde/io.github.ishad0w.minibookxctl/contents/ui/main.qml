// SPDX-License-Identifier: Apache-2.0
//
// Read-only Plasma view of `minibookx-ctl --status`. It runs that fixed,
// unprivileged command and never changes service state or configuration.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    // Fixed command; status reads need no privileges and nothing is configurable.
    readonly property string command: "minibookx-ctl --status"
    readonly property int maxOutputBytes: 65536

    // "unknown" until the first reply, then "running", "starting",
    // "stopped" or "error".
    property string serviceState: "unknown"
    property string errorText: ""
    property var policy: ({})
    property var fan: ({})
    property var tablet: null

    readonly property bool managedFan: policy.fan_control === true
    readonly property var warnings: {
        const list = [];
        if (serviceState !== "running")
            return list;
        if (fan.emergency_override === true || policy.broker_emergency === true)
            list.push(i18n("High-temperature override is driving the fan"));
        if (managedFan && fan.tach_state === "failed")
            list.push(i18n("Fan speed feedback failed"));
        if (policy.config_error === true)
            list.push(i18n("The config file was rejected; the last valid settings remain in use"));
        if (policy.power_deferred === true)
            list.push(i18n("The requested power limits were not applied"));
        return list;
    }
    readonly property bool needsAttention: serviceState === "error" || warnings.length > 0

    Plasmoid.icon: {
        if (needsAttention)
            return fan.emergency_override === true ? "temperature-warm-symbolic" : "dialog-warning-symbolic";
        if (serviceState === "running" && managedFan && policy.target_pwm_percent === 0)
            return "temperature-cold-symbolic";
        return "temperature-normal-symbolic";
    }
    Plasmoid.status: needsAttention ? PlasmaCore.Types.NeedsAttentionStatus : PlasmaCore.Types.ActiveStatus
    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Refresh")
            icon.name: "view-refresh"
            onTriggered: root.refresh()
        }
    ]

    toolTipMainText: i18n("MiniBook X controller")
    toolTipSubText: {
        switch (serviceState) {
        case "running":
            if (warnings.length > 0)
                return warnings[0];
            if (!managedFan)
                return i18n("%1 · firmware fan control", presetName(policy.preset));
            return i18n("%1 · CPU %2 · fan %3", presetName(policy.preset), celsius(policy.cpu_c), percent(policy.policy_applied_pwm_percent));
        case "starting":
            return i18n("Starting or recovering");
        case "stopped":
            return i18n("Service is not running");
        case "error":
            return errorText;
        default:
            return i18n("Reading status…");
        }
    }

    function presetName(name) {
        return typeof name === "string" && name.length > 0 ? name.charAt(0).toUpperCase() + name.slice(1) : i18n("Unknown");
    }
    function celsius(value) {
        return typeof value === "number" ? i18n("%1 °C", Math.round(value)) : i18n("Unknown");
    }
    function percent(value) {
        return typeof value === "number" ? i18n("%1%", Math.round(value)) : i18n("Unknown");
    }
    function watts(value) {
        return typeof value === "number" ? i18n("%1 W", value) : i18n("firmware");
    }

    function fail(message) {
        serviceState = "error";
        errorText = message;
        policy = {};
        fan = {};
        tablet = null;
    }

    function apply(exitCode, stdout, stderr) {
        if (exitCode === 127)
            return fail(i18n("minibookx-ctl was not found on the desktop's PATH"));
        if (exitCode !== 0) {
            const detail = (stderr || "").trim().split("\n")[0].slice(0, 200);
            return fail(detail.length > 0 ? detail : i18n("Status command failed (exit %1)", exitCode));
        }
        if (typeof stdout !== "string" || stdout.length > maxOutputBytes)
            return fail(i18n("Status output was missing or too large"));
        let reply;
        try {
            reply = JSON.parse(stdout);
        } catch (error) {
            return fail(i18n("Status output was not valid JSON"));
        }
        if (reply === null || typeof reply !== "object")
            return fail(i18n("Status output was not an object"));
        if (reply.active === false || (reply.policy && reply.policy.active === false)) {
            serviceState = reply.state === "starting-or-recovering" ? "starting" : "stopped";
            errorText = "";
            policy = {};
            fan = {};
            tablet = null;
            return;
        }
        if (!reply.policy || typeof reply.policy !== "object")
            return fail(i18n("Status output has no policy record"));
        serviceState = "running";
        errorText = "";
        policy = reply.policy;
        fan = reply.fan && typeof reply.fan === "object" ? reply.fan : {};
        tablet = reply.tablet && typeof reply.tablet === "object" ? reply.tablet : null;
    }

    function refresh() {
        // Skip a tick while the previous command is still running.
        if (executable.connectedSources.length === 0)
            executable.connectSource(command);
    }

    P5Support.DataSource {
        id: executable

        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            root.apply(data["exit code"], data["stdout"], data["stderr"]);
        }
    }

    Timer {
        // Worker status records are refreshed on a similar cadence.
        interval: 5000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    fullRepresentation: PlasmaExtras.Representation {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 16
        Layout.minimumHeight: Kirigami.Units.gridUnit * 10
        collapseMarginsHint: true

        header: PlasmaExtras.PlasmoidHeading {
            Kirigami.Heading {
                anchors.fill: parent
                level: 3
                text: root.toolTipMainText
                elide: Text.ElideRight
            }
        }

        contentItem: Item {
            PlasmaExtras.PlaceholderMessage {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 2
                visible: root.serviceState !== "running"
                iconName: root.serviceState === "error" ? "dialog-warning" : "temperature-normal"
                text: root.serviceState === "error" ? i18n("Status unavailable") : root.toolTipSubText
                explanation: root.serviceState === "error" ? root.errorText : ""
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                visible: root.serviceState === "running"
                spacing: Kirigami.Units.largeSpacing

                Repeater {
                    model: root.warnings

                    delegate: Kirigami.InlineMessage {
                        required property string modelData

                        Layout.fillWidth: true
                        visible: true
                        type: Kirigami.MessageType.Warning
                        text: modelData
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: Kirigami.Units.largeSpacing
                    rowSpacing: Kirigami.Units.smallSpacing

                    PlasmaComponents.Label {
                        text: i18n("Profile:")
                        opacity: 0.7
                    }
                    PlasmaComponents.Label {
                        text: root.presetName(root.policy.preset)
                    }

                    PlasmaComponents.Label {
                        text: i18n("Fan control:")
                        opacity: 0.7
                    }
                    PlasmaComponents.Label {
                        text: root.managedFan ? i18n("Managed") : i18n("Firmware")
                    }

                    PlasmaComponents.Label {
                        visible: root.managedFan
                        text: i18n("CPU temperature:")
                        opacity: 0.7
                    }
                    PlasmaComponents.Label {
                        visible: root.managedFan
                        text: root.celsius(root.policy.cpu_c)
                    }

                    PlasmaComponents.Label {
                        visible: root.managedFan
                        text: i18n("EC temperature:")
                        opacity: 0.7
                    }
                    PlasmaComponents.Label {
                        visible: root.managedFan
                        text: root.celsius(root.policy.ec_c)
                    }

                    PlasmaComponents.Label {
                        visible: root.managedFan
                        text: i18n("Fan duty:")
                        opacity: 0.7
                    }
                    PlasmaComponents.Label {
                        visible: root.managedFan
                        text: i18n("%1 PWM (target %2)", root.percent(root.policy.policy_applied_pwm_percent), root.percent(root.policy.target_pwm_percent))
                    }

                    PlasmaComponents.Label {
                        visible: root.managedFan
                        text: i18n("Fan speed reading:")
                        opacity: 0.7
                    }
                    PlasmaComponents.Label {
                        visible: root.managedFan
                        text: typeof root.fan.fan_speed_ec === "number" ? i18n("%1 (uncalibrated)", root.fan.fan_speed_ec) : i18n("Unknown")
                    }

                    PlasmaComponents.Label {
                        text: i18n("Power limits:")
                        opacity: 0.7
                    }
                    PlasmaComponents.Label {
                        text: root.policy.power_requested === true ? i18n("PL1 %1, PL2 %2", root.watts(root.policy.pl1_w_requested), root.watts(root.policy.pl2_w_requested)) : i18n("Firmware")
                    }

                    PlasmaComponents.Label {
                        text: i18n("Tablet mode:")
                        opacity: 0.7
                    }
                    PlasmaComponents.Label {
                        text: {
                            if (root.tablet === null)
                                return i18n("Not reported");
                            const mode = root.tablet.tablet === true ? i18n("On") : i18n("Off");
                            return root.tablet.reason === "Valid" ? mode : i18n("%1 (%2)", mode, root.tablet.reason);
                        }
                    }
                }

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    visible: root.policy.paused_for_sleep === true
                    text: i18n("Paused for sleep")
                    opacity: 0.7
                }

                Item {
                    Layout.fillHeight: true
                }
            }
        }
    }
}
