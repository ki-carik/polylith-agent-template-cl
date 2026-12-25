# Data in SQLite: how to use it

`db` handles one SQLite file: statements, transactions, the steps that change its tables, and backups. Your data gets a **store**: a component that says in words of your product what can be done (`notes:add`, `notes:find-note`), with all its SQL in one place behind it.

In the examples `db:` is `{{top_ns}}.db.ifc`, and `;; =>` shows what the line above it returns. `test/guide-test.lisp` runs them all.

| I want to | Read |
|---|---|
| read and write | Statements |
| have two writes count together | Transactions |
| make or change a table | Steps |
| keep a new kind of data | A store of your own |
| open it when the program starts | In the program |
| copy it, or bring it back | Backups |
| know why it fails | What goes wrong, and why |

## Statements

```lisp
(defparameter *db* (db:open-database ":memory:"))

(db:query *db* "CREATE TABLE pens (id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE,
                                   size INTEGER) STRICT")
```

`":memory:"` is an empty database that is gone when it is closed: right for tests. Else give the name of a file; it and its folder are made when they are missing.

```lisp
(db:query *db* "INSERT INTO pens (name, size) VALUES (?, ?) RETURNING id" "Red" 3)
;; => ((1))
(db:query *db* "INSERT INTO pens (name, size) VALUES (?, ?) RETURNING id" "Blue" nil)
;; => ((2))
(db:query *db* "SELECT name, size FROM pens WHERE size > ? OR size IS NULL ORDER BY name" 2)
;; => (("Blue" NIL) ("Red" 3))
(db:query *db* "SELECT name FROM pens WHERE id = ?" 9)
;; => NIL
(db:execute *db* "UPDATE pens SET size = ? WHERE name = ?" 5 "Red")
;; => 1
```

| Function | Returns |
|---|---|
| `(db:query db sql value...)` | the rows, each a list |
| `(db:execute db sql value...)` | how many rows an `INSERT`, `UPDATE` or `DELETE` changed: 0 often means "not there" |

**Every value goes in by a `?`**, never into the text of the SQL, not even one you trust. A name from a user that is put into the text can end the statement and start another one.

| Lisp | SQLite |
|---|---|
| string, integer up to 64 bits, `double-float`, octets | `TEXT`, `INTEGER`, `REAL`, `BLOB` |
| `NIL` | `NULL` |

Everything else is refused: write `1` and `0` for yes and no, a word for a keyword, and a time as an integer, `(get-universal-time)`. In SQL nothing is `= NULL`: write `IS NULL`.

Say the rules of the data in the table: `STRICT` (else SQLite keeps a text in a number column), `NOT NULL`, `UNIQUE`, `CHECK`, `REFERENCES`. The database holds to them whatever the code forgets, also when two requests come at once.

## When the database says no

```lisp
(handler-case (db:query *db* "INSERT INTO pens (name) VALUES (?)" "Red")
  (db:constraint-violation (condition) (db:constraint-violation-kind condition)))
;; => :unique
```

The kind is `:unique`, `:foreign-key`, `:not-null` or `:check`. **Do not look first and write then**: another request can come between. Write, and handle `:unique`. All other faults are a `db:database-error`. No message holds a stored value, so all of them may go to a log.

## Transactions

What must happen together goes into one:

```lisp
(ignore-errors
 (db:with-transaction (*db*)
   (db:execute *db* "UPDATE pens SET size = 0 WHERE name = 'Red'")
   (error "something went wrong here")))

(db:query *db* "SELECT size FROM pens WHERE name = 'Red'")
;; => ((5))
```

It counts when the end is reached, and is undone when it is left in another way. Read inside it what you decide by. Other threads wait until it ends, so **keep it short**: no mail, no call to another service and no waiting inside. One inside another is part of the outer one, so let an error in it go out of the outer one too.

## Steps

The tables of a file that is in use must change without losing what is in it. So a store has a list of steps, and `db:migrate` runs those that this file has not had:

```lisp
(defparameter *steps*
  '("CREATE TABLE cups (id INTEGER PRIMARY KEY, name TEXT NOT NULL) STRICT"))

(db:migrate *db* "cups" *steps*)
;; => 1
(db:migrate *db* "cups" *steps*)
;; => 0
```

Later the cups get a colour: add a step **at the end**. One step may be a list of statements.

```lisp
(defparameter *more-steps*
  (append *steps*
          '(("ALTER TABLE cups ADD COLUMN color TEXT NOT NULL DEFAULT 'white'"
             "CREATE INDEX cups_by_color ON cups (color)"))))

(db:migrate *db* "cups" *more-steps*)
;; => 1
```

