#!/usr/bin/env node
// EN: Tests for the shell code the plugin ships or generates:
//       - scripts/adguardvpn-dms-control (systemd lifecycle helper)
//       - the connect preflight and the tunnel-log opener, which the Service
//         builds as template literals.  `scripts/run-tests.mjs` captures the
//         exact text the Service hands to `sh` and passes it here, so what is
//         tested is the real generated script, not a copy.
//     Every script runs in a sandbox: an empty PATH with only the tools the
//     test provides, and a throwaway HOME.  Nothing touches the real system.
// PT-BR: Testes do código shell que o plugin distribui ou gera:
//       - scripts/adguardvpn-dms-control (helper de ciclo de vida via systemd)
//       - o preflight de conexão e o abridor do log do túnel, que o Service
//         monta como template literals. O `scripts/run-tests.mjs` captura o
//         texto exato que o Service entrega ao `sh` e repassa para cá, então o
//         que se testa é o script gerado de verdade, não uma cópia.
//     Cada script roda num sandbox: PATH vazio só com as ferramentas que o
//     teste fornece e um HOME descartável. Nada toca o sistema real.
// Run: node scripts/run-tests.mjs   (standalone: only the helper tests run)

import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, symlinkSync, writeFileSync } from "node:fs";
import net from "node:net";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const captureDir = process.env.ADGUARD_CAPTURE_DIR || "";
const workRoot = mkdtempSync(path.join(tmpdir(), "adguard-shell-"));

let passed = 0;
const failures = [];
const tests = [];

function test(name, fn) {
    tests.push({ name, fn });
}

function eq(actual, expected, label) {
    const a = JSON.stringify(actual);
    const b = JSON.stringify(expected);
    if (a !== b) {
        throw new Error(`${label || "value"}: expected ${b}, got ${a}`);
    }
}

function ok(condition, label) {
    if (!condition) {
        throw new Error(`${label}: expected a truthy value`);
    }
}

function which(tool) {
    const probe = spawnSync("sh", ["-c", `command -v ${tool}`], { encoding: "utf8" });
    return probe.status === 0 ? probe.stdout.trim() : "";
}

// EN: POSIX shells to run each script with. The Service calls plain `sh`,
//     which is bash on some distros and dash on others — test both.
// PT-BR: Shells POSIX usados em cada script. O Service chama `sh`, que é bash
//     em algumas distros e dash em outras — testa os dois.
const shells = ["sh", "dash", "bash"].map(which).filter(Boolean)
    .filter((shell, index, list) => list.indexOf(shell) === index);

let sandboxCounter = 0;

// A sandbox is a private HOME plus a private bin/ that is the whole PATH.
function sandbox({ tools = [] } = {}) {
    const dir = path.join(workRoot, `s${sandboxCounter += 1}`);
    const bin = path.join(dir, "bin");
    const home = path.join(dir, "home");
    const calls = path.join(dir, "calls");
    mkdirSync(bin, { recursive: true });
    mkdirSync(home, { recursive: true });
    mkdirSync(calls, { recursive: true });

    const box = {
        dir,
        bin,
        home,
        // Real system tool, exposed under its own name.
        real(tool) {
            const target = which(tool);
            if (!target) {
                throw new Error(`required tool not found on this machine: ${tool}`);
            }
            symlinkSync(target, path.join(bin, tool));
            return box;
        },
        // Fake tool: records its argv (one argument per line), then runs `body`.
        fake(tool, body = "exit 0") {
            const file = path.join(bin, tool);
            writeFileSync(file, `#!${shells[0]}\nprintf '%s\\n' "$@" >> "${calls}/${tool}"\n${body}\n`);
            chmodSync(file, 0o755);
            return box;
        },
        called(tool) {
            const file = path.join(calls, tool);
            return existsSync(file) ? readFileSync(file, "utf8").split("\n").filter(Boolean) : null;
        },
        run(shell, script, args = [], env = {}) {
            const result = spawnSync(shell, ["-c", script, "sh", ...args], {
                encoding: "utf8",
                env: { PATH: bin, HOME: home, ...env },
                timeout: 20000
            });
            if (result.error) {
                throw result.error;
            }
            return { status: result.status, stdout: result.stdout, stderr: result.stderr };
        }
    };
    for (const tool of tools) {
        box.real(tool);
    }
    return box;
}

