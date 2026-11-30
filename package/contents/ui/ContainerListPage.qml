import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.ksvg as KSvg
import org.kde.kirigami as Kirigami
import org.kde.kitemmodels as KItemModels
import org.kde.plasma.components as PlasmaComponents
import "../Utils.js" as Utils

ColumnLayout{
    id: containerListPage
    spacing: 0

    property alias view: containerListView
    property alias searchText: filter.text
    property bool ascending: true
    property var actionsDialog: null
    // Collapsed network groups, read once here for every row and header.
    readonly property var collapsedNetworks: Array.from(cfg.collapsedNetworks)

    // action: delete (a container), drop-network (id and name = the network)
    // or prune (no id or name).
    function createActionsDialog(containerId, containerName, action) {
        if (actionsDialog === null) {
            var component = Qt.createComponent("./components/ActionsDialog.qml");
            var props = {
                containerId: containerId,
                containerName: containerName,
                action: action,
                standardButtons: QQC2.Dialog.Yes | QQC2.Dialog.No
            };
            if (action === "drop-network") {
                var stats = Utils.networkStats(containerName);
                props.containerCount = stats.total;
                props.sharedCount = stats.shared;
                props.builtinNetwork = Utils.isBuiltinNetwork(containerName);
            }
            actionsDialog = component.createObject(containerListPage, props);
            if (actionsDialog !== null) {
                actionsDialog.closeActionsDialog.connect(destroyActionsDialog);
                actionsDialog.doActions.connect(doActionsHandler);
            }
        }
    }

    function destroyActionsDialog() {
        if (actionsDialog !== null) {
            actionsDialog.destroy();
            actionsDialog = null;
        }
    }

    function doActionsHandler(containerId, containerName, action) {
        if (action === "delete") {
            Utils.commands["deleteContainer"].run(containerId, containerName);
        } else if (action === "drop-network") {
            Utils.dropNetwork(containerName);
        } else if (action === "prune") {
            Utils.pruneContainers();
        }
    }

    Connections {
        target: main
        function onExpandedChanged() {
            destroyActionsDialog();
        }
        function onRequestPrune() {
            createActionsDialog("", "", "prune");
        }
    }

    KItemModels.KSortFilterProxyModel {
        id: filterModel
        sourceModel: containerModel
        filterRoleName: "containerName"
        filterRegularExpression: RegExp(filter.text, "i")
        filterCaseSensitivity: Qt.CaseInsensitive
        sortCaseSensitivity: Qt.CaseInsensitive
        // network + name, so each network's containers stay together.
        sortRoleName: "sortKey"
        recursiveFilteringEnabled: true
        sortOrder: ascending ? Qt.AscendingOrder : Qt.DescendingOrder
    }

    // Header item inside the layout
    Item {
        id: headerItem
        Layout.fillWidth: true
        implicitHeight: headerLayout.implicitHeight + Kirigami.Units.smallSpacing * 2

        Rectangle {
            anchors.fill: parent
            color: Kirigami.Theme.backgroundColor
            opacity: 0.8
        }

        ColumnLayout {
            id: headerLayout
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: Kirigami.Units.smallSpacing
                rightMargin: Kirigami.Units.smallSpacing
            }
            spacing: Kirigami.Units.smallSpacing

            // Title, engine and prune buttons, only where no heading shows
            // them: the system tray draws its own with the title and the
            // contextual actions (main.qml).
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                visible: !main.hostDrawsHeading

                Kirigami.Heading {
                    level: 3
                    leftPadding: Kirigami.Units.smallSpacing
                    text: main.widgetTitle
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                }

                PlasmaComponents.BusyIndicator {
                    visible: main.engineBusy
                    running: visible
                    Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                }

                PlasmaComponents.ToolButton {
                    id: engineButton
                    text: main.dockerEnable ? i18n("Stop Engine") : i18n("Start Engine")
                    icon.name: main.dockerEnable ? "media-playback-stop-symbolic" : "media-playback-start-symbolic"
                    enabled: !main.engineBusy
                    onClicked: Utils.setEngine(!main.dockerEnable)
                    display: QQC2.AbstractButton.TextBesideIcon
                    PlasmaComponents.ToolTip {
                        text: main.dockerEnable ? i18n("Stop the Docker engine (docker.service and docker.socket)")
                                                : i18n("Start the Docker engine (docker.service and docker.socket)")
                    }
                }

                PlasmaComponents.ToolButton {
                    text: i18n("Prune")
                    icon.name: "edit-clear-all-symbolic"
                    enabled: main.dockerEnable && !main.engineBusy
                    onClicked: containerListPage.createActionsDialog("", "", "prune")
                    display: QQC2.AbstractButton.TextBesideIcon
                    PlasmaComponents.ToolTip { text: i18n("Remove all stopped containers") }
                }
            }

            // Sort, search, refresh: only with containers to show.
            RowLayout {
                Layout.fillWidth: true
                spacing: 0
                enabled: main.dockerEnable && containerModel.count > 0

                PlasmaComponents.ToolButton {
                    id: sortButton
                    text: ascending ? i18n("Sort by network and name") : i18n("Sort by network and name (descending)")
                    icon.name: ascending ? "view-sort-ascending-name" : "view-sort-descending-name"
                    onClicked: ascending = !ascending
                    display: QQC2.AbstractButton.IconOnly
                    PlasmaComponents.ToolTip { text: sortButton.text }
                }

                Kirigami.SearchField {
                    id: filter
                    Layout.fillWidth: true
                }

                PlasmaComponents.ToolButton {
                    text: i18n("Refresh")
                    icon.source: Qt.resolvedUrl("icons/dockio-refresh.svg")
                    onClicked: {
                        dockerCommand.fetchContainers.get();
                        fetchTimer.restart();
                        startProgressBar();
                    }
                    display: QQC2.AbstractButton.IconOnly
                    PlasmaComponents.ToolTip{ text: parent.text }
                }
            }
        }
    }

    Kirigami.InlineMessage {
        id: errorMessage
        Layout.fillWidth: true
        type: Kirigami.MessageType.Error
        icon.source: Qt.resolvedUrl("icons/dockio-error.svg")
        text: main.error
        visible: main.error != ""
        actions: Kirigami.Action {
            text: i18nc("@action:button","Clear")
            onTriggered: {
                error = ""
                Utils.initState();
            }
        }
    }

    Kirigami.InlineMessage {
        id: infoMessage
        Layout.fillWidth: true
        type: Kirigami.MessageType.Positive
        text: main.info
        visible: main.info != ""
        showCloseButton: true
        onVisibleChanged: if (!visible) main.info = ""
    }

    // Experimental: Progress Bar
    PlasmaComponents.ProgressBar {
        id: progressBar
        visible: cfg.showProgressBar && dockerEnable && containerListView.count !== 0
        topInset: 0
        topPadding: 0
        bottomInset: 0
        bottomPadding: 0
        spacing: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        from: 0
        to: 100
        value: 0
        indeterminate: false

        SequentialAnimation on value {
            id: progressBarAnimation
            running: cfg.showProgressBar && dockerEnable && main.expanded
            loops: Animation.Infinite

            NumberAnimation {
                from: 0
                to: 100
                duration: cfg.fetchContainerInterval * 1000
                easing.type: Easing.Linear
            }
            PauseAnimation {
                duration: 0
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        PlasmaComponents.ScrollView {
            anchors.fill: parent
            background: null

            contentItem: ListView {
                id: containerListView

                model: filterModel
                highlight: Rectangle {
                    color: Kirigami.Theme.hoverColor
                }
                highlightMoveDuration: 0
                highlightResizeDuration: 0
                currentIndex: -1
                reuseItems: true

                section.property: "networkName"
                section.criteria: ViewSection.FullString
                section.delegate: NetworkSectionHeader {
                    width: containerListView.width
                }

                Connections {
                    target: main
                    function onExpandedChanged() {
                        if (main.expanded) {
                            containerListView.currentIndex = -1
                            containerListView.positionViewAtBeginning()
                        }
                    }
                }

                delegate: ContainerItemDelegate {
                    width: containerListView.width
                }
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 2
            visible: containerListView.count === 0
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Icon {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                Layout.preferredHeight: Kirigami.Units.iconSizes.huge
                source: {
                    if (filter.text !== "") return Qt.resolvedUrl("icons/dockio-cube.svg");
                    else if (error !== "") return Qt.resolvedUrl("icons/dockio-error.svg");
                    else return Qt.resolvedUrl("icons/dockio-icon.svg");
                }
            }

            PlasmaComponents.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                font.bold: true
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
                text: {
                    if (filter.text !== "") return i18n("No results.");
                    else if (main.engineBusy) return i18n("Please wait…");
                    else if (!main.dockerEnable) return i18n("The Docker engine is stopped.");
                    else if (error !== "") return i18n("Some error occurred.");
                    else return i18n("No containers.");
                }
            }

            PlasmaComponents.Button {
                Layout.alignment: Qt.AlignHCenter
                visible: !main.dockerEnable && filter.text === ""
                enabled: !main.engineBusy
                text: i18n("Start Docker Engine")
                icon.name: "media-playback-start-symbolic"
                onClicked: Utils.setEngine(true)
            }
        }
    }

    KSvg.SvgItem {
        Layout.fillWidth: true
        Layout.topMargin: 0
        Layout.bottomMargin: 0
        visible: cfg.showStatusBar
        imagePath: "widgets/line"
        elementId: "horizontal-line"
    }

    // Engine state, always; the counts only while the engine runs.
    Rectangle {
        id: mainStatusBar
        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.smallSpacing
        visible: cfg.showStatusBar
        implicitHeight: mainStatusBarContent.implicitHeight
        color: "transparent"
        bottomLeftRadius: 5
        bottomRightRadius: 5

        RowLayout {
            id: mainStatusBarContent
            anchors.verticalCenter: parent.verticalCenter
            spacing: Kirigami.Units.largeSpacing

            RowLayout {
                Layout.alignment: Qt.AlignTop
                spacing: Kirigami.Units.smallSpacing

                Rectangle {
                    implicitWidth: Kirigami.Units.smallSpacing * 2
                    implicitHeight: implicitWidth
                    radius: width / 2
                    color: main.dockerEnable ? Kirigami.Theme.positiveTextColor
                         : main.engineBusy || main.dockerState === "activating" || main.dockerState === "deactivating" ? Kirigami.Theme.neutralTextColor
                         : Kirigami.Theme.disabledTextColor
                }

                PlasmaComponents.Label {
                    text: main.statusMessage
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }
            }

            ColumnLayout {
            visible: main.dockerEnable
            spacing: 1

                PlasmaComponents.Label {
                    text: i18n("Images: ") + dockerCommand.infoArray.Images
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }

                PlasmaComponents.Label {
                    text: i18n("Containers: ") + dockerCommand.infoArray.Containers
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }
            }

            ColumnLayout {
                visible: main.dockerEnable
                spacing: 1

                Item {
                    Layout.fillHeight: true
                }

                PlasmaComponents.Label {
                    text: i18n("Running: ") + dockerCommand.infoArray.ContainersRunning
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }
            }

            ColumnLayout {
                visible: main.dockerEnable
                spacing: 1

                Item {
                    Layout.fillHeight: true
                }

                PlasmaComponents.Label {
                    text: i18n("Stopped: ") + dockerCommand.infoArray.ContainersStopped
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }
            }
        }
    }

    Connections {
        target: main
        function onStartProgressBar() {
            progressBarAnimation.stop(); // Experimental: Stop progress bar animation
            progressBar.value = 0 // Experimental: Reset progress bar value to 0
            progressBarAnimation.start(); // Experimental: Start progress bar animation
            }
        function onStopProgressBar() {
            progressBarAnimation.stop();
            progressBar.value = 0
        }
    }
}
