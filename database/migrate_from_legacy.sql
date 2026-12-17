-- =====================================================================
--  OPTIONAL - import data copied from the first MySQL version of
--  Salla Sportive (legacy tables: admins, anetaret, planet, trajneret,
--  pagesat, ardhjet).
--
--  First back up the old database and copy its legacy tables into this
--  PostgreSQL database (for example with pgloader). Run bin/setup.php
--  against this database, then apply this file once with psql.
--
--  The source database is not changed. If an insert fails because of a
--  duplicate, the migration is rolled back and the new tables stay intact.
-- =====================================================================

BEGIN;

ALTER TABLE ardhjet ADD COLUMN IF NOT EXISTS dalja TIMESTAMP WITHOUT TIME ZONE NULL;

-- The gym's real plans and prices replace the three defaults.
DELETE FROM membership_plans;
INSERT INTO membership_plans (id, name, duration_months, price, description)
SELECT id, emri, GREATEST(1, ROUND(ditet / 30.4375)::integer), cmimi, '' FROM planet;

INSERT INTO trainers (id, name, phone, specialization)
SELECT id, TRIM(CONCAT(emri, ' ', mbiemri)), COALESCE(telefoni, ''), COALESCE(specialiteti, '') FROM trajneret;

-- Members keep their id.
INSERT INTO users (id, name, email, phone, password, role, created_at)
SELECT id, TRIM(CONCAT(emri, ' ', mbiemri)), NULLIF(LOWER(TRIM(email)), ''),
       COALESCE(telefoni, ''), fjalekalimi, 'client', data_regjistrimit
FROM anetaret;

-- Old admin names become usernames (or e-mails, if they look like one).
INSERT INTO users (name, email, username, password, role)
SELECT username,
       CASE WHEN username LIKE '%@%' THEN LOWER(username) ELSE NULL END,
       CASE WHEN username LIKE '%@%' THEN NULL ELSE username END,
       fjalekalimi, 'admin'
FROM admins;

-- The old version marked unpaid registrations with an end date before the
-- registration date. They become "pending".
INSERT INTO memberships (user_id, plan_id, trainer_id, start_date, end_date, status, created_at)
SELECT a.id, a.plan_id, a.trajner_id,
       CASE WHEN a.data_skadimit < a.data_regjistrimit THEN NULL ELSE a.data_regjistrimit END,
       CASE WHEN a.data_skadimit < a.data_regjistrimit THEN NULL ELSE a.data_skadimit END,
       CASE WHEN a.data_skadimit < a.data_regjistrimit THEN 'pending'
            WHEN a.data_skadimit < CURRENT_DATE THEN 'expired' ELSE 'active' END,
       a.data_regjistrimit
FROM anetaret a;

-- The old version did not store the plan of a payment; the member's plan is used.
INSERT INTO payments (id, user_id, membership_id, plan_id, amount, payment_method, payment_date, created_at)
SELECT p.id, p.anetar_id, m.id, m.plan_id, p.shuma,
       CASE WHEN p.metoda ILIKE 'Kart%' THEN 'card'
            WHEN p.metoda ILIKE '%bank%' OR p.metoda ILIKE 'Transfer%' THEN 'bank_transfer'
            ELSE 'cash' END,
       p.data_pageses, p.data_pageses
FROM pagesat p JOIN memberships m ON m.user_id = p.anetar_id;

INSERT INTO attendance (id, user_id, membership_id, entry_time, exit_time, created_at)
SELECT c.id, c.anetar_id, m.id, c.koha, c.dalja, c.koha
FROM ardhjet c JOIN memberships m ON m.user_id = c.anetar_id;

-- Explicit ids do not advance PostgreSQL identity sequences.
SELECT setval(pg_get_serial_sequence('users', 'id'), GREATEST(COALESCE(MAX(id), 1), 1), COUNT(*) > 0) FROM users;
SELECT setval(pg_get_serial_sequence('trainers', 'id'), GREATEST(COALESCE(MAX(id), 1), 1), COUNT(*) > 0) FROM trainers;
SELECT setval(pg_get_serial_sequence('membership_plans', 'id'), GREATEST(COALESCE(MAX(id), 1), 1), COUNT(*) > 0) FROM membership_plans;
SELECT setval(pg_get_serial_sequence('memberships', 'id'), GREATEST(COALESCE(MAX(id), 1), 1), COUNT(*) > 0) FROM memberships;
SELECT setval(pg_get_serial_sequence('payments', 'id'), GREATEST(COALESCE(MAX(id), 1), 1), COUNT(*) > 0) FROM payments;
SELECT setval(pg_get_serial_sequence('attendance', 'id'), GREATEST(COALESCE(MAX(id), 1), 1), COUNT(*) > 0) FROM attendance;

COMMIT;
