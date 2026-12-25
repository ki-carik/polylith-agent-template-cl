# Optional: fetch an address that someone else chose

A component for the rule "Outside addresses" in `AGENTS.md` Section 4. Use it when your **server** opens an address that a user, a visitor or another server gave it: a link preview, a picture from a link, a feed, a page to import.

It only reads (`GET`). To send something to an address a user gave you, such as a webhook, add a `POST` to `send-request` in this component, with tests, and keep all its checks.

You do not need it for a service you chose yourself, such as a mail or payment provider: its address is yours. That is an external service (`spec/polylith-guide.md` Section 7).

**Why it needs care.** Your server can reach what strangers cannot: itself, its database, the machines next to it, and at a cloud provider the address `169.254.169.254`, which hands out keys. Whoever chooses the address makes your server ask there for them. They can also answer without end, or so slowly that every thread waits for them.

## Add it to your project

After `scripts/init.sh`:

```bash
cp -r extras/fetch components/fetch
for lib in babel bordeaux-threads cl+ssl quri usocket flexi-streams; do
  grep -qx "ql $lib" qlfile || echo "ql $lib" >> qlfile
done
qlot install
```

Add `"<top>.fetch"` to `:depends-on` in `development/<top>.development.asd` and of each brick that uses it. Then `scripts/check.sh <top>.fetch`: the tests need no network. OpenSSL's library (`libssl`) must be installed where the program runs.

## Use it

```lisp
(handler-case (fetch:fetch "https://example.com/")     ; the octets of the page
  (fetch:fetch-refused (condition)
    (fetch:fetch-refused-reason condition)))           ; a text users may read
```

| Reason | When |
|---|---|
| `not a web address` | It cannot be read as one, or it holds a space, a line break or a letter that is not ASCII. |
| `only https addresses on the usual port are fetched` | `http`, `ftp`, `file`, or a port other than 443, also after a redirect. |
| `the host is unknown` | The name has no address, or the address is an IPv6 number in brackets. |
| `the host is not public` | At least one of its addresses is your own machine, a private network or a reserved one. |
| `the other side could not be reached` | No connection, a certificate that is not valid for that name, or an answer that is broken or cut off. |
| `the other side did not answer with a page` | Any status but 200, or a redirect that does not say where to. |
| `the answer is too big`, `it took too long`, `too many redirects` | A limit below was reached. |

What comes back is a stranger's text. Check it like any untrusted input: parse it with limits, and never show its HTML as it is.

## Which values to choose

They are at the top of `src/core.lisp`.

| Limit | Set to | Change it |
|---|---|---|
| `*max-octets*` | 1 MB for each answer, its headers included | Lower for JSON or a feed; higher for pictures, up to what you can hold in memory times the fetches at once. |
| `*max-seconds*` | 10 for the whole fetch, redirects included | Lower (3 to 5) when a person waits for it. |
| `*max-redirects*` | 3 | Rarely. |

**On ECL** reading is much slower: a page of 0.5 MB took 31 seconds, where SBCL needs less than 10. Raise `*max-seconds*` there, or fetch only small pages. Nothing is left open on either Lisp when a certificate is wrong.

**Fetches at once.** Each holds a thread until it ends, so 32 slow ones can stop a server with 32 threads. Fetch in a background job with a few workers, or let only a few in at a time and tell the others to try again. Limit also how often one person may ask.

## What goes wrong, and why

- **Checking only the text of the address.** `https://2130706433/` and `https://0x7f.1/` are 127.0.0.1, and any name can point to a private address. So the name is looked up first, and all its addresses are checked.
- **Letting an HTTP library connect by the name.** It looks the name up again, and the second answer can be a private address. So this connects to the address that was checked, and uses the name only for the certificate. `dexador` cannot do that: when a connection you gave it drops, it opens its own, by name.
- **Letting a library follow redirects.** A public address can redirect to a private one. Here each step is checked like the first.
- **A connection left open when the certificate is wrong.** `dexador` leaves it open for good (seen in version 20260101): strangers with a bad certificate can use up your server's files. `connect` closes it.
- **A limit only for each wait.** A server that sends one octet every few seconds never reaches it. `*max-seconds*` holds for the whole.
- **An error that leaves `bt2:with-timeout` on ECL.** Its timer stays, and interrupts the thread when the time is over, whatever it does by then. `within` catches the error inside and signals it again outside; do the same in your own code.
- **Looking up a name takes long.** On SBCL the time limit does not reach into the system's resolver. Set `RES_OPTIONS="timeout:2 attempts:1"` in the program's environment.
- **A proxy.** This uses none, whatever `HTTPS_PROXY` says: a proxy would look the name up itself, after the check.
- **A switch that allows private addresses for tests.** One day it is on in production. Tests give `fetch` their own `:resolve` and `:connect` instead, as `test/ifc-test.lisp` shows; no user input reaches these.
