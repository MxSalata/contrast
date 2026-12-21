# Installing Contrast

The start is in the README's [Run it yourself](https://github.com/MxSalata/contrast#run-it-yourself): what you need, the three lines, the address to open and how long the first start takes. This guide repeats the start under [With Docker](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-docker) and holds the rest: the check before the first start, the stages, the passwords, the settings, a start that stops, updating, removing, and the package manager's route.

There are two ways to install Contrast. With Docker you get everything in three running containers, on the contest's data, with nothing to set up: the instance, the web gateway, and weather, which serves the recorded humidity. With IPM the same package goes into a Supply Chain Orchestrator instance you already have.

## With Docker

You need Git and Docker with Compose 2.24 or later; 4 GB of memory for Docker and 12 GB of free disk recommended. No key or account. No step needs sudo once Docker runs for your user.

The first build needs internet access to GitHub to download the data files; a failed fetch prints a line beginning `contrast dataset failed:`. More under [Supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms). The page opens on port 8080, unless you put a line such as `CONTRAST_WEB_PORT=8090` in a file named `.env` beside `docker-compose.yml`. The start command itself prints no address: it ends with lines that read `Healthy`, a line for each container that keeps running (`contrast-init`, which prepares the volumes and stops, reads `Exited`), and the last line of the start's log names the address ([the six stages](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#the-six-stages-of-the-first-start)).

**Before the first start**, run the first two lines below (`git clone` and `cd contrast`), then this check, then the third line (`docker compose up -d --wait`):

```shell
./scripts/preflight.sh
```

It checks Docker, Compose, the port, memory, disk and the number of CPUs, and if something is in the way it says what to change. It refuses to go on with less than 2 GiB of memory for Docker or less than 8 GB of free disk. It also refuses when Docker has more CPUs than the Community Edition's licence allows, unless `COMPOSE_FILE` names `docker-compose.cores.yml` beside `docker-compose.yml`. It is a bash script: on Windows, run it in Git Bash or WSL. Its lines are under [If it does not start](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#if-it-does-not-start).

```shell
git clone https://github.com/MxSalata/contrast.git
cd contrast
docker compose up -d --wait
```

While the third line runs the first time, it prints several hundred lines of the images' build, most of them starting `#`; then lines that read `Waiting` while the instance goes through its six stages, often a minute or more with nothing new; then lines that read `Healthy`, and it returns. Once the `Waiting` lines show, run `docker compose logs --follow --no-log-prefix contrast | grep "^contrast "` from a second terminal in the same folder to watch the stages as they end; Ctrl+C ends it ([the six stages](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#the-six-stages-of-the-first-start)).

What the three lines do:

