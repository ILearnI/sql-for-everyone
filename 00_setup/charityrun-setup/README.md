# Charityrun practice database

This folder gives you the database used in the course "SQL for Everyone", Project A1 "Messy Data Rescue": the raw sign-up export
of a charity fun run (3,000 form submissions with duplicates, mixed date formats, misspelled countries and amounts stored as text),
plus two small reference tables (`countries`, `distance_options`).

## Option 1 (recommended): Docker

1. Install Docker Desktop (Mac, Windows) or Docker Engine (Linux) and start it.
2. Open a terminal in this folder and run:

       docker compose up -d --wait

   The first start loads the data and takes a few seconds. The command returns when the database is ready.
3. Open psql:

       docker compose exec db psql

   You should see the `charityrun=#` prompt. Try: `SELECT count(*) FROM signups_raw;` (3000 rows)
4. Leave psql with `\q`.

Handy commands:

| What | Command |
|---|---|
| Stop the database (keeps your data) | `docker compose stop` |
| Start it again | `docker compose start` |
| Start over with the raw data (deletes your changes) | `docker compose down -v` then `docker compose up -d --wait` |

Your own `.sql` files live in the `work` folder. Inside psql they are at `/work`, for example `\i /work/rescue.sql`.

## Option 2: a normal PostgreSQL installation

1. Install PostgreSQL 17 (or newer) and make sure `psql` works.
2. Create the database and load the data:

       createdb charityrun
       psql -d charityrun -f init/01-charityrun.sql

3. Copy `psqlrc` to your home folder as `.psqlrc` (on Windows: `%APPDATA%\postgresql\psqlrc.conf`).
4. Start with `psql -d charityrun`.
