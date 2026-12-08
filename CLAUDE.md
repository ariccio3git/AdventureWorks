# AdventureWorks Power BI Portfolio

AI-assisted, enterprise-quality Power BI portfolio demonstrating senior BI development, SQL, semantic modeling, data validation, and source control. First report: **Executive Overview** ("Where is the business at today?").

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
- Prefer supported authoring tools over manual file edits where appropriate.
- Store report specifications in `docs/specs/`.
- If Fabric IQ is unavailable, discover data with read-only SQL, DAX, and model metadata queries.

## Validation
- Before semantic model development, validate source grain, keys, relationships, and data quality.
- Reconcile important DAX measures to independent SQL results.
- Document material discrepancies and limitations. Never claim validation succeeded without evidence.

## Documentation
Create each only when needed. Read on demand; do not `@`-import.
- `docs/environment.md`
- `docs/architecture.md`
- `docs/data-discovery.md`
- `docs/metrics.md`
- `docs/validation.md`
- `docs/specs/`
