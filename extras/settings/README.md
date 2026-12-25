# Settings: how to use them

What differs from one computer to the next (a port, a key, the place of a file) is a setting. It comes from the environment, is read **once**, when the program starts, and is checked then: a program with a wrong setting says so and does not start, instead of failing at night.

All of them are in one table, `src/table.lisp`. In the examples `settings:` is `{{top_ns}}.settings.ifc`, and `;; =>` shows what the line above it returns. `test/guide-test.lisp` runs them all.

**Is it a setting?** Yes, when it differs between computers, or is secret. No, when it is the same everywhere: then it is a `defparameter` next to the code that uses it. Every setting is one more thing that can be wrong.

## Add it to your project

After `scripts/init.sh` (with `extras/web`, its `README.md` does this):

```bash
[ -d components/settings ] || cp -r extras/settings components/settings
```

Add `"<top>.settings"` to `:depends-on` in `development/<top>.development.asd` and of your bases. Then `scripts/check.sh <top>.settings`. It uses no library.

## A setting, from start to end

One row in the table. Here is a table of its own, as an example:

```lisp
(defparameter *table*
  '((:port :env "PORT" :type (:number 1 65535) :default 8080
     :about "the port the server listens at")
    (:store :env "STORE" :type (:one-of "memory" "sqlite") :default :memory
     :about "where the data is kept")
    (:mail-key :env "MAIL_KEY" :type (:secret 20) :required t
     :about "the key of the mail service")
    (:no-sign-in :env "NO_SIGN_IN" :type :yes-no :default nil :test-only t
     :about "nobody has to sign in")
    (:development :env "DEVELOPMENT" :type :yes-no :default nil :test-only t
     :about "this is a computer to develop at")))
```

| In a row | Means |
|---|---|
| `:env` | the variable |
| `:type` | what it may be, below |
| `:default` | the value when it is not set or empty: a value (`8080`, `:memory`, `nil`), not a text |
| `:required t` | there is no sensible default: without it the program does not start |
| `:test-only t` | dangerous on a real server; see below |
| `:about` | what it does, for the person who sets it |

| Type | The environment has | You get |
|---|---|---|
| `:text` | any text | the text |
| `(:number 1 65535)` | a whole number, both ends included | a number |
| `:yes-no` | `true` or `false`, nothing else | `T` or `NIL` |
| `(:one-of "memory" "sqlite")` | one of these words | `:memory`, `:sqlite` |
| `(:secret 20)` | at least so many characters | a box; see Secrets |

Read them, and take one:

```lisp
(defparameter *settings*
  (settings:read-settings :table *table*
                          :environment '(("STORE" . "sqlite")
                                         ("MAIL_KEY" . "k3y-of-the-mail-service"))))

(settings:setting *settings* :port)
;; => 8080
(settings:setting *settings* :store)
;; => :sqlite
```

In your program it is `(settings:read-settings)`: without `:table` it takes the one of `src/table.lisp`, without `:environment` that of the program. A key that is not in the table is an error, so a typing mistake does not become a silent `NIL`.

**Only a base reads settings**, in its `main`, and hands the values on: `(mailer:start :key ...)`. A component that reads them itself cannot be tested with other values, and hides what it needs.

## When something is wrong

`settings:read-settings` signals `settings:wrong-settings`, with **all** problems at once. They name the variable, never its value:

```lisp
(handler-case (settings:read-settings :table *table*
                                      :environment '(("PORT" . "eighty") ("STORE" . "disk")))
  (settings:wrong-settings (condition)
    (settings:wrong-settings-problems condition)))
;; => ("PORT must be a number from 1 to 65535."
;;     "STORE must be one of memory, sqlite."
;;     "MAIL_KEY is missing. It must be 20 characters or more.")
```

Show these lines and end with exit code 1, as `main` of the web base does.

## Secrets

A secret is in a box that does not show what is inside. So a log line, an error message or the REPL cannot give it away by mistake:

```lisp
(princ-to-string (settings:setting *settings* :mail-key))
;; => "#<a secret>"
(settings:reveal (settings:setting *settings* :mail-key))
;; => "k3y-of-the-mail-service"
```

- Call `settings:reveal` where the text is needed, in the call of the service, and nowhere before.
- Compare what somebody sent with a secret by `ironclad:constant-time-equal` on octets, never with `string=`: how long `string=` takes tells how much was right.
- For a secret of your own (to sign cookies, say) ask for `(:secret 32)` and make it with `openssl rand -hex 32`.
- Never give a secret a `:default`: it would be in git, and be the same everywhere.

## What is only for tests

Some settings would be a hole on a real server: nobody has to sign in, mails are not sent, private addresses are allowed. Mark them `:test-only t`. They work only together with `DEVELOPMENT=true`:

```lisp
(handler-case (settings:read-settings :table *table*
                                      :environment '(("MAIL_KEY" . "k3y-of-the-mail-service")
                                                     ("NO_SIGN_IN" . "true")))
  (settings:wrong-settings (condition) (princ-to-string condition)))
;; => "NO_SIGN_IN is only for tests: it needs DEVELOPMENT=true."
```

At your own computer, set it in `scripts/serve.sh`: `SETTINGS=(HOST=localhost DEVELOPMENT=true NO_SIGN_IN=true)`. **Never set `DEVELOPMENT` on a server.** If somebody does, the log says so at each start:

```lisp
(settings:report (settings:read-settings :table *table*
                                         :environment '(("MAIL_KEY" . "k3y-of-the-mail-service")
                                                        ("DEVELOPMENT" . "true")))
                 :table *table*)
;; => ("WARNING: DEVELOPMENT is set: this is a computer to develop at. Never on a real server!"
;;     "Settings: MAIL_KEY=#<a secret>, DEVELOPMENT=true.")
```

The last line has what differs from the defaults. Look there first when a setting seems to do nothing: when it is missing in that line, its name is typed wrong (`PROT=8090`), or it did not reach the program.

## In tests

Give a component its values as arguments. For what reads settings itself, pass `:environment`, as above. Do not change the environment of the test's own process: other tests see it too.

## On a server

One line for each, `NAME=value`, in the file that starts the program; with `extras/deploy-ec2/` they are parameters in the Parameter Store, secrets as `SecureString`. Changed settings count after a restart.

## What goes wrong, and why

- **`X must be true or false`** for `yes`, `1` or `True`. On purpose: a program that takes `False` for "set, so yes" opens the very door that somebody wanted closed.
- **`X is missing`, but I set it.** It is empty, or it was set in a shell and not exported: `export X=...`, or `X=... scripts/serve.sh`.
- **A path in a `:text` is not found.** A relative one starts where the program was started. Write the full path on a server.
- **A new row has no effect at the REPL.** Compile `src/table.lisp` again and call `settings:read-settings` again.
- **`There is no setting :x`.** The table has no such key, or `setting` got the settings of another table.
