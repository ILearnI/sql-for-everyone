# Meters practice database (Project A4: Performance Clinic)

The database `meters` starts empty. You create the data yourself with one script that uses generate_series
(500,000 readings, nothing to download).

## Option 1 (recommended): Docker

1. Install Docker Desktop (Mac, Windows) or Docker Engine (Linux) and start it.
2. In a terminal in this folder run:

       docker compose up -d --wait
       docker compose exec db psql

3. At the `meters=#` prompt build the data (takes a few seconds):

       \i /work/meters_generate.sql

   Check: `SELECT count(*) FROM readings;` returns 500000.
   (`/work/meters_generate_small.sql` builds a smaller version with 100,000 readings.)
4. Start over (also removes the indexes you created): run `\i /work/meters_generate.sql` again,
   or `docker compose down -v` and start again.

## Option 2: a normal PostgreSQL installation

       createdb meters
       psql -d meters -f work/meters_generate.sql
