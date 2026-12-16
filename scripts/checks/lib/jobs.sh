# CI jobs as evidence. Until the public repository runs a job, its script run on a sandbox
# VM, with its output under evidence/, is the dated record. A job named in the list of acceptance checks is built when its workflow file
# .github/workflows/<job>.yml and its script scripts/checks/lib/jobs/<job>.sh both exist; run.sh runs the script.
# Sourced by run.sh.

# run_job JOB LOG: exit 0 when the job's script passes.
run_job() { ( cd "$ROOT" && bash "$LIB_DIR/jobs/$1.sh" ) >>"$2" 2>&1; }
