# The plain fixtures: the pinned product image as an existing instance has it, with the package manager added and
# nothing of ours installed. Sourced by fixtures.sh. Each runs as its own Compose project of plain-compose.yml, named
# with the prefix of stack.sh, and is removed with stack_down.
#   plain-empty  the instance, its expired passwords replaced, the gateway's account given its own, IPM added from
#                vendor/ipm after its SHA-256 matched, and the module's folder (the tree's tracked files) copied in at
#                PLAIN_MODULE_DIR; nothing of ours installed
#   F8           the same instance and IPM, then the 16 files of data/dataset/ loaded by the product's own loader from a
#                copy of the folder (SHA256SUMS in it): the 16 tables at their counts, SC_Data.BOM empty, nothing of ours
#   plain-install  plain-empty, then Contrast installed by the package manager with the load on (-Dload=1), then the
#                waiting command the install ends with; an error the install prints, or a stage row that is not done,
#                fails it
#   F8-install   F8 with the module's folder, then the same install and waiting command: the load is refused by stage data
#                on the loaded tables, which is the fixture's purpose, never its failure
#   F8-load0     F8 with a checksum of every SC_Data table kept at PLAIN_SUMS_FILE, the module's folder with the
#                contest's data files placed in its data/dataset/ (an instance that holds the data was loaded from them,
#                and an install with no load downloads nothing), then the install with no load parameter (load 0) and
#                the waiting command, so stage data has run once in the existing data's mode
# The install is a zpm "install contrast" line (the README's own line is zpm "load" on the folder), from a filesystem
# repository on the module's folder registered first, since the package is not published to a registry yet; each
# fixture's log says so.
# There is no first-start runner of ours on these: every step is typed by the harness through iris session and has
# ended when the fixture is made, and stage rows are read through Contrast.Setup in iris session, never from log lines.

PLAIN_FILE="$LIB_DIR/plain-compose.yml"
PLAIN_MODULE_DIR=/home/irisowner/contrast/
PLAIN_REPO=contrastfs
PLAIN_DATA_DIR=/tmp/contrast-fixture-data/dataset/
PLAIN_IPM_DIR=/tmp/contrast-fixture-ipm/
# The tables the product's loader fills from the 16 files and their counts, then BOM, which it does not write.
PLAIN_COUNTS="Location 17 Carrier 3 Product 24 Customer 10 Supplier 6 InventoryThreshold 24 ProductInventory 120
SalesOrder 3620 SalesOrderLine 7161 SalesShipment 4204 SalesShipmentLine 6625 PurchaseOrder 1510 PurchaseOrderLine 2974
SupplyShipment 1777 SupplyShipmentLine 2786 DemandPlan 38 BOM 0"
# Where F8-load0 keeps the checksums of the SC_Data tables taken before its install, which its test compares after it.
PLAIN_SUMS_FILE=/durable/fixture/sc-data-sums.txt

plain_known() { case $1 in plain-empty|F8|plain-install|F8-install|F8-load0) return 0 ;; *) return 1 ;; esac; }

plain_ready_to_use() {
  have docker || { echo "docker not found"; return 1; }
  docker compose version >/dev/null 2>&1 || { echo "docker compose not found"; return 1; }
  have python3 || { echo "python3 not found: the gateway's answer is read as JSON"; return 1; }
}

# plain_start CODE LOG: makes the fixture; 0 when every step and check passed.
plain_start() {
  local code=$1 log=$2 why
  if ! why=$(plain_ready_to_use); then echo "$why" >>"$log"; return 1; fi
  plain_new "$log"
  plain_up "$log" && plain_users "$log" && plain_gateway "$log" && plain_ipm "$log" || return 1
  case $code in
    plain-empty) plain_module "$log" && plain_counts "$log" empty && plain_nothing_ours "$log" ;;
    F8)          plain_data "$log" && plain_counts "$log" loaded && plain_nothing_ours "$log" ;;
    plain-install) plain_module "$log" && plain_counts "$log" empty && plain_nothing_ours "$log" && plain_install "$log" 1 strict ;;
    F8-install)  plain_data "$log" && plain_counts "$log" loaded && plain_nothing_ours "$log" && plain_module "$log" &&
                 plain_install "$log" 1 ;;
    F8-load0)    plain_data "$log" && plain_counts "$log" loaded && plain_nothing_ours "$log" && plain_sums "$log" &&
                 plain_module "$log" && plain_module_data "$log" && plain_install "$log" "" ;;
  esac
}

