# Showtime practice database

This folder gives you the database used in Project A3 of the course "SQL for Everyone": the data of a live-events company
(concerts, theatre, comedy, sport, festivals) in two source systems, from which you build a small data warehouse.

* schema `crm`: `customers` (the customer export of the CRM system)
* schema `ticketing`: `venues`, `events`, `orders`, `tickets` (the export of the ticketing system)

The data is raw on purpose: dates are text in mixed formats, spellings differ, and the two systems do not share a key.

## Option 1 (recommended): Docker

1. Install Docker Desktop (Mac, Windows) or Docker Engine (Linux) and start it.
2. Open a terminal in this folder and run:

       docker compose up -d --wait

   The first start loads the data and takes a few seconds. The command returns when the database is ready.
3. Open psql:

       docker compose exec db psql

   You should see the `showtime=#` prompt. Try: `SELECT count(*) FROM ticketing.tickets;` (26943)
4. Leave psql with `\q`.

Handy commands:

| What | Command |
|---|---|
| Stop the database (keeps your data) | `docker compose stop` |
| Start it again | `docker compose start` |
| Start over with fresh data (deletes your changes) | `docker compose down -v` then `docker compose up -d --wait` |

Your own `.sql` files live in the `work` folder. Inside psql they are at `/work`, for example `\i /work/my_query.sql`.
The same data as CSV files (header row, comma separated) is in `work/exports`, at `/work/exports` inside psql, in case you want to
practise loading with `\copy`.

## Option 2: a normal PostgreSQL installation

1. Install PostgreSQL 17 (or newer) and make sure `psql` works.
2. Create the database and load the data:

       createdb showtime
       psql -d showtime -f init/01-showtime.sql

3. Copy `psqlrc` to your home folder as `.psqlrc` (on Windows: `%APPDATA%\postgresql\psqlrc.conf`).
4. Start with `psql -d showtime`.

The files in `work` are in this folder, so use their real path in `\copy` and `\i` commands.
