# Appexp practice database

This folder gives you the database used in the course "SQL for Everyone": Habitly, a habit-tracking mobile app: 25,000 users, 286,531 raw app events and one A/B test on the onboarding flow.
Used in Portfolio Capstone 2 (Product Experiments). The first start loads about 29 MB of data and takes 15-30 seconds.

## Option 1 (recommended): Docker

1. Install Docker Desktop (Mac, Windows) or Docker Engine (Linux) and start it.
2. Open a terminal in this folder and run:

       docker compose up -d --wait

   The first start loads the data and takes up to about 30 seconds. The command returns when the database is ready.
3. Open psql:

       docker compose exec db psql

   You should see the `appexp=#` prompt. Try: `SELECT count(*) FROM events;`
4. Leave psql with `\q`.

Handy commands:

| What | Command |
|---|---|
| Stop the database (keeps your data) | `docker compose stop` |
| Start it again | `docker compose start` |
| Start over with fresh data (deletes your changes) | `docker compose down -v` then `docker compose up -d --wait` |

Tables: `users`, `events`, `experiment_assignments`. Your own `.sql` files live in the `work` folder. Inside psql they are at `/work`,
for example `\i /work/my_query.sql`.

## Option 2: a normal PostgreSQL installation

1. Install PostgreSQL 17 (or newer) and make sure `psql` works.
2. Create the database and load the data:

       createdb appexp
       psql -d appexp -f init/01-appexp.sql

3. Copy `psqlrc` to your home folder as `.psqlrc` (on Windows: `%APPDATA%\postgresql\psqlrc.conf`).
4. Start with `psql -d appexp`.

The files in `work` are in this folder, so use their real path in `\copy` and `\i` commands.
