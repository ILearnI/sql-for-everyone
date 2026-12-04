# Marketplace practice database

This folder gives you the database used in the Portfolio Capstone "Marketplace Growth" of the course "SQL for Everyone": an online marketplace
with sellers, buyers, products, orders, reviews and website events (January 2024 to June 2026, about 310,000 rows).

## Option 1 (recommended): Docker

1. Install Docker Desktop (Mac, Windows) or Docker Engine (Linux) and start it.
2. Open a terminal in this folder and run:

       docker compose up -d --wait

   The first start loads the data and takes about 20 seconds. The command returns when the database is ready.
3. Open psql:

       docker compose exec db psql

   You should see the `marketplace=#` prompt. Try: `SELECT count(*) FROM orders;`
4. Leave psql with `\q`.

Handy commands:

| What | Command |
|---|---|
| Stop the database (keeps your data) | `docker compose stop` |
| Start it again | `docker compose start` |
| Start over with fresh data (deletes your changes) | `docker compose down -v` then `docker compose up -d --wait` |

Your own `.sql` files live in the `work` folder. Inside psql they are at `/work`, for example `\i /work/my_query.sql`.

## Option 2: a normal PostgreSQL installation

1. Install PostgreSQL 17 (or newer) and make sure `psql` works.
2. Create the database and load the data:

       createdb marketplace
       psql -d marketplace -f init/01-marketplace.sql

3. Copy `psqlrc` to your home folder as `.psqlrc` (on Windows: `%APPDATA%\postgresql\psqlrc.conf`).
4. Start with `psql -d marketplace`.
