import QtQuick
import org.kde.plasma.plasma5support as Plasma5Support

Item {
    id: dockerCommand
    property alias executable: executable
    property alias fetchContainers: fetchContainers
    property var infoArray: ({})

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
                    containerModel.clear();
                    // One row per network the container is on, so it shows
                    // under each of them; "(none)" when it has no network.
                    containers.forEach(container => {
                        const containerName = container.Names[0].substring(1);
                        const settings = container.NetworkSettings || {};
                        let networks = Object.keys(settings.Networks || {});
                        if (networks.length === 0) networks = ["(none)"];
                        const containerInfo = JSON.stringify(container, null, 2);
                        networks.forEach(networkName => {
                            containerModel.append({
                                "containerName": containerName,
                                "containerId": container.Id,
                                "containerImage": container.Image,
                                "containerState": container.State,
                                "containerStatus": container.Status,
                                "containerInfo": containerInfo,
                                "networkName": networkName,
                                "networkCount": networks.length,
                                // Groups stay together whatever the sort order.
                                "sortKey": (networkName + "\u0001" + containerName).toLowerCase()
                            });
                        });
                    });
                    main.modelRevision++;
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