-- SQL for Everyone: From Zero to Confident
-- Mini-Project: The Operations Manager's First Questions
-- Lesson: Questions 5-6: New Riders and Missing Bikes
-- Database: citybikes (setup: 00_setup/citybikes-setup)
-- Run it in your browser, nothing to install: https://www.codepion.com/exercises/udemy-sql-course/playground/questions-5-6-new-riders-and-missing-bikes/

-- Query riders
SELECT first_name, last_name, member_type
FROM riders
WHERE member_type IN ('student', 'casual');

-- Query riders
SELECT first_name, last_name, member_type, joined_date
FROM riders
WHERE member_type IN ('student', 'casual')
  AND joined_date >= '2025-01-01'
  AND joined_date <  '2025-04-01'
ORDER BY joined_date;

-- Query riders
SELECT first_name, last_name, member_type, joined_date
FROM riders
WHERE member_type = 'student'
   OR member_type = 'casual'
  AND joined_date >= '2025-01-01'
ORDER BY joined_date
LIMIT 4;

-- Query trips
SELECT trip_id, bike_id, started_at, ended_at
FROM trips
WHERE ended_at IS NULL;

-- Query trips
SELECT trip_id, bike_id, started_at
FROM trips
WHERE ended_at IS NULL
ORDER BY started_at
LIMIT 5;

-- Query trips
SELECT trip_id, bike_id
FROM trips
WHERE ended_at = NULL;
