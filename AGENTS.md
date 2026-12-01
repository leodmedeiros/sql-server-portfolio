# Repository instructions

Authorized repository: `leodmedeiros/sql-server-portfolio`
Expected origin: `https://github.com/leodmedeiros/sql-server-portfolio.git`
Expected visibility: public.

## Purpose
Public SQL Server portfolio. Use synthetic databases. Document SQL Server version, setup, execution plans and reproducible performance measurements. Never execute against production.

## Personal and corporate isolation
- This task belongs exclusively to the personal Trabalho em USD workspace.
- Never access, read, copy, modify or publish Equilíbrio TI organization repositories, data, credentials, settings or integrations.
- Before every write session, verify the current directory, Git root, branch, and all fetch/push remote URLs with `git rev-parse --show-toplevel`, `git branch --show-current` and `git remote -v`. The root must be this repository's dedicated directory. Every remote must resolve to the authorized repository above; HTTPS and SSH GitHub equivalents are acceptable.
- Stop if ownership, a remote, the target branch or account cannot be verified. Do not guess or switch accounts automatically. Connector operations must explicitly target the authorized owner/name and verify metadata before writing.
- Never change global Git, Codex, Claude Code, SSH, credential-manager or corporate configuration. Keep settings local to this personal repository.
- Use only personal credentials. Never print secrets or commit client data. Use synthetic examples and placeholders.
- Review the diff and staged paths before committing. A .gitignore does not protect already tracked files.
- Publish code, change visibility/permissions, perform destructive operations or mutate external systems only when explicitly authorized by the user for that task.

## Work and verification
- Keep technical portfolio documentation in English and report progress to the user in Portuguese.
- Read the README and existing instructions first. Make focused changes and document setup and verification commands.
- Run checks appropriate to changed behavior; do not claim tests or successful integrations without evidence.
- Do not invent client work, certifications, metrics or completed portfolio projects.
