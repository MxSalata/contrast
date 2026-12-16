# Test helpers (`src/test`)

| File | What it is for |
| --- | --- |
| `setup.ts` | Vitest's setup: jest-dom matchers, the jsdom gaps Mantine needs, Floating UI made fast in jsdom, and the end of every test: no element of the document it drew carries a native title. |
| `render.tsx` | `renderUi(ui, { detail, path })`: a piece of the page with its theme and a router. |
| `app.tsx` | `renderPage(hash, options)`: the whole page on the development mock at a hash route. |
| `a11y.ts` | `axeViolations(container)`: axe-core over the document, colour contrast left to a real browser. |
| `dashes.test.ts` | The repository has no en or em dash in its own text, walked from the repository's root (dependencies, builds, caches, hidden folders and `vendor/` left out). |