# plain_new LOG: a fresh project of the plain Compose file, with the file that passes every exported CONTRAST_*
# setting (by name only, so no value is written to disk) laid over it.
plain_new() {
  local log=$1 n names
  STACK_PROJECT="$STACK_PREFIX-$$-$RANDOM" STACK_PLAIN=1
  STACK_WORK=$(mktemp -d)
  stack_env
  names=$(compgen -e | grep -E '^CONTRAST_[A-Z0-9_]+$' | grep -Ev '^CONTRAST_(CHECKS_|PRODUCT_API_BASE$)' | LC_ALL=C sort)
  { echo "services:"; echo "  contrast:"; echo "    environment:"; for n in $names; do echo "      - $n"; done; } >"$STACK_WORK/settings.yml"
  STACK_FILES=(-f "$PLAIN_FILE" -f "$STACK_WORK/settings.yml")
  stack_live_add
  echo "plain project $STACK_PROJECT, port $STACK_PORT; settings passed to contrast: $(printf '%s ' $names)" >>"$log"
}

# plain_session NAMESPACE LOG: ObjectScript on standard input, run by iris session in the plain instance as its owner.
plain_session() { compose exec -T contrast iris session IRIS -U "$1" 2>&1 | tee -a "$2"; }

# plain_up LOG: starts the project and waits until the instance answers in iris session.
plain_up() {
  local log=$1 t0
  compose up -d >>"$log" 2>&1 || { echo "docker compose up failed" >>"$log"; return 1; }
  t0=$(date +%s)
  while [ $(( $(date +%s) - t0 )) -lt "$STACK_TIMEOUT" ]; do
    if printf ' write !,"PLAIN-UP ",$zversion,! halt\n' | compose exec -T contrast iris session IRIS -U %SYS 2>/dev/null | grep -q '^PLAIN-UP '; then
      echo "instance answers after $(( $(date +%s) - t0 ))s" >>"$log"; return 0
    fi
    sleep 3
  done
  echo "the instance did not answer within ${STACK_TIMEOUT}s" >>"$log"; return 1
}

