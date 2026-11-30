import QtQuick
import org.kde.plasma.plasma5support as Plasma5Support

Item {
    id: dockerCommand
    property alias executable: executable
    property alias fetchContainers: fetchContainers
    property var infoArray: ({})
    // Container JSON from the last fetch, by id (for the details page).
    property var containersById: ({})
    // Raw reply of the last fetch; Utils.applyEngineState() resets it when it
    // empties the model.
    property string lastContainersReply: ""

    // Fills containerModel from a /containers/json reply. One row per network
    // the container is on, so it shows under each of them; "(none)" when it
    // has no network. When the rows are the same containers in the same order
    // they're updated in place, so the list keeps its delegates, scroll
    // position and hover; otherwise the model is refilled in one insertion.
    function applyContainers(containers) {
        const rows = [];
        const byId = {};
        const stats = {};
        containers.forEach(container => {
            byId[container.Id] = container;
            const containerName = container.Names[0].substring(1);
            const settings = container.NetworkSettings || {};
            let networks = Object.keys(settings.Networks || {});
            if (networks.length === 0) networks = ["(none)"];
            networks.forEach(networkName => {
                rows.push({
                    "containerName": containerName,
                    "containerId": container.Id,
                    "containerImage": container.Image,
                    "containerState": container.State,
                    "containerStatus": container.Status,
                    "networkName": networkName,
                    "networkCount": networks.length,
                    // Groups stay together whatever the sort order.
                    "sortKey": (networkName + "\u0001" + containerName).toLowerCase()
                });
                const s = stats[networkName] || (stats[networkName] = { total: 0, running: 0, shared: 0 });
                s.total++;
                if (container.State === "running") s.running++;
                if (networks.length > 1) s.shared++;
            });
        });
        containersById = byId;

        let sameRows = rows.length === containerModel.count;
        for (let i = 0; sameRows && i < rows.length; i++) {
            const old = containerModel.get(i);
            sameRows = old.containerId === rows[i].containerId && old.networkName === rows[i].networkName;
        }
        if (sameRows) {
            // set() reports only the roles whose value changed.
            rows.forEach((row, i) => containerModel.set(i, row));
        } else {
            containerModel.clear();
            containerModel.append(rows);
        }
        if (JSON.stringify(stats) !== JSON.stringify(main.networkStats)) {
            main.networkStats = stats;
        }
        main.modelRevision++;
    }

    Plasma5Support.DataSource {
        id: fetchContainers
        engine: "executable"
        connectedSources: []
        interval: 0

        onNewData: (sourceName, data) => {
            var stdout = data.stdout;
            var cmd = sourceName.split(" ")[0];

            if (cmd === "curl") {
                if (sourceName.includes("containers/json")) {
                    let containers;
                    try {
                        containers = JSON.parse(stdout);
                    } catch (e) {
                        // The engine stopped between the check and the fetch.
                        disconnectSource(sourceName);
                        return;
                    }
                    // Same reply as last time (nothing changed, not even a
                    // status like "Up 5 minutes"): keep the model as it is.
                    if (stdout === lastContainersReply) {
                        disconnectSource(sourceName);
                        return;
                    }
                    lastContainersReply = stdout;
                    applyContainers(containers);
                } else if (sourceName.includes("info")) {
                    let info;
                    try {
                        info = JSON.parse(stdout);
                    } catch (e) {
                        disconnectSource(sourceName);
                        return;
                    }
                    infoArray = {
                        "Containers": info.Containers,
                        "ContainersRunning": info.ContainersRunning,
                        "ContainersPaused": info.ContainersPaused,
                        "ContainersStopped": info.ContainersStopped,
                        "Images": info.Images
                    };
                }
            }
            disconnectSource(sourceName);
        }

        function get() {
            // Never touch the socket while the engine is down: socket
            // activation would start it.
            if (!dockerEnable) return;
            var getContainers = "curl --unix-socket /var/run/docker.sock http://localhost/containers/json?all=true";
            var getInfo = "curl --unix-socket /var/run/docker.sock http://localhost/info";
            connectSource(getContainers);
            connectSource(getInfo);
        }
    }

    Plasma5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            var cmd = sourceName
            var out = data["stdout"].replace(/\u001b\[[0-9;]*[m|K]/g, '')
            var err = data["stderr"]
            var code = data["exit code"]
            var listener = listeners[cmd]

            if (listener) listener(cmd, out, err, code)

            exited(cmd, out, err, code)
            disconnectSource(sourceName)
        }

        signal exited(string cmd, string out, string err, int code)

        property var listeners: ({})

        function exec(cmd, callback) {
            listeners[cmd] = execCallback.bind(executable, callback)
            if (cfg.debug) console.log("Running command:", cmd)
            connectSource(cmd)
        }

        function endAll(){
            for( var proc in listeners ){
                delete listeners[proc]
                disconnectSource(proc)
            }
        }

        function execCallback(callback, cmd, out, err, code) {
            delete listeners[cmd]
            if (callback) callback(cmd, out, err, code)
        }
    }
}