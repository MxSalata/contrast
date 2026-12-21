# Test helpers (`src/test`)

| File | What it is for |
| --- | --- |
| `setup.ts` | Vitest's setup: jest-dom matchers, the jsdom gaps Mantine needs, Floating UI made fast in jsdom, and the end of every test: no element of the document it drew carries a native title. |
| `render.tsx` | `renderUi(ui, { detail, path })`: a piece of the page with its theme and a router. |
| `app.tsx` | `renderPage(hash, options)`: the whole page on the development mock at a hash route. |
| `a11y.ts` | `axeViolations(container)`: axe-core over the document, colour contrast left to a real browser. |
| `refuseStarts.ts` | `refuseStarts(times, answer)`: a stand-in in front of the development data that refuses the page's next starts (`POST /workspace`) with the answer given, as the demo does when it cannot open another workspace. |
| `tourTable.ts` | The tour's words as a table: every card, and the finish, in every state a workspace can be in, which the tour's tests hold the page to. |
| `dashes.test.ts` | The repository has no en or em dash in its own text, walked from the repository's root (dependencies, builds, caches, hidden folders and `vendor/` left out). |
| `headingFocus.test.ts` | A heading that takes the focus when a view opens shows no focus outline, while the controls reached with the keyboard keep theirs. |
| `stylesheets.test.ts` | Every style sheet of the page, in the sources, the public files and the committed build, holds ASCII alone, so a gateway that does not say UTF-8 shows no wrong characters. |
