# The web base: how to use it

A handler is a function from a request to an answer. A route says which handler answers which address. That is all a page needs, and a test calls it without a server.

In the examples, `web:` is this base's package, `{{top_ns}}.web.core`, and `;; =>` shows what the line above it returns. `test/guide-test.lisp` runs them all, so change an example here and the tests check it.

| I want to | Read |
|---|---|
| add a page | Your first route |
| show a text that a user wrote | HTML |
| take data from a page or a program | JSON in and out |
| say no: not found, not allowed, wrong data | Refusing |
| add a picture, a script or a style | Files |
| test it | Tests |
| run it, set its port, put it on a server | Run it |
| know why it fails | What goes wrong, and why |

## Your first route

```lisp
(defun note (request id)
  (declare (ignore request))
  (web:text 200 (format nil "Note ~a" id)))

(defparameter *routes*
  '((:get "/notes/:id" note)))

(web:respond '(:method :get :path "/notes/7") *routes*)
```

`web:respond` gives the answer as a list: the status, the headers, the body.

```lisp
(third (web:respond '(:method :get :path "/notes/7") *routes*))
;; => "Note 7"
(first (web:respond '(:method :get :path "/elsewhere") *routes*))
;; => 404
(first (web:respond '(:method :delete :path "/notes/7") *routes*))
;; => 405
```

The program's own routes are `*routes*` in `src/core.lisp`. To add one, write the test, the handler and the line in the table. What the handler does belongs in a component: add the component to `:depends-on` in the `.asd`, and let the handler read the request, call the component's `ifc` and make the answer.

| In a route | Fits | The handler gets |
|---|---|---|
| `"/notes"` | only that address; `/notes/` is another one | the request |
| `"/notes/:id"` | one part of any text | the request and that part, decoded |
| `"/files/*"` | all the rest; only at the end | the request and the rest as one text |

The first route that fits answers, so `"/notes/new"` stands before `"/notes/:id"`. A `:get` route answers `HEAD` too.

## What a request holds

| Key or function | Gives |
|---|---|
| `:method`, `:path`, `:query` | `:get`; the path and the query as they were sent |
| `(web:query-value request "q")` | the first `q` of the query, decoded, `""` when it is empty, or `NIL` |
| `(web:header request "user-agent")` | a header, by its name in small letters, or `NIL` |
| `(web:read-json request)` | the body as JSON, or a refusal |
| `:body` | the body as octets, or `NIL` |
| `:peer` | the IP address of the other side |

```lisp
(defun search-notes (request)
  (web:text 200 (or (web:query-value request "q") "everything")))

(third (web:respond '(:method :get :path "/search" :query "q=red+tea")
                    '((:get "/search" search-notes))))
;; => "red tea"
```

All of it comes from a stranger: check it before you use it.

## HTML

A page that is always the same is a file in `static/`, like `static/index.html`. For one that changes, make the text yourself and put **every value** through `web:escape`:

```lisp
(defun greeting (request)
  (web:html 200 (format nil "<!DOCTYPE html><title>Hi</title><p>Hi, ~a!"
                        (web:escape (or (web:query-value request "name") "you")))))

(third (web:respond '(:method :get :path "/hi" :query "name=<script>")
                    '((:get "/hi" greeting))))
;; => "<!DOCTYPE html><title>Hi</title><p>Hi, &lt;script&gt;!"
```

Without `web:escape`, a link with a script in it would run that script in the browser of whoever opens it. As a second net, every answer allows only scripts and styles that come as files from your own site: `<script>…</script>` and `style="…"` inside a page do nothing.

## JSON in and out

Objects are hash tables with text keys, arrays are vectors, `false` is `NIL`, and `null` is `cl:null`. JSON may hold anything, so check its shape first:

```lisp
(defun add-note (request)
  (let* ((data (web:read-json request))
         (words (and (hash-table-p data) (gethash "words" data))))
    (unless (and (stringp words) (<= 1 (length words) 500))
      (web:refuse 422 "A note has 1 to 500 characters."))
    (web:json 201 (vector 1 words))))

(defun send (words)
  (web:respond (list :method :post :path "/notes"
                     :headers '(("content-type" . "application/json"))
                     :body (map '(vector (unsigned-byte 8)) #'char-code words))
               '((:post "/notes" add-note))))

(third (send "{\"words\": \"Buy tea\"}"))
;; => "[1,\"Buy tea\"]"
(third (send "{\"words\": 7}"))
;; => "A note has 1 to 500 characters."
(first (send "{\"words"))
;; => 400
```

In the browser: `fetch("/notes", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ words }) })`. `web:read-json` insists on that header: another site can make a browser send a form in your user's name, but not JSON.

## Refusing

`(web:refuse status message)` ends the request from anywhere below the handler. The user sees the message, so write it for them.

| Status | For |
|---|---|
| 400 | what was sent cannot be read |
| 401, 403 | not signed in; signed in, but not allowed |
| 404 | not there. Also for what they may not know is there |
| 409 | somebody changed it meanwhile |
| 422 | it can be read, but a value is wrong |
| 429 | too often |

