# Design item flow

Foreman runs every design item through its design track (Foreman's ADR 0120). One design item carries the whole design of one feature: the Designer's two options, Diadem's pick, and the finished components and screens. It keeps one branch and one pull request (Foreman's D-220 and D-509). Foreman moves the item from state to state; no agent moves it. An agent reports its result, and Foreman checks the evidence before the item moves.

The **`design/` tree is designer-only.** See [Who edits what](./component-gallery.md#who-edits-what) for who may edit `design/`, `components/` and `screens/`.

## States

| #   | State                        | Who acts | What happens                                                                                                                                                                                                                                                                   |
| --- | ---------------------------- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1   | Ready for design exploration | Designer | Waits for Foreman to start the Designer's run.                                                                                                                                                                                                                                 |
| 2   | In design exploration        | Designer | Builds exactly two options as real components and screens, each in `design/<area>/<feature>/options/<name>/`. CI renders the screens, and Foreman sends them to Diadem as one visual-approval request.                                                                         |
| 3   | Waiting for Diadem           | Diadem   | Diadem picks one option, asks for changes, or rejects. This is the only approval in the design track, and nothing approves automatically. Changes or a rejection send the item back to row 2 with Diadem's words.                                                              |
| 4   | Finishing design             | Designer | Moves the picked option's components into `components/<name>/` and its screens into `screens/<feature>/`, keeping each screen's id. Adds the states the screens do not show, accessibility, tests and each screen's own behaviour, and writes the pick into `design/BRIEF.md`. |
| 5   | In QA review                 | QA       | Reviews the acceptance criteria, the new states, accessibility, tests, scope and code standards, and checks that every option folder is gone. QA never judges how a locked screen looks. On a pass, Foreman merges the pull request.                                           |
| 6   | Verifying on staging         | QA       | Confirms the merged change works on staging.                                                                                                                                                                                                                                   |
| 7   | Done                         | Foreman  | The developer item that waits on this design item can start.                                                                                                                                                                                                                   |

Foreman removes the folders of the options Diadem did not pick. Once the Designer has moved the picked option, no option folder may remain, so the item reaches row 5 only when the pull request carries none.

## The screen lock

Diadem's pick fixes how the approved screens look. At each new head in Finishing design and In QA review, Foreman checks, with no model, that CI drew every approved screen again pixel for pixel. It posts the result as a comment on the pull request (Foreman's D-546 and D-557).

- **When a screen changed in Finishing design:** the Designer's report is refused, and the next run is told which screens changed.
- **When a screen changed in In QA review:** the merge is refused and the item goes back to Finishing design.

The Designer restores the look, or stops and says so when a screen must change. Each refusal counts as a failure, and repeats escalate to Foreman's Council.

## The developer item

Each design item gets a developer item that waits on it. Once the design item is Done, the Developer wires the finished components and screens to data and the API. The Developer changes `components/` and `screens/` only for props or tiny non-design wiring fixes. A design item that only restyles existing components, with nothing to wire, gets no developer item (Foreman's D-241).

## Older features

Before Foreman's ADR 0120, a design item wrote a spec, `design/<area>/<feature>/spec.md`, and built gallery components from it. Older features keep their specs as history, listed in [design/README.md](../design/README.md). A new design item writes no spec.

Related: [component gallery](./component-gallery.md) (directories, screens, and the screenshots Foreman reads). Decision records: [ADR 0004](./decisions/0004-component-gallery.md) for the gallery, and Foreman's ADR 0120 for the design track on built screens.
