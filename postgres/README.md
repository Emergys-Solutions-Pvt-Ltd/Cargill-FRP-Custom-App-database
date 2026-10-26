# PostgreSQL schema (Supabase)

Everything lives in schema **`app`**. Supabase exposes only `public` through its auto-generated
REST API, so these tables (including password hashes) are reachable only through the backend.

```
postgres/
  deploy_schema.sql      Create OR update the schema: one transaction, safe to re-run, never drops data
  reset_schema.sql       DESTRUCTIVE: DROP SCHEMA app CASCADE, then deploy (dev / demo only)
  seed.sql               Demo data mirroring the frontend mock (expects empty tables)
  seed_master_data.sql   Demo master data (countries, states, cities, BUs, team codes, processes);
                         re-runnable, so it can be applied to an existing database
  tables/                One file per table (01_users.sql … 13_invoice_ccpps.sql, 14-20 master data,
                         23-25 one invoice table per application, 26 upgrade from the single table)
  types/response/        udt_*_result composite types: the shape of every function result
  functions/             ufn_like_contains (literal, case-insensitive "contains" search)
  views/                 vw_user_summary, vw_app_invoices, vw_invoice_summary (shared SELECTs)
  procedures/<area>/     app.usp_* functions: apps, users, invoices, app_config, lookups
```

## Running

psql's `\ir` resolves includes relative to the script, so you can run these from any directory.
Put the password in `PGPASSWORD` (or `~/.pgpass`), never on the command line:

```bash
export PGPASSWORD='<password>'
psql "host=<host> port=5432 dbname=postgres user=<user> sslmode=require" -f database/postgres/deploy_schema.sql
```

Fresh database with demo data (demo logins use the password `password`):

```bash
psql "<connection>" -f database/postgres/reset_schema.sql
psql "<connection>" -f database/postgres/seed.sql
```

## Request / response types

| SQL Server original | PostgreSQL equivalent |
|---|---|
| Table-valued parameter `dbo.udt_IdList` / `udt_CodeList` | Native arrays `integer[]` / `text[]` |
| Result set shaped by a `udt_*Result` table variable | `RETURNS SETOF app.udt_*_result` / `RETURNS app.udt_*_result` |
| Several result sets (page info + rows) | One set: list types carry `total_items, total_pages, page, page_size` on every row |
| Four result sets for invoice detail | One row of `udt_invoice_detail_result`: `invoice` plus `attachments`, `line_items` and `ccpps` as JSON built from the typed rows |

| Function | Parameters | Returns |
|---|---|---|
| `usp_app_module_get_by_slug` | `p_slug` | `SETOF udt_app_module_result` |
| `usp_user_get_for_login` | `p_login` (email or username, case-insensitive) | `SETOF udt_user_login_result` |
| `usp_user_get_by_id` | `p_user_id`, `p_active_only` | `SETOF udt_user_result` |
| `usp_user_touch_last_login` | `p_user_id` | `udt_row_count_result` |
| `usp_user_list` | `p_search`, `p_app_code`, `p_role`, `p_page`, `p_page_size` | `SETOF udt_user_list_result` |
| `usp_user_create` | user fields, `p_app_codes text[]` | `udt_user_result` |
| `usp_user_update` | `p_user_id`, optional fields, `p_app_codes text[]` (NULL = keep) | `udt_user_result` |
| `usp_invoice_list` | `p_module_id`, `p_search`, `p_status`, `p_page`, `p_page_size` | `SETOF udt_invoice_list_result` |
| `usp_invoice_get_by_code` | `p_invoice_code` | `SETOF udt_invoice_detail_result` |
| `usp_attachment_get_by_id` | `p_attachment_id` | `SETOF udt_attachment_result` |
| `usp_team_list` | – | `SETOF udt_lookup_value_result` |
| `usp_team_member_list` | `p_module_id`, `p_team`, `p_search`, `p_page`, `p_page_size` | `SETOF udt_team_member_list_result` |
| `usp_team_member_add` | `p_module_id`, `p_name`, `p_email`, `p_alias`, `p_team` | `udt_team_member_result` |
| `usp_team_member_remove` | `p_module_id`, `p_member_ids integer[]` | `udt_row_count_result` |
| `usp_lookup_get_all` | – | `udt_lookups_result` (incl. active statuses with colors) |
| `usp_user_delete` | `p_user_id`, `p_deleted_by` | `udt_row_count_result` |

