-- =====================================================================
-- Upgrade: one invoices table -> one invoice table per application.
-- Databases created before the split hold every invoice in a wide app.invoices table.
-- This copies each row into the table of its application (GP -> ros_invoices,
-- sjo -> frp_invoices, rospbu -> latam_invoices) and then drops the moved columns, so
-- app.invoices becomes the registry described in 10_invoices.sql. Ids are kept, so
-- attachments, line items, CCPPs and source emails stay linked.
-- No-op on new databases and once the upgrade has run (app.invoices has no vendor_id).
-- Depends on: 10_invoices.sql, 23-25 per-app invoice tables
-- Run through deploy_schema.sql (inside its transaction: all or nothing).
-- =====================================================================
DO $$
DECLARE
    v_columns constant text :=
        'vendor_id, station_id, invoice_1a, invoice_2a, first_invoice_number, second_invoice_number, '
        'invoice_date, expiry_days, invoice_expiry_date, support_team, pre_settlement_number, credit_note, '
        'currency_code, amount, invoice_subtotal, invoice_subtotal_with_tax, status, reception_date, '
        'email_reception_date, process_id, origin_city_id, destination_city_id, team_id, assigned_user_id, '
        'claim_number, additional_info, filenet_id, created_by, created_at, updated_at';
    v_unknown text;
    r record;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns
                   WHERE table_schema = 'app' AND table_name = 'invoices' AND column_name = 'vendor_id') THEN
        RETURN;
    END IF;

    SELECT string_agg(DISTINCT a.code, ', ') INTO v_unknown
    FROM app.invoices i
    JOIN app.app_modules m  ON m.id = i.module_id
    JOIN app.applications a ON a.id = m.application_id
    WHERE a.code NOT IN ('GP', 'sjo', 'rospbu');
    IF v_unknown IS NOT NULL THEN
        RAISE EXCEPTION 'Invoices of application(s) % have no per-app invoice table yet.', v_unknown;
    END IF;

    FOR r IN SELECT * FROM (VALUES ('GP', 'ros_invoices'), ('sjo', 'frp_invoices'), ('rospbu', 'latam_invoices')) AS t (app_code, tbl)
    LOOP
        EXECUTE format(
            'INSERT INTO app.%I (invoice_id, %s)
             SELECT i.id, %s
             FROM app.invoices i
             JOIN app.app_modules m  ON m.id = i.module_id
             JOIN app.applications a ON a.id = m.application_id
             WHERE a.code = %L
             ON CONFLICT (invoice_id) DO NOTHING',
            r.tbl, v_columns, regexp_replace(v_columns, '(\w+)', 'i.\1', 'g'), r.app_code);
    END LOOP;

    -- CASCADE drops the old vw_invoice_summary; deploy_schema.sql recreates the views afterwards
    EXECUTE 'ALTER TABLE app.invoices '
         || (SELECT string_agg(format('DROP COLUMN %I CASCADE', c), ', ')
             FROM unnest(string_to_array(replace(v_columns, ' ', ''), ',')) AS c);
    DROP INDEX IF EXISTS app.ix_invoices_module_status;
    DROP INDEX IF EXISTS app.ix_invoices_module_received;

    RAISE NOTICE 'Invoices moved into app.ros_invoices / app.frp_invoices / app.latam_invoices.';
END $$;
