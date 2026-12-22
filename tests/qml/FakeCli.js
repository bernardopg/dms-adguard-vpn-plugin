// EN: In-memory stand-in for `adguardvpn-cli` and the few shell helpers the
//     Service spawns.  It answers the mocked `Proc.runCommand` with output in
//     the same shape the real CLI prints, and keeps tunnel/config state so a
//     test can drive a whole flow (connect -> status -> disconnect) end to end.
// PT-BR: Substituto em memória do `adguardvpn-cli` e dos helpers de shell que
//     o Service executa. Responde ao `Proc.runCommand` mockado com saída no
//     mesmo formato do CLI real e mantém estado de túnel/config, permitindo
//     dirigir um fluxo inteiro (connect -> status -> disconnect) de ponta a ponta.

function defaultLocations() {
    return [
        { iso: "BR", country: "Brazil", city: "Sao Paulo", ping: 20 },
        { iso: "AR", country: "Argentina", city: "Buenos Aires", ping: 62 },
        { iso: "CL", country: "Chile", city: "Santiago", ping: 74 },
        { iso: "US", country: "United States", city: "Miami", ping: 118 },
        { iso: "US", country: "United States", city: "New York", ping: 132 },
        { iso: "PT", country: "Portugal", city: "Lisbon", ping: 149 },
        { iso: "ES", country: "Spain", city: "Madrid", ping: 171 },
        { iso: "FR", country: "France", city: "Paris", ping: 188 },
        { iso: "DE", country: "Germany", city: "Frankfurt", ping: 203 },
        { iso: "JP", country: "Japan", city: "Tokyo", ping: 301 },
        { iso: "AU", country: "Australia", city: "Sydney", ping: -1 }
    ];
}

