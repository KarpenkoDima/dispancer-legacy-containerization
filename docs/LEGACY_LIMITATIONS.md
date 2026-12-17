# Legacy application limitations

This document separates **inherited application debt** from the containerization and deployment work demonstrated by the repository.

## Inherited behavior intentionally kept compatible

The current Angular build expects the legacy endpoints:

- `GET /users`
- `GET /archive`
- `POST /add`
- `PATCH /add?location=...&id=...`
- `DELETE /users?location=...&id=...`

Changing those contracts would turn the containerization project into an application rewrite, so Phase 1 preserves them.

## Known limitations

### No application-level authentication or authorization

The legacy API does not implement login, roles or policies. A real deployment must therefore remain behind trusted network controls until application-level security is added.

The Angular build shows a password dialog before edit/delete operations, but the check happens **only in the browser**: the password is a hard-coded constant in the bundled `main.*.js`, and the API accepts the same requests without it. Treat that dialog as an "are you sure?" prompt, not as access control.

### Filial APIs share the gateway network

Every filial API joins `traefik-public`, so one filial's API container can reach another filial's API directly (databases stay isolated on their own `internal` networks). This is acceptable while all stacks run the same trusted code; a hardened deployment can put each API behind its own gateway network.

### Full-table reads

`GET /users` and `GET /archive` return all rows. This is retained for frontend compatibility but is not suitable for large datasets. A replacement API should introduce server-side search and pagination.

### Legacy database model

Dates and domain fields are largely stored as strings. The schema is preserved because Phase 1 focuses on deployment isolation rather than data-model migration.

### Legacy endpoint naming

Routes such as `/add` do not follow modern REST conventions. They are preserved only to avoid breaking the existing Angular build.

### HTTP-only public example

The sample Traefik stack exposes port 80 for a LAN demo. A production deployment should terminate TLS and define explicit network access controls.

### Docker socket

Traefik discovers containers through a read-only Docker socket mount. Read-only does not make the Docker API a low-risk interface. A hardened deployment can introduce a Docker socket proxy and expose only required API endpoints.

## Small compatibility hardening already applied

Without changing the frontend contract, the public snapshot adds:

- JSON body size limit;
- server-header removal;
- allowlisted table names;
- allowlisted database columns;
- scalar-only column values (objects/arrays are rejected with `400`);
- positive integer ID validation;
- `404` for updates/deletes of missing records;
- generic client-facing database errors, `400` for over-long values;
- production mode and a JSON error handler (no stack traces to clients);
- least-privilege DB account (`SELECT/INSERT/UPDATE/DELETE` only) and `root@localhost` only;
- health endpoints;
- graceful SIGTERM/SIGINT shutdown.

These changes do not make the legacy application a production-grade healthcare backend; they reduce obvious risks while preserving compatibility.
