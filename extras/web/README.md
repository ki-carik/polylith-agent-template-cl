# Optional: a web server

A small base that serves pages, files and JSON, and the project that builds it into one program. Use it when your product has a page in the browser or an address that other programs call. It is plain Lisp over Hunchentoot, runs on SBCL and ECL, and needs no build step for its JS and CSS.

What it does for you: handlers are plain functions, so tests need no port; bodies have a limit in size and time; errors go to the log and not to the user; every answer has safe headers; the files of `static/` are inside the program; `kill` and Ctrl-C end it in order.

What it does not do: sign-in, sessions, uploads (`multipart/form-data`), WebSockets, HTTPS. HTTPS is the work of a proxy in front of it, as in `extras/deploy-ec2/`.

## Add it to your project

After `scripts/init.sh`:

```bash
[ -d components/settings ] || cp -r extras/settings components/settings
cp -r extras/web/bases/web bases/ && cp -r extras/web/projects/server projects/
for lib in bordeaux-threads com.inuoe.jzon flexi-streams hunchentoot usocket; do
  grep -qx "ql ${lib#com.inuoe.}" qlfile || echo "ql ${lib#com.inuoe.}" >> qlfile
done
qlot install
sed -i -e 's/^SERVER=.*/SERVER="server"/' -e 's/^SETTINGS=(HOST=localhost)/SETTINGS=(HOST=localhost DEVELOPMENT=true)/' scripts/serve.sh
```

1. Add `"<top>.settings"` and `"<top>.web"` to `:depends-on` in `development/<top>.development.asd`, and `"server"` to `:projects` in `workspace.sexp`.
2. `scripts/check.sh <top>.web` must say `ok`.
3. `scripts/serve.sh`, then open http://localhost:8080.

Then read `bases/web/README.md`, the guide to pages and JSON, and `components/settings/README.md`, the guide to settings. Their examples run as tests. For data that stays, add `extras/storage/`.