1. `git clone` copies the repository: the code, the built page and the package manager's installer. The contest's 17 data files (4.6 MB) are not in it: the first build downloads them from the organisers' repository at a fixed commit and checks each against `data/dataset/SHA256SUMS`. Nothing is mounted from your disk at run time; the files stay in the built image, so later starts download nothing.
2. `cd contrast` moves into the folder the clone made.
3. `docker compose up -d --wait` builds three images the first time (Contrast on top of the contest's product image, the web gateway, and weather, the recorded humidity on nginx), starts them, and returns when Contrast answers that it is ready, or with an error within seconds if the start stopped. After its last `Waiting` line it may print nothing for a minute or more; that is normal. A short-lived container, `contrast-init`, prepares the two volumes first and then exits; that is expected. The first start prepares the instance in six stages, below. On later starts each finished stage is checked and skipped, and its line reads `contrast stage <name> skipped <n>s already done, checked`; when the build has changed, the start loads the code again.

Then open <http://localhost:8080/contrast/>, with your port if you changed it. If the command ends with an error instead, see [If it does not start](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#if-it-does-not-start). A terminal's `curl` needs `-L` and shows nothing but the loading screen, since the browser draws the page; with no desktop, check the start with `./scripts/verify.sh` ([Run it yourself](https://github.com/MxSalata/contrast#run-it-yourself)).

**Docker on a server or a virtual machine?** From another computer the page does not answer: the port is published on `127.0.0.1`. From your own computer, open a tunnel to it, keep it open, and open the same address in your own browser:

```shell
ssh -L 8080:localhost:8080 <user>@<server>
```

Or, on a network you trust, put `CONTRAST_BIND_ADDRESS=0.0.0.0` in `.env` before the start (after it, start again with `docker compose up -d --force-recreate --wait`), then open `http://<server>:8080/contrast/`. The page and its API need no sign-in, so they then answer anyone who can reach that machine, and the Management Portal, behind its sign-in, is reachable there too.

If the tunnel prints `administratively prohibited` and the page does not open, the server's SSH does not allow tunnels (`AllowTcpForwarding no` in its settings): use `CONTRAST_BIND_ADDRESS` as above, or ask whoever runs the server.

### On Windows, on Docker Desktop, or with many CPUs

- In PowerShell, to start on another port: `$env:CONTRAST_WEB_PORT=8090; docker compose up -d --wait`, then open the page on that port.
- In PowerShell, to read the start's own lines: `findstr /B /C:"contrast "` in place of `grep "^contrast "`.
- In Windows PowerShell, `curl` is another command: type `curl.exe` in its place, as in `curl.exe -L` for the page.
- In Windows PowerShell, write `.env` with `Set-Content`, as in `Set-Content .env 'CONTRAST_WEB_PORT=8090'`. `echo CONTRAST_WEB_PORT=8090 > .env` writes the file as UTF-16, and every Compose command then stops on it.
- The package manager's way below gives a host port for Windows, where its port can be reserved, and the Git Bash form of its `chown` line.
- On Docker Desktop the start takes a few minutes.
- More than 20 CPUs in Docker? The Community Edition's licence allows 20: put `COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml` in `.env` before the start (on Windows, `;` in place of `:`).

**The check without python3.** `./scripts/verify.sh` needs bash and python3, and Windows has no python3 until you install Python (the `python3` it offers opens the Microsoft Store). This line runs the same check inside Contrast's own image, which holds both, against the running start, from the clone's folder; it ends on PASS as the script does, whatever port the page is on. In PowerShell:

```powershell
docker compose run --rm --no-deps -v "${PWD}:/repo" --entrypoint bash contrast /repo/scripts/verify.sh http://gateway
```

In cmd:

```bat
docker compose run --rm --no-deps -v "%cd%:/repo" --entrypoint bash contrast /repo/scripts/verify.sh http://gateway
```

In Git Bash, which would otherwise rewrite the path `/repo/...`:

```shell
MSYS_NO_PATHCONV=1 docker compose run --rm --no-deps -v "$(pwd -W):/repo" --entrypoint bash contrast /repo/scripts/verify.sh http://gateway
```

Or check by eye: the page opens, and the start's own lines end on `contrast ready` and the task lines after it.

### The six stages of the first start

Each stage prints one line when it ends. This command shows those lines, the first line `contrast starting`, the line that says Contrast is ready and the four task lines after it, without the instance's own start-up messages. Each line appears as soon as its stage ends, so you can also run it from a second terminal while the start is still waiting:

```shell
docker compose logs --follow --no-log-prefix contrast | grep "^contrast "
```

On Windows without Git Bash or WSL, the same in PowerShell or cmd:

```powershell
docker compose logs --follow --no-log-prefix contrast | findstr /B /C:"contrast "
```

Ctrl+C stops the watching while the start goes on.

| # | Stage | What it does | The line it prints ends with | About |
|---|---|---|---|---|
| 1 | `instance` | Checks the product image and that its data folder is writable, then replaces the image's expired default passwords with one generated password | `admin password generated` | 6 s |
| 2 | `ipm` | Installs the package manager, IPM 0.10.10, from the installer in the repository, only after its SHA-256 matches the value kept beside it | `package manager 0.10.10 installed from vendor/ipm` | 47 s |
| 3 | `code` | Loads Contrast's package: its classes, the allocation engine, the page, the web applications, roles and users | `application loaded` | 13 s |
| 4 | `data` | Loads the contest's 17 data files into the product's tables, into empty tables only, and checks what it loaded | `contest data loaded: 31 of 31 checks passed` | 17 s |
| 5 | `workspace` | Makes the first plan of the Friday snapshot | `504 open orders: 173 ready, 139 short, 192 whose stock expires too soon` | 9 s |
| 6 | `product_loop` | Registers Contrast's items in the product's production and starts them, so shortages become issues in the product | `Contrast's items running in Supply Chain Orchestrator's production` | 14 s |

When the product's loader leaves a table short, the stage empties the tables and loads once more; its line then ends `, after a second load (the first filled only N of 17 tables)`, and the lines `contrast log warn stage_data_load ...` above it keep what the first load said.

The seconds are from one real first start, on a fresh volume with the product images already downloaded. For a first start that completes, the command above prints:

```text
contrast starting
contrast stage instance done 6s admin password generated
contrast stage ipm done 47s package manager 0.10.10 installed from vendor/ipm
contrast stage code done 13s application loaded
contrast stage data done 17s contest data loaded: 31 of 31 checks passed
contrast stage workspace done 9s 504 open orders: 173 ready, 139 short, 192 whose stock expires too soon
contrast stage product_loop done 14s Contrast's items running in Supply Chain Orchestrator's production
contrast ready: open http://localhost:8080/contrast/
contrast task 1, late deliveries by supplier: 40.4% late against the promised date (673 of 1,667 deliveries); most often late: North Pole Confections, 44.4% after its promise, 5.6% after our date
contrast task 2, next lot to use: for Gingerbread Cookies (10 ct), lot 7c6c1fec, which expires 4 Jan 2027
contrast task 3, humidity alerts: damp spell, 11 hours (replay)
contrast task 4, dashboard: 7 KPIs, http://localhost:8080/contrast/bi/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Contrast/Warehouse.dashboard
```

The address in the line `contrast ready` carries your port when you change it. After it the start prints four lines that start `contrast task`: what the four contest tasks answer on this data. If a stage fails, its line says `failed` and why, the start stops there, and the last line says what to do: see [If it does not start](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#if-it-does-not-start).

### The administrator password

The first start generates one password of 24 letters and digits for the instance's administrator accounts, `SuperUser` among them, and keeps it in Contrast's volume at `/durable/contrast/admin-password.txt`. It is not printed in the logs. To read it:

```shell
docker compose exec contrast cat /durable/contrast/admin-password.txt
```

In Git Bash on Windows, which rewrites paths that start with `/`, use this instead:

```shell
MSYS_NO_PATHCONV=1 docker compose exec contrast cat /durable/contrast/admin-password.txt
```

You need it for the instance's Management Portal, which the gateway also serves, at <http://localhost:8080/csp/sys/UtilHome.csp> (sign in as `SuperUser`); the product's worklist, which the judges' guide opens in steps 3 and 6, is a page of that portal, and needs only the user `contrast_worklist`, whose password the page shows beside the worklist's link on a local install. Signed in as that user, press **Logout** at the top of the worklist before you open the portal's other pages as `SuperUser`. The board itself needs no sign-in.

To choose the password yourself, set `CONTRAST_ADMIN_PASSWORD` in `.env` before the first start. Then no file is kept: the password is the value in `.env`. Changing the value after the first start does not change the password, because the next start checks the finished stage and skips it. To use a new password, begin again from clean (below).

The IRIS BI dashboard under `/contrast/bi/` signs in as `contrast_viewer`. The first start generates its password too and keeps it in the instance's manager folder. To read it (in Git Bash on Windows, put `MSYS_NO_PATHCONV=1 ` in front of it):

```shell
docker compose exec contrast grep contrast_viewer /durable/iris/mgr/contrast/users.txt
```

On a local install the board gives the same user and password under Dashboard in Contest tasks: press **Show the sign-in**.

The product's worklist signs in as `contrast_worklist`, a user limited to the worklist, which lists the open tasks. The page shows its password under the worklist's links (**Show the sign-in**); the same file holds it (in Git Bash on Windows, put `MSYS_NO_PATHCONV=1 ` in front of it):

```shell
docker compose exec contrast grep contrast_worklist /durable/iris/mgr/contrast/users.txt
```

### Settings

Every setting has a default, so you need none of them. To change one, create a file named `.env` beside `docker-compose.yml` with one line per setting, for example `CONTRAST_WEB_PORT=8090`, then start with this one line:

```shell
docker compose up -d --force-recreate --wait
```

The same line starts again after a start that stopped. `.env.example` lists every setting, commented out with its default. The ones you are most likely to want:

| Setting | Default | What it does |
|---|---|---|
| `CONTRAST_WEB_PORT` | `8080` | The port on your machine where the page is published |
| `CONTRAST_BIND_ADDRESS` | `127.0.0.1` | The address the port is published on. `0.0.0.0` makes it reachable from other machines on your network |
| `CONTRAST_ADMIN_PASSWORD` | empty: generated | The administrators' password, used at the first start |
| `CONTRAST_LOAD_DATA` | `1` | What the first start loads into the product's tables: `1` the contest's 17 data files, into empty tables only; `0` nothing, for tables that already hold the data; `bom` only the recipes. Any other value stops the start at stage `data`, naming the value |
| `CONTRAST_WEATHER_SOURCE` | `fixture` | `fixture` replays the recorded humidity, read over HTTP from the weather container; `live` reads Open-Meteo's forecast for the warehouse; `off` reads none |
| `CONTRAST_WEATHER_REPLAY_URL` | `http://weather/fixture.json` | The replay address, read over HTTP or HTTPS. Empty, or no line, reads the weather container |
| `CONTRAST_HUMIDITY_THRESHOLD_PCT` | `80` | The humidity, in percent, at which an hour counts as damp |
| `CONTRAST_HUMIDITY_MIN_HOURS` | `3` | How many damp hours in a row make a damp spell |

A request to the live weather service is sent only when the server's certificate verifies; otherwise it is refused, with the reason.

Every setting, with what reads it: [docs/SETTINGS.md](https://github.com/MxSalata/contrast/blob/main/docs/SETTINGS.md). Never commit a `.env` that holds a key or a password.

### Start again, stop, update, remove

One command for each. Run each from the folder of the copy, `contrast`.

**Start.** The third of the three lines starts Contrast, the first time and after a stop. A later start carries on where the last start stopped, with your data and its finished stages skipped:

```shell
docker compose up -d --wait
```

**Stop.** Everything is kept:

```shell
docker compose down
```

**After a changed setting in `.env`, or after a start that stopped,** start with this line instead. It makes the containers again, so they read `.env`:

```shell
docker compose up -d --force-recreate --wait
```

**Update.** After git pull, the same start line runs the new code: the start sees that the build changed, loads the code again in about 15 seconds and keeps your data. Its line for stage code then ends `the build changed: application loaded again, data kept`, as in `contrast stage code done 19s the build changed: application loaded again, data kept`. Every start builds the images first, from cached layers in seconds:

```shell
git pull
docker compose up -d --wait
```

Plans and decisions made before the update are kept too. `./scripts/verify.sh` holds the start to a workspace without decisions, so after a release it fails and says `press Reset this workspace on the page, then run this again`: press **Reset this workspace**, then run it again.

**Download ZIP.** GitHub's **Download ZIP** works as the clone does: unpack it, then run the same lines from the folder it makes, `contrast-main`. Where an unzip tool drops the scripts' executable marks, `./scripts/preflight.sh` and `./scripts/verify.sh` answer `Permission denied`: run them as `bash scripts/preflight.sh` and `bash scripts/verify.sh`.

**A copy without Git,** such as a downloaded archive, does not know its commit: "How this was calculated" then says "Built from a copy that names no commit or tag." To name it, add `CONTRAST_BUILD_COMMIT=<the commit's id>` and, for a release, `CONTRAST_BUILD_TAG=<the tag>` to `.env` (the check before the start then warns that these names are not in `.env.example`; that warning needs nothing), then start again with `docker compose up -d --wait`.

**A second copy on the same machine.** Every copy is the Compose project `contrast`, whatever its folder, so a start in a second copy's folder takes over the first copy's containers and data, with no warning. To run a second copy, give it a project name of its own and a free port, and give the same `-p` to every later command for that copy, `down` and `logs` included:

```shell
CONTRAST_WEB_PORT=8090 docker compose -p contrast2 up -d --wait
```

**Begin again from clean.** This deletes Contrast's data, its plans and decisions, and the generated passwords. Remove the containers and Contrast's volumes, then start: it is a first start again, with all six stages and a new password:

```shell
docker compose down -v
docker compose up -d --wait
```

**Remove everything**, Contrast's data and the three images it built included:

```shell
docker compose down -v --rmi all
```

If you started a container of the product's image yourself, as the package manager's short way below does, remove that container and its image next, before the build cache, which keeps the image's layers while the image is there:

```shell
docker rm -f sco
docker image rm containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3
```

The first build also kept the layers it downloaded and built, the two product images it was built on among them, in Docker's build cache (about 6.5 GB), not as images of their own. This frees them, and the unused build cache of every other project on this machine too:

```shell
docker builder prune -f
```

`docker system df` then shows what Docker still keeps.

A start that stops: [If it does not start](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#if-it-does-not-start).

## With IPM, into an existing instance

**By name, from the community package registry.** Where IPM lists the community package registry, `pm.community.intersystems.com`, Contrast installs by its name in namespace `SC`, with no copy of the repository: `zpm "install contrast -Dload=1"`, then the check that **Install Contrast** gives after it. What the instance needs is listed below; **Add IPM** says how to add IPM and how to tell whether it lists that registry, and **Install Contrast** says what `-Dload=1` loads and where an install by name keeps the package.

The same package that the Docker route loads can go into a Supply Chain Orchestrator instance you already have. You need:

- InterSystems IRIS 2026.1 with the supply chain product `isc-supply-chain` 1.7.3, as in the contest's image, and its namespace `SC`;
- Interoperability enabled in `SC`;
- a terminal session as a user with the role `%All`, because the install creates users, roles and web applications;
- IPM. The contest's image does not include it, and the first step below adds it. The repository holds the installer Contrast itself uses, IPM 0.10.10, in `vendor/ipm/`.

You need not check the instance, the namespace or your role yourself: the install checks them before it changes anything, and refuses with one line that says what is wrong (the table under step 2).

**A fresh container of the product's image, the short way.** Every line below is explained in the steps after it. No container yet? This line starts a container named `sco`, with the instance's web server on port 52773; then use `sco` in place of `<container>`:

```shell
docker run -d --name sco -p 127.0.0.1:52773:52773 containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3
```

It is ready for the next line when `docker ps` shows `(healthy)` in its status.

On Windows the port can lie in a range that Windows keeps for Hyper-V (52770 to 52869 on the PC where it was run). The line then stops with `bind: An attempt was made to access a socket in a way forbidden by its access permissions.` and leaves `sco` in the state Created: remove it with `docker rm -f sco`, start it on host port 9773 instead, and open `http://localhost:9773/contrast/index.html` once Contrast is installed:

```shell
docker run -d --name sco -p 127.0.0.1:9773:52773 containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3
```

On your machine, with the container's name in place of `<container>`, put a copy of the repository into the container:

```shell
docker exec <container> bash -c "curl -sSL https://github.com/MxSalata/contrast/archive/refs/heads/main.tar.gz | tar -xz -C /home/irisowner"
```

Or, from the folder that holds your clone, `contrast`, copy the clone in and give it to the instance's user:

```shell
docker cp contrast <container>:/home/irisowner/contrast-main
docker exec -u root <container> chown -R irisowner /home/irisowner/contrast-main
```

In Git Bash, put `MSYS_NO_PATHCONV=1 ` in front of the `chown` line, which Git Bash would otherwise rewrite to a Windows path.

Check the package manager's installer in that copy; it prints `zpm-0.10.10.xml: OK`:

```shell
docker exec <container> bash -c "cd /home/irisowner/contrast-main/vendor/ipm && sha256sum -c zpm-0.10.10.xml.sha256"
```

Open the instance's terminal, `docker exec -it <container> iris session iris`, and run these lines in turn:

```text
zn "%SYS"
do $system.OBJ.Load("/home/irisowner/contrast-main/vendor/ipm/zpm-0.10.10.xml","c-d")
zpm "enable -map -globally"
zn "SC"
zpm "load /home/irisowner/contrast-main/ -Dload=1"
do ##class(Contrast.Setup).Verify()
```

The installer line prints several hundred lines as it compiles IPM; those that begin `WARNING: Target directory` are IPM's own and need nothing. When the check's last line starts with `Contrast is installed and ready`, open `/contrast/index.html` on the port your Management Portal uses: for the container `sco` above, <http://localhost:52773/contrast/index.html>. Keep the copy in place while Contrast is installed: the allocation engine's Python code is read from it.

Contrast calls the product's REST API at `http://127.0.0.1:52773/api/SC`, the instance's own web server inside the product's image, unless the IRIS process's environment sets `CONTRAST_PRODUCT_API_BASE`. If the instance's web server is elsewhere, set that variable, before the install, to its address followed by `/api/SC` (for a container, with `-e` or under `environment:` in the Compose file):

```text
CONTRAST_PRODUCT_API_BASE=http://<host>:<port>/api/SC
```

**What it changes in the product**, so you know before you install. No class of the product is changed. The install adds the two custom fields below, Contrast's KPI definitions and Contrast's items in the production `SC.Core.BP.SCDefaultProduction`, and sets the interval of the product's issue analysis queue (`Queue Issue Analysis`, set to 2 seconds so an analysis starts within seconds). For the runs of Scenario Analysis it adds the template `ContrastDeliveries` with its transformation, validation, impact and rules, the production item `Contrast.SAM.NoAction` (the runs' call action, which does nothing) and the task `Contrast delete old snapshots` (the product's own `SC.Core.Tasks.DeleteOldSnapshots`, once a day), and sets the pool of `Run Scenario Analysis` and the interval of `Queue Scenario Analysis` to the settings `CONTRAST_SCO_POOL` and `CONTRAST_SCO_POLL_SECONDS`; the uninstall puts both values back, removes that task and resolves every finished run Contrast started; the product keeps each run's snapshots, the resolved ones marked inactive, with their tables in the namespace's `SAM` package. When a release reserves stock, Contrast writes the reserved quantity (`quantityReserved`) on the lots it reserves; `CONTRAST_RESERVATION_MIRROR=0` switches that off, and it stays off when the product's lots already held reserved quantities before Contrast's first start. When a receipt is recorded in the warehouse's own workspace, Contrast adds its packs to the product's inventory as a lot whose uid starts `contrast-`, with the expiry date entered; a reset of that workspace and the uninstall remove those lots. The same switch off keeps receipts in Contrast's tables too. It also makes `SuperUser` a workflow user in the inspection tasks' role, so those tasks reach the product's own Workflow inbox; the uninstall keeps that user and names it. Nothing else of the product's configuration changes.

The page and its API need no sign-in: anyone who can reach the instance's web server can decide and release. Only the IRIS BI dashboard asks for a password.

**On the contest's own setup.** The organisers' setup example ([sco-community-setup-example](https://github.com/intersystems-community/sco-community-setup-example)) runs the product's image as the service `sco`, with the web gateway in front of it. On Linux, make its `external` folder and give it to the instance's user before the first start (`mkdir external && sudo chown 51773:51773 external`); otherwise the instance stops with `Cannot create target: /external/dur/`. A terminal on the instance, from the folder of that setup's `docker-compose.yml`, signs in as the instance's owner, who holds `%All`:

```shell
docker compose exec sco iris session iris
```

The commands below are written for that setup. With any other container of the product, the terminal is `docker exec -it <container> iris session iris`, and the page is on the port your Management Portal uses.

**First, put a copy of the repository where the instance's user can write.** The install reads the package from the copy, and with `-Dload=1` or `-Dload=bom` it downloads the contest's data files into the copy's `data/dataset/` folder. From a copy that user cannot write to, the install stops and keeps nothing: on an instance without Contrast it stops at once, before IPM compiles the package; where Contrast is installed already, IPM compiles the package first. Its last line names the folder, that user and what to do: `ERROR! Contrast was not installed and nothing of this install was kept: /tmp/contrast/data/dataset/ cannot be written by irisowner; give the copy to that user, or unpack it in a folder that user owns, then run the install again`. The product's image has no `git`, so IPM's own `zpm "load https://github.com/<owner>/<repository>.git"` stops there with `git: command not found`: put the repository's archive into the container instead. With the organisers' setup, from the folder of its Compose file (the service is `sco`):

```shell
docker compose exec sco bash -c "curl -sSL https://github.com/MxSalata/contrast/archive/refs/heads/main.tar.gz | tar -xz -C /home/irisowner"
```

With any other container of the product:

```shell
docker exec <container> bash -c "curl -sSL https://github.com/MxSalata/contrast/archive/refs/heads/main.tar.gz | tar -xz -C /home/irisowner"
```

Either way the copy is `/home/irisowner/contrast-main/` and belongs to the instance's user, `irisowner`. A copy made another way, such as `docker cp` of a clone, belongs to another user: give it to the instance's user before you install. From the folder that holds your clone, `contrast`:

```shell
docker cp contrast <container>:/home/irisowner/contrast-main
docker exec -u root <container> chown -R irisowner /home/irisowner/contrast-main
```

In Git Bash, put `MSYS_NO_PATHCONV=1 ` in front of the `chown` line, which Git Bash would otherwise rewrite to a Windows path.

Keep the copy in place while Contrast is installed: the allocation engine's Python code is read from it.

For an instance that is not a container, unpack the archive as the user the instance runs as, or give the folder to that user.

**How long it takes.** On a fresh container, a minute or two of commands: 15 to 45 seconds for IPM, 10 to 25 for the install and 15 to 45 for the check, which prints nothing while the data loads. When the product's loader leaves a table short, the data loads a second time and the check takes a few minutes; its data line then says `after a second load`.

**1. Add IPM** in `%SYS`, if the instance does not have it. Ask first:

```text
zpm "version"
```

When IPM is there, it answers with IPM's version in each namespace that has it. If it answers for `%SYS`, IPM is there: run only the last line below, `zpm "enable -map -globally"`, in `%SYS`. It changes no package registry. `SC` is listed with `Installed In: %SYS` even before that line, and without it the install in `SC` stops with `User defined document 'contrast.ZPM' not supported`. An instance without IPM answers `IPM is not installed. No namespace found with IPM enabled.`

The lines below load the installer in the repository's `vendor/ipm` folder and make IPM answer in every namespace, `SC` included. They need no package registry and change none: `zpm "repo -list"` prints the same list before and after them. Run them in `%SYS`, not in `SC`: in `SC`, IPM's installer stops with `Object open failed because 'Name' key value of 'zpm' was not found`, because that namespace already lists the product's own modules.

Check the installer first, in your copy, where the install reads it. It should print `zpm-0.10.10.xml: OK`. In the container, after the lines above:

```shell
docker exec <container> bash -c "cd /home/irisowner/contrast-main/vendor/ipm && sha256sum -c zpm-0.10.10.xml.sha256"
```

In a clone on your machine, from the repository's folder, before you copy it in:

```shell
cd vendor/ipm
sha256sum -c zpm-0.10.10.xml.sha256
```

On macOS, which may not have `sha256sum`, the second line is:

```shell
shasum -a 256 -c zpm-0.10.10.xml.sha256
```

Then, in an IRIS terminal, with the path to your copy (`/home/irisowner/contrast-main/` after the lines above):

```text
zn "%SYS"
```

```text
do $system.OBJ.Load("/path/to/contrast/vendor/ipm/zpm-0.10.10.xml","c-d")
```

```text
zpm "enable -map -globally"
```

The installer line takes 15 to 45 seconds and prints several hundred lines as it compiles IPM. Among them are warnings of IPM's own that need nothing done: lines that begin `WARNING: Target directory`.

**Leave `zpm "enable -community"` out on an instance you already use.** It first runs `repo -delete-all`, which removes every package registry the instance lists, and then puts back only the community registry. Only an install by name (below) needs that registry; `zpm "repo -list"` shows whether your instance lists it already. On an instance whose list you can lose, IPM can also come from the registry, with IPM's own installer line, pinned to 0.10.10, the version this route was tested with (the instance needs internet access to `pm.community.intersystems.com`), followed by `zpm "enable -community"`, which prints a warning about `-password` though you typed no password:

```text
s version="0.10.10" s r=##class(%Net.HttpRequest).%New(),r.Server="pm.community.intersystems.com",r.SSLConfiguration="ISC.FeatureTracker.SSL.Config" d r.Get("/packages/zpm/"_version_"/installer"),$system.OBJ.LoadStream(r.HttpResponse.Data,"c")
```

**2. Install Contrast** in `SC`. On a fresh instance, which does not hold the contest's data yet:

```text
zn "SC"
```

```text
zpm "load /path/to/contrast/ -Dload=1"
```

The install's own last line, above IPM's `Activate SUCCESS`, names the next step:

```text
contrast installed; its last three stages run now: do ##class(Contrast.Setup).Verify() waits for them and checks, then open /contrast/index.html at this instance's Management Portal address
```

Without `-Dload=1` the install loads no business data and changes none. One option, `-Dload`, says what it may load:

| Option | What it loads |
|---|---|
| none, or `-Dload=0` | Nothing, and it downloads nothing. For an instance that already holds the contest's data with its recipes; its checks read the contest's 17 data files, so the module's `data/dataset/` must hold them. When the files are missing, the install stops once IPM has compiled the package and keeps nothing, with one line that names the folder and, on an empty instance, asks for `-Dload=1` |
| `-Dload=bom` | Only the recipes (bills of materials), into an empty `SC_Data.BOM`. For an instance that holds the contest's data loaded the product's way, which leaves the recipes out. Like `-Dload=1` it downloads the data files that are missing |
| `-Dload=1` | The contest's 17 data files, into empty tables only. The package does not carry them: the install downloads them from the organisers' repository, so the instance needs internet access, or uses them if the module's `data/dataset/` already holds them |

On an instance that already holds the contest's data with its recipes, the install takes no option:

```text
zpm "load /path/to/contrast/"
```

The same option goes with an install by name from the community package registry, once `zpm "search contrast"` lists it (IPM must list that registry: the last paragraph of **Add IPM**, above):

```text
zpm "install contrast -Dload=1"
```

An install by name needs no copy of the repository: IPM downloads the package into a folder of its own, `ipm/contrast/<version>/` in the instance's data directory, and the install reads it from there. The contest's data files are downloaded into that folder's `data/dataset/`, and the allocation engine's Python code is read from its `python/`.

With the copy the first lines above made, the install on a fresh instance is:

```text
zpm "load /home/irisowner/contrast-main/ -Dload=1"
```

Before it changes anything, the install checks the instance and refuses with one line, `Contrast cannot install here:`, followed by what is wrong and what to do:

| The line goes on | When |
|---|---|
| `this install runs in namespace <namespace>, not SC: run zn "SC", then the install again` | The terminal is in another namespace |
| `the supply chain product isc-supply-chain is <version> here, not 1.7.3: install on Supply Chain Orchestrator 1.7.3 (supplychainorchestrator-community:2026.1-1.7.3)` | Another version of the product, or none: then the line reads `is not installed here` |
| `this instance runs InterSystems IRIS <version>, not 2026.1: install on Supply Chain Orchestrator 1.7.3 (supplychainorchestrator-community:2026.1-1.7.3)` | Another version of IRIS |
| `the user <user> does not hold the role %All, which the install needs to make users, roles and web applications: run the install as a user that holds %All` | The terminal's user lacks `%All` |
| `the web application <path> exists and is not Contrast's: rename or delete it in the Management Portal (System Administration > Security > Applications > Web Applications)` | Another application holds `/contrast`, `/contrast/api/v1` or `/contrast/bi` |
| `the production item <name> exists and is not Contrast's: remove it from SC.Core.BP.SCDefaultProduction in the Management Portal (Interoperability > Configure > Production)` | An item of that name is already in the product's production |

In `%SYS`, or another namespace without Interoperability, IPM stops before these checks with `This module requires an interoperability-enabled namespace`: run `zn "SC"`, then the install again.

**What each install step does**, in order:

1. Creates Contrast's roles and IRIS users, each with a generated password kept in `contrast/users.txt` in the instance's manager folder; the check prints its whole path.
2. Creates the workflow roles for decisions, packing and inspection, and their workflow users.
3. Creates the credential Contrast's own code uses to call the product's REST API.
4. Adds two custom fields through the product's API: `contrastDecisionRequired` on products and `contrastHumidityAlert` on locations.
5. Compiles the two cubes that read those fields.
6. Creates three web applications: `/contrast/` (the page), `/contrast/api/v1` (Contrast's REST API) and `/contrast/bi/` (the IRIS BI dashboard, with a password).
7. Records where the allocation engine's Python code is, and checks that it imports.

Then the same stages as on Docker: `data` (only what `-Dload` allows), `workspace` and `product_loop`.

**3. Check that it worked**, in `SC`. This one command is the next step after every install:

```text
do ##class(Contrast.Setup).Verify()
```

It first starts the install's last stages if they are still waiting and waits for them, then prints a line for each part: the module with the version of IPM, Contrast's classes, each of the contest's 17 data files against `SHA256SUMS` with the rows of its table, the six stages, each readiness check, the plan's figures, the page's address and the file that keeps the generated passwords. After an install with `-Dload=1` on an empty instance, its last line is:

```text
Contrast is installed and ready: 504 open orders, 173 ready to pack and 331 not ready on Fri 11 Dec 2026 (plan pl-1-1); open /contrast/index.html at this instance's Management Portal address
```

The page is `/contrast/index.html` on your instance's web server, for example `http://<host>:<port>/contrast/index.html`: open it once the line that starts `Contrast is installed and ready` is printed; four lines that start `contrast task` follow it. Readiness is on the same server, at `http://<host>:<port>/contrast/api/v1/health/ready`: it answers HTTP 200 with `"state":"ok"` when Contrast is ready. Wherever the README or the judges' guide writes `http://localhost:8080`, use your instance's own address.

When a part is missing or not ready, the last line starts `Contrast is not ready:` and names the first such part and what to do. From a shell, `Verify(1)` prints the same lines and ends with a non-zero exit status when a part is missing or not ready:

```shell
docker compose exec sco iris session iris -U SC '##class(Contrast.Setup).Verify(1)'
```

The same check runs on a Docker start of Contrast, from the repository's folder; there that line gives the page's address as the start's ready line does:

```shell
docker compose exec contrast iris session IRIS -U SC '##class(Contrast.Setup).Verify(1)'
```

**To run the package's unit tests**, in `SC`, once the check says Contrast is ready:

```text
zpm "test contrast -only"
```

The package manager loads the core suite (`tests/core/`) from your copy, or after an install by name from the package's own folder, and runs it with the instance's own `%UnitTest` manager: the engine's self-test through Embedded Python and the Friday's headline figures, read from Contrast's API. It ends with `[SC|contrast]	Test SUCCESS` within seconds and changes no data. The install itself does not load the tests; `-only` keeps the package manager from installing the module again before it runs them. What each test holds: [the developer guide](https://github.com/MxSalata/contrast/blob/main/docs/DEVELOPING.md#the-core-suite-by-the-package-manager).

**To watch the stages only**, run the wait in place of the check. It starts those stages if they are still waiting, waits for them and for readiness, and prints the stage lines and a last line:

```text
do ##class(Contrast.Setup).Wait()
```

It prints each stage's line as the stage ends. A stage that an earlier install finished prints its line once this install has checked it. When Contrast is ready, the last line is:

```text
contrast ready: open /contrast/index.html at this instance's Management Portal address
```

When the stages are done but a readiness check still fails, it prints one line for each failing check, saying what is wrong and the one thing to do, then a closing line:

```text
contrast not ready: <what is wrong>: <what to do>
contrast stopped before ready: do what the line above says, then run do ##class(Contrast.Setup).Wait()
```

When a stage fails, its line says `failed` and why, and the last line is `contrast stopped at stage <stage>: do what the line above says, then run the install again`. If the stages are still running when the wait gives up, the last line is `contrast not ready after 1200s: the install's stages are still running; run this command again to keep waiting`.

**The passwords of this route.** The install keeps the generated passwords of the users it creates in `contrast/users.txt` in the instance's manager folder. This line, in the instance's terminal, prints the file's path:

```text
write $system.Util.ManagerDirectory()_"contrast/users.txt"
```

In a container started from the product's image with no settings of its own, that is `/usr/irissys/mgr/contrast/users.txt`, and this reads the dashboard viewer's line:

```shell
docker exec <container> grep contrast_viewer /usr/irissys/mgr/contrast/users.txt
```

The administrator accounts, `SuperUser` among them, keep the passwords your instance already has: where the page says to sign in as `SuperUser`, use your own. On a fresh container of the product's image, `SuperUser` still has the image's public default password, `SYS`, and the Management Portal makes you choose a new password at the first sign-in.

**To remove it**, in `SC`, run `zpm "uninstall contrast"`. It prints a line for each of its steps and ends with `contrast uninstalled; left: the custom attributes contrastDecisionRequired and contrastHumidityAlert (false now), the closed issues Contrast raised and the product's business data, the loaded snapshot included, the runs' snapshots`. When the install made `SuperUser` a workflow user for the inspection tasks, the line goes on `; the workflow user SuperUser, kept without its place in Contrast's roles`. Its second step counts the decision tasks that ended with the issues it closed, whether the product ended them or the step did. A step may pause while the product finishes analysing an issue Contrast raised; its line says so and how long it waits at most. A step it cannot do stops it with a line that names what to put right; then run `zpm "uninstall contrast"` again. IPM itself stays in the instance, and so does your copy of the repository, with the data files the install downloaded into it: remove them yourself if you added them only for this. After an install by name, the package's own folder stays as well, with the data files in it: `ipm/contrast/<version>/` in the instance's data directory. The check counts the package's own classes and the ones generated from them; the uninstall's line counts the package's own, less the class that runs the uninstall, which IPM removes after it, and with the core suite's class when the unit tests were run.

**Humidity with IPM.** No `weather` container runs, so by default Contrast reads the package's own copy of the recording inside the instance. To read it from outside IRIS as the Docker start does, serve `data/weather/fixture.json` from any web server the instance can reach and put its address in `CONTRAST_WEATHER_REPLAY_URL`; or set `CONTRAST_WEATHER_SOURCE=live`.

**What this route does not give**, against the Docker start. No `weather` container: the humidity comes from the package's copy of the recording, as above. No port of its own: the page is on the instance's web server at `/contrast/index.html`; with the organisers' setup that is `http://localhost:52773/contrast/index.html`, and `/contrast/`, with its last slash, leads to it. No password of the instance changes but those of the users the install creates: the Docker start's stage `instance` replaces the image's expired default passwords, and this route leaves them to you. The data files are downloaded by the install itself, so with `-Dload=1` or `-Dload=bom` the instance needs internet access to `raw.githubusercontent.com` at that moment.

**For developers: API** at the foot of the board opens the instance's API page in a new tab, `/contrast/api/v1/docs/`, which lists every call in the instance's description. **Try this first** fills in a next-lot request for `PART004`, quantity 1, ship date 2026-12-11; one press of **Send** shows the instance's own answer. The page sends GET requests only; every call, of any method, comes with a curl command to copy. The API page needs no step of its own: it is part of `web/dist/api-docs/`, beside the description at `/contrast/api/v1/openapi.json`. Another REST application can serve its own description by mounting a subclass of `Contrast.REST.ApiPage` that names its own description file.

## If it does not start

Run the check first, `./scripts/preflight.sh` (see [Before the first start](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-docker)), then the start again. When a check fails, the check prints one line that starts with `preflight:` and says what to do, and stops there: do that before the start. When nothing fails, its last line is the pass line. The lines:

| The line says | What it means |
|---|---|
| `preflight passed: Docker <version>, Compose <version>, port <port> on <address> is free, <n> GiB of memory, <n> GB free, <arch>` | Nothing it checks is in the way: run `docker compose up -d --wait` |
| `Contrast is already running on <address>:<port>` | Contrast's own gateway holds the port: open the page |
| `Contrast's gateway holds port <port> on <address>, but its instance keeps restarting: ...` | Read why with `docker compose logs contrast`, then start again with `docker compose up -d --wait` |
| `Contrast's gateway holds port <port> on <address>, but its instance has stopped: ...` | Read why with `docker compose logs contrast`, then start again with `docker compose up -d --wait` |
| `Docker is not installed: ...` | Install Docker Desktop or Docker Engine |
| `Docker is not running: ...` | Start Docker Desktop or the Docker service; in WSL, with Docker Desktop running, switch on its WSL integration for this distribution (Settings, Resources, WSL integration) |
| `Docker is running but this user may not use it: ...` | Add your user to the `docker` group, then sign out and in again |
| `Docker Compose v2 is not installed: ...` | Install Docker Compose v2.24 or later |
| `Docker Compose <version> is too old: install v2.24 or later` | Update Docker Compose |
| `CONTRAST_WEB_PORT is <value>, not a port number: ...` | Set `CONTRAST_WEB_PORT` in `.env` to a port number, such as 8080 |
| `CONTRAST_BIND_ADDRESS <address> is not an address of this machine: ...` | Set `CONTRAST_BIND_ADDRESS` in `.env` to `127.0.0.1` or `0.0.0.0` |
| `port <port> on <address> is in use by another program: ...` | Set `CONTRAST_WEB_PORT` in `.env` to a free port, or stop that program |
| `Docker did not say how much memory it has (docker info): ...` | Restart Docker Desktop or the Docker service, then run this again |
| `Docker has <n> GiB of memory, under the 2 GiB Contrast needs: ...` | Give Docker 4 GB of memory or more (Docker Desktop: Settings, Resources), then run this again |
| `<n> GB free where Docker keeps its data (<dir>), under the 8 GB needed: ...` | Free some space, then run this again |
| `Docker has <n> CPUs and the Community Edition's licence allows <n>, so the instance would stop at its start: ...` | Start with `docker compose -f docker-compose.yml -f docker-compose.cores.yml up -d --wait`, or put `COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml` in `.env` (on Windows, `COMPOSE_FILE=docker-compose.yml;docker-compose.cores.yml`), then run this again |
| `COMPOSE_FILE names docker-compose.cores.yml alone, and both files are needed: ...` | Put both files in `COMPOSE_FILE` in `.env`, then run this again |

The lines that say the gateway's instance keeps restarting or has stopped come only when Compose reports it as restarting or stopped. Between its restarts Compose may report it as starting, and the check then says `Contrast is already running`: if the page does not answer, read `docker compose logs contrast`.

On Linux, add your user to the `docker` group with `sudo usermod -aG docker $USER`, then sign out and in again.

On Docker Desktop, or with Docker on another machine, the disk is not checked, and the pass line says `disk not checked` in place of the free space.

With `COMPOSE_FILE` in `.env`, every later `docker compose` command reads both files, so the instance stays held to the CPUs the licence allows; with `-f`, give both files to every later command. On Windows, `COMPOSE_FILE` joins the files with `;` in place of `:`.

A warning is one line, and the check goes on. These are the warnings it can print:

```text
preflight: warning: Docker has <n> GiB of memory; 4 GB of memory for Docker is recommended, and the first start may be slow
preflight: warning: <n> GB free where Docker keeps its data; 12 GB or more is recommended
preflight: warning: this machine is <arch>: starts are tested natively on x86-64; on arm64 a whole start has run only under emulation
preflight: warning: .env sets <name>, which is not a Contrast setting: check its spelling against .env.example
preflight: warning: .env.example is missing, so the names in .env were not checked
```

**The port is in use.** If the start ends with a Docker error that names the port, such as `failed to bind host port 127.0.0.1:8080/tcp: address already in use` or `port is already allocated`, or on Windows `ports are not available: exposing port TCP 127.0.0.1:8080` ending `forbidden by its access permissions`, another program or container holds it. Put a free port in `.env` beside `docker-compose.yml`, then start again:

```text
CONTRAST_WEB_PORT=8090
```

```shell
docker compose up -d --force-recreate --wait
```

The start then replaces the instance that had begun to start, which takes two to three minutes with nothing in the terminal but `Waiting`. Open the page at the new port.

Typed in front of the start line, as in the README, `CONTRAST_WEB_PORT=8090 docker compose up -d --wait` holds the port for that command alone: the next plain `docker compose up -d --wait` goes back to the default port and stops on the same error. A line in `.env` keeps the port for every later start.

**A folder name outside plain ASCII.** If the start stops within seconds, before anything is built, with `failed to dial gRPC` and `header key "x-docker-expose-session-sharedkey" contains value with non-printable ASCII characters`, the folder of the copy has a letter outside plain ASCII in its own name, such as `contrást`, which Docker's build cannot use. Clone into a folder with a plain name, such as `contrast`; the folders above it may have such letters, and spaces are fine.

**`.env` cannot be read.** If every Compose command stops with `failed to read` the `.env` file and `unexpected character "�" in variable name`, the file was written as UTF-16, as `echo NAME=value > .env` does in Windows PowerShell: write it again with `Set-Content .env 'NAME=value'`.

**A container is unhealthy.** If the check passes and the start still stops, `docker compose up -d --wait` returns with an error within seconds of the stop, and the instance stays up. When Docker's error says a container `is unhealthy`, it names the container. For weather, see **A humidity read fails** below. For the instance, the start stopped at a stage, and the stage lines show which stage stopped and what to do:

```shell
docker compose logs --follow --no-log-prefix contrast | grep "^contrast "
```

On Windows, use the [PowerShell form above](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#the-six-stages-of-the-first-start).

When no stage line says `failed` and the last line is a stage still running, the start is slow, not stopped: wait for `contrast ready`, then run `docker compose up -d --wait` again.

While `docker compose up -d --wait` is still waiting, you can run this from a second terminal: a failed stage shows at once.

The failed stage's line says what is wrong, naming the setting, file or address and its value, then the one thing to change and where. Before it, the start prints that stage's own warning and error lines from Contrast's log, each starting `contrast log`. For example, with `CONTRAST_LOAD_DATA=2` in `.env`:

```text
contrast stage data failed 0s CONTRAST_LOAD_DATA=2 is not a load mode: remove that line from .env, or set it to 1, 0 or bom
contrast stopped at stage data: do what the line above says, then run docker compose up -d --force-recreate --wait
```

Whatever the stage, the last line is then:

```text
contrast stopped at stage <stage>: do what the line above says, then run docker compose up -d --force-recreate --wait
```

When the step after the stages fails, the last line is instead, for example:

```text
contrast stopped after the stages: the product's own API sign-in could not be set at this start; run docker compose up -d --force-recreate --wait
```

Fix what the line names, then:

```shell
docker compose up -d --force-recreate --wait
```

The start carries on from the stage that failed; the stages before it are checked, not run again. When nothing but a start from clean puts the stage right, the last line says so instead: `contrast stopped at stage <stage>: start again from clean as the line above says: run docker compose down -v, which removes the data, then docker compose up -d --wait`. If the start ends some other way before its last line, the last line is `contrast stopped at stage <stage>: the start ended before its last line; docker compose logs contrast shows why, then run docker compose up -d --force-recreate --wait`, or, once the stages are done, `contrast stopped after the stages: the start ended before its last line; docker compose logs contrast shows why, then run docker compose up -d --force-recreate --wait`.

**The stages are done, but it is not ready.** The last line `contrast ready` comes only once every readiness check passes. When the first check after the stages fails, the start says it waits, `contrast waiting for the readiness checks to pass, up to about <seconds>s`. A check that still fails then gets a line of its own, and the start ends:

```text
contrast not ready: <what is wrong>: <what to do>
contrast stopped before ready: do what the line above says, then run docker compose up -d --force-recreate --wait
```

**The data download fails.** A line of the build that starts `contrast dataset failed:` says why the contest's data files cannot be downloaded and what to do; if the output is folded away, `docker compose build --progress=plain contrast` shows it again.

**The image download fails.** Both product images come from `containers.intersystems.com` and download without a sign-in. Check that your network reaches it, then run `docker compose up -d --wait` again.

The weather container's base image comes from Docker Hub. If your network blocks it, put `CONTRAST_WEATHER_IMAGE=mirror.gcr.io/library/nginx:1.30.8@sha256:755983e0e0e568e4c86297cc91485d7a6f9fb73e42d8a19cdba3eac9e8b8cfc9` in `.env`.

**A humidity read fails.** If the weather container is stopped or absent, `docker compose up -d --wait` starts or recreates it; after a failed read Contrast reads again within about a minute. If the feed answers 404 or does not return a recording, check `CONTRAST_WEATHER_REPLAY_URL` in `.env`; remove that line to use the weather container, then run `docker compose up -d --wait` again. If the start stops at its humidity step because weather is absent, `docker compose up -d --force-recreate --wait` starts it again.

**No stage line at all.** If the start fails before any stage line, or the logs line above prints nothing, read what Docker reports, unfiltered:

```shell
docker compose ps -a
```

```shell
docker compose logs --tail=100 contrast
```

**Too many cores.** If that log shows `Too many Cores (<n>) for InterSystems IRIS License.`, Docker gives the instance more CPUs than the Community Edition's licence allows, and the instance shuts down at each start; `docker compose up -d --wait` then ends saying that the instance's container `is unhealthy`, and `./scripts/preflight.sh`, run again, names the CPUs and the line to put in `.env`. Put `COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml` in `.env` (on Windows, `COMPOSE_FILE=docker-compose.yml;docker-compose.cores.yml`), which holds the instance to as many CPUs as the licence allows, then start again:

```shell
docker compose up -d --force-recreate --wait
```

**Rootless Docker on Debian 12.** If that log shows `Error while moving data directories ERROR #5001: Error executing /usr/irissys/bin/iris update IRIS datadir=/durable/iris/: Error:1:` at every restart, Docker runs rootless and its overlay storage refuses a write the product makes at its first start (seen on Debian 12's kernel 6.1; Ubuntu 24.04's kernel 6.8 is not affected). Install `fuse-overlayfs` (`sudo apt install fuse-overlayfs`), then from the folder of the copy run `docker compose down -v`, put `{"storage-driver": "fuse-overlayfs"}` in `~/.config/docker/daemon.json`, run `systemctl --user restart docker`, and start again with `docker compose up -d --wait`. The images download and build again, because Docker keeps them apart for each storage driver.

Contrast's readiness answer names every check and the stage that failed, at <http://localhost:8080/contrast/api/v1/health/ready>.

## Supported platforms

**What you need**

- Docker Desktop, or Docker Engine, with Docker Compose v2.24 or later.
- Podman is not supported. With podman-compose the web gateway does not start and the command does not return; with Docker Compose on Podman's socket, Podman gives the gateway's password volume back to root and the instance stops at stage instance. Use Docker Engine or Docker Desktop.
- Memory: 4 GB available to Docker. The instance uses about 1.6 GB when idle and up to about 2.1 GB on the judges' route.
- Disk: 12 GB free where Docker keeps its images and volumes. The two images Contrast builds on take about 6.2 GB.
- Network: at the first build, to download the images from their registries and the data files from GitHub (`raw.githubusercontent.com`). After that Contrast runs without internet access, unless you switch on live weather or a language model. The start line itself builds first and asks the image registry about the product's base images, so without internet it stops within seconds with `failed to resolve source metadata`. Offline, start with `docker compose up -d --wait --no-build`, which uses the images already built, or, after `docker compose stop`, with `docker compose start`.
- No key, no account and no registry sign-in. The images are the ones the contest names, `containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3` and `containers.intersystems.com/intersystems/webgateway:2026.1`, and they download without signing in. `docker-compose.yml` names both by tag. The weather container uses `nginx:1.30.8` from Docker Hub, pinned by digest.
- Starts are tested natively on x86-64 (Intel or AMD).

A whole start of the instance and the web gateway ran to ready on the arm64 builds of their images on 1 December 2026, under emulation on an x86-64 Linux machine, from a tree that had no weather container and no data download. On 21 December 2026 the README's start, with all three containers and the data download, ran to ready on an arm64 Linux machine emulated in software, on the arm64 builds of all three images, after one recreate, and `./scripts/verify.sh` passed; that first start ran past the time limits of that day's build, which are longer now. Nothing has been run on Apple hardware or in Docker Desktop on a Mac.

On a host where Docker has more than 20 CPUs, the most the Community Edition's licence allows, the instance shuts down as it starts, with `Too many Cores (<n>) for InterSystems IRIS License.` in its log. The check refuses such a start unless `COMPOSE_FILE` names `docker-compose.cores.yml` beside `docker-compose.yml`, which holds the instance to as many CPUs as the licence allows; held that way, the same start ran to ready.

**What was tested, and what was not**

| Where | Tested | Result |
|---|---|---|
| Docker 29.1.3 with Compose 2.40.3, a fresh volume, default settings | The first start | The stage lines in this guide came from it |
| Docker 29.1.3 with Compose 5.0.0 and no image or build cache, in Docker on a Linux virtual machine, with the virtual machine as the other computer | The start of the README from a copy of the repository; the page from the other computer by the tunnel and with `CONTRAST_BIND_ADDRESS=0.0.0.0`; **Remove everything** with the build cache; the package manager's short way from its `docker run` line, then its removal | Ready, and the page answered both ways (on the default address it did not answer from the other computer); after the removal `docker system df` showed nothing kept |
| Docker 29.1.3 with Compose 2.40.3 on an Ubuntu 24.04 virtual machine, the product's images already in its build cache, over a start of the previous public build | A release, then `git pull` and `docker compose up -d --wait` without `-v` | Run on 21 December 2026. Ready in 56 s; the line for stage code ended `the build changed: application loaded again, data kept`, the release was kept and the new page served. `./scripts/verify.sh` failed and asked for **Reset this workspace**; after it, the check passed |
| The same machine | `docker compose stop` then `docker compose start`; `docker compose down` then `docker compose up -d --wait`; a first start stopped during stage data, and another killed during stage product_loop, each started again with `docker compose up -d --wait` | Run on 21 December 2026. Ready 5 s after `start`, and in 14 s after `down`; after each interruption, ready in 23 to 38 s with nothing loaded twice. The check passed each time |
| The same machine, a memory cap on each container: about 4 GB in all, then about 2.4 GB | The README's start and the check | Run on 21 December 2026. Ready in 145 s and in 92 s, the check passed, and no container was stopped for memory. The instance sized its memory from the machine's 9.7 GiB, not from the cap, and the check before the start saw the machine's memory, not the caps |
| The same machine, a shell set to Asia/Tokyo and German (`de_DE.UTF-8`) | The README's start and the check; the page in a browser set to German, in four time zones from UTC-11 to UTC+14 | Run on 21 December 2026. Ready in 82 s and the check passed; the page was the same in every zone, its dates and words in English |
| The same machine, GitHub's Download ZIP in place of `git clone`, then the same with every executable mark removed | The check, the start and `./scripts/verify.sh` from `contrast-main` | Run on 21 December 2026. Ready in 92 s, the page said `Built from a copy that names no commit or tag.`, and the check passed. Without the marks the start was ready as well; the two scripts answered `Permission denied`, and ran with `bash` in front |
| The same machine, a second clone in another folder beside a running first copy | The start as the README gives it, on port 8090; then, with the first copy stopped, the same with `-p contrast2` | Run on 21 December 2026. The plain start took over the first copy's containers and data. With `-p contrast2`, a first start on volumes of its own, ready in 88 s, and the check passed on port 8090 |
| Windows PowerShell 5.1 on Windows 11 Pro, Docker Desktop 4.100.0 with Compose 5.7.1, no image or build cache | The README's start lines; the start's own lines with `findstr`; the page with `curl.exe -L` and in Edge; the next-lot call with `curl.exe` | Run on 21 December 2026. Ready 2 minutes 50 seconds after `docker compose up -d --wait`, with the stage lines this guide lists; the page answered, and Edge drew the whole board. `curl` without `.exe` failed |
| The same PC, in cmd, in Git Bash, and in PowerShell from a folder whose path has a space | The README's start lines and the start's own lines; in Git Bash, the check before the start | Ready each time. The check refused a free port until it waited longer for the port's answer, as it now does |
| The same PC, in PowerShell | `docker compose down`, then the start again without `-v`; another port with `$env:CONTRAST_WEB_PORT`; the check without python3 by the lines above, in PowerShell, cmd and Git Bash | The data was kept; the page answered on the other port; the check ended on PASS in each shell |
| The same PC, the package manager's short way in PowerShell and in Git Bash | The install and `Verify`, the page and the next-lot call | Docker refused host port 52773; on 9773, ready |
| A WSL Ubuntu shell on the same PC | Not tested: Docker Desktop's WSL integration was off for it | |
| Fedora 45 (kernel 7.2) with SELinux enforcing and firewalld on, Docker 29.10.2 with Compose 5.8.1 from Docker's repository, no image or build cache | The check, the README's start, the page with `curl`, `./scripts/verify.sh`, the logs line; a start over it with `CONTRAST_BIND_ADDRESS=0.0.0.0`; a first start again with Docker's SELinux labels on (`"selinux-enabled": true`); **Remove everything** with the build cache | Ready in 197 s and the check passed; no SELinux denial either time; the page answered from outside the machine with `0.0.0.0`, although firewalld's zone allowed no more than ssh, mdns and dhcpv6-client |
| Ubuntu 24.04 (kernel 6.8), Docker 29.10.2 rootless for a plain user, set up with `dockerd-rootless-setuptool.sh install` | The check, the README's start, the page, `./scripts/verify.sh`, **Remove everything** | Ready in 121 s and the check passed |
| Debian 12 (kernel 6.1), Docker 29.10.2 rootless for a plain user, set up with `dockerd-rootless-setuptool.sh install` | The check, the README's start; then the same with `fuse-overlayfs` as Docker's storage driver | With Docker's default storage the start stopped: `is unhealthy`, the instance logging `Error while moving data directories` at every restart. With `fuse-overlayfs`, ready in 219 s and the check passed |
| Fedora 45, Podman 6.1.3 rootless, with podman-compose 1.6.0, then with Docker Compose 5.8.1 on Podman's socket | The README's start with `podman compose` | Not ready. With podman-compose the gateway did not start and the command did not return. On Podman's socket the weather image did not build (`config/weather/weather.conf` not in the build context), and with that file let in, the instance could not write the gateway's password. Not supported |
| The lowest Docker Compose with which `--wait` passes | A first start in a fresh Docker on each version | Ready on 2.24.0; on 2.23.3 Docker refused the start as too old for its API |
| arm64 builds of the product and gateway images, under emulation on x86-64 Linux, from a tree with no weather container and no data download | A whole start of the instance and the gateway | Run on 1 December 2026. Ready |
| Ubuntu 24.04 arm64 in a fully emulated virtual machine (6 CPUs, 8 GB), Docker 29.10.2 with Compose 5.8.1, no image or build cache | The README's three lines with the check first, all three images built on arm64 bases, the data download and its checksums, the weather container, the page, the API and `./scripts/verify.sh` | Run on 21 December 2026, at the time limits of that day's build. Ready after one recreate: under emulation the first start's stages ran 38 minutes, so `docker compose up -d --wait` ended `unhealthy` at that build's 30-minute limit and the start then stopped on a readiness check that took over 5 seconds; `docker compose up -d --force-recreate --wait` then ended Healthy in 11 minutes and `./scripts/verify.sh` passed. No amd64 image was used. Not Apple hardware or Docker Desktop |
| Apple hardware or Docker Desktop on a Mac | Not tested | |
| The form of `docker-compose.cores.yml`, holding the instance to fewer CPUs than its host had | A first start | Ready; the instance counted only the CPUs it was held to |
| A Linux virtual machine where Docker has 24 CPUs, more than the Community Edition's licence allows | The check, then a first start as it is, then a start over it with `docker-compose.cores.yml` in `COMPOSE_FILE` and `--force-recreate` | Run on 12 December 2026. The check refused the first start. The first start stopped: the instance logged `Too many Cores (<n>) for InterSystems IRIS License.` and shut down at every restart. The second was ready, and the instance saw only the 20 CPUs it was held to. Run again then over the first start's containers, with `COMPOSE_FILE` in `.env`, the check said `Contrast is already running on <address>:<port>`. It has changed since: over an instance that keeps restarting it names the CPUs, or, with `COMPOSE_FILE` naming the override, says that the instance keeps restarting and to read its log. Its own test of its branches shows both lines; no host with more than 20 CPUs has run it since |
| The organisers' setup example, a fresh container: IPM 0.10.10 from the package registry in `%SYS`, `enable -community`, then `zpm "load"` of the repository's archive with `-Dload=1` | The install and `Verify` | Ready; with a data file moved away, `Verify(1)` names it and exits non-zero |
| A fresh container of the product's image, and another that already had IPM with a package registry of its own: IPM 0.10.10 from the repository's `vendor/ipm`, `enable -map -globally`, then `zpm "load"` of a copy of the repository with `-Dload=1` | The install and `Verify`; `zpm "repo -list"` before and after each line | Ready; the list was the same after every line. After `enable -community` that registry was gone |
| The same setup, the package published to a private copy of the registry software, then `zpm "install contrast -Dload=1"` | The install, `Verify`, and `Verify` again after the container was created anew on the same data | Ready both times |
| A fresh container of the product's image: IPM 0.10.10 from the repository's `vendor/ipm`, the repository's folder registered with `zpm "repo"` as a filesystem package repository, then `zpm "install contrast -Dload=1"` | The install, `Verify`, the page and the board's call | Ready |
| The same setup, the repository's tree packed as the archive a package registry serves and installed the way IPM installs a downloaded package, into the package manager's own folder for it, with `-Dload=1`; then `zpm "uninstall contrast"` | The install, `Verify`, the page and the board's call; each object the uninstall's list names, read before the install and after the uninstall | Ready; after the uninstall each read as before the install |
| An install by name from the community package registry | A fresh container of the product's image, IPM from the package registry with `enable -community`, then `zpm "install contrast -Dload=1"`: the install, `Verify`, the page, the board and `zpm "test contrast -only"` | Ready |