async function withSocket(socketPath, fn) {
    mkdirSync(path.dirname(socketPath), { recursive: true });
    const server = net.createServer();
    await new Promise((resolve, reject) => {
        server.once("error", reject);
        server.listen(socketPath, resolve);
    });
    try {
        return await fn();
    } finally {
        await new Promise(resolve => server.close(resolve));
    }
}

// ---------------------------------------------------------------------------
// scripts/adguardvpn-dms-control
// ---------------------------------------------------------------------------

function controlSandbox({ active = false } = {}) {
    const box = sandbox({ tools: ["install", "cat", "chmod"] });
    const stateDir = path.join(box.dir, "state");
    // EN: Same script, only the state directory is redirected away from /var/lib.
    // PT-BR: Mesmo script, só o diretório de estado sai de /var/lib.
    const source = readFileSync(path.join(root, "scripts", "adguardvpn-dms-control"), "utf8");
    ok(source.includes("STATE_DIR=/var/lib/adguardvpn-dms"), "helper declares its state dir");
    const script = path.join(box.dir, "adguardvpn-dms-control");
    writeFileSync(script, source.replace("STATE_DIR=/var/lib/adguardvpn-dms", `STATE_DIR=${stateDir}`));
    box.fake("systemctl", `if [ "$1" = "is-active" ]; then exit ${active ? 0 : 3}; fi\nexit 0`);
    box.stateDir = stateDir;
    box.locationFile = path.join(stateDir, "location");
    box.locale = "C";
    box.control = (shell, ...args) => {
        const result = spawnSync(shell, [script, ...args], { encoding: "utf8", env: { PATH: box.bin, HOME: box.home, LC_ALL: box.locale } });
        return { status: result.status, stdout: result.stdout, stderr: result.stderr };
    };
    return box;
}

