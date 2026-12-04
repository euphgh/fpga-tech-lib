---
name: design
description: Implement or modify FTL SystemVerilog primitives and platform backends, including native resource mapping, source integration, and design checks. Use for RTL design tasks, not independent verification or public-contract changes.
---

# FTL design workflow

## 1. Establish the design contract

Read the root AGENTS.md, README.md, relevant architecture and development rules, and the applicable primitive specification. Identify the requested primitive, backend, parameter scope and intended qualification level.

Inspect existing RTL, packages, tests, Bender manifest and build entry points if present. Separate agreed requirements from open questions. If the requested implementation depends on an unresolved contract, report the issue and obtain a decision before inventing semantics.

## 2. Plan the implementation

Identify the public signature, legal inputs, cycle timing, initialization/reset behavior, unspecified behavior, illegal configurations and physical requirements. For a vendor backend, inspect the relevant native primitive or macro documentation for the actual device and tool version.

Choose the smallest implementation satisfying the contract. For Generic, implement the complete functional reference behavior, including specified diagnostics. For a vendor backend, prefer native capabilities and qualified inference; document supported configurations and reject unsupported ones. Do not silently change latency, resource class or public behavior, add feature emulation to compensate for an unsupported feature, or imply deployment support from a behavioral model.

Identify required constraints, attributes, vendor dependencies, helper logic and validation steps before editing.

## 3. Implement and integrate

- Follow docs/development/development.md for file placement, naming and HDL conventions. Keep the public declaration consistent with the specification and other implementations; compare manually.
- Implement parameter checks and applicable runtime diagnostics. Preserve specified X behavior without requiring physical hardware to reproduce unspecified values.
- Update shared definitions and the root Bender.yml only as required by the task. Use the agreed native override mechanism for platform replacements. Keep test sources separate from consumer design sources.
- Inspect resolved sources when changing backend selection; verify the intended replacement and inherited sources. Do not implement deferred automated checkers as part of an ordinary primitive task.

Keep changes small and self-contained. Do not change the specification to make an implementation pass. If a hardware limitation requires a different contract, explain the limitation and propose a separate engineering decision.

## 4. Check the design

Use the actual repository Make/Bender flow if available. Apply the agreed formatter to touched handwritten HDL and run applicable Slang checks with the correct sources and libraries. Review diagnostics; do not suppress genuine errors or use broad waivers.

If the required flow has not been implemented, use available appropriate tool invocations or add minimal build integration only when it is in scope. Record the actual commands and versions. Do not claim a lint, simulation, synthesis or deployment result without executing the corresponding check.

Run existing relevant tests when feasible. New verification work follows the verification skill; design checks do not replace independent contract-based testing or hardware qualification.

## 5. Hand off

Report:
- Changed files and implementation approach.
- Public contract and backend configuration supported by the change.
- Native mapping, assumptions, constraints and unsupported combinations where applicable.
- Checks executed, tool versions, results and evidence locations.
- Remaining verification work, blockers and any unresolved design questions.

Do not label an implementation qualified until the applicable verification and qualification requirements are met. Keep this workflow minimal until actual reference implementations establish repeatable commands and examples.
