import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.notification
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import "../Utils.js" as Utils

PlasmoidItem {
    id: main

    property var cfg: plasmoid.configuration
    property bool showNotification: cfg.useNotif
    // systemctl is-active docker.service: active, inactive, activating, …
    property string dockerState: "unknown"
    property bool dockerEnable: false
    // A start or stop of the engine is running.
    property bool engineBusy: false
    property string error: ""
    property string info: ""
    property string statusMessage: ""
    property string statusIcon: ""
    property string notifTitle: ""
    property string notifText: ""
    property var delayCallback: function() {}
    // network name -> {total, running, shared}, computed once per fetch
    // (DockerCommand.applyContainers) for the section headers.
    property var networkStats: ({})
    // The one instance of Utils.js, for every other file (main.utils.…). A
    // script without .pragma library is evaluated again for every component
    // that imports it, delegates included, and its functions then resolve
    // names (fetchTimer, notif, …) in that component's context. Shared from
    // here it is evaluated once, in this file's context.
    readonly property var utils: Utils
    readonly property string widgetTitle: (cfg.widgetTitle || "").trim() || i18n("Dockio")
    // The system tray draws its own heading with the title and the
    // contextual actions; elsewhere the popup shows them itself.
    readonly property bool hostDrawsHeading: (Plasmoid.containmentDisplayHints & PlasmaCore.Types.ContainmentDrawsPlasmoidHeading) !== 0

    signal pop()
    signal requestPrune() // opens the prune confirmation in ContainerListPage
    signal startProgressBar() // Experimental: Signal to start progress bar
    signal stopProgressBar() // Experimental: Signal to stop progress bar

    switchWidth: Kirigami.Units.gridUnit * 5
    switchHeight: Kirigami.Units.gridUnit * 5
    Plasmoid.title: widgetTitle
    Plasmoid.status: (containerModel.count || error !== "") ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus
    toolTipMainText: widgetTitle
    toolTipSubText: statusMessage
    Component.onCompleted: () => {
        Utils.notificationInstall();
        // The engine state is always read (systemd only, it never starts
        // Docker); fetchOnStart decides whether containers load right away.
        if (cfg.fetchOnStart) {
            startupTimer.start();
        } else {
            Utils.checkEngine();
        }
    }

    ListModel {
        id: containerModel
    }

    DockerCommand {
        id: dockerCommand
    }

    Notification {
        id: notif
        componentName: "dockio"
        eventId: "sound"
        title: notifTitle
        text: notifText
    }

    Timer {
        id: timer
        interval: cfg.pollApiInterval * 1000
        repeat: true
        running: true
        onTriggered: Utils.checkEngine()
    }

    Timer {
        id: startupTimer
        interval: 2000
        onTriggered: {
            Utils.initState();
        }
        running: false
        repeat: false
    }

    Timer {
        id: delayTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (delayCallback) {
                delayCallback();
            }
        }
    }

    Timer {
        id: infoTimer
        interval: 10000
        repeat: false
        onTriggered: main.info = ""
    }

    function delayTimerCallback(callback) {
        delayCallback = callback;
        delayTimer.start();
    }

    // Experimental: Kill progress bar
    function killProgressBar() {
        stopProgressBar();
    }

    // Containers are fetched only while the popup is open, and at once when
    // it opens. Closed, the panel icon needs only the engine state (timer
    // above, systemd only). Notifications don't depend on it: each action
    // sends its own from its reply.
    Timer {
        id: fetchTimer
        interval: cfg.fetchContainerInterval * 1000
        repeat: true
        triggeredOnStart: true
        running: dockerEnable && main.expanded
        onTriggered: {
            dockerCommand.fetchContainers.get()
            startProgressBar()
        }
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            id: dockerAction
            text: engineBusy ? (dockerEnable ? i18n("Stopping Docker Engine…") : i18n("Starting Docker Engine…"))
                             : (dockerEnable ? i18n("Stop Docker Engine") : i18n("Start Docker Engine"))
            icon.name: dockerEnable ? "media-playback-stop-symbolic" : "media-playback-start-symbolic"
            enabled: !engineBusy
            onTriggered: Utils.setEngine(!dockerEnable)
        },
        PlasmaCore.Action {
            id: pruneAction
            text: i18n("Prune Containers")
            icon.name: "edit-clear-all-symbolic"
            enabled: dockerEnable && !engineBusy
            onTriggered: {
                // From the right-click menu the popup may be closed: open it
                // first, the confirmation lives there.
                main.expanded = true;
                Qt.callLater(main.requestPrune);
            }
        }
    ]

    compactRepresentation: CompactRepresentation {}

    fullRepresentation: Item {
        id: dialogItem

        Layout.minimumWidth: Kirigami.Units.gridUnit * 24
        Layout.minimumHeight: Kirigami.Units.gridUnit * 24
        Layout.maximumWidth: Kirigami.Units.gridUnit * 80
        Layout.maximumHeight: Kirigami.Units.gridUnit * 40

        QQC2.StackView {
            id: stack
            anchors.fill: parent
            initialItem: ContainerListPage {
            }
            Connections {
                target: main
                function onPop() {
                    stack.pop();
                }
            }
        }
    }
}
