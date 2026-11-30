// Docker Engine API over the unix socket. Every call appends the HTTP status
// as "Response:<code>" after the body, which parseResponse() splits off.
const API = "curl -s --unix-socket /var/run/docker.sock --write-out 'Response:%{http_code}'";

// Docker's own networks: they can't be removed.
const BUILTIN_NETWORKS = ["bridge", "host", "none"];
// Group of containers with no network at all.
const NO_NETWORK = "(none)";

// States in which a container counts as up (Stop is offered, Start isn't).
const UP_STATES = ["running", "removing", "restarting", "created", "paused"];

// One shell word, whatever text holds (a network name can contain a quote).
function shellQuote(text) {
    return "'" + String(text).replace(/'/g, "'\\''") + "'";
}

function api(method, path) {
    return `${API} -X ${method} ${shellQuote("http://localhost" + path)}`;
}

function parseResponse(stdout) {
    const match = stdout.match(/Response:(\d{3})\s*$/);
    return {
        code: match ? match[1] : "",
        body: match ? stdout.slice(0, match.index) : stdout
    };
}

function isUp(state) {
    return UP_STATES.includes(state);
}

// fetchTimer stops by itself: its running is bound to dockerEnable.
function endAll() {
    main.killProgressBar();
}

// Shows message in the error bar; an empty message does nothing.
function errorRaised(message) {
    if (!message) return;
    main.error = message;
    main.statusIcon = "dockio-error";
}

// Shows message in the info bar (it hides itself after a while).
function infoRaised(message) {
    main.info = message;
    infoTimer.restart();
}

// Installs the notification config and its icon, in one shell command: as
// separate commands they ran at the same time, so the file could be written
// before its directory existed.
function notificationInstall() {
    const iconsdir = "$HOME/.local/share/icons/hicolor/scalable/status"
    const iconssrc = Qt.resolvedUrl("ui/icons/dockio-icon.svg").toString().replace(/^file:\/\//, "")
    const notifydir = "$HOME/.local/share/knotifications6"
    const notifycontent = `
[Global]
IconName=dockio-icon
Comment=Dockio

[Event/sound]
Name=Sound popup
Comment=Popup and Sound options enabled
Action=Popup|Sound
Sound=message-new-instant.ogg`
    dockerCommand.executable.exec(`mkdir -p "${notifydir}" "${iconsdir}"`
        + ` && printf '%s\\n' ${shellQuote(notifycontent)} > "${notifydir}/dockio.notifyrc"`
        + ` && cp ${shellQuote(iconssrc)} "${iconsdir}/"`, () => { })
}

function invokeDelayTimerCallback(callback) {
    if (typeof delayTimerCallback === "function") {
        delayTimerCallback(callback);
    } else {
        if (cfg.debug) console.log("delayTimerCallback is not defined or not a function");
    }
}

class Command {
    constructor(cmd, txt, callback) {
        this.cmd = cmd;
        this.txt = txt;
        this.callback = callback;
    }

    run(...args) {
        const newCmd = this.cmd.replace("{}", args[0]);
        if (cfg.debug) console.log(`New Command: ${newCmd}`);
        this.exec(newCmd, ...args);
    }

    exec(cmd, ...args) {
        dockerCommand.executable.exec(cmd, (_,stdout,stderr,_2) => {
            const resCode = parseResponse(stdout.trim()).code;
            if (cfg.debug) {
                console.log("Command identifier:", this.txt);
                console.log("Response Code:", resCode || "No match found for response code");
            }
            this.callback(resCode, ...args, stdout);
            if (cfg.debug) console.log(`Command: ${cmd}\nOutput: ${stdout}\nstderr: ${stderr}`);
        });
    }
}

let commands = {
    startContainer: new Command(api("POST", "/containers/{}/start"),
        "start-container", startContainerCallback
    ),
    stopContainer: new Command(api("POST", "/containers/{}/stop"),
        "stop-container", stopContainerCallback
    ),
    restartContainer: new Command(api("POST", "/containers/{}/restart"),
        "restart-container", restartContainerCallback
    ),
    deleteContainer: new Command(api("DELETE", "/containers/{}"),
        "delete-container", deleteContainerCallback
    ),
    inspectContainer: new Command(api("GET", "/containers/{}/json"),
        "inspect-container", inspectContainerCallback
    ),
};

// --- Docker Engine -----------------------------------------------------------
// The state comes from systemd, never from the socket: docker.socket is
// socket-activated, so a request to it would start the engine.

function checkEngine() {
    dockerCommand.executable.exec("systemctl is-active docker.service", (_, stdout) => {
        applyEngineState(stdout.trim());
    });
}

function applyEngineState(state) {
    const wasEnabled = main.dockerEnable;
    main.dockerState = state || "unknown";
    main.dockerEnable = state === "active";
    if (cfg.debug) console.log("Docker state: " + main.dockerState);

    if (main.dockerEnable) {
        main.statusMessage = i18n("Docker is running");
        main.statusIcon = "dockio-rocket";
        if (!wasEnabled) dockerCommand.fetchContainers.get();
    } else {
        endAll();
        main.statusMessage = state === "activating" ? i18n("Docker is starting")
            : state === "deactivating" ? i18n("Docker is stopping")
            : i18n("Docker is not running");
        main.statusIcon = "dockio-error";
        containerModel.clear();
        dockerCommand.lastContainersReply = "";
        dockerCommand.containersById = {};
        main.networkStats = {};
    }
}

// Starts (start = true) or stops the engine. Both units, in one systemctl
// call: stopping only the service would leave the socket to start it again.
// Without a terminal, systemctl doesn't ask polkit's agent for a password: it
// works when a polkit rule allows it (globus-system: the docker group), and
// otherwise polkit denies it, so it's retried once through pkexec, which
// always shows Plasma's password dialog.
function setEngine(start) {
    if (main.engineBusy) return;
    main.engineBusy = true;
    const systemctl = `systemctl ${start ? "start" : "stop"} docker.socket docker.service`;

    const finish = (stderr, code) => {
        main.engineBusy = false;
        if (code !== 0) {
            const reason = code === 126 ? i18n("authentication cancelled or refused")
                         : stderr.trim() || ("exit code " + code);
            errorRaised(start ? i18n("Couldn't start the Docker engine: %1", reason)
                              : i18n("Couldn't stop the Docker engine: %1", reason));
        } else {
            notifBuild("Docker API", start ? i18n("Docker engine started.") : i18n("Docker engine stopped."));
        }
        checkEngine();
    };

    dockerCommand.executable.exec(systemctl, (_, stdout, stderr, code) => {
        if (code !== 0 && /Access denied|Interactive authentication required/i.test(stderr)) {
            dockerCommand.executable.exec("pkexec " + systemctl, (_2, out2, err2, code2) => finish(err2, code2));
        } else {
            finish(stderr, code);
        }
    });
}

function initState() {
    checkEngine();
    if (main.dockerEnable) dockerCommand.fetchContainers.get();
}

function refresh() {
    invokeDelayTimerCallback(() => dockerCommand.fetchContainers.get());
}

// --- Several requests at once --------------------------------------------------

// Runs every command in cmds (each string must be unique) and calls
// done(results) once all have finished; results[i] = {code, body, stderr}
// for cmds[i].
function runBatch(cmds, done) {
    const results = new Array(cmds.length);
    let left = cmds.length;
    if (left === 0) {
        done(results);
        return;
    }
    cmds.forEach((cmd, i) => {
        if (cfg.debug) console.log("Batch command:", cmd);
        dockerCommand.executable.exec(cmd, (_, stdout, stderr) => {
            const res = parseResponse(stdout.trim());
            results[i] = { code: res.code, body: res.body, stderr: stderr };
            if (--left === 0) done(results);
        });
    });
}

// Error text from a Docker API reply ({"message": "..."}), or the HTTP code.
function apiMessage(result) {
    try {
        const message = JSON.parse(result.body).message;
        if (message) return message;
    } catch (e) { }
    if (result.code) return "HTTP " + result.code;
    return (result.stderr || i18n("no reply")).trim();
}

// --- Prune -------------------------------------------------------------------

function pruneContainers() {
    dockerCommand.executable.exec(api("POST", "/containers/prune"), (_, stdout, stderr) => {
        const res = parseResponse(stdout.trim());
        if (res.code === "200") {
            let removed = 0, bytes = 0;
            try {
                const reply = JSON.parse(res.body);
                removed = (reply.ContainersDeleted || []).length;
                bytes = reply.SpaceReclaimed || 0;
            } catch (e) { }
            const message = removed === 0 ? i18n("No stopped containers to remove.")
                : i18np("Removed 1 stopped container, %2 freed.", "Removed %1 stopped containers, %2 freed.",
                        removed, formatBytes(bytes));
            infoRaised(message);
            notifBuild("Docker API", message);
        } else {
            errorRaised(i18n("Prune failed: %1", apiMessage({ code: res.code, body: res.body, stderr: stderr })));
        }
        refresh();
    });
}

function formatBytes(bytes) {
    const units = ["B", "KB", "MB", "GB", "TB"];
    let i = 0;
    while (bytes >= 1000 && i < units.length - 1) {
        bytes /= 1000;
        i++;
    }
    return (i === 0 ? bytes : bytes.toFixed(1)) + " " + units[i];
}

// --- Networks ------------------------------------------------------------------

function isBuiltinNetwork(name) {
    return BUILTIN_NETWORKS.includes(name) || name === NO_NETWORK;
}

// The containers in network name, each once: [{id, name, state, networks}].
function containersOf(name) {
    const seen = {};
    const list = [];
    for (let i = 0; i < containerModel.count; i++) {
        const row = containerModel.get(i);
        if (row.networkName !== name || seen[row.containerId]) continue;
        seen[row.containerId] = true;
        list.push({
            id: row.containerId,
            name: row.containerName,
            state: row.containerState,
            networks: row.networkCount
        });
    }
    return list;
}

function networkStats(name) {
    const list = containersOf(name);
    return {
        total: list.length,
        running: list.filter(c => c.state === "running").length,
        shared: list.filter(c => c.networks > 1).length
    };
}

function toggleNetwork(name) {
    const list = Array.from(cfg.collapsedNetworks);
    const i = list.indexOf(name);
    if (i >= 0) list.splice(i, 1);
    else list.push(name);
    cfg.collapsedNetworks = list;
}

// kind: start | stop | restart, on every container of the network that needs it.
function networkAction(name, kind) {
    let targets = containersOf(name);
    if (kind === "start") targets = targets.filter(c => !isUp(c.state));
    else if (kind === "stop") targets = targets.filter(c => isUp(c.state));

    if (targets.length === 0) {
        infoRaised(kind === "start" ? i18n("Network %1: every container is already running.", name)
                                    : i18n("Network %1: no running containers.", name));
        return;
    }

    runBatch(targets.map(c => api("POST", `/containers/${c.id}/${kind}`)), results => {
        const failed = [];
        results.forEach((r, i) => {
            if (r.code !== "204" && r.code !== "304") failed.push(`${targets[i].name}: ${apiMessage(r)}`);
        });
        const done = targets.length - failed.length;
        const message = kind === "start" ? i18n("Network %1: %2 of %3 containers started.", name, done, targets.length)
                      : kind === "stop" ? i18n("Network %1: %2 of %3 containers stopped.", name, done, targets.length)
                      : i18n("Network %1: %2 of %3 containers restarted.", name, done, targets.length);
        if (failed.length) errorRaised(message + "\n" + failed.join("\n"));
        else infoRaised(message);
        notifBuild("Docker API", message);
        refresh();
    });
}

// Force-removes every container of the network, then the network itself
// (Docker's own networks are kept).
function dropNetwork(name) {
    const targets = containersOf(name);
    runBatch(targets.map(c => api("DELETE", `/containers/${c.id}?force=true`)), results => {
        const failed = [];
        results.forEach((r, i) => {
            if (r.code !== "204" && r.code !== "404") failed.push(`${targets[i].name}: ${apiMessage(r)}`);
        });
        const removed = targets.length - failed.length;

        const finish = (networkRemoved, networkError) => {
            const message = networkRemoved
                ? i18np("Network %2: removed 1 container and the network.", "Network %2: removed %1 containers and the network.", removed, name)
                : i18np("Network %2: removed 1 container.", "Network %2: removed %1 containers.", removed, name);
            const errors = failed.slice();
            if (networkError) errors.push(i18n("Network %1 kept: %2", name, networkError));
            if (errors.length) errorRaised(message + "\n" + errors.join("\n"));
            else infoRaised(message);
            notifBuild("Docker API", message);
            refresh();
        };

        if (isBuiltinNetwork(name)) {
            finish(false, "");
        } else if (failed.length) {
            finish(false, i18n("some of its containers are left"));
        } else {
            dockerCommand.executable.exec(api("DELETE", `/networks/${encodeURIComponent(name)}`), (_, stdout, stderr) => {
                const res = parseResponse(stdout.trim());
                const ok = res.code === "204" || res.code === "404";
                finish(ok, ok ? "" : apiMessage({ code: res.code, body: res.body, stderr: stderr }));
            });
        }
    });
}

// --- One container -------------------------------------------------------------

function startContainerCallback(resCode, containerId, containerName) {
    let errorMessage = "";
    let notifMessage = "";

    if (resCode === "204") {
        notifMessage = "container started successfully.";
        invokeDelayTimerCallback(() => dockerCommand.fetchContainers.get());
        notifBuild(containerName, notifMessage);
        if (cfg.debug) console.log(`Container ${containerName} started successfully.`);
    } else if (resCode === "304") {
        errorMessage = `Container ${containerName} is already running.`;
    } else if (resCode === "404") {
        errorMessage = `Error, no such container ${containerName}.`;
    } else if (resCode === "500") {
        errorMessage = "Internal server error.";
    } else {
        errorMessage = `Failed to start container name: ${containerName} id: ${containerId}. Response: ${resCode}`;
    }

    if (cfg.debug) console.log("start container callback error message: " + errorMessage);
    errorRaised(errorMessage);
}

function stopContainerCallback(resCode, containerId, containerName) {
    let errorMessage = "";
    let notifMessage = "";

    if (resCode === "204") {
        notifMessage = "container stopped successfully.";
        notifBuild(containerName, notifMessage);
        invokeDelayTimerCallback(() => dockerCommand.fetchContainers.get());
        if (cfg.debug) console.log(`Container ${containerName} stopped successfully.`);
    } else if (resCode === "304") {
        errorMessage = `Container ${containerName} is already stopped.`;
    } else if (resCode === "404") {
        errorMessage = `Error, no such container ${containerName}.`;
    } else if (resCode === "500") {
        errorMessage = "Internal server error.";
    } else {
        errorMessage = `Failed to stop container name: ${containerName} id: ${containerId}. Response: ${resCode}`;
    }

    if (cfg.debug) console.log("stop container callback error message: " + errorMessage);
    errorRaised(errorMessage);
}

function restartContainerCallback(resCode, containerId, containerName) {
    let errorMessage = "";
    let notifMessage = "";

    if (resCode === "204") {
        notifMessage = "container restarted successfully.";
        invokeDelayTimerCallback(() => dockerCommand.fetchContainers.get());
        notifBuild(containerName, notifMessage);
        if (cfg.debug) console.log(`Container ${containerName} restarted successfully.`);
    } else if (resCode === "404") {
        errorMessage = `Error, no such container ${containerName}.`;
    } else if (resCode === "500") {
        errorMessage = "Internal server error.";
    } else {
        errorMessage = `Failed to restart container name: ${containerName} id: ${containerId}. Response: ${resCode}`;
    }

    if (cfg.debug) console.log("restart container callback error message: " + errorMessage);
    errorRaised(errorMessage);
}

function deleteContainerCallback(resCode, containerId, containerName) {
    let errorMessage = "";
    let notifMessage = "";

    if (resCode === "204") {
        notifMessage = "container deleted successfully.";
        invokeDelayTimerCallback(() => dockerCommand.fetchContainers.get());
        notifBuild(containerName, notifMessage);
        if (cfg.debug) console.log(`Container ${containerName} deleted successfully.`);
    } else if (resCode === "400") {
        errorMessage = "Something went wrong.";
    } else if (resCode === "404") {
        errorMessage = `Error, no such container ${containerName}.`;
    } else if (resCode === "409") {
        errorMessage = `You cannot remove a running container: ${containerName}. Stop the\ncontainer before attempting removal or force remove.`;
    } else if (resCode === "500") {
        errorMessage = "Internal server error.";
    } else {
        errorMessage = `Failed to delete container name: ${containerName} id: ${containerId}. Response: ${resCode}`;
    }

    if (cfg.debug) console.log("delete container callback error message: " + errorMessage);
    errorRaised(errorMessage);
}

// showText(text) puts the result on the page that asked for it.
function inspectContainerCallback(resCode, containerId, containerName, showText, stdout) {
    let errorMessage = "";

    if (resCode === "200") {
        try {
            showText(JSON.stringify(JSON.parse(parseResponse(stdout.trim()).body), null, 2));
        } catch (e) {
            errorMessage = `Failed to read the inspect reply for ${containerName}.`;
        }
    } else if (resCode === "404") {
        errorMessage = `Error, no such container ${containerName}.`;
    } else if (resCode === "500") {
        errorMessage = "Internal server error.";
    } else {
        errorMessage = `Failed to inspect container name: ${containerName} id: ${containerId}. Response: ${resCode}`;
    }
    if (cfg.debug) console.log("inspect container callback error message: " + errorMessage);
    errorRaised(errorMessage);
}

function notifBuild(containerName, notifMessage) {
    if (!main.showNotification) return;
    main.notifTitle = containerName === "Docker API" ? main.widgetTitle : "Container: " + containerName;
    main.notifText = notifMessage;
    notif.sendEvent();
}
