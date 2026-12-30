# Start the Nearby project in Codex

This folder contains the build plan and test cases. Codex will create the application code in the project you open.

## 1. Choose your folder

- **New project.** Extract the ZIP into a new folder. Open the folder containing `AGENTS.md` and `Nearby_App_Codex_Master.md` in VS Code with Codex or in your preferred Codex workspace. Keep the files together.
- **Existing app.** Read the existing instructions first. Copy the master document into the project root. Merge the other files only where needed. Never overwrite your own `AGENTS.md`, status log or application files. If a workspace uses Git, review local changes before starting.
- **Master file only.** Save the Markdown in the project root and paste the first prompt below. The document includes the complete requirements and tests.

## 2. Paste this into Codex

```text
Read Nearby_App_Codex_Master.md in full and follow the applicable repository instructions.
Inspect this project only. Check existing files and tool versions before changing anything.
Start at P0 in section 10 and implement through P2, including working code and tests.
If a verified phase already exists, preserve it and work on the first missing requirement.
Use the documented defaults for reversible choices. Use local services and synthetic data.
Continue with independent work if a dependency is missing. Do not fake a passing result.
Keep BUILD_STATUS.md current. End with the changed files, actual checks, open risks,
how I can run this build and the next precise task. Do not deploy or spend money.
```

The first milestone covers the local setup, sign-in, location permission screen and a working two-account Nearby demo. Expect the app to start hidden until someone chooses a visibility duration.

## 3. Continue development

In the same project, use this after each milestone.

```text
Read Nearby_App_Codex_Master.md and BUILD_STATUS.md. Check the working tree and verify
the last checkpoint. Implement the next incomplete phase in section 10 end to end.
Run its tests and relevant regressions, update the progress log and report the evidence.
Do not rebuild completed work. Keep the private pilot local unless I ask otherwise.
```

If you want to run all remaining phases in a single task, use the following prompt.

```text
Use Nearby_App_Codex_Master.md and the current BUILD_STATUS.md. Work from the first
unverified task through P7. Complete each available implementation, test it and record
progress before moving on. Continue with independent tasks around blocked services.
Preserve prior user changes. Stay local and use synthetic data. Do not publish, link a
remote database or pay for services. Report any untested device behavior separately.
```

## 4. Check the result

Ask for the exact commands to run the current build and the IDs of the checks that passed. The first useful demo uses two accounts near each other. Verify that hiding either account removes the match. Later, confirm that accepting chat leaves Story screenshots restricted until friendship is confirmed on supported Android devices.

The private pilot keeps your mandatory location entry rule. Public release needs a separate policy review. Do not promise complete screenshot prevention on iPhone.

## Files in this folder

| File | How to use it |
| --- | --- |
| `Nearby_App_Codex_Master.md` | Product requirements, provisional technical choices, eight phases, 38 tests, references and run instructions. |
| `AGENTS.md` | Short working instructions for Codex at the repository root. |
| `BUILD_STATUS.md` | Phase progress, decisions and evidence. Update after each session. |
| `spec/acceptance.csv` | Filterable list of all 38 checks with space for results. |
| `spec/rule_cases.json` | Synthetic inputs and expected outcomes for automated tests. |
