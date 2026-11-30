# MonOdin coding guidelines

## Technical decisions

Treat implementation suggestions as proposals. When an alternative better serves the goal and constraints, raise it before implementing and explain the tradeoffs.

Flag a focused refactor before adding a feature when it would solve a concrete problem in the existing design, such as duplicated logic or a data layout that makes the new behavior expensive. Explain the scope of the refactor, what it would simplify, and its expected impact on hot paths, allocations, or memory use where relevant.

Back up recommendations with evidence such as official documentation, relevant source code, or a reproducible experiment. When performance drives the decision, compare the options under a representative workload. State any assumptions or uncertainty that could change the recommendation.

## Code layout

Group related statements into short blocks. Use a blank line when the code moves to a different idea, such as from validating inputs to preparing resources or from drawing a scene to presenting it. Keep statements that implement one small idea together so they can be read as a unit.

## Testing

Write or run unit tests only when the developer explicitly requests them. Keep requested unit tests focused on framework behavior. Use playable examples to try the framework by hand. Game rules and gameplay outcomes are outside the unit test scope.

## Visibility

Use Odin's default visibility throughout the framework and game. Keep procedures, types, and state open for other code to access and modify. Omit access modifiers such as `@(private)`.

## Milestone acceptance checks

Keep code used only for milestone acceptance in standalone examples whenever practical. Add a short summary at the smallest useful scope, whether that is a file, function, or block. Label it as an acceptance check, identify the milestone and the behavior it verifies, and make clear that it sits outside the framework implementation. If a check must be inline, mark the exact block it applies to.

## Framework procedures

Write a brief documentation comment directly above each framework-specific procedure. Explain what it does, what each parameter means, and what it returns when it has a return value. Include details such as units, ownership, or failure behavior when callers need them. Write for someone using the framework for the first time and keep the comment focused on how to use the procedure.

## README

Write README.md for developers who are new to the project. Explain what MonOdin is and how to get it running. Include the prerequisites, setup steps, and commands a developer needs to build, run, and check their setup. Put agent instructions in AGENTS.md and milestone tracking and implementation notes in PLAN.md.
