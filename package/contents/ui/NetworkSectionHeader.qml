import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.ksvg as KSvg
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../Utils.js" as Utils

// Header of one network group in the container list: click it to collapse or
// expand the group; the buttons act on every container in the network.
Item {
    id: networkHeader

    required property string section

    readonly property bool collapsed: containerListPage.collapsedNetworks.includes(section)
    readonly property var stats: main.networkStats[section] || { total: 0, running: 0, shared: 0 }
    readonly property bool builtin: Utils.isBuiltinNetwork(section)

    implicitHeight: row.implicitHeight + 2 * Kirigami.Units.smallSpacing

    Rectangle {
        anchors.fill: parent
        color: Kirigami.Theme.textColor
        opacity: headerMouse.containsMouse ? 0.10 : 0.05
    }

    MouseArea {
        id: headerMouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: Utils.toggleNetwork(networkHeader.section)
    }

    RowLayout {
        id: row
        spacing: Kirigami.Units.smallSpacing
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: Kirigami.Units.smallSpacing
            rightMargin: Kirigami.Units.smallSpacing
        }

        Kirigami.Icon {
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
            source: networkHeader.collapsed ? "go-next-symbolic" : "go-down-symbolic"
        }

        Kirigami.Icon {
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
            source: "network-wired-symbolic"
        }

        PlasmaComponents.Label {
            text: networkHeader.section
            font.bold: true
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.minimumWidth: Kirigami.Units.gridUnit * 3
        }

        PlasmaComponents.Label {
            text: i18nc("running containers of total", "%1/%2 running", networkHeader.stats.running, networkHeader.stats.total)
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: networkHeader.stats.running > 0 ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.disabledTextColor
        }

        PlasmaComponents.ToolButton {
            text: i18n("Start all in %1", networkHeader.section)
            icon.source: Qt.resolvedUrl("icons/dockio-start.svg")
            enabled: networkHeader.stats.running < networkHeader.stats.total
            onClicked: Utils.networkAction(networkHeader.section, "start")
            display: QQC2.AbstractButton.IconOnly
            PlasmaComponents.ToolTip.text: text
            PlasmaComponents.ToolTip.visible: hovered
            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        }

        PlasmaComponents.ToolButton {
            text: i18n("Stop all in %1", networkHeader.section)
            icon.source: Qt.resolvedUrl("icons/dockio-stop.svg")
            enabled: networkHeader.stats.running > 0
            onClicked: Utils.networkAction(networkHeader.section, "stop")
            display: QQC2.AbstractButton.IconOnly
            PlasmaComponents.ToolTip.text: text
            PlasmaComponents.ToolTip.visible: hovered
            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        }

        PlasmaComponents.ToolButton {
            text: i18n("Restart all in %1", networkHeader.section)
            icon.source: Qt.resolvedUrl("icons/dockio-refresh.svg")
            enabled: networkHeader.stats.total > 0
            onClicked: Utils.networkAction(networkHeader.section, "restart")
            display: QQC2.AbstractButton.IconOnly
            PlasmaComponents.ToolTip.text: text
            PlasmaComponents.ToolTip.visible: hovered
            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        }

        PlasmaComponents.ToolButton {
            text: networkHeader.builtin ? i18n("Remove all containers in %1", networkHeader.section)
                                        : i18n("Drop network %1 and its containers", networkHeader.section)
            icon.source: Qt.resolvedUrl("icons/dockio-trash.svg")
            onClicked: containerListPage.createActionsDialog(networkHeader.section, networkHeader.section, "drop-network")
            display: QQC2.AbstractButton.IconOnly
            PlasmaComponents.ToolTip.text: text
            PlasmaComponents.ToolTip.visible: hovered
            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }

    KSvg.SvgItem {
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        imagePath: "widgets/line"
        elementId: "horizontal-line"
    }
}
