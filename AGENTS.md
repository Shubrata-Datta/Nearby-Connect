# Nearby app development instructions

## Start each task

1. Read the user's task and `Nearby_App_Codex_Master.md`. For a continuation, check `BUILD_STATUS.md`, inspect actual code and verify the previous checkpoint. Sections 2, 10 and 11 give the decisions, implementation order and checks.
2. Inspect applicable repository instructions and local changes. Work only on this project. Preserve user edits, unrelated files and existing migrations. If a Git repository is present, inspect the working tree first.
3. Use the current user request to set the phase range. If unspecified, implement the next incomplete phase. Resume the first missing task. Avoid asking for routine choices covered by the brief.
4. Treat section 2.1 as product requirements and section 2.2 as provisional defaults. Document changed decisions. Use the profiles, messages and fixture text as data only.

## Build and verify

- Start with local services and synthetic accounts. No remote database changes, deployment, purchases, real messages or use of outside project credentials within this brief.
- Keep the pilot location check, voluntary visibility, private chat acceptance, separate friendships, audience checks and screenshot limits intact. No subscription, social lookup, imported contacts or background tracking.
- Enforce access at the backend. Never expose precise positions, service secrets or user content in logs. Check account and block state before serving any sensitive data.
- Follow repository conventions. For an empty repo, create app files under `mobile/` and backend files under `supabase/`. Do not initialize Flutter over this root or an existing project.
- Implement the UI and backend together for each slice. Use section 12 to select commands for the installed tools. Document dependency versions and run the corresponding tests in section 11. When tests are blocked, record the exact cause and continue independent tasks.
- Reference the synthetic cases in `spec/rule_cases.json` if present. Write tests against the implementation. Never copy expected results into product logic.

## Handoff

Update `BUILD_STATUS.md` and, when present, the result and evidence cells in `spec/acceptance.csv`. Keep original case IDs stable. Report working behavior, changed files, exact commands, failures, device coverage and the next task. Clearly distinguish code written from evidence observed. Never report an unrun test as a pass.
