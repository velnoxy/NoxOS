// NoxOS açılış kaplaması: Hyprland açılır açılmaz ekranı kaplar, Caelestia kabuğu tamamen açılınca solarak kapanır.
//
// Plymouth, ekran denetimini compositor'a bırakmak zorunda olduğundan splash'i masaüstü açılana kadar uzatamaz. Bu kaplama
// aynı görünümü (assets/logo/boot-animation.html, Plymouth teması) Wayland üstünde sürdürür: giriş dönüşü, dönen yörünge,
// yıldız/iğne nefesi, yazı ve dalgalı yükleme çubuğu. Görseller Plymouth temasıyla ortaktır.
//
// "Hazır" ölçütü: hyprctl katmanlarında caelestia-drawers (panel/çekmeceler) ve caelestia-background (duvar kâğıdı) vardır.
// En az MIN_SHOW sn görünür; hazır olmasa bile MAX_SHOW sn sonra solar. Çıkış: FADE_MS içinde solup Qt.quit().
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    readonly property string themeDir: "file:///usr/share/plymouth/themes/noxos/"
    readonly property real minShow: 2.5
    readonly property real maxShow: 45
    readonly property int fadeMs: 700
    readonly property int settleMs: 600

    property real t: 0                 // saniye (kare sayacı)
    property bool shellUp: false
    property real readyAt: -1          // hazır olunan an (t)
    property bool leaving: false

    function clamp01(v) { return v < 0 ? 0 : (v > 1 ? 1 : v); }

    // CSS cubic-bezier(x1,y1,x2,y2): ilerleme p için y (Newton).
    function bez(p, x1, y1, x2, y2) {
        var t = clamp01(p);
        for (var i = 0; i < 6; i++) {
            var u = 1 - t;
            var x = 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t;
            var dx = 3 * u * u * x1 + 6 * u * t * (x2 - x1) + 3 * t * t * (1 - x2);
            if (dx > 0.0001 || dx < -0.0001) t = t - (x - p) / dx;
        }
        t = clamp01(t);
        var v = 1 - t;
        return 3 * v * v * t * y1 + 3 * v * t * t * y2 + t * t * t;
    }

    // 0 -> 1 -> 0 kosinüs nefesi.
    function breathe(tt, period) {
        var f = tt / period;
        f = f - Math.floor(f);
        return 0.5 - 0.5 * Math.cos(2 * Math.PI * f);
    }

    FrameAnimation {
        running: true
        onTriggered: {
            root.t += frameTime;
            if (!root.leaving && root.shellUp) {
                if (root.readyAt < 0) root.readyAt = root.t;
                if (root.t >= root.minShow && (root.t - root.readyAt) * 1000 >= root.settleMs) root.leaving = true;
            }
            if (!root.leaving && root.t >= root.maxShow) root.leaving = true;
        }
    }

    // Caelestia hazır mı: hyprctl katmanları.
    Process {
        id: probe
        command: ["hyprctl", "layers", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.indexOf("caelestia-drawers") >= 0 && text.indexOf("caelestia-background") >= 0) root.shellUp = true;
            }
        }
    }
    Timer {
        interval: 400
        repeat: true
        running: !root.shellUp
        onTriggered: if (!probe.running) probe.running = true
    }

    // Solma: opaklık 1 -> 0, sonra çık.
    property real fade: 1
    NumberAnimation {
        id: fadeOut
        target: root
        property: "fade"
        to: 0
        duration: root.fadeMs
        easing.type: Easing.InOutQuad
        running: root.leaving
        onFinished: Qt.quit()
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "noxos-splash"
            color: "transparent"

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: root.fade

                // Mantıksal tuval 360x428 piksel (Plymouth SCALE=0.45); ekran yüksekliğine göre büyür.
                Item {
                    id: stage
                    width: 360
                    height: 428
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -8
                    scale: Math.max(1, win.height / 1080)
                    opacity: root.fade

                    readonly property real e: root.bez(root.t / 1.0, 0.16, 1, 0.3, 1)         // nx-enter
                    readonly property real enterAngle: -120 * (1 - e)
                    readonly property real enterScale: 0.55 + 0.45 * e
                    readonly property real nb: root.t > 1 ? root.breathe(root.t - 1, 2.4) : 0   // nefes
                    readonly property real turn: 360 * root.bez((root.t / 3.2) - Math.floor(root.t / 3.2), 0.65, 0, 0.35, 1)

                    // Dönme merkezi: tuvalde (180, 157.5).
                    Item {
                        id: orbitLayer
                        x: 0; y: -22.5; width: 360; height: 360
                        rotation: stage.enterAngle + stage.turn
                        scale: stage.enterScale * (1 + 0.035 * stage.nb)
                        opacity: stage.e
                        Image { anchors.fill: parent; source: root.themeDir + "orbit.png"; smooth: true; mipmap: true }
                    }
                    Item {
                        x: 0; y: -22.5; width: 360; height: 360
                        rotation: stage.enterAngle
                        scale: stage.enterScale * (1 + 0.05 * stage.nb)
                        opacity: stage.e * (0.92 + 0.08 * stage.nb)
                        Image { anchors.fill: parent; source: root.themeDir + "needles.png"; smooth: true; mipmap: true }
                    }
                    Item {
                        x: 0; y: -22.5; width: 360; height: 360
                        rotation: stage.enterAngle
                        scale: stage.enterScale * (0.94 + 0.16 * stage.nb)
                        opacity: stage.e * (0.9 + 0.1 * stage.nb)
                        Image { anchors.fill: parent; source: root.themeDir + "star.png"; smooth: true; mipmap: true }
                    }

                    // nx-wordmark: 0.45 sn gecikme, 0.8 sn'de 26 birim yukarı çıkar; 1.4 sn'den sonra parıltı.
                    Image {
                        readonly property real we: root.bez((root.t - 0.45) / 0.8, 0.16, 1, 0.3, 1)
                        x: 0
                        y: 319.5 + 26 * 0.45 * (1 - we)
                        width: 360
                        height: 68
                        source: root.themeDir + "wordmark.png"
                        smooth: true
                        opacity: root.t > 1.4 ? 0.85 + 0.15 * root.breathe(root.t - 1.4, 3.0) : we
                    }

                    // nx-progress: dalgalı çubuk, 125 karelik 2,6 sn döngü; 0,9 sn gecikmeyle 0,6 sn'de belirir.
                    Repeater {
                        model: 125
                        Image {
                            required property int index
                            readonly property real u: Math.max(0, root.t - 0.9)
                            readonly property int cur: Math.min(124, Math.floor(((u / 2.6) - Math.floor(u / 2.6)) * 125))
                            x: 17.2
                            y: 405.2
                            width: 326
                            height: 16
                            visible: root.t >= 0.9 && cur === index
                            opacity: root.clamp01((root.t - 0.9) / 0.6)
                            smooth: true
                            source: root.themeDir + "bar-" + (index < 10 ? "00" : (index < 100 ? "0" : "")) + index + ".png"
                        }
                    }
                }
            }
        }
    }
}