### Invoices: one table per application

| Table | Application (code) | Menu name |
|---|---|---|
| `app.ros_invoices` | `GP` | Rosario GO Freight Processing |
| `app.frp_invoices` | `sjo` | Freight Processing |
| `app.latam_invoices` | `rospbu` | LATAM Freight Processing |

Each per-app table holds all of its application's invoice data: vendor, station, invoice numbers,
amounts, `status`, dates and the Invoice Details workflow fields (`process_id`, `origin_city_id` /
`destination_city_id`, `team_id` = "Stage", `assigned_user_id`, `claim_number`, `additional_info`,
`filenet_id`). The tables start with the same columns and may diverge.

`app.invoices` is the registry every invoice is created in first (`id`, `invoice_code`, `module_id`).
It keeps invoice codes unique across applications, and attachments, line items, CCPPs and source
emails reference it. The per-app row uses the same id (`invoice_id`).

- A trigger (`app.trg_invoice_application_check`) rejects a per-app row whose registry module belongs
  to another application, and a registry update that would move an invoice to another application.
- `app.vw_app_invoices` maps the three tables to one shape (`UNION ALL`). `vw_invoice_summary`,
  and through it `usp_invoice_list` / `usp_invoice_get_by_code`, read from it, so the API is unchanged.
  When a per-app table gains a column, add it (or `NULL`) to every branch of that view.
- A new application needs its own table (copy `23_ros_invoices.sql`), a branch in `vw_app_invoices`,
  and its user-delete cleanup in `usp_user_delete`.
- `tables/26_invoices_split_upgrade.sql` upgrades databases created with the former single invoices
  table: it copies every invoice into its application's table (ids kept) and drops the moved columns.
  It does nothing on new or already upgraded databases.

Adding an invoice:

```sql
BEGIN;
INSERT INTO app.invoices (invoice_code, module_id)
SELECT 'INV-GP-9001', id FROM app.app_modules WHERE slug = 'GP';

INSERT INTO app.ros_invoices (invoice_id, vendor_id, amount, reception_date)
SELECT id, 1, 1500.00, current_date FROM app.invoices WHERE invoice_code = 'INV-GP-9001';
COMMIT;
```

### Master data

Countries, states (per country), cities (per state), business units, teams (queues), statuses and
processes share one column set: `code, name, description, sort_order, is_active`. States and cities
also have a parent column, and statuses a pill `color`. They are maintained in Invoice Processing;
the viewer reads teams and statuses through `usp_lookup_get_all` / `usp_team_list`.

**Statuses drive invoices**: `status` in each per-app invoice table references `statuses.code`
(`ON UPDATE CASCADE`). The four core statuses are created by `tables/18_statuses.sql`.

**Errors**: functions `RAISE` with custom SQLSTATEs `CA400`, `CA404` and `CA409`. The backend
maps them to HTTP 400/404/409 and returns the message, which is written to be shown to users.
Emails, usernames and search text are compared case-insensitively.

**Calling** (named notation, so argument order does not matter):

```sql
SELECT * FROM app.usp_user_list(p_search => 'vazquez', p_page => 1, p_page_size => 5);
SELECT * FROM app.usp_invoice_list(p_module_id => 1, p_status => 'Pending', p_page => 1, p_page_size => 10);
```

## Changing the schema

- **Tables**: append guarded statements to the table file's UPGRADES section, for example
  `ALTER TABLE app.ros_invoices ADD COLUMN IF NOT EXISTS po_number varchar(30);`. Leave the
  `CREATE TABLE` block alone so databases created earlier still receive the change.
- **Types / functions / views**: edit the file and re-run `deploy_schema.sql`. It drops every
  `app.usp_*` / `ufn_*` function, `vw_*` view and `udt_*` type and recreates them in one transaction.
- **New files** must be added to `deploy_schema.sql`, after anything they depend on. New tables also go in
  `seed.sql` if they need demo data.
- Functions are not executable by `PUBLIC`. The backend connects as the database owner; if you use
  a dedicated role, grant it `USAGE ON SCHEMA app` and `EXECUTE ON ALL FUNCTIONS IN SCHEMA app`.
