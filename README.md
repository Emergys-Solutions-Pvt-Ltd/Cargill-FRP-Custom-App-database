# Database – Cargill Freight Processing

This app's own database: the Invoice Processing schema without the SAP integration objects.

| Folder | Status | Used by |
|---|---|---|
| [`postgres/`](postgres/README.md) | **Active**: PostgreSQL / Supabase (schema `app`) | `backend/` |

One script per table, request/response types, shared views, stored procedures (functions named
`usp_*`), seed data, and an idempotent deploy script.
