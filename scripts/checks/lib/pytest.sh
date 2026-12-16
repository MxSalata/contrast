# Runs a pytest id in the harness's container: the image of lib/pytest/Dockerfile, the tree
# mounted read only, no network, pytest's cache plugin off, after the contest's data files are fetched into the tree
# (dataset_ready in common.sh). Sourced by run.sh.

PYTEST_IMAGE=${CONTRAST_PYTEST_IMAGE:-contrast-checks-pytest:3.12.3-9.2.0}

pytest_image() {
  have docker || { echo "docker not found: a pytest id runs in a container"; return 1; }
  docker image inspect "$PYTEST_IMAGE" >/dev/null 2>&1 && return 0
  docker build -q -t "$PYTEST_IMAGE" "$LIB_DIR/pytest" >/dev/null || { echo "could not build $PYTEST_IMAGE"; return 1; }
}

# run_pytest NAME LOG: exit 0 passed, 1 failed, 3 when the id is not there to run (pytest 4: not found; 5: nothing
# collected; or exit 0 with no test passed, every one skipped or deselected: a test must run).
run_pytest() {
  local name=$1 log=$2 why rc out summary passed
  if ! why=$(pytest_image); then echo "$why" >>"$log"; return 1; fi
  # The engine's tests read the contest's data files; the container has no network, so they are fetched before it.
  dataset_ready "$log" || { echo "the contest's data files could not be put in data/dataset, so $name cannot run" >>"$log"; return 1; }
  echo "image $PYTEST_IMAGE: $(docker run --rm --network none "$PYTEST_IMAGE" sh -c 'python --version; pytest --version' 2>&1 | tr '\n' ' ')" >>"$log"
  out=$(docker run --rm --network none -e PYTHONDONTWRITEBYTECODE=1 -v "$ROOT":/src:ro -w /src "$PYTEST_IMAGE" \
    pytest -p no:cacheprovider -q -rs "$name" 2>&1)
  rc=$?
  printf '%s\n' "$out" >>"$log"
  # The summary line, such as "2 passed, 1 skipped in 0.01s".
  summary=$(printf '%s\n' "$out" | grep -E '^=*[ ]*[0-9]+ [a-z]+.* in [0-9.]+s' | tail -1)
  passed=$(printf '%s\n' "$summary" | grep -oE '[0-9]+ passed' | grep -oE '^[0-9]+')
  echo "pytest exit $rc; passed ${passed:-0}; summary: ${summary:-none}" >>"$log"
  case $rc in
    0) if [ "${passed:-0}" -gt 0 ]; then return 0; fi
       echo "no test of $name passed: every one was skipped or deselected" >>"$log"; return 3 ;;
    4|5) echo "pytest exit $rc: $name was not found or collected nothing" >>"$log"; return 3 ;;
    *) return 1 ;;
  esac
}
