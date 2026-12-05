// Tegra X1 CPU/GPU temperature in the panel: ksystemstats does not see Tegra thermal zones (not hwmon), so we read them ourselves.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    id: root
    property string shortText: "…"
    property string tip: ""
    readonly property string cmd: "for z in /sys/class/thermal/thermal_zone*; do echo \"$(cat $z/type) $(cat $z/temp)\"; done; " +
                                  "echo \"fan $(cat /sys/class/hwmon/hwmon*/cur_pwm 2>/dev/null | head -1)\""
    preferredRepresentation: compactRepresentation
    toolTipMainText: "Temperature"
    toolTipSubText: tip

    compactRepresentation: PlasmaComponents.Label {
        text: root.shortText
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth
        verticalAlignment: Text.AlignVCenter
    }
    fullRepresentation: PlasmaComponents.Label { text: root.tip; padding: 8 }

    P5Support.DataSource {
        id: src
        engine: "executable"
        onNewData: function(sourceName, data) {
            var t = {};
            (data["stdout"] || "").trim().split("\n").forEach(function(l) {
                var p = l.trim().split(/\s+/);
                if (p.length === 2) t[p[0]] = p[1];
            });
            function c(k) { return t[k] ? Math.round(parseInt(t[k]) / 1000) : "?"; }
            root.shortText = "CPU " + c("CPU-therm") + "°  GPU " + c("GPU-therm") + "°";
            root.tip = "CPU " + c("CPU-therm") + " °C\nGPU " + c("GPU-therm") + " °C\nBoard " + c("Tboard_tegra") +
                       " °C\nBattery " + (t["battery"] ? (parseInt(t["battery"]) / 1000).toFixed(1) : "?") +
                       " °C\nFan (PWM) " + (t["fan"] || "?") + " / 255";
            disconnectSource(sourceName);
        }
    }
    Timer {
        interval: 3000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: src.connectSource(root.cmd)
    }
}