for (const shell of shells) {
    const tag = `[${path.basename(shell)}] control`;

    test(`${tag}: usage errors exit 64`, () => {
        const box = controlSandbox();
        for (const args of [[], ["bogus"], ["connect-fastest", "--nope"], ["connect-fastest", "--force", "extra"], ["connect-location"],
            ["connect-location", "BR", "--nope"], ["connect-location", "BR", "--force", "extra"], ["disconnect", "now"], ["status", "x"]]) {
            const result = box.control(shell, ...args);
            eq(result.status, 64, `exit for "${args.join(" ")}"`);
            ok(result.stderr.includes("usage:"), `usage printed for "${args.join(" ")}"`);
        }
        eq(box.called("systemctl"), null, "systemctl never called");
    });

    test(`${tag}: connect-fastest writes an empty target and restarts`, () => {
        const box = controlSandbox();
        const result = box.control(shell, "connect-fastest");
        eq(result.status, 0, "exit");
        eq(readFileSync(box.locationFile, "utf8"), "", "empty location = fastest");
        eq(statSync(box.locationFile).mode & 0o777, 0o600, "location file mode");
        eq(statSync(box.stateDir).mode & 0o777, 0o700, "state dir mode");
        eq(box.called("systemctl"), ["is-active", "--quiet", "adguardvpn-svc.service", "restart", "adguardvpn-svc.service"], "systemctl calls");
    });

    test(`${tag}: connect-fastest is idempotent while active on the same target`, () => {
        const box = controlSandbox({ active: true });
        mkdirSync(box.stateDir, { recursive: true });
        writeFileSync(box.locationFile, "");
        eq(box.control(shell, "connect-fastest").status, 0, "exit");
        eq(box.called("systemctl"), ["is-active", "--quiet", "adguardvpn-svc.service"], "no restart");

        eq(box.control(shell, "connect-fastest", "--force").status, 0, "forced exit");
        eq(box.called("systemctl").slice(-2), ["restart", "adguardvpn-svc.service"], "--force restarts");
    });

    test(`${tag}: connect-fastest restarts when the target differs or the unit is down`, () => {
        const active = controlSandbox({ active: true });
        mkdirSync(active.stateDir, { recursive: true });
        writeFileSync(active.locationFile, "Lisbon\n");
        active.control(shell, "connect-fastest");
        eq(active.called("systemctl").slice(-2), ["restart", "adguardvpn-svc.service"], "different target");
        eq(readFileSync(active.locationFile, "utf8"), "", "target cleared");

        const down = controlSandbox({ active: false });
        mkdirSync(down.stateDir, { recursive: true });
        writeFileSync(down.locationFile, "");
        down.control(shell, "connect-fastest");
        eq(down.called("systemctl").slice(-2), ["restart", "adguardvpn-svc.service"], "unit down");
    });

    test(`${tag}: connect-location stores the target and restarts`, () => {
        // sudo usually resets the locale to C: non-ASCII city names must
        // still be accepted there, as well as in a UTF-8 locale.
        for (const locale of ["C", "C.UTF-8"]) {
            const box = controlSandbox();
            box.locale = locale;
            const result = box.control(shell, "connect-location", "São Paulo");
            eq(result.status, 0, `exit (${locale})`);
            eq(readFileSync(box.locationFile, "utf8"), "São Paulo\n", `location stored (${locale})`);
            eq(statSync(box.locationFile).mode & 0o777, 0o600, "location file mode (umask 077)");
            eq(box.called("systemctl").slice(-2), ["restart", "adguardvpn-svc.service"], "restart");
        }
    });

    test(`${tag}: connect-location is idempotent and honours --force`, () => {
        const box = controlSandbox({ active: true });
        mkdirSync(box.stateDir, { recursive: true });
        writeFileSync(box.locationFile, "Tokyo\n");
        eq(box.control(shell, "connect-location", "Tokyo").status, 0, "exit");
        eq(box.called("systemctl"), ["is-active", "--quiet", "adguardvpn-svc.service"], "no restart for the same target");

        box.control(shell, "connect-location", "Tokyo", "--force");
        eq(box.called("systemctl").slice(-2), ["restart", "adguardvpn-svc.service"], "--force restarts");

        box.control(shell, "connect-location", "Madrid");
        eq(readFileSync(box.locationFile, "utf8"), "Madrid\n", "new target stored");
    });

    test(`${tag}: connect-location rejects empty and non-printable targets`, () => {
        const box = controlSandbox();
        for (const locale of ["C", "C.UTF-8"]) {
            box.locale = locale;
            for (const target of ["", "BR\u0007", "line\nbreak", "tab\there", "esc\u001b[0m", "del\u007f"]) {
                const result = box.control(shell, "connect-location", target);
                eq(result.status, 64, `exit for ${JSON.stringify(target)} (${locale})`);
                ok(result.stderr.includes("invalid location"), "error message");
            }
        }
        ok(!existsSync(box.locationFile), "nothing written");
        eq(box.called("systemctl"), null, "systemctl never called");
    });

    test(`${tag}: disconnect and status map to systemctl`, () => {
        const box = controlSandbox({ active: true });
        eq(box.control(shell, "disconnect").status, 0, "disconnect exit");
        eq(box.called("systemctl"), ["stop", "adguardvpn-svc.service"], "stop");
        eq(box.control(shell, "status").status, 0, "status exit while active");
        eq(box.called("systemctl").slice(-2), ["is-active", "adguardvpn-svc.service"], "is-active");
        eq(controlSandbox({ active: false }).control(shell, "status").status, 3, "status exit while inactive");
    });
}

// ---------------------------------------------------------------------------
// Captured scripts (need scripts/run-tests.mjs)
// ---------------------------------------------------------------------------

function captured(name) {
    const file = path.join(captureDir, `capture-${name}.sh`);
    if (!captureDir || !existsSync(file)) {
        return "";
    }
    return readFileSync(file, "utf8");
}

const prepareTun = captured("prepare-tun");
const prepareBypass = captured("prepare-bypass");
const prepareSocks = captured("prepare-socks");
const tunnelLog = captured("tunnel-log");
const haveCaptures = !!(prepareTun && prepareBypass && prepareSocks && tunnelLog);

const PREPARE_TOOLS = ["awk", "sort", "head", "wc", "tr", "cut"];
const ONE_ROUTE = "default via 192.168.0.1 dev eth0 proto dhcp src 192.168.0.10 metric 100";
const socketOf = box => path.join(box.home, ".local", "share", "adguardvpn-cli", "vpn.socket");

