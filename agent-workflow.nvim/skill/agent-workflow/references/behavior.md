# Behavior file

`changes/<change>/behavior.feature` holds the behavior the user agreed to, as Gherkin scenarios. The project's own test library runs them; do not add Cucumber.

The file is optional. Use it for business rules and flows a user can see. Skip it for refactors, plumbing, and small fixes. The why and the scope stay in `proposal.md`, and the approach in `design.md`.

## Write and approve

- Draft it with the user from `proposal.md`, before the tasks, using the template. Ask about unclear cases with `# <id> >>> question` lines.
- Describe what a user or API client sees, not classes, tables, or selectors.
- Use one `When` per scenario, and real values (`$600`, not "a large amount").
- Starting factory mode on the change approves the file. In pair mode, stop after the draft and wait for the user to approve it.
- After approval, change a scenario only when the user asks. If one looks wrong, is missing or can't be met, write a question at that spot and set the task to `PENDING`.
- In factory mode, do not create the file when it is missing; work without it.

## Link tasks to scenarios

Name the scenarios a task delivers on a `Scenarios:` line under it, separated by ` · `:

```
- [ ] Hold rewards over the limit
  Scenarios: Reward above the limit · Reward at the limit
```

Every scenario belongs to at least one task. A task with no visible behavior needs no `Scenarios:` line.

## Map scenarios to tests

The names in the test output match the file, word for word:

| Gherkin | RSpec | Vitest |
| --- | --- | --- |
| `Feature` | `RSpec.describe` | `describe` |
| `Rule` | `context` | `describe` |
| `Given` | `context "given …"` | `describe("given …")` |
| `When` | `context "when …"` | `describe("when …")` |
| `Then` | `it "then …"` | `it("then …")` |
| `Scenario Outline` | loop over the examples | `describe.each` |

- The scenario title stays in the feature file; the test path is feature, rule, given, when, then.
- Join `And` and `But` lines into the block they follow (`"given an admin and a $500 limit"`), so the nesting stays shallow. Fold a `Background` into the `given` block the same way.
- Scenarios with the same `Given` can share its block.
- Keep a `Then` and its `And` lines in one `it`. Split them only when separate failures help.
- RSpec: put each block's values in `let`.
- Vitest: keep fixed values as `const` in the block, and do the setup and the action inside `it` or a small helper. Do not reassign `let` variables in nested `beforeEach` blocks.
- Other libraries: use their nested blocks the same way.
- Use this wording only in tests that implement a feature file. Leave other tests in the repo's style.

```ruby
RSpec.describe "Reward approval" do
  context "Rewards over the limit need approval" do
    context "given an organization with a $500 approval limit" do
      let(:organization) { create(:organization, approval_limit: 500) }

      context "when a member sends a $600 reward" do
        let(:reward) { send_reward(organization, amount: 600) }

        it "then the reward is held for approval" do
          expect(reward).to be_held
        end
      end
    end
  end
end
```

## Check before DONE

A task with a `Scenarios:` line is `DONE` only when, for each scenario:

1. The test output (`rspec --format documentation`, `vitest run --reporter=verbose`) shows its full path, and it passes. Skipped or pending does not count.
2. The test body does what the text says: the same values, the real action, and an expectation that fails when the behavior is missing. Matching names prove nothing on their own.

List the scenario tests first in the task's tour.

## When the change is done

Merge the scenarios into `specs/<capability>.feature`, replacing the ones this change made out of date.
