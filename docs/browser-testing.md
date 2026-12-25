# Real-Browser Checks (Headless Chromium + CDP)

Unit tests do not see layout, audio, WebGL, minification or touch bugs. In earlier projects a real-browser pass found clipped labels at 360px, music too quiet to hear on a phone, and broken asset paths after packaging — all with green unit tests. Run these checks for every batch that touches UI, and in every review of one.

## The whole check

Run the app with `scripts/serve.sh` (fill in the three values at its top the first time). In another terminal:

```bash
node scripts/browser/look.mjs / '/settings::button[aria-controls=menu]'
```

It starts its own browser, looks at every address at 320, 360, 390, 430 and 1280 px, with and without reduced motion, takes pictures into `target/look/`, says what is wrong, and takes its browser down again. After `::` comes what to click first, to look at an open menu or sheet.

| It says | What is wrong | What helps |
|---|---|---|
| `overflow` | the page is wider than the screen | let long words wrap; cut off what is only decoration |
| `clipped`, `unseen` | text is cut off, or something lies over it | give it room; wrap; look at the picture |
| `target`, `input` | a control under 44 by 44 px, or a field with letters under 16 px, into which phones zoom | padding; a larger font |
| `contrast` | letters too pale for what is behind them, also on a picture | a darker ink, or paper behind the words |
| `console` | an error in the console, or a file that did not load | mend the script; check the address |
| `other site` | the page asks another site for a file | serve the file yourself |
| `open` | the page, the click or the check did not work, or a signed-in look was led to another page | is the app running? does the selector match? has the session ended? |

- **Several languages**: `--langs=en,id`. The choice is a cookie, `locale`; `--cookie=NAME` for another name. If your app chooses otherwise, give one language and an address for each.
- **Pages behind a sign-in**: `--cookies=FILE`, a file with one `NAME=VALUE` in each line (`#` begins a comment). Sign in, copy the session's cookie into it, and look:

  ```bash
  # target/ is not in git. The file is as good as a password: only you may read it.
  mkdir -p target && install -m 600 /dev/null target/jar && install -m 600 /dev/null target/cookies
  # From curl, or by hand: your browser's developer tools show name and value (Application, Cookies).
  curl -s -o /dev/null -c target/jar --data-urlencode 'name=ani' --data-urlencode 'password=…' http://localhost:8080/signin
  awk -F '\t' 'NF >= 7 { print $6 "=" $7 }' target/jar > target/cookies
  node scripts/browser/look.mjs --cookies=target/cookies /account /settings
  ```

  The cookies go only to the site of `--base`, and no report shows them. A language among them is left out: `--langs` chooses it. A page that leads to another one is reported (`open`): else an ended session would have the sign-in page looked at in its place, and passed. Give the address where a page really is. For two people, run it twice with two files and two `--out` folders. If the app gives a new cookie at each request, use `cdp.mjs` and sign in there.
- **Another place**: `--base=http://localhost:3000`, or a whole address.
- **It takes long**: some 15 seconds for each address and language; `--widths=320,1280` while you work. `--jobs=1` on a busy computer.
- **What it does not judge**: words inside a picture file, text that CSS makes, what only hover or focus shows. Look at the pictures yourself all the same.

After a change of the tool: `node --test scripts/browser/look-test.mjs`, which puts each fault in on purpose (some three minutes; needs Chromium). The rest of this file is for what it does not check: sound, installing, what two people see.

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

`clickText` and `layoutProblems` read what a person sees of an element (`innerText`). A drawing (SVG) has none, so there it is `textContent`, which includes a `<title>`: `p.clickText('svg text', '^March$')` clicks a label in a chart.

`layoutProblems(selector)` gives one row for each element with a fault, and `[]` when there is none: `{ text, w, h, clipped, offscreen, small }`.

| Fault | Means |
|---|---|
| `clipped` | what is inside is wider than the element |
| `offscreen` | it goes past the left or right edge of the screen, also when a phone's browser widened the page to fit it |
| `small` | a button, link or input below 44x44 |

It looks only at what the selector names; `look.mjs` looks at the whole page. A page without `<meta name="viewport" content="width=device-width, initial-scale=1">` is laid out 980 wide on a phone, so nothing is `offscreen` there and everything is tiny: put that line in every page.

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
