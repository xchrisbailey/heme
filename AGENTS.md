# AGENTS.md

## Git & Branching

Never commit or push directly to `main`. Deliver all changes to `main` through a pull request from a fresh branch.

- **Standard changes:** Branch from up-to-date `main` (e.g. `feat/<topic>`, `fix/<topic>`, `chore/<topic>`), make scoped commits, verify, push the branch, and open a PR into `main`.
- **Multi-step features:** When work warrants staging across multiple sub-tasks, create a feature integration branch from up-to-date `main`, branch each sub-task off the integration branch, verify and merge each back into it, then open a single PR from the integration branch into `main`.
