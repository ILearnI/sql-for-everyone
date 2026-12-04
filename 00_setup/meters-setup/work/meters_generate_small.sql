-- Meters (SMALL variant, 100,000 readings): a smart-meter database for Project A4 "Performance Clinic" (SQL for Everyone).
-- ONE script, run it once:  \i /work/meters_generate.sql   (or paste it into the playground)
-- Creates 4 tables with generate_series + random(): customers 20,000, meters 25,000,
-- readings 100,000, alerts 20,000. Same data every run (setseed). Only primary keys, NO other index.
-- Re-running it drops and rebuilds everything (and removes the indexes you added).
DROP TABLE IF EXISTS alerts, readings, meters, customers CASCADE;
SELECT setseed(0.42);

CREATE TABLE customers (
  customer_id   int PRIMARY KEY,
  full_name     text NOT NULL,
  email         text NOT NULL,
  city          text NOT NULL,
  segment       text NOT NULL,          -- 'home' or 'business'
  joined_date   date NOT NULL
);
CREATE TABLE meters (
  meter_id       int PRIMARY KEY,
  customer_id    int NOT NULL REFERENCES customers,
  tariff         text NOT NULL,          -- standard, night, solar, business
  installed_date date NOT NULL,
  city           text NOT NULL,
  status         text NOT NULL           -- active, inactive, faulty
);
CREATE TABLE readings (
  reading_id   int PRIMARY KEY,
  meter_id     int NOT NULL REFERENCES meters,
  read_at      timestamp NOT NULL,
  kwh          numeric(8,3) NOT NULL,
  voltage      numeric(5,1) NOT NULL,
  power_factor numeric(4,3) NOT NULL,
  source       text NOT NULL,            -- gateway, mobile, manual
  quality      text NOT NULL             -- ok, estimated, error
);
CREATE TABLE alerts (
  alert_id    int PRIMARY KEY,
  meter_id    int NOT NULL REFERENCES meters,
  alert_type  text NOT NULL,             -- low_voltage, high_voltage, tamper, offline, spike
  severity    text NOT NULL,             -- low, medium, high
  raised_at   timestamp NOT NULL,
  resolved    boolean NOT NULL
);

-- customers: 20,000 (cities are skewed: the first ones are big)
INSERT INTO customers
SELECT g,
  (ARRAY['Anna','Ben','Carla','David','Emma','Felix','Grace','Hugo','Ines','Jack','Kira','Liam','Maya','Noah','Olga','Paul','Rosa','Sam','Tara','Victor'])[1 + floor(random()*19.999)::int]
   || ' ' ||
  (ARRAY['Adams','Baker','Carter','Davis','Evans','Foster','Green','Hughes','Irwin','Jones','Khan','Lopez','Moore','Nash','Owens','Price','Quinn','Reed','Smith','Turner','Usher','Vega','Walsh','Young','Zhang'])[1 + floor(random()*24.999)::int],
  'customer' || g || '@example.com',
  (ARRAY['London','London','London','Manchester','Manchester','Birmingham','Leeds','Glasgow','Bristol','Cardiff'])[1 + floor(random()*9.999)::int],
  CASE WHEN random() < 0.85 THEN 'home' ELSE 'business' END,
  DATE '2015-01-01' + floor(random()*3500)::int
FROM generate_series(1, 20000) g;

-- meters: 25,000 (every customer has one meter; 5,000 customers have a second one)
INSERT INTO meters
SELECT m.g, m.cust,
  CASE WHEN c.segment = 'business' THEN 'business'
       ELSE (ARRAY['standard','standard','standard','standard','night','night','solar'])[1 + floor(m.r1*6.999)::int] END,
  LEAST(c.joined_date + floor(m.r2*400)::int, DATE '2024-12-31'),
  c.city,
  CASE WHEN m.r3 < 0.90 THEN 'active' WHEN m.r3 < 0.98 THEN 'inactive' ELSE 'faulty' END
FROM (SELECT g,
             CASE WHEN g <= 20000 THEN g ELSE 1 + (g * 7919) % 20000 END AS cust,
             random() AS r1, random() AS r2, random() AS r3
      FROM generate_series(1, 25000) g) m
JOIN customers c ON c.customer_id = m.cust;

-- readings: 100,000, one every ~315 seconds across 2025 (so reading_id grows with time), random meter.
-- kwh depends on the tariff, the month (winter higher) and the hour (evening peak).
INSERT INTO readings
SELECT r.g, r.meter_id, r.read_at,
  ROUND((0.05 + random() * 0.5
         * CASE WHEN extract(month FROM r.read_at) IN (12,1,2) THEN 1.6
                WHEN extract(month FROM r.read_at) IN (6,7,8) THEN 0.8 ELSE 1.0 END
         * CASE WHEN extract(hour FROM r.read_at) BETWEEN 17 AND 21 THEN 1.8
                WHEN extract(hour FROM r.read_at) BETWEEN 0 AND 5 THEN 0.5 ELSE 1.0 END
         * CASE m.tariff WHEN 'business' THEN 4.0 WHEN 'solar' THEN 0.6 WHEN 'night' THEN 1.2 ELSE 1.0 END
        )::numeric, 3),
  ROUND((230 + (random() - 0.5) * 16)::numeric, 1),
  ROUND((0.85 + random() * 0.14)::numeric, 3),
  (ARRAY['gateway','gateway','gateway','mobile','manual'])[1 + floor(random()*4.999)::int],
  CASE WHEN r.q < 0.96 THEN 'ok' WHEN r.q < 0.99 THEN 'estimated' ELSE 'error' END
FROM (SELECT g,
             1 + floor(random() * 24999.999)::int AS meter_id,
             TIMESTAMP '2025-01-01 00:00:00' + g * INTERVAL '315 seconds' + floor(random() * 300)::int * INTERVAL '1 second' AS read_at,
             random() AS q
      FROM generate_series(1, 100000) g) r
JOIN meters m ON m.meter_id = r.meter_id;

-- alerts: 20,000 (only about 8,000 of the 25,000 meters ever raise one)
INSERT INTO alerts
SELECT g, 1 + floor(random() * 7999.999)::int * 3,
  (ARRAY['low_voltage','high_voltage','tamper','offline','spike'])[1 + floor(random()*4.999)::int],
  CASE WHEN s < 0.6 THEN 'low' WHEN s < 0.9 THEN 'medium' ELSE 'high' END,
  TIMESTAMP '2025-01-01' + floor(random() * 364 * 86400)::int * INTERVAL '1 second',
  random() < 0.85
FROM (SELECT g, random() AS s FROM generate_series(1, 20000) g) a;

ANALYZE;
