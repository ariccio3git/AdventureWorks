# AdventureWorks Power BI Portfolio

AI-assisted, enterprise-quality Power BI portfolio demonstrating BI development, SQL, semantic modeling, data validation, and source control. The report opens on **Executive Overview** ("Where is the business at today?"), followed by further analytical pages.

These project constraints take precedence over conflicting optional workflows in installed authoring skills.

## Architecture
- Phase 1: Power BI reporting on `AdventureWorksDW2025`.
- Phase 2: analytics engineering on `AdventureWorks2025`.
- Phase 3: potential Azure or Microsoft Fabric integration.
- Use PBIP format and reusable semantic models.
- SQL Server: `localhost`, Windows Authentication.

## Database Safety
- Do not rely on database permissions to prevent unintended changes. Enforce read-only access through the approved development workflow.
- Source databases are read-only. Preserve both originals; changing them or server settings requires explicit approval.
- Do not access unrelated databases or projects.
- `AdventureWorks_Reporting` (schemas `reporting`, `config`) is the only approved reporting database. Creating it or deploying objects needs separate authorization. Build every object from version-controlled scripts in `sql/`; never drop or silently replace objects.

## Reporting Date
- The data is historical, and OLTP and DW date ranges may not align.
- Never default the business reporting date to `TODAY()` or `GETDATE()`.
- Use one centralized reporting cutoff: a maintained, approved value informed by source evidence, not calculated automatically from maximum transaction dates. Do not hardcode dates across measures.
- Document the selected date and its business rationale.

## Workflow
- Work incrementally. Get approval for a defined scope before making changes, then execute and validate it without asking again.
- Get new approval for anything out of scope.
- Report validation results, limitations, assumptions, blockers, and unexpected findings.
- Minimize unnecessary tool calls and token use.

## Git
- Review `git status` before changing the repository. Preserve unrelated and user-authored changes.
- Name feature branches, when needed, `feature/*`.
- Review changes, then stage explicitly named files. Never `git add -A`.
- Get approval before committing, pushing, merging, or publishing.
- Get explicit approval for **each** destructive operation, including `reset --hard`, `clean -fd`, `branch -D`, and force push.

## Power BI Authoring
- Use the installed `powerbi-authoring` skills for model and report work; do not restate their general standards here.
- The approved architecture and naming conventions in `docs/architecture.md` override conflicting generic skill conventions.
- Prefer supported authoring tools over manual file edits where appropriate.
- Store report specifications in `docs/specs/`.
- If Fabric IQ is unavailable, discover data with read-only SQL, DAX, and model metadata queries.

## Power BI Desktop File Safeguard
Saving a Desktop window overwrites PBIR and TMDL files with its in-memory copy, discarding edits made on disk since it loaded them.
- Before editing those files, confirm Desktop is closed, or that `powerbi-report-author preview "<report folder>" --host desktop --status` shows `hasUnsavedChanges: false`.
- If it shows unsaved changes, do not edit or reload. Ask the user to close without saving, or to say what must be kept.
- If Desktop is open, reload right after editing (`--reload`; `--reload-with-model` for model changes), and tell the user not to save until the reload succeeds.
- Never terminate the user's Desktop process.
- Never save during viewing, functional validation, slicer testing or screenshot capture: a save persists slicer selections, sorts, expansion and column state from the session.
- Save only intentionally, and never from a stale session (one opened before the files on disk last changed).
- Before an intentional save, capture hashes and a snapshot of the report and model definitions. After it, compare every file: accept serialization-only changes; report, then restore by explicit path (with approval) before committing, any change to visual configuration, slicer defaults, sorting, column widths, labels, expand/collapse state, filters, bookmarks, the opening page or model content. Reset Filters does not restore authored visual configuration.
- Never edit `diagramLayout.json` outside Desktop.

## Model Metadata Safeguard
- Offline TMDL parsing (MCP `ConnectFolder`) checks syntax and names, not Desktop engine compatibility.
- Never set `isAvailableInMdx: false` on a sort-by target or source, a field parameter group-by column or a hierarchy level.
- After any TMDL edit and before opening Desktop, run `dax/validation/check_model_metadata.ps1`; it must pass.
- A model change is engine-validated only after Desktop opens it and a refresh succeeds.

## Validation
- Before semantic model development, validate source grain, keys, relationships, and data quality.
- Reconcile important DAX measures to independent SQL on the original warehouse tables, not the reporting views. Follow the gates in `docs/validation.md` and record results there.
- Document material discrepancies and limitations. Never claim validation succeeded without evidence.
- DAX validation runners: run one at a time against an idle engine; smoke-test a new runner on one section first.
- Prefer grouped queries (one per case or scope family) over one query per filter context; aim for tens of queries, not hundreds.
- Log each query's start, end, duration and each mismatch incrementally, and cancel from the client (watchdog) at about 60 s. The ADOMD CommandTimeout alone is not reliable.
- If a query exceeds 60 s, isolate it; do not rerun the suite. Treat a missing oracle key as untested, not as blank.

## Documentation
Create each only when needed. Read on demand; do not `@`-import.
- `docs/environment.md`
- `docs/architecture.md`
- `docs/data-discovery.md`
- `docs/metrics.md`
- `docs/validation.md`
- `docs/specs/`
