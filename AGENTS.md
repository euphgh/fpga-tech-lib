# AGENTS.md

FTL (FPGA Technology Library) is an FPGA-first SystemVerilog library of technology-dependent primitives with portable public contracts and replaceable backend implementations.

## Before working

Read [README.md](README.md) for project scope and current status. Read the relevant sections of:

- [Architecture](docs/architecture.md): design philosophy, primitive scope and backend selection.
- [Development conventions](docs/development/development.md): source organization, coding rules and development tools.
- [Verification and qualification](docs/verification.md): test methodology and acceptance requirements.
- The applicable primitive specification under docs/ (currently [memory.md](docs/memory.md) for RAM and ROM).

Inspect the current repository and existing implementations before making changes. Examples in the documentation are not proof that a tool, target or workflow already exists.

## Select the workflow

| Task | Skill |
| --- | --- |
| Implement or modify a primitive or backend | [design](.agents/skills/design/SKILL.md) |
| Plan, implement or execute tests and qualification | [verification](.agents/skills/verification/SKILL.md) |

Read the selected SKILL.md before beginning the corresponding work. For tasks spanning both roles, follow both skills in sequence and keep design and verification results distinct. Documentation-only tasks need not invoke either skill.

## Working boundaries

- The approved specifications define the contract. Skills describe how to work, not new technical requirements. Do not silently resolve open design questions or change public behavior; identify conflicts and obtain an engineering decision where necessary.
- Keep changes scoped to the assigned task. Preserve unrelated work and avoid adding deferred infrastructure without a concrete requirement.
- Discover actual build entry points and available tools locally. Use existing Make/Bender flows where present; do not invent commands or silently substitute tools.
- Report what was changed, what was actually checked, and what remains unverified. Do not claim success for skipped, unavailable or unexecuted checks.

The initial workflows will be refined using the first complete reference primitive. Keep README and docs human-readable; keep Agent-specific execution procedures in the repository-local skills.