# plain_users LOG: every enabled user whose password the image left expired gets one generated password, kept at
# stack_admin_file for the harness's password sign-in; any other enabled user that still accepts the public password
# SYS gets a generated one kept nowhere; the gateway's account CSPSystem gets its own, written to the file its gateway
# waits for. No password is written to the output.
plain_users() {
  local log=$1
  plain_session %SYS "$log" <<'OS' | grep -q '^PLAIN-USERS ok' || { echo "the plain instance's passwords could not be set" >>"$log"; return 1; }
 set letters="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789", why=""
 set admin="" for { set byte=$ascii($system.Encryption.GenCryptRand(1)) set:byte<248 admin=admin_$extract(letters,byte#62+1) quit:$length(admin)=24 }
 do ##class(%File).CreateDirectoryChain("/durable/fixture/") do $zf(-100,"","chmod","700","/durable/fixture") set f="/durable/fixture/admin-password.txt", s=##class(%Stream.FileCharacter).%New(), st=s.LinkToFile(f) do s.Write(admin) set st=s.%Save() kill s do $zf(-100,"","chmod","600",f) set:'st why=why_"; the admin password could not be kept"
 set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT Name FROM Security.Users WHERE Enabled = 1 AND ChangePassword = 1") while rs.%Next() { set n=rs.%Get("Name") continue:$zconvert(n,"U")="CSPSYSTEM"  kill c set c("Password")=admin, c("ChangePassword")=0, st=##class(Security.Users).Modify(n,.c) set:'st why=why_"; "_n_" kept its expired password" }
 set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT ID, Name FROM Security.Users WHERE Enabled = 1") while rs.%Next() { set n=rs.%Get("Name") continue:$zconvert(n,"U")="CSPSYSTEM"  set u=##class(Security.Users).%OpenId(rs.%Get("ID")) continue:'$isobject(u)  set a=##class(Security.Users).CheckPassword(u,"SYS") kill u continue:'a  set o="" for { set byte=$ascii($system.Encryption.GenCryptRand(1)) set:byte<248 o=o_$extract(letters,byte#62+1) quit:$length(o)=24 } kill c set c("Password")=o, st=##class(Security.Users).Modify(n,.c) kill o set:'st why=why_"; "_n_" still accepts SYS" }
 set gw="" for { set byte=$ascii($system.Encryption.GenCryptRand(1)) set:byte<248 gw=gw_$extract(letters,byte#62+1) quit:$length(gw)=24 }
 kill c set c("Password")=gw, c("ChangePassword")=0, st=##class(Security.Users).Modify("CSPSystem",.c) set:'st why=why_"; CSPSystem could not be given its password"
 if st { set f="/gateway-secret/csp-password", s=##class(%Stream.FileCharacter).%New(), st=s.LinkToFile(f) do s.Write(gw) set st=s.%Save() kill s do $zf(-100,"","chmod","600",f) set:'st why=why_"; the gateway's password file could not be written" }
 kill admin, gw, c
 set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT Name FROM Security.Users WHERE Enabled = 1 AND ChangePassword = 1") while rs.%Next() { set why=why_"; "_rs.%Get("Name")_" must still change its password" }
 write !,"PLAIN-USERS ",$select(why="":"ok",1:"failed "_$extract(why,3,*)),!
 halt
OS
}

# plain_gateway LOG: the product's API answers 200 through the gateway's published port as SuperUser, listing its 33
# objects, within 300 s: the gateway has its account's password and reaches the instance. The password goes to curl
# on standard input, never in an argument.
plain_gateway() {
  local log=$1 t0 code url
  url="http://127.0.0.1:$STACK_PORT/api/SC/scmodel/v1/objects"
  t0=$(date +%s)
  while [ $(( $(date +%s) - t0 )) -lt 300 ]; do
    code=$(compose exec -T contrast cat "$(stack_admin_file)" 2>/dev/null | { IFS= read -r pw; printf 'user = "SuperUser:%s"\n' "$pw"; } |
      curl -s -K - -o "$STACK_WORK/objects.json" -w '%{http_code}' "$url" 2>/dev/null)
    if [ "$code" = 200 ] && python3 -I -c 'import json, sys; sys.exit(0 if len(json.load(open(sys.argv[1]))) == 33 else 1)' "$STACK_WORK/objects.json" 2>/dev/null; then
      echo "gateway: $url answered 200 with 33 objects as SuperUser after $(( $(date +%s) - t0 ))s" >>"$log"; return 0
    fi
    sleep 3
  done
  echo "gateway: $url did not answer 200 with 33 objects within 300s (last ${code:-no answer})" >>"$log"
  compose logs --no-color gateway 2>&1 | tail -5 >>"$log"
  return 1
}

# plain_ipm LOG: the installer of vendor/ipm copied in; in one iris session in %SYS its SHA-256 is computed and compared
# with the value pinned in its .sha256 file, and only on a match is it loaded and enabled in every namespace (the two
# lines of an install of IPM), then SC must list the product's module.
plain_ipm() {
  local log=$1
  compose exec -T contrast mkdir -p "$PLAIN_IPM_DIR" >>"$log" 2>&1 &&
    compose cp "$ROOT/vendor/ipm/zpm-0.10.10.xml" "contrast:${PLAIN_IPM_DIR}zpm-0.10.10.xml" >>"$log" 2>&1 &&
    compose cp "$ROOT/vendor/ipm/zpm-0.10.10.xml.sha256" "contrast:${PLAIN_IPM_DIR}zpm-0.10.10.xml.sha256" >>"$log" 2>&1 ||
    { echo "the IPM installer could not be copied in" >>"$log"; return 1; }
  sed "s|@DIR@|$PLAIN_IPM_DIR|g" <<'OS' | plain_session %SYS "$log" | grep -q '^PLAIN-IPM ok' || { echo "IPM could not be added" >>"$log"; return 1; }
 set installer="@DIR@zpm-0.10.10.xml", s=##class(%Stream.FileCharacter).%New(), st=s.LinkToFile(installer_".sha256"), pin=$zconvert($extract($zstrip(s.ReadLine(),"<W"),1,64),"L") kill s
 set digest="", b=##class(%Stream.FileBinary).%New(), st=b.LinkToFile(installer) set:st digest=$zconvert(##class(%xsd.hexBinary).LogicalToXSD($system.Encryption.SHAHashStream(256,b,.st)),"L") kill b
 write !,"PLAIN-IPM-SHA256 ",digest," pinned ",pin,!
 if (pin'?64(1N,1"a",1"b",1"c",1"d",1"e",1"f"))||(digest'=pin) { write !,"PLAIN-IPM failed the installer's SHA-256 does not match its pinned value; nothing was loaded",! halt }
 set sc=$system.OBJ.Load(installer,"c-d") if 'sc { write !,"PLAIN-IPM failed ",$system.Status.GetErrorText(sc),! halt }
 zpm "enable -map -globally"
 zn "SC"
 set m="" set:##class(%Dictionary.CompiledClass).%ExistsId("%IPM.Storage.Module") m=##class(%IPM.Storage.Module).NameOpen("isc-supply-chain")
 write !,"PLAIN-IPM ",$select('$isobject(m):"failed SC does not list isc-supply-chain",1:"ok zpm 0.10.10, isc-supply-chain "_m.VersionString),!
 halt
OS
}

# plain_module LOG: the module's folder, the tree's tracked files (every file when the tree is not a git checkout,
# evidence/ aside), copied in at PLAIN_MODULE_DIR, owned by the instance's user.
plain_module() {
  local log=$1 n
  if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    n=$(git -C "$ROOT" ls-files | wc -l | tr -d ' ')
    ( cd "$ROOT" && git ls-files -z | tar --null -T - -cf - ) | compose exec -T contrast sh -c "mkdir -p $PLAIN_MODULE_DIR && tar -x -C $PLAIN_MODULE_DIR" >>"$log" 2>&1
  else
    n=$(cd "$ROOT" && find . -path ./evidence -prune -o -type f -print | wc -l | tr -d ' ')
    tar -C "$ROOT" --exclude=./evidence -cf - . | compose exec -T contrast sh -c "mkdir -p $PLAIN_MODULE_DIR && tar -x -C $PLAIN_MODULE_DIR" >>"$log" 2>&1
  fi || { echo "the module's folder could not be copied in" >>"$log"; return 1; }
  compose exec -T contrast test -f "${PLAIN_MODULE_DIR}module.xml" || { echo "no module.xml at $PLAIN_MODULE_DIR" >>"$log"; return 1; }
  echo "module folder: $n files at $PLAIN_MODULE_DIR" >>"$log"
}

# plain_module_data LOG: the contest's 17 data files placed by hand in the module's data/dataset/, owned by the
# instance's user, as a person who loaded the data from them has them.
plain_module_data() {
  local log=$1
  dataset_ready "$log" || { echo "the contest's data files could not be put in data/dataset" >>"$log"; return 1; }
  ( cd "$ROOT/data/dataset" && tar -cf - ./*.csv ) |
    compose exec -T contrast sh -c "tar -x -C ${PLAIN_MODULE_DIR}data/dataset" >>"$log" 2>&1 ||
    { echo "the data files could not be placed in the module's folder" >>"$log"; return 1; }
  echo "data files placed in ${PLAIN_MODULE_DIR}data/dataset: $(compose exec -T contrast sh -c "ls ${PLAIN_MODULE_DIR}data/dataset | grep -c '\.csv\$'")" >>"$log"
}

# plain_data LOG: a copy of data/dataset/ (the 17 files and SHA256SUMS) put in the instance and loaded in SC by the
# product's loader. Its status says nothing useful, so plain_counts decides.
plain_data() {
  local log=$1
  dataset_ready "$log" || { echo "the contest's data files could not be put in data/dataset" >>"$log"; return 1; }
  compose exec -T contrast mkdir -p "$(dirname "$PLAIN_DATA_DIR")" >>"$log" 2>&1 &&
    compose cp "$ROOT/data/dataset" "contrast:${PLAIN_DATA_DIR%/}" >>"$log" 2>&1 ||
    { echo "data/dataset could not be copied in" >>"$log"; return 1; }
  compose exec -T contrast test -f "${PLAIN_DATA_DIR}SHA256SUMS" || { echo "the copy holds no SHA256SUMS" >>"$log"; return 1; }
  sed "s|@DIR@|$PLAIN_DATA_DIR|g" <<'OS' | plain_session SC "$log" | grep -q '^PLAIN-LOAD ' || { echo "the product's loader did not return" >>"$log"; return 1; }
 set t0=$zhorolog, sc=##class(SC.Core.Util.DataLoader).LoadData("@DIR@") write !,"PLAIN-LOAD ",$select(sc=1:"ok",1:"status "_$system.Status.GetErrorText(sc))," ",$fnumber($zhorolog-t0,"",1),"s",! halt
OS
}

# plain_install LOG LOAD [strict]: a filesystem repository registered in SC on the module's folder, then Contrast
# installed from it by the package manager with the README's line, -Dload=LOAD (no parameter when LOAD is empty), then
# the install's waiting command, Contrast.Setup's Wait, bounded by the start timeout. Both outputs go to the log. Made
# when the package manager lists the module afterwards and the waiting command has returned; without strict, whatever
# the stages' results (the rows' waits and tests judge those, and F8-install's refusal is its purpose); with strict,
# only when the install printed no error and every stage row reads done. Whenever the package manager ends the install
# with its own Activate SUCCESS, the line directly above it must be the install's own last line (plain_last_line).
plain_install() {
  local log=$1 load=$2 strict=${3:-} cmd repo out errs rows
  cmd="install contrast${load:+ -Dload=$load}"
  repo="repo -n $PLAIN_REPO -fs -path $PLAIN_MODULE_DIR -depth 1"
  echo "install: zpm \"$repo\", then the README's zpm \"$cmd\" in SC, from that filesystem repository (not published yet)" >>"$log"
  out=$(printf ' zpm "%s"\n zpm "%s"\n write !,"PLAIN-INSTALL ",$select(##class(%%IPM.Storage.Module).NameExists("contrast"):"listed",1:"not listed"),!\n halt\n' "$repo" "$cmd" |
    plain_session SC "$log" | tr -d '\r')
  printf '%s\n' "$out" | grep -qx 'PLAIN-INSTALL listed' || { echo "the package manager does not list contrast after the install" >>"$log"; return 1; }
  plain_last_line "$log" "$out" "$strict" || return 1
  if [ -n "$strict" ]; then
    errs=$(printf '%s\n' "$out" | sed 's/\x1b\[[0-9;]*m//g' | grep -E 'ERROR|FAILURE|^<[A-Z]+>' | head -3 | paste -sd';' -)
    [ -z "$errs" ] || { echo "the install printed an error: $errs" >>"$log"; return 1; }
  fi
  printf ' set sc=##class(Contrast.Setup).Wait(%s) write !,"PLAIN-WAITED ",+sc,!\n halt\n' "$STACK_TIMEOUT" |
    plain_session SC "$log" | tr -d '\r' | awk '/^PLAIN-WAITED / { f = 1 } END { exit !f }' || { echo "the waiting command did not return" >>"$log"; return 1; }
  rows=$(plain_stage_rows product_loop)
  echo "stage rows after the install: $(printf '%s\n' "$rows" | paste -sd';' -)" >>"$log"
  if [ -n "$strict" ]; then
    [ -n "$rows" ] || { echo "a stage is not done after the install: no stage rows" >>"$log"; return 1; }
    errs=$(printf '%s\n' "$rows" | awk '$2 != "done" { printf "%s%s %s", s, $1, ($2 == "" ? "(no row)" : $2); s = "; " }')
    [ -z "$errs" ] || { echo "a stage is not done after the install: $errs" >>"$log"; return 1; }
  fi
}

# plain_last_line LOG OUTPUT [strict]: where the package manager's output ends the install of contrast with its own
# Activate SUCCESS, the nearest line above it that is not blank starts "contrast installed; ", the line Contrast.Setup's
# Install prints as it ends, so a reader never sees the package manager's success alone. With strict, that success must
# be there. Logged either way.
plain_last_line() {
  local log=$1 out=$2 strict=${3:-} got
  got=$(printf '%s\n' "$out" | sed 's/\x1b\[[0-9;]*m//g' | awk '
    /^\[[^]|]*\|contrast\][[:space:]]+Activate SUCCESS/ { seen = 1; if (index(prev, "contrast installed; ") != 1) bad = 1 }
    /[^[:space:]]/ { prev = $0 }
    END { print (seen ? (bad ? "bare" : "ours") : "none") }')
  case $got in
    ours) echo "the install's own last line stands directly above the package manager's Activate SUCCESS" >>"$log" ;;
    bare) echo "the package manager's Activate SUCCESS ends the install with no line of ours directly above it" >>"$log"; return 1 ;;
    none) if [ -n "$strict" ]; then echo "the install did not end with the package manager's Activate SUCCESS" >>"$log"; return 1; fi
          echo "the install did not end with the package manager's Activate SUCCESS, so there is no last line of ours to read" >>"$log" ;;
  esac
}

# plain_counts LOG empty|loaded: every SC_Data table's row count. empty: every table holds none, as the image ships;
# loaded: the 16 tables of the loader at their counts and BOM empty, every other table as the loader leaves it.
plain_counts() {
  local log=$1 want=$2 out bad=0 t n got
  out=$(plain_session SC "$log" <<'OS' | grep '^PLAIN-COUNT '
 set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA='SC_Data'")
 while rs.%Next() { set t=rs.%Get("TABLE_NAME"), c=##class(%SQL.Statement).%ExecDirect(,"SELECT COUNT(*) AS n FROM SC_Data."_t) write !,"PLAIN-COUNT ",t," ",$select(c.%SQLCODE<0:"error",c.%Next():c.%Get("n"),1:"error"),! }
 halt
OS
)
  [ -n "$out" ] || { echo "no SC_Data table could be counted" >>"$log"; return 1; }
  if [ "$want" = empty ]; then
    bad=$(printf '%s\n' "$out" | awk '$3 != "0"' | wc -l | tr -d ' ')
    echo "SC_Data: $(printf '%s\n' "$out" | wc -l | tr -d ' ') tables, $bad with rows (want none)" >>"$log"
  else
    set -- $PLAIN_COUNTS
    while [ $# -ge 2 ]; do
      t=$1 n=$2; shift 2
      got=$(printf '%s\n' "$out" | awk -v t="$t" '$2 == t { print $3 }')
      echo "SC_Data.$t ${got:-absent} (want $n)" >>"$log"
      [ "$got" = "$n" ] || bad=$((bad + 1))
    done
  fi
  [ "$bad" = 0 ] || { echo "SC_Data counts not as wanted: $bad table(s)" >>"$log"; return 1; }
}

# plain_nothing_ours LOG: no class named Contrast.* and no global named ^Contrast* in SC or %SYS.
# plain_sums LOG: before the install, a checksum of each SC_Data table kept in the instance at PLAIN_SUMS_FILE, one line
# per table in name order: its name, its row count, a SHA-256 in Base64 chained over its rows in ID order, each row the
# list of its ID and every column as SQL returns them, and those columns' names, comma separated (error for a table
# that cannot be read). The test of the install with no data takes the same over the same columns after it and compares.
plain_sums() {
  local log=$1
  sed "s|@FILE@|$PLAIN_SUMS_FILE|g" <<'OS' | plain_session SC "$log" | grep -q '^PLAIN-SUMS ok' || { echo "the SC_Data checksums could not be kept" >>"$log"; return 1; }
 set f="@FILE@", o=##class(%Stream.FileCharacter).%New(), st=o.LinkToFile(f), n=0
 set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = 'SC_Data' AND TABLE_TYPE = 'BASE TABLE' ORDER BY TABLE_NAME")
 while st&&rs.%Next() { set t=rs.%Get("TABLE_NAME"), h="", c=0, r=##class(%SQL.Statement).%ExecDirect(,"SELECT %ID, * FROM SC_Data."_t_" ORDER BY %ID") if r.%SQLCODE<0 { do o.WriteLine(t_" error") set n=n+1 continue } set m=r.%GetMetadata(), k=m.columnCount, l="" for i=2:1:k { set l=l_$select(l="":"",1:",")_m.columns.GetAt(i).colName } while r.%Next() { set w="" for i=1:1:k { set w=w_$listbuild(r.%GetData(i)) } set h=$system.Encryption.SHAHash(256,h_w), c=c+1 } do o.WriteLine(t_" "_c_" "_$system.Encryption.Base64Encode(h,1)_" "_l) set n=n+1 }
 set:st st=o.%Save() kill o
 write !,"PLAIN-SUMS ",$select(st&&n:"ok",1:"failed")," ",n," tables",!
 halt
OS
  echo "SC_Data checksums kept at $PLAIN_SUMS_FILE" >>"$log"
}

plain_nothing_ours() {
  local log=$1 out
  out=$(plain_session %SYS "$log" <<'OS' | grep '^PLAIN-OURS '
 set found="" for ns="SC","%SYS" { set $namespace=ns set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT COUNT(*) AS n FROM %Dictionary.ClassDefinition WHERE Name %STARTSWITH 'Contrast.'") do rs.%Next() set:rs.%Get("n")>0 found=found_"; "_rs.%Get("n")_" Contrast.* classes in "_ns  set g="^Contras" for { set g=$order(^$GLOBAL(g)) quit:g=""  quit:$extract(g,1,9)'="^Contrast"  set found=found_"; global "_g_" in "_ns } }
 write !,"PLAIN-OURS ",$select(found="":"none",1:$extract(found,3,*)),!
 halt
OS
)
  echo "of ours: ${out#PLAIN-OURS }" >>"$log"
  [ "$out" = "PLAIN-OURS none" ]
}

# plain_wait WAIT LOG: the waits on a plain fixture. stopped: there is no runner of ours, and every step the harness
# typed has returned. ready: readiness through the gateway's port, given up as soon as a stage row reads failed
# (stack_start_failed). stage:NAME: NAME's row reads done through
# Contrast.Setup and no stage before it reads failed.
plain_wait() {
  local wait=$1 log=$2
  case $wait in
    stopped) echo "no first-start runner on the plain image: every step the harness typed has returned" >>"$log" ;;
    ready)   stack_wait_ready "$log" ;;
    stage:?*) plain_wait_stage "${wait#stage:}" "$log" ;;
    *) echo "unknown wait ${wait:-(none)}" >>"$log"; return 1 ;;
  esac
}

# plain_stage_rows STAGE: "NAME STATE" for every stage up to STAGE, in order, read through Contrast.Setup in SC; a stage
# with no row reads an empty state, and an instance without Contrast.Setup prints none.
plain_stage_rows() {
  local s
  for s in instance ipm code data workspace product_loop; do
    printf ' write !,"PLAIN-STAGE %s " do ##class(Contrast.Setup).Recorded("%s")\n' "$s" "$s"; [ "$s" = "$1" ] && break
  done | { cat; echo ' halt'; } | compose exec -T contrast iris session IRIS -U SC 2>&1 | tr -d '\r' |
    awk '/^PLAIN-STAGE / { s = $2; next } /^contrast-state: / { sub(/^contrast-state: /, ""); print s, $0 }'
}

plain_wait_stage() {
  local stage=$1 log=$2 t0 out verdict
  t0=$(date +%s)
  while [ $(( $(date +%s) - t0 )) -lt "$STACK_TIMEOUT" ]; do
    out=$(plain_stage_rows "$stage")
    verdict=$(printf '%s\n' "$out" | awk -v t="$stage" '$2 == "failed" { print "failed"; exit } $1 == t && $2 == "done" { print "done"; exit }')
    case $verdict in
      done) printf '%s\n' "$out" >>"$log"; echo "stage $stage done" >>"$log"; return 0 ;;
      failed) printf '%s\n' "$out" >>"$log"; echo "a stage failed before stage $stage was done" >>"$log"; return 1 ;;
    esac
    sleep 5
  done
  printf '%s\n' "$out" >>"$log"; echo "timed out after ${STACK_TIMEOUT}s waiting for stage $stage's row" >>"$log"; return 1
}
