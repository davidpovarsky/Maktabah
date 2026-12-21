## Cost and token budget — mandatory

API usage is paid per token. Minimize model calls aggressively.

### Agent behavior

- Do not poll background jobs repeatedly.
- When a long-running build, CI run, download, or acceptance test has started:
  - start it once;
  - record its process/run ID;
  - do not repeatedly inspect logs while it is healthy;
  - wait for completion or inspect only after failure/completion.
- Never use repeated "sleep -> check -> reason -> check again" agent loops.

### Context discipline

- Never reread the whole repository.
- Never reread files already inspected unless they changed.
- Prefer `rg`, `git diff`, `git show`, targeted `sed` ranges, and failed-log excerpts.
- Do not ingest entire GitHub Actions logs.
- Do not summarize files merely to keep yourself oriented.
- Keep working notes concise.

### Build/test discipline

- Do not run expensive validation speculatively.
- Identify the root cause before rerunning CI.
- Run the narrowest relevant test first.
- Do not rerun passing expensive tests unless affected code changed.
- Never rerun full corpus acceptance unless indexing semantics changed.
- Never start heavy acceptance while fast CI is red.

### Background jobs

For long-running operations:
1. Start the operation.
2. Tell the user exactly what command/run was started and its ID.
3. Stop active agent work while it runs.
4. Do not monitor it continuously.
5. Resume investigation only when the user asks or when completion/failure is available without repeated polling.

### Scope

- Implement only the requested task.
- Do not proactively investigate unrelated improvements.
- Do not perform optional refactors.
- Do not continue with "while I'm here" work.
- Once the requested Definition of Done is satisfied, stop.

### Reporting

- Do not provide a live diary.
- Do not repeatedly restate prior context.
- Report only:
  - a newly discovered blocker,
  - a decision requiring the user,
  - a failed validation and its root cause,
  - final results.

### Model usage

- Use Sonnet by default.
- Do not switch to Opus unless explicitly authorized by the user.

<!-- itorah-hygiene-and-catalog-policy-20261221 -->
## Repository Cleanliness, Order & Cataloging Rules (Mandatory)

1. **Product Code, Tests & Real Docs Only (`EVIDENCE_ARCHIVE.md`):**
   - Never commit agent evidence, validation captures, QA run outputs, screenshots/videos, or logs into this repository (`evidence/`, `Evidence/`, `Verification/`, `artifacts/`, `reports/`, `docs/**/validation/`, `Documentation/Validation/`, `Documentation/QA/`, `*.log`, `*.stdout`, `*.stderr`, `*.ips`, `*.xcresult/` outside `Tests/`/`Fixtures/`/`testdata/`).
   - Store all evidence outside Git under `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or untracked `.reports/`, and cite exact path + `SHA-256` in Asana.
2. **Branch & Structural Order:**
   - Always branch from an up-to-date, cleaned branch that already contains `EVIDENCE_ARCHIVE.md`, `CODE_ATLAS.md`, and `.github/workflows/evidence-hygiene-guard.yml`. Never branch from stale pre-cleanup commits.
   - Never commit duplicate root files (`* (2).*` such as `CLAUDE (2).md`), stray root logs/archives, or new top-level case-sensitivity collisions (`Docs/` vs `docs/`, `Scripts/` vs `scripts/`, `Tools/` vs `tools/`).
   - Keep local worktrees minimal and clean up temporary worktrees after pushing.
3. **Code Cataloging (`CODE_ATLAS.md` & `.github/code-atlas/current/`):**
   - Consult [`CODE_ATLAS.md`](CODE_ATLAS.md) and the live branch catalog ([`MODULES.md`](.github/code-atlas/current/MODULES.md) · [`TREE.txt`](.github/code-atlas/current/TREE.txt) · [`paths.tsv`](.github/code-atlas/current/paths.tsv) · [`symbols.tsv`](.github/code-atlas/current/symbols.tsv)) BEFORE broad searches or structural edits to respect module ownership and Upstream/Downstream boundaries.
   - Refresh the catalog when adding major modules, targets, or long-lived branches (`/mnt/development/tooling/bin/enforce_repo_hygiene_atlas.py`).
4. **Automated Enforcement:**
   - `.gitignore` and [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml) (running on both `pull_request` and `push`) enforce these rules. Never delete, weaken, or bypass them.
<!-- /itorah-hygiene-and-catalog-policy-20261221 -->