function create() {
    const cli = {
        binary: "adguardvpn-cli",
        installed: true,
        version: "AdGuard VPN CLI v1.8.4",
        connected: false,
        location: "",
        mode: "TUN",
        protocol: "Default (auto)",
        channel: "release",
        dns: "1.1.1.1",
        socksHost: "127.0.0.1",
        socksPort: 1080,
        iface: "tun0",
        dnsWarning: false,
        loggedIn: true,
        locations: defaultLocations(),
        // Answers for the shell helpers.
        prepare: { stdout: "clean", exitCode: 0 },
        tunnelLog: { stdout: "", exitCode: 0 },
        clipboardExitCode: 0,
        clipboard: null,
        // op -> function(command) returning an answer, or `undefined` to fall
        // through to the default behaviour.
        overrides: {},
        // op -> true keeps the call pending (see Proc.complete()).
        hold: {},
        // Every operation seen, in order, plus the raw commands per op.
        log: [],
        commands: {}
    };

    cli.count = function (op) {
        return cli.log.filter(entry => entry === op).length;
    };

    cli.lastCommand = function (op) {
        const list = cli.commands[op] || [];
        return list.length ? list[list.length - 1] : null;
    };

    cli.clearLog = function () {
        cli.log = [];
        cli.commands = {};
    };

    cli.findLocation = function (target) {
        const wanted = (target || "").toString().trim().toLowerCase();
        for (let i = 0; i < cli.locations.length; i++) {
            const item = cli.locations[i];
            if (item.iso.toLowerCase() === wanted || item.city.toLowerCase() === wanted || item.country.toLowerCase() === wanted) {
                return item;
            }
        }
        return null;
    };

    cli.fastestLocation = function () {
        let best = null;
        for (let i = 0; i < cli.locations.length; i++) {
            const item = cli.locations[i];
            if (item.ping >= 0 && (!best || item.ping < best.ping)) {
                best = item;
            }
        }
        return best;
    };

    cli.statusText = function () {
        if (!cli.connected) {
            return "VPN is disconnected";
        }
        const lines = [`Connected to ${cli.location} in ${cli.mode} mode, running on ${cli.iface}`];
        if (cli.dnsWarning) {
            lines.push("Warning: System DNS could not be configured. DNS queries may bypass the VPN tunnel");
        }
        return lines.join("\n");
    };

    cli.configText = function () {
        return [
            "Current configuration:",
            `Mode: ${cli.mode}`,
            `Protocol: ${cli.protocol}`,
            `Update channel: ${cli.channel}`,
            `DNS upstream: ${cli.dns}`,
            `Socks host: ${cli.socksHost}`,
            `Socks port: ${cli.socksPort}`,
            "Tunnel routing mode: Global",
            "Change system DNS: off"
        ].join("\n");
    };

    cli.licenseText = function () {
        return [
            "Logged in as user@example.com",
            "You are using the PREMIUM version",
            "Up to 10 devices can be connected simultaneously",
            "Your subscription will be renewed on 2027-08-17"
        ].join("\n");
    };

    cli.locationsText = function (limit) {
        const rows = cli.locations.slice(0, limit).map(item => {
            const ping = item.ping >= 0 ? item.ping.toString() : "";
            return `${item.iso.padEnd(7)}${item.country.padEnd(22)}${item.city.padEnd(22)}${ping}`.replace(/\s+$/, "");
        });
        return ["ISO    COUNTRY               CITY                  PING ESTIMATE"].concat(rows).concat([
            "You can connect to a location by running `adguardvpn-cli connect -l <location>`"
        ]).join("\n");
    };

    cli.classify = function (command) {
        const program = command[0];
        if (program === "sudo") {
            return `systemd.${command[3]}`;
        }
        if (program === "sh") {
            const script = command[2] || "";
            if (script.indexOf("wl-copy") >= 0) {
                return "copy";
            }
            if (script.indexOf("SOCKET_PATH") >= 0) {
                return "prepare";
            }
            return "tunnelLog";
        }
        const args = command.slice(1);
        if (args[0] === "--version") {
            return "version";
        }
        if (args[0] === "config") {
            return args[1] === "show" ? "config" : args[1];
        }
        if (args[0] === "list-locations") {
            return "locations";
        }
        return args[0];
    };

    cli.connectTo = function (item) {
        cli.connected = true;
        cli.location = item.city.toUpperCase();
        return { stdout: `Successfully connected to ${cli.location}`, exitCode: 0 };
    };

    cli.connect = function (args) {
        if (args.indexOf("-f") >= 0) {
            return cli.connectTo(cli.fastestLocation());
        }
        const target = args[args.indexOf("-l") + 1];
        const item = cli.findLocation(target);
        if (!item) {
            return {
                stdout: "Failed to connect: there is no location with the specified city name, country name, or ISO code",
                exitCode: 1
            };
        }
        return cli.connectTo(item);
    };

    cli.answer = function (op, command) {
        if (op === "copy") {
            if (cli.clipboardExitCode === 0) {
                cli.clipboard = command[4];
            }
            return { stdout: "", exitCode: cli.clipboardExitCode };
        }
        if (op === "prepare") {
            return cli.prepare;
        }
        if (op === "tunnelLog") {
            return cli.tunnelLog;
        }
        if (op === "systemd.connect-fastest") {
            return cli.connectTo(cli.fastestLocation());
        }
        if (op === "systemd.connect-location") {
            return cli.connectTo(cli.findLocation(command[4]) || { city: command[4] });
        }
        if (op === "systemd.disconnect") {
            cli.connected = false;
            return { stdout: "", exitCode: 0 };
        }

        if (!cli.installed || command[0] !== cli.binary) {
            return { stdout: `sh: ${command[0]}: command not found`, exitCode: 127 };
        }

        const args = command.slice(1);
        if (op === "version") {
            return { stdout: cli.version, exitCode: 0 };
        }
        if (op === "status") {
            return { stdout: cli.statusText(), exitCode: 0 };
        }
        if (op === "config") {
            return { stdout: cli.configText(), exitCode: 0 };
        }
        if (op === "license") {
            return cli.loggedIn ? { stdout: cli.licenseText(), exitCode: 0 } : { stdout: "You are not logged in", exitCode: 1 };
        }
        if (op === "locations") {
            return { stdout: cli.locationsText(parseInt(args[1], 10)), exitCode: 0 };
        }
        if (op === "connect") {
            return cli.connect(args);
        }
        if (op === "disconnect") {
            cli.connected = false;
            cli.location = "";
            return { stdout: "VPN disconnected", exitCode: 0 };
        }
        if (op === "set-mode") {
            cli.mode = args[2].toUpperCase();
            return { stdout: `Successfully set mode to ${cli.mode}`, exitCode: 0 };
        }
        if (op === "set-protocol") {
            cli.protocol = args[2] === "auto" ? "Default (auto)" : args[2].toUpperCase();
            return { stdout: `Successfully set protocol to ${args[2]}`, exitCode: 0 };
        }
        if (op === "set-update-channel") {
            cli.channel = args[2];
            return { stdout: `Successfully set update channel to ${args[2]}`, exitCode: 0 };
        }
        if (op === "set-dns") {
            cli.dns = args[2];
            return { stdout: `Successfully set DNS upstream to ${args[2]}`, exitCode: 0 };
        }
        return { stdout: `Unknown command: ${args.join(" ")}`, exitCode: 2 };
    };

    // The function handed to Proc.responder.
    cli.respond = function (command, call) {
        const op = cli.classify(command);
        cli.log.push(op);
        if (!cli.commands[op]) {
            cli.commands[op] = [];
        }
        cli.commands[op].push(command);

        if (cli.hold[op]) {
            return undefined;
        }
        const override = cli.overrides[op];
        if (override) {
            const answer = override(command, call);
            if (answer !== undefined) {
                return answer;
            }
        }
        return cli.answer(op, command);
    };

    return cli;
}