function prepareSandbox(routes) {
    const box = sandbox({ tools: PREPARE_TOOLS });
    box.fake("sleep");
    if (routes !== null) {
        const lines = (routes || [ONE_ROUTE]).map(line => `echo '${line}'`).join("\n");
        box.fake("ip", `${lines}\nexit 0`);
    }
    return box;
}

if (haveCaptures) {
    for (const shell of shells) {
        const tag = `[${path.basename(shell)}] preflight`;

        test(`${tag}: no socket and one default route is clean`, () => {
            const box = prepareSandbox();
            const result = box.run(shell, prepareTun, ["adguardvpn-cli"]);
            eq([result.stdout, result.status], ["clean", 0], "result");
            eq(box.called("ip"), ["-o", "route", "show", "to", "default"], "ip arguments");
        });

        test(`${tag}: two default routes on the lowest metric block TUN`, () => {
            const sameMetric = prepareSandbox([ONE_ROUTE, "default via 10.0.0.1 dev wlan0 proto dhcp metric 100"]);
            eq([sameMetric.run(shell, prepareTun, ["cli"]).stdout, sameMetric.run(shell, prepareTun, ["cli"]).status], ["multi-default", 44], "same metric");

            const noMetric = prepareSandbox(["default via 192.168.0.1 dev eth0", "default via 10.0.0.1 dev wlan0"]);
            eq(noMetric.run(shell, prepareTun, ["cli"]).status, 44, "implicit metric 0 on both");
        });

        test(`${tag}: fallback routes and virtual interfaces are not conflicts`, () => {
            const fallback = prepareSandbox([ONE_ROUTE, "default via 10.0.0.1 dev wlan0 proto dhcp metric 600"]);
            eq(fallback.run(shell, prepareTun, ["cli"]).stdout, "clean", "higher metric is a fallback");

            for (const iface of ["docker0", "veth12ab", "br-3f2a", "virbr0", "dummy0", "lo"]) {
                const virtual = prepareSandbox([ONE_ROUTE, `default via 172.17.0.1 dev ${iface} metric 100`]);
                eq(virtual.run(shell, prepareTun, ["cli"]).stdout, "clean", `${iface} is ignored`);
            }
        });

        test(`${tag}: the route check is skipped without ip, with the bypass, and in SOCKS mode`, () => {
            const conflict = [ONE_ROUTE, "default via 10.0.0.1 dev wlan0 proto dhcp metric 100"];
            eq(prepareSandbox(null).run(shell, prepareTun, ["cli"]).stdout, "clean", "no ip tool");

            const bypass = prepareSandbox(conflict);
            eq(bypass.run(shell, prepareBypass, ["cli"]).stdout, "clean", "bypass setting");
            eq(bypass.called("ip"), null, "ip not even called with the bypass");

            const socks = prepareSandbox(conflict);
            eq(socks.run(shell, prepareSocks, ["cli"]).stdout, "clean", "SOCKS mode");
            eq(socks.called("ip"), null, "ip not even called in SOCKS mode");
        });

        test(`${tag}: a socket still in use is reported as busy`, async () => {
            const byLsof = prepareSandbox().fake("adguardvpn-cli").fake("lsof", "exit 0");
            await withSocket(socketOf(byLsof), () => {
                const result = byLsof.run(shell, prepareTun, ["adguardvpn-cli"]);
                eq([result.stdout, result.status], ["busy", 42], "lsof sees a holder");
                eq(byLsof.called("adguardvpn-cli"), ["disconnect"], "CLI asked to disconnect first");
                eq(byLsof.called("lsof"), ["-nP", socketOf(byLsof)], "lsof arguments");
                eq(byLsof.called("sleep"), ["1"], "waits for the CLI to settle");
            });

            const byFuser = prepareSandbox().fake("adguardvpn-cli").fake("lsof", "exit 1").fake("fuser", "exit 0");
            await withSocket(socketOf(byFuser), () => {
                const result = byFuser.run(shell, prepareTun, ["adguardvpn-cli"]);
                eq([result.stdout, result.status], ["busy", 42], "fuser sees a holder");
            });
        });

        test(`${tag}: an orphan socket is removed`, async () => {
            const box = prepareSandbox().real("rm").fake("adguardvpn-cli", "exit 1").fake("lsof", "exit 1").fake("fuser", "exit 1");
            await withSocket(socketOf(box), () => {
                const result = box.run(shell, prepareTun, ["adguardvpn-cli"]);
                eq([result.stdout, result.status], ["cleaned", 0], "result (a failing disconnect is tolerated)");
                ok(!existsSync(socketOf(box)), "socket removed");
            });

            const noCli = prepareSandbox().real("rm");
            await withSocket(socketOf(noCli), () => {
                eq(noCli.run(shell, prepareTun, [""]).stdout, "cleaned", "works without a CLI path and without lsof/fuser");
                eq(noCli.called("sleep"), null, "no CLI: no settle wait");
            });
        });

        test(`${tag}: a socket that cannot be removed is reported as stale`, async () => {
            const box = prepareSandbox().fake("adguardvpn-cli").fake("rm", "exit 1");
            await withSocket(socketOf(box), () => {
                const result = box.run(shell, prepareTun, ["adguardvpn-cli"]);
                eq([result.stdout, result.status], ["stale", 43], "result");
            });
        });

        test(`${tag}: HOME falls back to the passwd entry`, async () => {
            const box = prepareSandbox().fake("adguardvpn-cli").fake("lsof", "exit 0").fake("id", "echo 4242");
            box.fake("getent", `echo "user:x:4242:4242::${box.home}:/bin/sh"`);
            await withSocket(socketOf(box), () => {
                const result = box.run(shell, prepareTun, ["adguardvpn-cli"], { HOME: "" });
                eq([result.stdout, result.status], ["busy", 42], "socket found through getent");
                eq(box.called("getent"), ["passwd", "4242"], "getent arguments");
            });
        });
    }

    const LOG_LOCATIONS = [
        [".local", "share", "adguardvpn-cli", "tunnel.log"],
        [".local", "state", "adguardvpn-cli", "tunnel.log"],
        [".cache", "adguardvpn-cli", "tunnel.log"],
        [".cache", "adguardvpn", "tunnel.log"]
    ];

    function logSandbox(location = LOG_LOCATIONS[0]) {
        const box = sandbox();
        box.real("sleep");
        if (location) {
            box.logFile = path.join(box.home, ...location);
            mkdirSync(path.dirname(box.logFile), { recursive: true });
            writeFileSync(box.logFile, "tunnel line\n");
        }
        return box;
    }

    // A terminal blocks until its window closes: the fake stays alive briefly.
    const LIVE_WINDOW = "exec sleep 1";

    for (const shell of shells) {
        const tag = `[${path.basename(shell)}] tunnel log`;

        test(`${tag}: a missing log exits 44`, () => {
            const box = logSandbox(null).fake("xdg-open");
            const result = box.run(shell, tunnelLog);
            eq([result.stdout, result.status], ["", 44], "result");
            eq(box.called("xdg-open"), null, "nothing opened");
        });

        test(`${tag}: every known log location is found`, () => {
            for (const location of LOG_LOCATIONS) {
                const box = logSandbox(location).fake("xdg-open");
                eq(box.run(shell, tunnelLog).status, 0, `exit for ${location.join("/")}`);
                eq(box.called("xdg-open"), [box.logFile], `target for ${location.join("/")}`);
            }
        });

        test(`${tag}: kitty opens a window with the localized title`, () => {
            const box = logSandbox().fake("kitty", LIVE_WINDOW);
            eq(box.run(shell, tunnelLog).status, 0, "exit");
            const argv = box.called("kitty");
            eq(argv.slice(0, 4), ["--title", "AdGuard VPN Log", "sh", "-lc"], "kitty arguments");
            eq(argv[argv.length - 1], box.logFile, "log path is the last argument");
            ok(argv.join("\n").includes("tail -n 200 -f"), "runs tail");
        });

        test(`${tag}: kitty remote control is preferred when available`, () => {
            const box = logSandbox().fake("kitty", "exit 0");
            eq(box.run(shell, tunnelLog, [], { KITTY_LISTEN_ON: "unix:/tmp/kitty" }).status, 0, "exit");
            eq(box.called("kitty").slice(0, 3), ["@", "launch", "--type=window"], "remote control call");

            const fallback = logSandbox().fake("kitty", `[ "$1" = "@" ] && exit 1\n${LIVE_WINDOW}`);
            eq(fallback.run(shell, tunnelLog, [], { KITTY_LISTEN_ON: "unix:/tmp/kitty" }).status, 0, "exit after remote control fails");
            ok(fallback.called("kitty").includes("--title"), "fell back to a new kitty window");
        });

        test(`${tag}: every other terminal and opener is tried in turn`, () => {
            const openers = {
                "x-terminal-emulator": LIVE_WINDOW,
                "gnome-terminal": "exit 0",
                "konsole": LIVE_WINDOW,
                "alacritty": LIVE_WINDOW,
                "wezterm": LIVE_WINDOW,
                "xfce4-terminal": LIVE_WINDOW,
                "mate-terminal": LIVE_WINDOW,
                "lxterminal": LIVE_WINDOW,
                "terminator": LIVE_WINDOW,
                "xdg-open": "exit 0",
                "gio": "exit 0",
                "code": "exit 0"
            };
            for (const [opener, body] of Object.entries(openers)) {
                const box = logSandbox().fake(opener, body);
                eq(box.run(shell, tunnelLog).status, 0, `exit with only ${opener}`);
                ok(box.called(opener).join("\n").includes(box.logFile), `${opener} received the log path`);
            }
        });

        test(`${tag}: a terminal that dies at once falls through to the next opener`, () => {
            const box = logSandbox().fake("kitty", "exit 1").fake("konsole", "exit 1").fake("xdg-open", "exit 0");
            const result = box.run(shell, tunnelLog);
            eq(result.status, 0, "exit");
            eq(box.called("xdg-open"), [box.logFile], "xdg-open used");
            ok(result.stdout.startsWith("DBG:kitty_failed "), "kitty failure leaves a debug line");
        });

        test(`${tag}: with no way to open it, exits 45 with the manual command`, () => {
            const box = logSandbox();
            const result = box.run(shell, tunnelLog, [], { WAYLAND_DISPLAY: "wayland-1", XDG_SESSION_TYPE: "wayland" });
            eq(result.status, 45, "exit");
            eq(result.stdout.split("\n"), [box.logFile, `tail -n 200 -f '${box.logFile}'`, "DBG:display= wayland=wayland-1 xdg=wayland"], "stdout contract");
        });

        test(`${tag}: the viewer command prints the header and follows the log`, () => {
            const box = logSandbox().fake("xfce4-terminal", LIVE_WINDOW).fake("konsole", LIVE_WINDOW);
            box.run(shell, tunnelLog);
            // konsole gets: -e sh -lc <command> sh <log>
            const argv = box.called("konsole");
            const viewer = argv.slice(3, argv.length - 2).join("\n");
            const view = sandbox().fake("tail", `echo "TAIL $*"`);
            const result = view.run(shell, viewer, [box.logFile]);
            eq(result.stdout.split("\n"), [`AdGuard VPN Log: ${box.logFile}`, "Press Ctrl+C to exit.", "", `TAIL -n 200 -f ${box.logFile}`, ""], "viewer output");
        });
    }
}

// ---------------------------------------------------------------------------
// Report
// ---------------------------------------------------------------------------

for (const { name, fn } of tests) {
    try {
        await fn();
        passed += 1;
    } catch (error) {
        failures.push({ name, message: error.message });
    }
}

rmSync(workRoot, { recursive: true, force: true });

if (failures.length) {
    console.error(`❌ ${failures.length} shell test(s) failed, ${passed} passed:`);
    for (const failure of failures) {
        console.error(`  - ${failure.name}: ${failure.message}`);
    }
    process.exit(1);
}

if (captureDir && !haveCaptures) {
    console.error("❌ The QML run did not capture the Service's shell scripts; the preflight and tunnel-log tests could not run.");
    process.exit(1);
}

console.log(`✅ All ${passed} shell tests passed (shells: ${shells.map(shell => path.basename(shell)).join(", ")})`);
if (!haveCaptures) {
    console.log("ℹ️ Only the systemd helper was tested. Run `node scripts/run-tests.mjs` to also test the scripts generated by the Service.");
}
