# Real-Browser Checks (Headless Chromium + CDP)

Unit tests do not see layout, audio, WebGL, minification or touch bugs. In earlier projects a real-browser pass found clipped labels at 360px, music too quiet to hear on a phone, and broken asset paths after packaging — all with green unit tests. Run these checks for every batch that touches UI, and in every review of one.

## Start a browser

```bash
SCRATCH=<a private temp dir>          # never a shared /tmp path
rm -rf "$SCRATCH/profile"
chromium --headless=new --use-angle=gl --ignore-gpu-blocklist \
  --remote-debugging-port=0 --user-data-dir="$SCRATCH/profile" --no-first-run about:blank \
  > "$SCRATCH/chrome.log" 2>&1 &
for i in $(seq 30); do [ -f "$SCRATCH/profile/DevToolsActivePort" ] && break; sleep 0.5; done
PORT=$(head -1 "$SCRATCH/profile/DevToolsActivePort"); WSPATH=$(sed -n 2p "$SCRATCH/profile/DevToolsActivePort")
node my-check.mjs "ws://127.0.0.1:$PORT$WSPATH" http://localhost:3000/
```

- `--use-angle=gl --ignore-gpu-blocklist` is what gives headless Chromium a WebGL context on Linux; without it Three.js/WebGL code silently gets no canvas and is never exercised.
- Add `--autoplay-policy=no-user-gesture-required` only for audio-level measurements; otherwise unlock audio with a trusted click (`p.click`) like a user would.
- `--remote-debugging-port=0` picks a free port; read it from `DevToolsActivePort`. Never hardcode it.

## Drive it

`scripts/browser/cdp.mjs` has a dependency-free driver: `connect`, `openPage` (one isolated context per user, phone viewport + touch), `ev`, `click`/`tap` (trusted events), `clickText`, `goto`, `shot`, `layoutProblems`, `consoleErrors`, `close`, and `AUDIO_PROBE` (wraps `AudioContext` and measures output in dBFS).

Close each page before you open the next. Pages that stay open go on drawing: 30 animated ones took half as long again, and with heavy ones new pages and screenshots hung after about ten. Keep two open only to check that one person sees what another does.

```js
for (const width of [320, 360, 390, 430]) {
  const p = await openPage(cdp, { width, height: 800 });
  await p.goto(url);
  console.log(width, await p.layoutProblems('header *, button'), p.consoleErrors());
  await p.close();
}
```

`ev` gives the value of a script, also of a promise. When the script fails, `ev` throws, with the error of the page and the script, so that a check cannot pass by mistake; only a script without a value gives `undefined`. When the browser ends, all that waits for it throws `the browser is gone`, and `connect` throws `no browser at ws://...` when none is there: look into `chrome.log`.

```js
await p.ev('document.title');                  // 'My app'
await p.ev('fetch("/health").then((r) => r.status)');   // 200
await p.ev('document.querySelector("#no").value');      // throws: TypeError: Cannot read properties of null
```

After a change of the driver: `node --test scripts/browser/cdp-test.mjs` (no browser needed).

**Can the app be installed?** Pages are private windows, from which a browser installs nothing: there the answer is always `in-incognito`. Ask in the browser's own profile, with `isolated: false`:

```js
const p = await openPage(cdp, { isolated: false });
await p.goto(url);                                         // localhost or https
console.log((await p.send('Page.getInstallabilityErrors')).installabilityErrors);   // [] when it can
await p.close();
```

Such pages share cookies, storage and the service worker, also with later ones: use it only for this, and private windows for everything else. What it lists otherwise names the fault, such as `no-manifest` or `manifest-missing-suitable-icon`.

Check at least: **320x640, 360x800, 390x844, 430x932**, in every supported language, in each UI state (idle, during a timed event, with a sheet open). For each: `layoutProblems('header *, button')` is empty, no horizontal overflow (`document.documentElement.scrollWidth <= innerWidth`), `consoleErrors()` is empty, and look at the screenshots yourself (`montage a.png b.png -tile 1x sheet.png` makes one image to inspect).

Test the **release build** served the way production serves it (the project binary), not only a development server: packaging, path and caching bugs only show there. If CSS/HTML/JS lives inside the binary, rebuild it after every static file change before re-measuring.

## Stop it (do not skip)

`/usr/bin/chromium` is a wrapper that execs `/usr/lib/chromium/chromium ...`, so `pgrep -f "^chromium"` matches nothing and browsers are silently left running. Stop them by their unique profile path, and avoid matching your own shell:

```bash
pkill -f "user-data-dir=$SCRATCH/profil[e]"
pgrep -fc "user-data-dir=$SCRATCH/profil[e]"   # must print 0
```

Same for servers you started: kill them by PID or by a pattern that cannot match the shell running `pkill` (a `pkill -f "<the command you are running>"` kills your own shell).
