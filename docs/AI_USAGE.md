# AI usage

Claude Code wrote most of the code, scripts and Terraform from `CLAUDE.md` and `SPECS.md`. Every piece was checked by running it: the pytest, Temporal and Playwright suites, the React component test, the crash and resume script on Docker Compose and on Azure, and `terraform plan`/`apply`. Failures found during those runs were fixed and recorded in `docs/DECISIONS.md` and `PROGRESS.md`. Generated text was read for accuracy before it was committed.
