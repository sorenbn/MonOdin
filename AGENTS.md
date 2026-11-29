# MonOdin coding guidelines

## Code layout

Group related statements into short blocks. Use a blank line when the code moves to a different idea, such as from validating inputs to preparing resources or from drawing a scene to presenting it. Keep statements that implement one small idea together so they can be read as a unit.

## Milestone acceptance checks

Keep code used only for milestone acceptance in tests or examples whenever practical. Add a short summary at the smallest useful scope, whether that is a file, function, or block. Label it as an acceptance check, identify the milestone and the behavior it verifies, and make clear that it sits outside the framework implementation. If a check must be inline, mark the exact block it applies to.

## Framework procedures

Write a brief documentation comment directly above each framework-specific procedure. Explain what it does, what each parameter means, and what it returns when it has a return value. Include details such as units, ownership, or failure behavior when callers need them. Write for someone using the framework for the first time and keep the comment focused on how to use the procedure.

## README

Write README.md for developers who are new to the project. Explain what MonOdin is and how to get it running. Include the prerequisites, setup steps, and commands a developer needs to build, run, and check their setup. Put agent instructions in AGENTS.md and milestone tracking and implementation notes in PLAN.md.
