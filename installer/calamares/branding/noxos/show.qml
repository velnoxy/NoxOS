import QtQuick
import calamares.slideshow 1.0

Presentation {
    id: presentation

    Slide {
        Text {
            anchors.centerIn: parent
            text: qsTr("NoxOS kuruluyor...")
            color: "#e2e8f0"
            font.pixelSize: 28
        }
    }
}
