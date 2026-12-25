# Optional: keep data in SQLite

For data that must be there after a restart. SQLite is a library, not a server: the data is one file, and there is nothing to run or to set up. It carries most products with one server a long way. Choose another database when several servers must write at once, or when the data does not fit on one disk.

| Part | What it is |
|---|---|
| `db` | One SQLite file: statements, transactions, steps that change the tables, backups. Its `README.md` is the guide, whose examples run as tests. |
| `notes`, `notes-fake`, `notes-live` | An example store to copy: what it can do, a version in memory for development and tests, and the real one in SQLite. Both pass the same cases. |

## Add it to your project

After `scripts/init.sh`. The program needs the library `libsqlite3.so.0` where it is built and where it runs (`sqlite-libs` on Fedora and Amazon Linux, `libsqlite3-0` on Debian and Ubuntu), version 3.37 or newer.

```bash
cp -r extras/storage/components/* components/
for lib in bordeaux-threads cl-sqlite; do
  grep -qx "ql $lib" qlfile || echo "ql $lib" >> qlfile
done
qlot install
```

1. Add `"<top>.db"` and `"<top>.notes-fake"` to `:depends-on` in `development/<top>.development.asd`.
2. Add `"<top>.notes-live"` to `:depends-on` of the project that is deployed, such as `projects/server/`. `scripts/poly check` reports a project that ships the fake.
3. `scripts/check.sh <top>.db`, and the same for the three others.

Then read `components/db/README.md`. When your first own store works, delete the three `notes` folders and their lines.

With `extras/deploy-ec2/`: add `sqlite-libs` to the second `dnf install` in `build.Containerfile`, run `dnf install -y sqlite-libs` on the server (in `bootstrap.sh`), and keep the file under `/var/lib/<app>/`, the only folder the program may write to.
