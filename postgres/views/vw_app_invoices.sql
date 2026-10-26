-- =====================================================================
-- app.vw_app_invoices - the per-app invoice tables (ros_invoices, frp_invoices,
-- latam_invoices) in one shared shape, keyed by the app.invoices registry id.
-- When a per-app table gains or loses a column, map it here (or SELECT NULL) so the
-- shape stays the same.
-- Used by: vw_invoice_summary, seed scripts
-- =====================================================================
CREATE OR REPLACE VIEW app.vw_app_invoices AS
    SELECT invoice_id, vendor_id, station_id, invoice_1a, invoice_2a, first_invoice_number,
           second_invoice_number, invoice_date, expiry_days, invoice_expiry_date, support_team,
           pre_settlement_number, credit_note, currency_code, amount, invoice_subtotal,
           invoice_subtotal_with_tax, status, reception_date, email_reception_date, process_id,
           origin_city_id, destination_city_id, team_id, assigned_user_id, claim_number,
           additional_info, filenet_id, created_by, created_at, updated_at
    FROM app.ros_invoices
UNION ALL
    SELECT invoice_id, vendor_id, station_id, invoice_1a, invoice_2a, first_invoice_number,
           second_invoice_number, invoice_date, expiry_days, invoice_expiry_date, support_team,
           pre_settlement_number, credit_note, currency_code, amount, invoice_subtotal,
           invoice_subtotal_with_tax, status, reception_date, email_reception_date, process_id,
           origin_city_id, destination_city_id, team_id, assigned_user_id, claim_number,
           additional_info, filenet_id, created_by, created_at, updated_at
    FROM app.frp_invoices
UNION ALL
    SELECT invoice_id, vendor_id, station_id, invoice_1a, invoice_2a, first_invoice_number,
           second_invoice_number, invoice_date, expiry_days, invoice_expiry_date, support_team,
           pre_settlement_number, credit_note, currency_code, amount, invoice_subtotal,
           invoice_subtotal_with_tax, status, reception_date, email_reception_date, process_id,
           origin_city_id, destination_city_id, team_id, assigned_user_id, claim_number,
           additional_info, filenet_id, created_by, created_at, updated_at
    FROM app.latam_invoices;
