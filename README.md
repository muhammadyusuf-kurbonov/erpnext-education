# ERPNext + Education

A custom ERPNext v16 image with [Frappe Education](https://github.com/frappe/education) for an offline academy:
students, program enrollments, fees (Sales Invoices) and payments, attendance. Built from a copy of
frappe_docker's `images/custom/Containerfile` with size cleanup (marked `local:`).

**Image:** `ghcr.io/muhammadyusuf-kurbonov/erpnext-education:version-16` (public; also dated tags
`version-16-YYYYMMDD` for rollbacks). GitHub Actions rebuilds it weekly and on changes to the build files.

Frappe v16 has a built-in MCP server per site at `/api/v2/mcp` (System Settings → enable MCP), so no FAC here.

| File | Purpose |
| --- | --- |
| `apps.json` | Apps and branches (erpnext, education: `version-16`). |
| `Containerfile` | frappe_docker's `images/custom/Containerfile` plus size cleanup; local changes are marked `local:`. |
| `build.sh` | Fetches the pinned frappe_docker commit (the build context), builds, optionally pushes. |
| `.github/workflows/build.yml` | CI: builds with `build.sh`, smoke-tests the apps, pushes to GHCR. |
| `compose.local.yaml` | Local stack, http://localhost:8090, site `academy.localhost`. |
| `compose.dokploy.yaml` | Production stack for Dokploy. |

## Build

```bash
./build.sh            # -> ghcr.io/muhammadyusuf-kurbonov/erpnext-education:version-16, local only
PUSH_IMAGE=registry.example.com/me/erpnext-education:version-16 ./build.sh   # also tag + push elsewhere
```

`apps.json` goes in as a BuildKit secret (`--secret=id=apps_json`); frappe_docker dropped the `APPS_JSON_BASE64`
build-arg. Branch-tracked apps aren't re-cloned while `apps.json` is unchanged; use `CACHE_BUST=$(date +%s) ./build.sh`
to pick up the latest `version-16` heads.

### Size optimizations

- **No PDF engine:** `INSTALL_CHROMIUM=false`, `INSTALL_WKHTMLTOPDF=false`. Print Settings → PDF Generator must be
  **PlutoPrint** (the compose files set it on new sites); don't leave it on `chrome`.
- **No build-only frontend dependencies:** `node_modules` of `BUILD_ONLY_NODE_MODULES` (Frappe `flow`,
  `island-toolchain`, `studio/frontend`; ERPNext `islands`, `banking`; Education `frontend`) are removed after
  `bench build`. `apps/<app>/node_modules` stay because desk serves files from them.
- `tests/` folders in the virtualenv are deleted and shared libraries are stripped.

## Run locally

```bash
docker compose -f compose.local.yaml up -d                   # pulls the image unless built locally
docker compose -f compose.local.yaml logs -f create-site     # first start creates the site
```

Open http://localhost:8090/desk (Administrator / admin). After an image rebuild:

```bash
docker compose -f compose.local.yaml up -d
docker compose -f compose.local.yaml exec backend bench --site academy.localhost migrate
```

`docker compose -f compose.local.yaml down -v` deletes everything, including the site's data.

## Deploy with Dokploy

Service type **Docker Compose** with `compose.dokploy.yaml`. The image is public, so the host needs no
registry login. Pin `VERSION=version-16-YYYYMMDD` to stay on one build. Environment for the first deploy:

```env
SITE_NAME=academy.example.com
ADMIN_PASSWORD=...
DB_ROOT_PASSWORD=...
ENABLE_DB=1
CONFIGURE=1
CREATE_SITE=1
```

Domain: service `frontend`, port `8080`. Every deploy runs `bench --site all migrate` before the app services start
(`MIGRATE=0` skips it). After the first deploy, `CONFIGURE` and `CREATE_SITE` can go back to `0`.

## Using it (offline academy)

1. Setup wizard: company, country, currency, fiscal year. Education Settings → current Academic Year.
2. Masters: Program, Course, Student Batch, Student Group, Fee Category, Fee Structure.
3. Students → Program Enrollment (or Program Enrollment Tool for a whole class).
4. Billing: Fee Schedule per Student Group → Sales Invoices → Payment Entry (Cash / Card / Transfer).
   Reports: Student Fee Collection, Program-wise Fee Collection, Accounts Receivable.
5. Attendance: Student Attendance Tool; Student Monthly Attendance Sheet, Absent Student Report.

Log in with a staff user (Education Manager, Accounts User) for daily work: Administrator lands on the
student/guardian portal (`/edu-portal`) because it holds every role.

## License

MIT + NO CLAUDE License (MITNC-1.0), see [LICENSE](LICENSE). Frappe, ERPNext and Education keep their own licenses (MIT / GPL-3.0).
