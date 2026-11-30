import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

PlasmaComponents.Dialog {
    id: actionsDialog

    anchors.centerIn: parent
    contentWidth: Kirigami.Units.gridUnit * 18
    height: actionsDialogItem.height + footer.height + Kirigami.Units.gridUnit
    bottomInset: -10

    dim: true
    modal: true
    visible: true
    closePolicy: QQC2.Popup.CloseOnPressOutside

    // delete: a container. drop-network: containerId and containerName are
    // the network. prune: neither is used.
    property string containerId: ""
    property string containerName: ""
    property string action: ""
    // drop-network only.
    property int containerCount: 0
    property int sharedCount: 0
    property bool builtinNetwork: false

    signal doActions(string containerId, string containerName, string action)
    signal closeActionsDialog

    ColumnLayout {
        id: actionsDialogItem
        anchors.centerIn: parent
        Layout.preferredWidth: actionsDialog.width
        Layout.fillWidth: true
        Layout.fillHeight: true

        PlasmaComponents.Label {
            id: modelDialogMessage
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Kirigami.Units.smallSpacing * 2
            Layout.preferredWidth: actionsDialog.contentWidth
            horizontalAlignment: Text.AlignHCenter
            font.bold: true
            wrapMode: Text.WordWrap
            text: {
                if (actionsDialog.action === "delete") {
                    return i18n("Delete \"%1\" container ?", actionsDialog.containerName);
                } else if (actionsDialog.action === "drop-network") {
                    return actionsDialog.builtinNetwork
                        ? i18n("Remove every container in \"%1\"?", actionsDialog.containerName)
                        : i18n("Drop network \"%1\"?", actionsDialog.containerName);
                } else if (actionsDialog.action === "prune") {
                    return i18n("Remove all stopped containers?");
                } else {
                    return "";
                }
            }
        }

        PlasmaComponents.Label {
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: Kirigami.Units.smallSpacing * 2
            Layout.preferredWidth: actionsDialog.contentWidth
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            visible: text !== ""
            text: {
                if (actionsDialog.action === "drop-network") {
                    let text = actionsDialog.builtinNetwork
                        ? i18np("1 container will be force-removed, running or not. The network itself is Docker's own and stays.",
                                "%1 containers will be force-removed, running or not. The network itself is Docker's own and stays.",
                                actionsDialog.containerCount)
                        : i18np("1 container will be force-removed, running or not, then the network is deleted.",
                                "%1 containers will be force-removed, running or not, then the network is deleted.",
                                actionsDialog.containerCount);
                    if (actionsDialog.sharedCount > 0) {
                        text += " " + i18np("1 of them is also on other networks and goes too.",
                                            "%1 of them are also on other networks and go too.",
                                            actionsDialog.sharedCount);
                    }
                    return text;
                } else if (actionsDialog.action === "prune") {
                    return i18n("Every container that isn't running is deleted. Running ones stay.");
                }
                return "";
            }
        }
    }

    footer: QQC2.DialogButtonBox {
        id: dialogButtonBox
        alignment: Qt.AlignHCenter
    }

    QQC2.Overlay.modal: Rectangle {
        color: "#50000000"
        bottomLeftRadius: 5
        bottomRightRadius: 5
    }

    onAccepted: {
        actionsDialog.doActions(containerId, containerName, action);
        actionsDialog.closeActionsDialog();
    }

    onRejected: {
        actionsDialog.closeActionsDialog();
    }
}
