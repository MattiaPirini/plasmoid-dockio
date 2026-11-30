import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.ksvg as KSvg
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../Utils.js" as Utils

PlasmaComponents.ItemDelegate {
    id: containerItem

    // Model roles. Declaring them (all of them: one required property turns
    // off the implicit context properties) makes lookups direct and keeps
    // reused delegates in sync.
    required property int index
    required property string containerId
    required property string containerName
    required property string containerImage
    required property string containerState
    required property string containerStatus
    required property string networkName

    readonly property bool up: Utils.isUp(containerState)

    // Hidden while its network group is collapsed, unless a search is on.
    readonly property bool collapsed: containerListPage.searchText === ""
                                      && containerListPage.collapsedNetworks.includes(networkName)

    visible: !collapsed
    height: collapsed ? 0 : Math.max(label.height, Math.round(Kirigami.Units.gridUnit * 1.6)) + 2 * Kirigami.Units.smallSpacing
    enabled: true

    property alias contextMenuButton: contextMenuButton
    property var contextMenu: null

    signal toOptPage(string ids, string name, string info)

    onToOptPage: (ids, name, info) => {
        stack.push(Qt.resolvedUrl("ContainerOptPage.qml"), {
            containerId: ids,
            containerName: name,
            containerInfo: info
        });
    }

    function createContextMenu(containerId, containerName) {
        if (contextMenu === null) {
            var component = Qt.createComponent("./components/ContextMenu.qml");
            contextMenu = component.createObject(contextMenuButton);
            contextMenuButton.checked = true;
            contextMenu.containerId = containerId;
            contextMenu.containerName = containerName;
            contextMenu.open();
            if (contextMenu !== null) {
                contextMenu.closeContextMenu.connect(destroyContextMenu);
            }
        }
    }

    function destroyContextMenu() {
        if (contextMenu !== null) {
            contextMenu.destroy();
            contextMenu = null;
        }
    }

    Connections {
        target: main
        function onExpandedChanged() {
            if (!main.expanded) {
                destroyContextMenu();
            } else if (main.expanded) {
                contextMenuButton.checked = false;
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        // propagateComposedEvents: true
        hoverEnabled: true
        onEntered: {
            containerListView.currentIndex = containerItem.index
        }
        onClicked: {
            // Pretty-printed only when a page is opened, not for every row.
            const container = dockerCommand.containersById[containerItem.containerId];
            containerItem.toOptPage(containerItem.containerId, containerItem.containerName,
                                    container ? JSON.stringify(container, null, 2) : "")
        }
        onExited: {
            if (containerListView.currentIndex === containerItem.index) {
                containerListView.currentIndex = -1
            }
        }

        Item {
            id: label
            height: childrenRect.height
            anchors {
                left: parent.left
                // Indented under its network header, like files in a folder.
                leftMargin: Kirigami.Units.gridUnit * 2
                right: parent.right
                verticalCenter: parent.verticalCenter
            }

            ColumnLayout {
                width: parent.width
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    id: nameLabel
                    text: containerItem.containerName
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    font.bold: true
                }

                RowLayout {
                    spacing: 0
                    PlasmaComponents.Label {
                        id: statusLabel
                        text: "Status: "
                        // Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    }

                    PlasmaComponents.Label {
                        text: containerItem.containerState + " - " + containerItem.containerStatus
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.capitalization: Font.Capitalize
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: containerItem.containerState === "exited" ? Kirigami.Theme.negativeTextColor
                             : containerItem.containerState === "running" ? Kirigami.Theme.positiveTextColor
                             : Kirigami.Theme.textColor
                    }
                }

                PlasmaComponents.Label {
                    id: imageLabel
                    text: "Image: " + containerItem.containerImage
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }
            }
        }

        RowLayout {
            spacing: 0
            anchors {
                right: label.right
                rightMargin: Kirigami.Units.smallSpacing
                verticalCenter: parent.verticalCenter
            }

            // Debug mode: separate Start and Stop buttons, built only then.
            Loader {
                active: cfg.debug
                visible: active
                sourceComponent: RowLayout {
                    spacing: 0

                    PlasmaComponents.ToolButton {
                        text: i18n("Start")
                        icon.source: Qt.resolvedUrl("icons/dockio-start.svg")
                        onClicked: Utils.commands["startContainer"].run(containerItem.containerId, containerItem.containerName);
                        display: QQC2.AbstractButton.IconOnly
                        PlasmaComponents.ToolTip.text: text
                        PlasmaComponents.ToolTip.visible: hovered
                        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                    }

                    PlasmaComponents.ToolButton {
                        text: i18n("Stop")
                        icon.source: Qt.resolvedUrl("icons/dockio-stop.svg")
                        onClicked: Utils.commands["stopContainer"].run(containerItem.containerId, containerItem.containerName);
                        display: QQC2.AbstractButton.IconOnly
                        PlasmaComponents.ToolTip.text: text
                        PlasmaComponents.ToolTip.visible: hovered
                        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                    }
                }
            }

            PlasmaComponents.ToolButton {
                id: actionToolButton
                visible: !cfg.debug
                text: containerItem.up ? i18n("Stop") : i18n("Start")
                icon.source: containerItem.up ? Qt.resolvedUrl("icons/dockio-stop.svg") : Qt.resolvedUrl("icons/dockio-start.svg")
                onClicked: Utils.commands[containerItem.up ? "stopContainer" : "startContainer"]
                               .run(containerItem.containerId, containerItem.containerName)
                display: QQC2.AbstractButton.IconOnly
                PlasmaComponents.ToolTip.text: text
                PlasmaComponents.ToolTip.visible: hovered
                PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
            }

            PlasmaComponents.ToolButton {
                id: restartToolButton
                text: i18n("Restart")
                icon.source: Qt.resolvedUrl("icons/dockio-refresh.svg")
                onClicked: Utils.commands["restartContainer"].run(containerItem.containerId, containerItem.containerName);
                display: QQC2.AbstractButton.IconOnly
                PlasmaComponents.ToolTip.text: text
                PlasmaComponents.ToolTip.visible: hovered
                PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
            }

            PlasmaComponents.ToolButton {
                id: deleteToolButton
                visible: !cfg.moveDeleteButton
                text: i18n("Delete")
                icon.source: Qt.resolvedUrl("icons/dockio-trash.svg")
                onClicked: containerListPage.createActionsDialog(containerItem.containerId, containerItem.containerName, "delete");
                display: QQC2.AbstractButton.IconOnly
                PlasmaComponents.ToolTip.text: text
                PlasmaComponents.ToolTip.visible: hovered
                PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
            }

            PlasmaComponents.ToolButton {
                id: contextMenuButton
                checkable: true
                text: i18n("More")
                icon.source: Qt.resolvedUrl("icons/dockio-option.svg")
                onClicked: containerItem.createContextMenu(containerItem.containerId, containerItem.containerName)
                display: QQC2.AbstractButton.IconOnly
                PlasmaComponents.ToolTip.text: text
                PlasmaComponents.ToolTip.visible: hovered
                PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }
    }

    KSvg.SvgItem {
        id: separatorLine
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.bottom
        }
        imagePath: "widgets/line"
        elementId: "horizontal-line"
        width: parent.width - Kirigami.Units.gridUnit
        visible: true
    }
}
