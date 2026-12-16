# Job scripts

One script per CI job that an id of the list of acceptance checks names as evidence: `<job>.sh`, run from the repository root by `run.sh` and by the
job's workflow file `.github/workflows/<job>.yml`. Exit 0 is a pass. The package that makes a job pass adds its script
with the job's file. Until then an id that names the job reports `not built`.
