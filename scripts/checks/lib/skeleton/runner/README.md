# Stubs for the check of the stage runner

`../runner.sh` copies these into its own plain containers of the pinned product image, never into the image or the
module: `stages/` stands in for `scripts/stages/`, `cls/Contrast/Stage/` for the stage classes, and
`cls/Contrast/Preflight.cls` for the module's preflight under `preload/`, so that the runner can be driven through every
path before the real bodies exist. Each stub does the least its stage's verify needs, and fails or passes when the check
sets `^ContrastCheck("<stage>", "run" | "verify")` to `"fail"`; `^ContrastCheck("product_loop", "verify")` set to
`"until-run"` fails that verify until the stub's body has run. `^ContrastCheck("ipm", "run")` set to `"nodetail"`
makes the ipm stub fail without its detail line and `"clean"` with a detail line that names a start from clean as its only remedy (`"either"`: a fix that keeps the data, or a
start from clean), and `^ContrastCheck("code", "step")` set to a step's number makes that
step of the module's install fail. `^ContrastCheck("data", "run")` set to `"errors"` makes the data stub return a
check report with a failed check; otherwise it returns one that passes, both of the real report's shape and longer than
2,000 characters; a data stub set to `"fail"` also writes an error line to our log. `^ContrastCheck("interval", "run")` set to
`"fail"` makes the analysis interval line of `AtStart` fail with its sentence, so the start stops after the stages. The preflight stub counts its calls and refuses when `^ContrastCheck("preflight", "run")` is
`"fail"`. `health-answer.cls.part` is the body that stands in for `Contrast.Health.Answer` in the tree's
`Contrast.Health` as the check places it: every readiness check passes unless `^ContrastCheck("ready", "fail")` lists
the ids of those that fail, each with the detail `^ContrastCheck("ready", "detail", <id>)` when it is set, else
`^ContrastCheck("ready", "detail")`, and with
`^ContrastCheck("ready", "until")` set to a number they fail in that many first answers only; it counts its answers in
`^ContrastCheck("ready", "calls")`.
