-- =====================================================================
-- app.latam_invoices - invoices of LATAM Freight Processing (application rospbu):
-- Invoices list and Invoice Detail header, including the workflow / Super User fields.
-- One row per app.invoices registry row of this application (same id); the trigger
-- rejects invoices of other applications. Columns may diverge from the other per-app
-- invoice tables; app.vw_app_invoices maps each of them to the shared shape.
-- Depends on: app.invoices, app.vendors, app.country_stations, app.statuses,
--             app.processes, app.cities, app.teams, app.users
-- Idempotent: creates the table when missing; the UPGRADES section brings
-- existing databases up to date. Run through deploy_schema.sql.
-- =====================================================================
CREATE TABLE IF NOT EXISTS app.latam_invoices (
    invoice_id                  integer         NOT NULL CONSTRAINT pk_latam_invoices PRIMARY KEY
                                CONSTRAINT fk_latam_invoices_invoice REFERENCES app.invoices (id) ON DELETE CASCADE,
    vendor_id                   integer         NOT NULL CONSTRAINT fk_latam_invoices_vendor  REFERENCES app.vendors (id),
    station_id                  integer         NULL     CONSTRAINT fk_latam_invoices_station REFERENCES app.country_stations (id),
    invoice_1a                  varchar(30)     NULL,           -- "1a Invoice" column
    invoice_2a                  varchar(30)     NULL,           -- "2a Invoice" column
    first_invoice_number        varchar(20)     NULL,           -- 1° Invoice Number (point of sale)
    second_invoice_number       varchar(20)     NULL,           -- 2° Invoice Number
    invoice_date                date            NULL,
    expiry_days                 integer         NULL,
    invoice_expiry_date         timestamptz(0)  NULL,
    support_team                boolean         NOT NULL DEFAULT false,
    pre_settlement_number       varchar(30)     NULL,
    credit_note                 boolean         NOT NULL DEFAULT false,
    currency_code               char(3)         NOT NULL DEFAULT 'ARS',
    amount                      numeric(18,2)   NOT NULL CONSTRAINT ck_latam_invoices_amount CHECK (amount >= 0),
    invoice_subtotal            numeric(18,2)   NULL,
    invoice_subtotal_with_tax   numeric(18,2)   NULL,
    -- Configuration > Statuses; renaming a status code updates the invoices
    status                      varchar(20)     NOT NULL DEFAULT 'Pending'
                                CONSTRAINT fk_latam_invoices_status REFERENCES app.statuses (code) ON UPDATE CASCADE,
    reception_date              date            NOT NULL,
    email_reception_date        timestamptz(0)  NULL,
    -- Workflow / Super User fields (Invoice Details page)
    process_id                  integer         NULL CONSTRAINT fk_latam_invoices_process          REFERENCES app.processes (id),
    origin_city_id              integer         NULL CONSTRAINT fk_latam_invoices_origin_city      REFERENCES app.cities (id),
    destination_city_id         integer         NULL CONSTRAINT fk_latam_invoices_destination_city REFERENCES app.cities (id),
    team_id                     integer         NULL CONSTRAINT fk_latam_invoices_team             REFERENCES app.teams (id),  -- current team / queue (the "Stage")
    assigned_user_id            integer         NULL CONSTRAINT fk_latam_invoices_assigned_user    REFERENCES app.users (id),
    claim_number                numeric(18,2)   NOT NULL DEFAULT 0 CONSTRAINT ck_latam_invoices_claim_number CHECK (claim_number >= 0),
    additional_info             varchar(1000)   NULL,
    filenet_id                  varchar(60)     NULL,           -- document id in IBM FileNet
    created_by                  integer         NULL CONSTRAINT fk_latam_invoices_created_by REFERENCES app.users (id),
    created_at                  timestamptz(0)  NOT NULL DEFAULT now(),
    updated_at                  timestamptz(0)  NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS ix_latam_invoices_status        ON app.latam_invoices (status) INCLUDE (reception_date, amount);
CREATE INDEX IF NOT EXISTS ix_latam_invoices_received      ON app.latam_invoices (reception_date DESC);
CREATE INDEX IF NOT EXISTS ix_latam_invoices_vendor        ON app.latam_invoices (vendor_id);
CREATE INDEX IF NOT EXISTS ix_latam_invoices_team          ON app.latam_invoices (team_id);
CREATE INDEX IF NOT EXISTS ix_latam_invoices_assigned_user ON app.latam_invoices (assigned_user_id);

CREATE OR REPLACE TRIGGER trg_latam_invoices_application
    BEFORE INSERT OR UPDATE OF invoice_id ON app.latam_invoices
    FOR EACH ROW EXECUTE FUNCTION app.trg_invoice_application_check('rospbu');

-- ---- UPGRADES (append guarded changes; never edit the CREATE above for existing DBs) ----