Any other error in a handler is a fault of the program: the log gets a line with it, the user a 500 that tells nothing. So turn the conditions of a component that a user can cause into a refusal, in the handler. What an error says goes to the log: never put a password or key into one.

## Files

Put them into `static/`: `static/js/app.js` is at `/static/js/app.js`. They are read when the program is compiled and are inside it, so a server needs only the program, and nobody can reach another file. A type that is missing in `*content-types*` (`src/static.lisp`) is only downloaded, not shown: add it there.

Browsers ask for each file again every time (`Cache-Control: no-cache`), so nobody sees an old one after an update. For many or large files, put a version into the address (`/static/3/js/app.js`) and answer those with `max-age=31536000`.

An answer may be made by hand, for another type or header:

```lisp
(defun as-table (request)
  (declare (ignore request))
  (list 200 '(("Content-Type" . "text/csv") ("Content-Disposition" . "attachment"))
        "name,age"))

(third (web:respond '(:method :get :path "/t") '((:get "/t" as-table))))
;; => "name,age"
```

To send the browser elsewhere: `(list 303 '(("Location" . "/notes")) "")`. Send it only to addresses of your own.

## Tests

- **A handler**: call `web:respond` with a request and your routes, as above. This is where nearly all tests belong: they are quick and need no port. `test/http-test.lisp` has a small helper, `ask`.
- **The server**: `test/server-test.lisp` starts one on a free port (`:port 0`) and talks to it over a socket. Add to it only what is about the wire: sizes, headers, closing.
- **What people see**: `docs/browser-testing.md`.

## Run it

`scripts/serve.sh` builds it when a source is newer and runs it at http://localhost:8080. At the REPL, `(defparameter *server* (web:start :port 8080))` and `(web:stop *server*)`; a handler or route that you compile again counts at the next request, a file in `static/` when `src/static.lisp` is compiled again.

| Setting | Means | Without it |
|---|---|---|
| `PORT` | the port, 1 to 65535 | 8080 |
| `HOST` | the address it listens at | `localhost`: only this computer reaches it |
| `DEVELOPMENT` | settings only for tests are allowed; never on a real server | `false` |

Add your own to the table in `components/settings/src/table.lisp`; `components/settings/README.md` is the guide. `run` in `src/core.lisp` takes them and hands the values on.

`kill` and Ctrl-C end it: no new requests, up to 5 seconds for those that run, exit code 0. With ECL, `kill` ends it at once.

**On a server, keep `HOST` at `localhost` and put a proxy in front** (Caddy in `extras/deploy-ec2/`): it does HTTPS and limits the size of headers, which this base does not. Point its health check at `/health`.

The limits are at the top of `src/server.lisp`:

| Limit | Set to | Change it |
|---|---|---|
| `*max-body*` | 1 MB | Lower when you only take small JSON. Each request that runs can hold this much. |
| `*body-seconds*` | 30 | Higher when people with slow phones send much. |
| `*wait-seconds*` | 10 without a sign from the other side | Rarely. |
| `*max-threads*` | 100 requests at once | Lower when each uses much memory. 20 more wait, the others get a 503. |

**On ECL** a body is read much more slowly: 1 MB took some three seconds. Lower `*max-body*` there, or use SBCL when people send much.

## What goes wrong, and why

- **My page has no style, or a script does nothing.** It is written inside the page. Move it to a file in `static/`. The browser's console says "Content Security Policy".
- **A picture or font from another site is missing.** The same rule. Copy it into `static/`, or add that one site to `Content-Security-Policy` in `src/http.lisp`.
- **415 for a POST.** The header `Content-Type: application/json` is missing.
- **404 for an address that is there.** `/notes/` is not `/notes`. Or an earlier route fits and refused.
- **Everybody has the address 127.0.0.1.** Behind a proxy, `:peer` is the proxy. Then, and only then, take what the proxy added last to `X-Forwarded-For`; what stands before it, anybody can write:

```lisp
(defun client-address (request)
  (let ((sent (or (web:header request "x-forwarded-for") "")))
    (string-trim " " (subseq sent (1+ (or (position #\, sent :from-end t) -1))))))

(client-address '(:headers (("x-forwarded-for" . "1.2.3.4, 198.51.100.7"))))
;; => "198.51.100.7"
```

- **"Another program uses this PORT already."** Often an older start of this one: `ss -ltnp` shows it. Or take another: `PORT=8090`.
- **Requests hang, then get a 503.** All threads are busy, mostly waiting for another service. Give each such call a time limit, or do it in the background.
- **Do not use Hunchentoot's own `raw-post-data`, `post-parameters` or its handlers beside this.** It reads the whole body before it answers, into an array as large as the request says it is: a few octets from a stranger can use up the memory. `src/server.lisp` reads the body itself, with a limit.
- **Every request opens a new connection.** On purpose: what is left of a refused body is never taken for the next request, and idle browsers hold no threads. The proxy in front keeps connections with browsers open.