- **Never change or remove a step that a real file has had**: that file would not get the change. Before that, while only your own computer had it, change it and delete your file.
- A step that fails leaves nothing behind, and the program does not start.
- An older program refuses a file with more steps than it knows. So before you go back to an older version, bring back the backup that was made with it.
- `ALTER TABLE` cannot do everything. To change a rule of a column, make a new table, copy with `INSERT INTO new SELECT ... FROM old`, drop the old one and rename the new one, all in one step.

## A store of your own

Copy the three `notes` components and rename them. What belongs where:

| Component | Holds |
|---|---|
| `notes` | The generic functions with their words, the struct, the conditions (`title-taken`), and in `:before` methods the checks of what is to be stored. No SQL. `test/cases.lisp` says what every store must do. |
| `notes-fake` | The same in memory, with a lock. Development and the tests of other bricks use it: quick, and empty each time. |
| `notes-live` | The SQL, the steps, and conditions of the database turned into those of `notes`. |

1. Write a case in `cases.lisp` and see it fail in both: `scripts/check.sh <top>.notes-fake`, then `<top>.notes-live`.
2. Write it in both.

Other bricks depend on `<top>.notes` only, and call `(notes:add notes:*store* title text)`. Which of the two answers is decided by what is loaded: `development/` has the fake, a deployed project the live one.

**Do you need the fake?** Not always. When only one or two bricks use the data, make it a single component that opens `":memory:"` in its tests. The fake is worth its lines when many tests need the data, or when a second kind of store may come.

**One store for what changes together.** A transaction cannot reach over two stores. If an order and its stock must change together, they are one store.

## In the program

Only `main` knows where the file is. With `extras/settings/`, a row in the table:

```cl
(:database :env "DATABASE" :type :text :default "data/notes.db" :about "the file with the notes")
```

and in the base, before the server starts and after it stopped:

```cl
(notes:open-store notes:*store* (settings:setting settings :database))
...
(notes:close-store notes:*store*)
```

The same lines work with the fake, which does not use the path. `data/` is in `.gitignore`. On a server, give the full path of a folder that stays when a new version is installed.

## Backups

`(db:backup db "/var/backups/notes-2026-12-25.db")` writes a whole copy while others go on working. The file must not exist yet. The copy is a database like any other: to bring it back, stop the program and put it in the place of the file; remove the old `-wal` and `-shm` files beside it.

**Do not copy the file itself** while the program runs: the newest writes are in the `-wal` file, and the copy may be broken. Keep copies on another computer, and try once whether you can bring one back.

## How much it can take

One connection does one thing at a time, which is seldom what is slow. Measured with the notes on a desktop computer with an SSD:

| | SBCL | ECL |
|---|---|---|
| find one by its id | 0.03 ms | 0.2 ms |
| read 2000 | 2 ms | 200 ms |
| write one | 5 ms | 6 ms |

- **A write waits until the disk has it**, so that it is there even after a power cut. Many writes at once, such as an import, go into one transaction: they wait once.
- **Read what is shown, not everything**: `LIMIT ?` with `WHERE id < ?` for the next page.
- Still slow? Look for a missing index with `EXPLAIN QUERY PLAN`, then for a long transaction.

## What goes wrong, and why

- **`SQLite refused a statement: busy`.** Another program holds the file for more than 5 seconds: a second copy of yours, or a tool with an open transaction.
- **`The database ... cannot be opened, made or read`.** The folder may not be written to, the disk is full, or the file is something else.
- **A removed note's id comes back.** SQLite gives the highest free one, so an old link shows a new row. `INTEGER PRIMARY KEY AUTOINCREMENT` never does.
- **`"Red"` and `"red"` are two names.** To make them one, declare the column `COLLATE NOCASE`. That knows only the letters A to Z.
- **It works with the fake and fails with the real one.** A case is missing in `cases.lisp`. Write it, so that it fails, before you repair it.
- **The program does not start on the server: `Unable to load any of the alternatives: ("libsqlite3.so.0" ...)`.** `libsqlite3.so.0` is not installed there.
- **`bare references to struct types are deprecated`.** ECL prints this when the library is loaded, also at each start of the program. It does no harm.
- **`near "STRICT": syntax error`.** SQLite is older than 3.37; `RETURNING` needs 3.35.

At the end of the program, or of these examples:

```lisp
(db:close-database *db*)
```
