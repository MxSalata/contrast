#!/usr/bin/env bash
# Runs at every start of the contrast container, once IRIS has started: the first-start stages in order (instance,
# ipm, code, data, workspace, product_loop), then Contrast.Setup.AtStart().
#
# Its first line, before the first stage, is "contrast starting", so a reader knows the lines below are Contrast's start.
#
# For each stage: a done stage whose verify passes is skipped, its line "contrast stage <stage> skipped <seconds>s
# already done, checked"; a done stage whose verify fails is marked failed and the
# start stops there (a done stage is never redone by itself); any other stage has its body run again. Stage code is
# the one exception: when the image was built from a tree that differs from the one the stage last loaded (a digest of
# /opt/contrast/app/ written at build time, against the one recorded when the stage last ended done), its body runs
# again even though it is done, so a start after git pull runs the new code; the data on the volume is kept. In such a
# start stage product_loop, which sets the production items as the code now gives them, has its body run again when its
# verify fails, instead of stopping the start, so an update that changes an item is ready at once. Each stage prints
# one progress line, "contrast stage <stage> <state> <seconds>s <detail>", and Contrast.Setup records it in the stage
# table and writes its log line. Stages instance and ipm run before our classes exist: their verify is here, and
# their rows are written once stage code has created the table. One closing line follows the last stage: "contrast
# ready: open http://<host>:<port>/contrast/" with the published port and the host of address_host, "contrast stopped at stage <stage>: <what
# to do>", "contrast stopped after the stages: <what failed>; <what to do>" when AtStart fails, or "contrast stopped
# before ready: <what to do>" when a readiness check still fails after the stages. Every line meant for the reader
# starts with "contrast ". After the ready line come the lines of task_lines, at most four: what the four contest tasks
# answer on this data.
#
# The ready line is never printed while a readiness check fails: after AtStart the readiness answer is worked out
# afresh every 5 seconds, for about READY_WAIT seconds (the bound is checked between answers, and one answer can take
# a few seconds), and the ready line follows the first answer in which every check passes. When the first answer
# fails, one line "contrast waiting for the readiness checks to pass, up to about <seconds>s" says so, so the wait is
# not a silence. When a check still fails at the end of that wait, one line "contrast not ready: <what is wrong>: <what
# to do>" names each failing check in plain words, then the closing line, and the start ends as a stopped one does.
#
# A start that stops prints the stage's own warning and error lines from our log first (each "contrast log <level>
# <event> <detail>", without the one that repeats the stage's line),
# then the stage's progress line, then the closing line. Stage data prints them too when it is done after a second
# load: its first load left a table without its rows, and what the product's loader said of that load is in those
# lines, above the stage's line, which says that it loaded again. IRIS keeps running, the readiness answer names the failed
# stage, and the script exits 0, since the image's --after option shuts IRIS down when its command fails. It exits 1
# only when IRIS does not answer within 60 seconds. A start that ends any other way (an error of the script itself, or
# a signal) still prints a closing line and marks its end on the way out.
#
# The end of each start is marked for the Compose health check, which runs this script as "first-start.sh --health"
# first: it waits while the start runs, and ends as soon as the start is ready or has stopped, so docker compose up -d
# --wait returns within seconds of either.

set -u

APP=/opt/contrast/app
STAGES=/opt/contrast/scripts/stages
# The digest of the application's folder this image was built with (first-start.sh --digest, run by the Dockerfile).
BUILD_DIGEST=/opt/contrast/build-digest
NS=SC
WAIT=60
# The longest the start waits after its last step for every readiness check to pass, in seconds.
READY_WAIT=300
# The marks of a start's end: each holds the start time of the container's process 1, so it names this start of the
# container only, and a container started again waits for its own start's end.
READY_MARK=/tmp/contrast-start-ready
STOPPED_MARK=/tmp/contrast-start-stopped

# The ObjectScript lines on standard input, run by iris session as the container's user (signed in by the operating
# system, no password). Prints the session's output; the exit code is the session's.
os() { iris session IRIS -U "${1:-$NS}"; }

# The text after the last "<prefix>" in the output given as $2.
after() { printf '%s\n' "$2" | grep -o "$1.*" | tail -1 | sed "s/^$1//"; }

# Double quotes doubled, for a string literal of ObjectScript.
q() { printf '%s' "${1//\"/\"\"}"; }

utc() { date -u '+%Y-%m-%d %H:%M:%S'; }

line() { printf '%s\n' "$(fit "contrast stage $1 $2 $3s " "$4")"; }

# The longest a line for the reader may be, its prefix included.
LINEMAX=200
# fit PREFIX DETAIL [MAX]: PREFIX and DETAIL as one line of at most MAX characters (LINEMAX when not given), without a
# line end. A detail is "what is wrong: what to do"; when the line would be longer, what is wrong is cut and marked
# with "...", so the line still ends with what to do. Only a remedy too long to leave room for the first words is cut.
# The remedy is what follows the last ": ", since what is wrong may quote an error that holds one, and no remedy does.
fit() {
  local p=$1 d=$2 max=${3:-$LINEMAX} wrong fix room all
  if [ $(( ${#p} + ${#d} )) -le "$max" ]; then printf '%s%s' "$p" "$d"; return; fi
  wrong=${d%: *} fix=${d##*: }
  [ "$fix" = "$d" ] && fix=""
  room=$(( max - ${#p} - ${#fix} - 5 ))
  if [ -n "$fix" ] && [ "$room" -ge 20 ]; then
    wrong=${wrong:0:room}
    printf '%s%s...: %s' "$p" "${wrong%"${wrong##*[! ]}"}" "$fix"
  else
    all="$p$d"
    printf '%s...' "${all:0:max-3}"
  fi
}

# The command that starts Contrast again after a stop: the container is made again, so a changed .env is read.
AGAIN="docker compose up -d --force-recreate --wait"
# The command that shows the lines of the start.
LINES='docker compose logs --no-log-prefix contrast | grep "^contrast "'

# only_clean DETAIL: true when the detail's only remedy is a start from clean: it holds "docker compose down -v",
# and nothing before that offers another way, neither an "or" nor a clause that starts with an instruction (the
# words that open the command itself, such as "run", are not counted). A detail that offers a fix that keeps the
# data gets the usual closing line, so the closing line never picks the half of a choice that removes the data.
only_clean() {
  local before
  case $1 in *"docker compose down -v"*) ;; *) return 1 ;; esac
  before=${1%%docker compose down -v*}
  case $before in *" or "*) return 1 ;; esac
  ! printf '%s\n' "$before" | sed -e 's/\. /\n/g' -e 's/: /\n/g' -e 's/; /\n/g' | sed '$d' |
    grep -qiE '^ *(set|put|load|fix|change|add|remove|delete|give|use|run|copy|move|start|stop|open) '
}

# stopped STAGE DETAIL: the closing line of a start that stopped at that stage. A failed stage runs again at the next
# start. When the stage's own line says a start from clean is the only remedy, the closing line says that one thing.
stopped() {
  if only_clean "${2:-}"; then
    printf 'contrast stopped at stage %s: start again from clean as the line above says: run docker compose down -v, which removes the data, then docker compose up -d --wait\n' "$1"
  else
    printf 'contrast stopped at stage %s: do what the line above says, then run %s\n' "$1" "$AGAIN"
  fi
}

# missing FILE: the failure sentence of a file of the image that is not there.
missing() { printf '%s is missing from the image: put it back as the repository has it, then run docker compose build' "$1"; }

# The start time of the container's process 1, the same for every process of this start of the container.
start_id() { sed 's/.*) //' /proc/1/stat | cut -d' ' -f20; }

# Ends a start that stopped: the mark for the health check, then exit 0, so that IRIS keeps running.
end_stopped() {
  start_id >"$STOPPED_MARK"
  exit 0
}

# The start's part of the Compose health check: waits while this start runs, then exits 1 when it stopped and 0 when
# it ended ready, after which the check asks the readiness answer.
health() {
  local id
  id=$(start_id)
  while :; do
    [ "$(cat "$STOPPED_MARK" 2>/dev/null)" = "$id" ] && { echo "the start stopped: $LINES says where and what to do"; exit 1; }
    [ "$(cat "$READY_MARK" 2>/dev/null)" = "$id" ] && exit 0
    sleep 1
  done
}

# Our log lines are in the Interoperability event log of SC. LOGMARK is its last entry's id before the step that runs
# now, so the lines of that step are the ones after it.
LOGMARK=""
mark_log() {
  local out
  out=$(os 2>/dev/null <<'OS'
 set m="",rs=##class(%SQL.Statement).%ExecDirect(,"SELECT MAX(ID) AS m FROM Ens_Util.Log") if rs.%SQLCODE>=0,rs.%Next() { set m=+rs.%Get("m") }
 write !,"contrast-mark: ",m,!
 halt
OS
)
  LOGMARK=$(after 'contrast-mark: ' "$out")
}

# print_log [SENTENCE [MOST]]: prints our warning and error lines written since LOGMARK, at most the last MOST (20
# when not given), as "contrast log <level> <event> <detail>". The lines of the event "stage" are left out, since the
# progress line says the same, and so is a line whose detail is SENTENCE, the line that follows it; the info lines are
# left out too, since a reader of a stopped start needs only what went wrong.
print_log() {
  [ -n "$LOGMARK" ] || return 0
  { sed -e "s/@MARK@/$LOGMARK/" -e "s/@MOST@/${2:-20}/" <<'OS' | os 2>/dev/null
 set mark=@MARK@,most=@MOST@,n=0,rs=##class(%SQL.Statement).%ExecDirect(,"SELECT ID, Text FROM Ens_Util.Log WHERE ID > ? AND SourceClass IN ('Contrast.Setup','Contrast.API') ORDER BY ID",mark)
 if rs.%SQLCODE>=0 { while rs.%Next() { set o="" try { set o={}.%FromJSON(rs.%Get("Text")) } catch { } if $isobject(o),o.event'="stage",o.level'="info",o.level'="debug" { set n=n+1,l(n)=o.level_" "_o.event_" "_$translate(o.detail,$char(13,10,9),"   ") } } }
 for i=$select(n>most:n-most+1,1:1):1:n { write !,"contrast-log: ",l(i),! }
 halt
OS
  } | grep '^contrast-log: ' | sed 's/^contrast-log: /contrast log /' |
    awk -v skip="${1:-}" '{ d = $0; sub(/^contrast log [^ ]+ [^ ]+ /, "", d); if (d != skip) print }'
}

# The digest of the application's folder: every file's path and SHA-256, in one fixed order, hashed again.
digest() { (cd "$APP" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0r sha256sum) | sha256sum | cut -c1-64; }

# The digest the image was built with; empty when the file is missing.
built_digest() { [ -r "$BUILD_DIGEST" ] && tr -d ' \r\n' <"$BUILD_DIGEST"; }

# What the image was built from, as one line of JSON: {"commit": ..., "tag": ...}, each a string or null. The
# Dockerfile writes it to /opt/contrast/built-from.json, and the health answer and "How this was calculated" show it.
# The build arguments CONTRAST_BUILD_COMMIT and CONTRAST_BUILD_TAG win when either is given (a build of a copy that has
# no .git folder, such as a downloaded archive, can name them). Otherwise both are read from the .git folder of the
# checkout given as $1, which the Dockerfile mounts for this one step, so nothing of .git reaches the image: the
# commit HEAD names (a branch's ref, loose or packed, or a detached commit) and a tag that names that commit (a packed
# tag, annotated or not, or a loose tag that holds the commit itself; of several, the highest version). What cannot be
# read is null, never a guess: a copy with no .git folder, or a worktree's .git file, records no commit. A build
# argument that is neither a commit id nor a tag's name stops the build with a line that says so.
built_from() {
  local dir=${1:-} commit=${CONTRAST_BUILD_COMMIT:-} tag=${CONTRAST_BUILD_TAG:-} git head
  if [ -n "$commit$tag" ]; then
    commit=$(printf '%s' "$commit" | tr 'A-F' 'a-f')
    if [ -n "$commit" ] && ! [[ $commit =~ ^[0-9a-f]{7,64}$ ]]; then
      echo "contrast build: CONTRAST_BUILD_COMMIT is not a commit id (7 to 64 hexadecimal digits): give the commit's id, or leave it empty" >&2
      return 1
    fi
    if [ -n "$tag" ] && ! tag_name "$tag"; then
      echo "contrast build: CONTRAST_BUILD_TAG is not a tag's name (letters, digits and . _ / + -, at most 100): give the tag, or leave it empty" >&2
      return 1
    fi
  elif [ -n "$dir" ] && [ -d "$dir/.git" ] && [ -r "$dir/.git/HEAD" ]; then
    git=$dir/.git
    head=$(head -n 1 "$git/HEAD" | tr -d '\r')
    case $head in
      'ref: refs/'*) commit=$(git_ref "$git" "${head#ref: }") ;;
      *) commit=$head ;;
    esac
    [[ $commit =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || commit=''
    [ -z "$commit" ] || tag=$(git_tag "$git" "$commit")
  fi
  printf '{"commit": %s, "tag": %s}\n' "$(json_or_null "$commit")" "$(json_or_null "$tag")"
}

# Whether $1 can be a tag's name as the page shows it: letters, digits and . _ / + -, starting with a letter or a
# digit, at most 100 characters, with no "..".
tag_name() { [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9._/+-]{0,99}$ ]] && [[ $1 != *..* ]]; }

# The commit the ref $2 (refs/...) names in the .git folder $1: its loose file, else its line in packed-refs.
git_ref() {
  [[ $2 =~ ^refs/[A-Za-z0-9._/+-]+$ ]] && [[ $2 != *..* ]] || return 0
  if [ -f "$1/$2" ]; then
    head -n 1 "$1/$2" | tr -d '\r'
  elif [ -r "$1/packed-refs" ]; then
    awk -v ref="$2" '$2 == ref && $1 !~ /^\^/ { print $1; exit }' "$1/packed-refs"
  fi
}

# The tag of the .git folder $1 that names commit $2, or nothing. A loose tag counts when it holds the commit itself
# (an annotated tag's loose file holds the tag's own id, which cannot be followed here without the objects); a packed
# tag counts when its id or its peeled line (^id, written under an annotated tag) is the commit, unless a loose file of
# the same name says otherwise. Of several, the highest version.
git_tag() {
  local name
  {
    if [ -d "$1/refs/tags" ]; then
      (cd "$1/refs/tags" && find . -type f) | sed 's|^\./||' | while IFS= read -r name; do
        [ "$(head -n 1 "$1/refs/tags/$name" | tr -d '\r')" = "$2" ] && printf '%s\n' "$name"
      done
    fi
    if [ -r "$1/packed-refs" ]; then
      awk -v c="$2" '
        /^\^/ { if (substr($1, 2) == c && last != "") print last; next }
        { last = ""; if ($2 ~ /^refs\/tags\//) { last = substr($2, 11); if ($1 == c) { print last; last = "" } } }
      ' "$1/packed-refs" | while IFS= read -r name; do
        [ -f "$1/refs/tags/$name" ] || printf '%s\n' "$name"
      done
    fi
  } | while IFS= read -r name; do tag_name "$name" && printf '%s\n' "$name"; done | sort -uV | tail -n 1
}

# $1 as a JSON string, or null when it is empty. Only values checked above reach it, so none holds a quote or a backslash.
json_or_null() { if [ -n "$1" ]; then printf '"%s"' "$1"; else printf 'null'; fi; }

# The digest recorded when stage code last ended done; empty when none was.
recorded_digest() {
  local out
  out=$(printf '%s\n' 'write !,"contrast-digest: ",$get(^Contrast.Config("buildDigest")),!' 'halt' | os)
  after 'contrast-digest: ' "$out"
}

# The host of the address the ready line gives: localhost when CONTRAST_BIND_ADDRESS is empty, a loopback address or
# every address (0.0.0.0, ::), else that address, an IPv6 one in brackets. The packing task's link uses the same rule.
address_host() {
  local a=${CONTRAST_BIND_ADDRESS:-}
  case $a in
    ''|127.*|::1|'[::1]'|localhost|0.0.0.0|::|'[::]') echo localhost ;;
    \[*\]) echo "$a" ;;
    *:*) echo "[$a]" ;;
    *) echo "$a" ;;
  esac
}

# Contrast.Setup exists once stage code has loaded the module.
have_setup() {
  local out
  out=$(printf '%s\n' 'write !,"contrast-setup: ",##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Setup"),!' 'halt' | os)
  [ "$(after 'contrast-setup: ' "$out")" = 1 ]
}

# The state recorded for a stage, empty when there is none yet; "error ..." when it cannot be read.
recorded() {
  local out
  have_setup || return 0
  out=$(printf '%s\n' "do ##class(Contrast.Setup).Recorded(\"$1\")" 'halt' | os)
  if printf '%s\n' "$out" | grep -q 'contrast-state: '; then after 'contrast-state: ' "$out"
  else echo "error the record of the install's stages could not be read: read why in docker compose logs contrast"; fi
}

# setup_call LINE: one call line into Contrast.Setup; prints its contrast-result text.
setup_call() {
  local out
  out=$(printf '%s\n' "$1" 'halt' | os)
  if printf '%s\n' "$out" | grep -q 'contrast-result: '; then after 'contrast-result: ' "$out"
  else echo "error the application gave no answer in namespace SC: read why in docker compose logs contrast"; fi
}

# end STAGE STATE DETAIL [STARTED ENDED]: writes the row.
end_row() {
  setup_call "do ##class(Contrast.Setup).End(\"$1\",\"$2\",\"$(q "$3")\",\"${4:-}\",\"${5:-}\")" >/dev/null
}

# The verify of stage instance. With "full", also the product call as SuperUser; after the stage's first done only
# the two user checks, so a changed admin password cannot fail it. The user checks cover every enabled user, the web
# gateway's own account among them, which stage instance gives its own password. Prints "ok" or "failed <why>". The kept password
# is read as its first line, with the line end and any space around it removed, as stage instance writes it. The product's
# address comes from Contrast.Setup.Setting once the module is loaded; on a first start, before it is, from the
# variable, or the Docker address when the variable is empty. The call waits up to 120 seconds for an answer while it
# cannot connect or the gateway answers 502, 503 or 504. When nothing answered the gateway's address, the remedy names
# the published port only when the name gateway does not resolve: Docker names only running containers, and a gateway
# Docker could not start most often has its port held by another program.
verify_instance() {
  local out
  out=$(sed "s/@FULL@/$([ "$1" = full ] && echo 1 || echo 0)/" <<'OS' | os %SYS
 set why="",full=@FULL@
 set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT Name FROM Security.Users WHERE Enabled = 1")
 while (why="")&&rs.%Next() { set u=##class(Security.Users).%OpenId(rs.%Get("Name")) if $isobject(u) { if u.ChangePassword { set why="the instance's user "_u.Name_" must change its password: set one in the Management Portal (System Administration > Security > Users)" } elseif (u.Password'="")&&(u.Salt'="") { set bits=$select(u.PasswordHashAlgorithm["512":512,u.PasswordHashAlgorithm["384":384,u.PasswordHashAlgorithm["256":256,1:160) if $system.Encryption.PBKDF2("SYS",u.PasswordHashWorkFactor,u.Salt,$length(u.Password),bits)=u.Password { set why="the instance's user "_u.Name_" accepts the public password SYS: set another in the Management Portal (System Administration > Security > Users)" } } } }
 if full { set base="",$namespace="SC" if ##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Setup") { try { set base=##class(Contrast.Setup).Setting("CONTRAST_PRODUCT_API_BASE") } catch { } } set $namespace="%SYS" }
 set given=$system.Util.GetEnviron("CONTRAST_PRODUCT_API_BASE")'="" if full,base="" { set base=$system.Util.GetEnviron("CONTRAST_PRODUCT_API_BASE") set:base="" base="http://gateway/api/SC" }
 if full { set:$extract(base,*)="/" base=$extract(base,1,*-1) do ##class(%Net.URLParser).Decompose(base,.url) }
 if full { set pw=$system.Util.GetEnviron("CONTRAST_ADMIN_PASSWORD") if pw="",##class(%File).Exists("/durable/contrast/admin-password.txt") { set f=##class(%Stream.FileCharacter).%New(),f.Filename="/durable/contrast/admin-password.txt",pw=$zstrip(f.ReadLine(),"<>WC") } }
 if full { set t0=$zhorolog,code="" for { set r=##class(%Net.HttpRequest).%New(),r.Server=$get(url("host")),r.Port=$get(url("port"),80),r.Username="SuperUser",r.Password=pw,r.Timeout=10,code="" if r.Get($get(url("path"))_"/scmodel/v1/objects") { set code=r.HttpResponse.StatusCode } quit:(code'="")&&(",502,503,504,"'[(","_code_","))  quit:($zhorolog-t0)>=120  hang 2 } }
 set port=$system.Util.GetEnviron("CONTRAST_WEB_PORT") set:port="" port=8080
 set fix=$select(given:"remove CONTRAST_PRODUCT_API_BASE from .env, or set it to the product's address",1:"start the gateway again with docker compose restart gateway"),silent=$select(given:fix,$system.INetInfo.HostNameToAddr("gateway")'="":fix,1:"free port "_port_", or set CONTRAST_WEB_PORT in .env to a free port")
 set image=$system.Util.GetEnviron("CONTRAST_IMAGE")'="",clean="run docker compose down -v, which removes the data"
 if full,why="" { if code="" { set why="the product's API did not answer in 120 s at "_base_": "_silent } elseif code=401 { set why="the product's API refused the admin password: set CONTRAST_ADMIN_PASSWORD in .env to SuperUser's password, or run docker compose down -v, which removes the data" } elseif code'=200 { set why="the product's API answered HTTP "_code_" at "_base_": "_fix } else { set n=-1 try { set n=[].%FromJSON(r.HttpResponse.Data).%Size() } catch { } set:n'=33 why="the product's API at "_base_" lists "_n_" objects, not the product's 33: "_$select(given:"remove CONTRAST_PRODUCT_API_BASE from .env",image:"remove CONTRAST_IMAGE from .env, then run docker compose build",1:clean) } }
 kill pw write !,"contrast-verify: ",$select(why="":"ok",1:"failed "_why),!
 halt
OS
)
  after 'contrast-verify: ' "$out"
}

# The verify of stage ipm: the package manager lists isc-supply-chain 1.7.3-202610011325 in SC.
verify_ipm() {
  local out
  out=$(os <<'OS'
 set m="" if ##class(%Dictionary.CompiledClass).%ExistsId("%IPM.Storage.Module") { set m=##class(%IPM.Storage.Module).NameOpen("isc-supply-chain") } set v=$select($isobject(m):m.VersionString,1:"")
 write !,"contrast-verify: ",$select('$isobject(m):"failed the package manager does not list the product isc-supply-chain in namespace SC",v="1.7.3-202610011325":"ok",1:"failed the package manager lists the product isc-supply-chain "_v_", not 1.7.3-202610011325"),$select(v="1.7.3-202610011325":"",$system.Util.GetEnviron("CONTRAST_IMAGE")'="":": remove CONTRAST_IMAGE from .env, then run docker compose build",1:": run docker compose down -v, which removes the data"),!
 halt
OS
)
  after 'contrast-verify: ' "$out"
}

# run_script STAGE: feeds scripts/stages/STAGE.script to iris session; sets CODE and DETAIL (the text after the last
# "contrast-detail: "). A session that ends without one either ran a script that has no such line, which is not the
# repository's, or stopped on an error or was cut short: then the session's last error lines are printed as our log's
# error lines, just above the stage's line, the sentence points to them, and CODE is not 0 even when the session's was.
run_script() {
  local out
  out=$(os <"$STAGES/$1.script" 2>&1)
  CODE=$?
  DETAIL=$(after 'contrast-detail: ' "$out")
  [ -n "$DETAIL" ] && return
  if ! grep -q 'contrast-detail: ' "$STAGES/$1.script"; then
    DETAIL="scripts/stages/$1.script has no line that reports its result: put it back as the repository has it, then run docker compose build"
    [ "$CODE" = 0 ] && CODE=1
    return
  fi
  session_errors "$1" "$out"
  DETAIL="scripts/stages/$1.script stopped before it reported its result: read why in docker compose logs contrast"
  # A session that ended with exit code 0 without its line did not finish either, so the stage fails whatever its
  # verify would find from an earlier run. Set after the log line, which gives the session's own exit code.
  [ "$CODE" = 0 ] && CODE=1
}

# session_errors STAGE OUTPUT: the error lines of an iris session's OUTPUT (an error of IRIS such as <UNDEFINED>, or
# a line with ERROR), at most the last five, as "contrast log error stage_STAGE_script <line>"; with none, one such
# line saying how the session ended.
session_errors() {
  local lines
  lines=$(printf '%s\n' "$2" | tr -d '\r' | sed -E 's/^[%A-Z][%A-Z0-9]*( [0-9a-z]+)?>//; s/^ +//' |
    grep -E '<[A-Z]+>|ERROR' | tail -n 5)
  [ -n "$lines" ] || lines="iris session ended with exit code $CODE and printed no error"
  printf '%s\n' "$lines" | sed "s/^/contrast log error stage_$1_script /"
}

# Rows of stages that ran before the table existed, written once stage code has created it.
HELD=()
# 1 once stage code has loaded a changed build in this start (a done stage code whose digest differed).
CODE_AGAIN=0

# The most log lines stage data prints: what two loads that each left a table short keep of themselves, and the
# stage's other lines.
DATA_LOG_MOST=80

# finish STAGE STATE DETAIL: prints the progress line. On a failure, the stage's log lines come first and the closing
# line after it, and the start stops here. A stage data that is done after a second load prints its log lines first
# too: they hold what the product's loader said of the first load.
finish() {
  local most=20
  [ "$1" = data ] && most=$DATA_LOG_MOST
  case $2 in
    done|skipped)
      case "$1 $3" in "data "*", after a second load "*) print_log "$3" "$most" ;; esac
      line "$1" "$2" "$(( SECONDS - T0 ))" "$3"; return 0 ;;
  esac
  print_log "$3" "$most"
  line "$1" "$2" "$(( SECONDS - T0 ))" "$3"
  stopped "$1" "$3"
  end_stopped
}

# The later stages and their verifies call the product through the gateway, which Compose may be starting again at the
# same time (docker compose restart restarts it after this container). Waits up to 120 seconds until it answers with
# anything but 502, 503 or 504; if it never does, the stage that needs it says so. Not before stage instance has run:
# on a first start the gateway waits for the password that stage writes.
wait_gateway() {
  local api=${CONTRAST_PRODUCT_API_BASE:-http://gateway/api/SC} g0=$SECONDS code
  while [ $(( SECONDS - g0 )) -lt 120 ]; do
    code=$(wget -S -q -O /dev/null -T 5 "${api%/}/scmodel/v1/objects" 2>&1 | awk '/^ *HTTP\//{c=$2} END{print c}')
    case $code in ''|502|503|504) sleep 2 ;; *) return 0 ;; esac
  done
}

# store_settings STAGE: stores the settings in force (Contrast.Setup.StoreSettings), so the stages after it read the
# values .env gives now. A store that fails stops the start at STAGE, the one about to run, without writing its row,
# since every stage after it would read the values of an earlier start; its reason is an error line of our log.
store_settings() {
  local out
  out=$(setup_call 'set sc=##class(Contrast.Setup).StoreSettings() if +sc=0 { do ##class(Contrast.Setup).LogFault("settings",sc) } write !,"contrast-result: ",$select(+sc:"ok",1:##class(Contrast.Setup).ReadWhy("the settings in .env could not be stored")),!')
  [ "$out" = ok ] || finish "$1" failed "${out#error }"
}

# begin STAGE: the clock and the log mark of the stage that runs next.
AT="at stage instance"
begin() { T0=$SECONDS; AT="at stage $1"; mark_log; }

# On the way out of a start that has not marked its end (an error of this script, or a signal): a closing line, and
# the stop mark, so the health check ends at once instead of waiting for its timeout.
on_exit() {
  local id
  id=$(start_id)
  [ "$(cat "$READY_MARK" 2>/dev/null)" = "$id" ] && return
  [ "$(cat "$STOPPED_MARK" 2>/dev/null)" = "$id" ] && return
  printf 'contrast stopped %s: the start ended before its last line; docker compose logs contrast shows why, then run %s\n' "$AT" "$AGAIN"
  printf '%s\n' "$id" >"$STOPPED_MARK"
}

# readiness: the readiness answer worked out afresh, as Contrast.Setup.StartReadiness gives it: "ok" when every check
# passes; otherwise the line "contrast not ready: ..." of each failing check, in plain words with the one thing to do.
# The stored answer is dropped only under the store's lock, held until the fresh answer is stored; when another
# request holds that lock for 10 seconds nothing is dropped and the attempt fails with a line saying so, so the guard
# asks again. Nothing printed when the class cannot answer: the guard then says the answer could not be read.
readiness() {
  os 2>/dev/null <<'OS' | tr -d '\r' | grep '^contrast-ready: ' | sed 's/^contrast-ready: //'
 set l="",p=0 try { set l=##class(Contrast.Setup).StartReadiness() } catch { set l="" }
 while $listnext(l,p,x) { write !,"contrast-ready: ",x,! }
 halt
OS
}

# task_lines: what the four contest tasks answer on this data, one line each with its figure ("contrast task <n>,
# <task>: <figure>"), as Contrast.Setup.TaskLines gives them: late deliveries by supplier, the next lot to use, humidity
# alerts and the dashboard. They follow the ready line. A line whose figure cannot be read is not printed, and nothing
# is printed when the class cannot answer.
task_lines() {
  os 2>/dev/null <<'OS' | tr -d '\r' | grep '^contrast-task: ' | sed 's/^contrast-task: //'
 set l="",p=0 try { set l=##class(Contrast.Setup).TaskLines() } catch { set l="" }
 while $listnext(l,p,x) { write !,"contrast-task: ",x,! }
 halt
OS
}

# ready_guard: waits until every readiness check passes, for about READY_WAIT seconds (checked between answers);
# returns when it does, after one line saying it waits when the first answer failed. Otherwise prints the failing
# checks' lines and the closing line, and ends the start as a stopped one.
ready_guard() {
  local t0=$SECONDS r said=0
  AT="before ready"
  while :; do
    r=$(readiness)
    [ "$r" = ok ] && return 0
    [ $(( SECONDS - t0 )) -ge "$READY_WAIT" ] && break
    [ "$said" = 1 ] || { printf 'contrast waiting for the readiness checks to pass, up to about %ss\n' "$READY_WAIT"; said=1; }
    sleep 5
  done
  [ -n "$r" ] || r="contrast not ready: the readiness answer could not be read: read why in docker compose logs contrast"
  # Each line of Contrast.Setup.NotReady already keeps within LINEMAX; this holds it for any other.
  r=$(printf '%s\n' "$r" | while IFS= read -r l; do fit 'contrast not ready: ' "${l#contrast not ready: }"; echo; done)
  printf '%s\n' "$r"
  printf 'contrast stopped before ready: do what the line above says, then run %s\n' "$AGAIN"
  end_stopped
}

# stage_script STAGE: stages instance and ipm, whose bodies are scripts and whose verifies are above.
stage_script() {
  local stage=$1 rec v started setup=0
  rec=$(recorded "$stage")
  case $rec in error*) finish "$stage" failed "${rec#error }" ;; esac
  have_setup && setup=1
  if [ "$rec" = done ]; then
    v=$("verify_$stage" users)
    if [ "$v" = ok ]; then
      printf '%s\n' "do ##class(Contrast.Setup).Skipped(\"$stage\",$(( SECONDS - T0 )))" 'halt' | os >/dev/null
      finish "$stage" skipped "already done, checked"; return
    fi
    end_row "$stage" failed "${v#failed }"
    finish "$stage" failed "${v#failed }"
  fi
  if [ ! -f "$STAGES/$stage.script" ]; then
    DETAIL=$(missing "scripts/stages/$stage.script")
    if [ "$setup" = 1 ]; then end_row "$stage" failed "$DETAIL" "$(utc)"; fi
    finish "$stage" failed "$DETAIL"
  fi
  [ "$setup" = 1 ] && setup_call "do ##class(Contrast.Setup).Begin(\"$stage\")" >/dev/null
  started=$(utc)
  run_script "$stage"
  STATE=failed
  if [ "$CODE" = 0 ]; then
    v=$("verify_$stage" full)
    if [ "$v" = ok ]; then STATE=done; else DETAIL=${v#failed }; fi
  fi
  if [ "$setup" = 1 ]; then end_row "$stage" "$STATE" "$DETAIL" "$started"
  else HELD+=("$stage|$STATE|$DETAIL|$started|$(utc)"); fi
  finish "$stage" "$STATE" "$DETAIL"
}

# Stage code: the module load of scripts/stages/code.script runs Contrast.Setup.Install, which runs the install's
# steps; the runner then calls Contrast.Stage.Code.Verify. Before it, the runner's mark (the install stops after its
# last step and leaves the later stages to the runner) and the route value (this instance is installed with Docker).
# A done stage is checked and skipped while the image's digest is the one recorded when the stage last ended done;
# with another digest (the tree changed since, as after git pull) the body runs again on the same data. The digest is
# recorded each time the stage ends done.
stage_code() {
  local rec out started setup=0 held s st d sa ea build again=0
  printf '%s\n' 'set ^Contrast.Install("runner")=1,^Contrast.Config("route")="docker"' 'halt' | os >/dev/null
  rec=$(recorded code)
  case $rec in error*) finish code failed "${rec#error }" ;; esac
  build=$(built_digest)
  if [ -z "$build" ]; then
    # Recorded first, as for a missing script, so the stored row of an earlier start cannot still read done.
    DETAIL="$BUILD_DIGEST is missing from the image: build the image again from the repository's Dockerfile with docker compose build"
    have_setup && end_row code failed "$DETAIL" "$(utc)"
    finish code failed "$DETAIL"
  fi
  if [ "$rec" = done ]; then
    if [ "$(recorded_digest)" = "$build" ]; then
      out=$(setup_call 'do ##class(Contrast.Setup).RunStage("code")')
      finish code "${out%% *}" "${out#* }"
      return
    fi
    again=1
  fi
  have_setup && setup=1
  if [ ! -f "$STAGES/code.script" ]; then
    DETAIL=$(missing scripts/stages/code.script)
    [ "$setup" = 1 ] && end_row code failed "$DETAIL" "$(utc)"
    finish code failed "$DETAIL"
  fi
  [ "$setup" = 1 ] && setup_call 'do ##class(Contrast.Setup).Begin("code")' >/dev/null
  started=$(utc)
  run_script code
  if ! have_setup; then
    [ "$CODE" = 0 ] && DETAIL="the application's classes are not in namespace SC after the load: put src back as the repository has it, then run docker compose build"
    finish code failed "$DETAIL"
  fi
  for held in "${HELD[@]}"; do
    IFS='|' read -r s st d sa ea <<<"$held"
    end_row "$s" "$st" "$d" "$sa" "$ea"
  done
  HELD=()
  [ "$again" = 1 ] && [ "$CODE" = 0 ] && DETAIL="the build changed: application loaded again, data kept"
  out=$(setup_call "do ##class(Contrast.Setup).AfterScript(\"code\",$CODE,\"$(q "$DETAIL")\",\"$started\")")
  [ "${out%% *}" = done ] && printf '%s\n' "set ^Contrast.Config(\"buildDigest\")=\"$build\"" 'halt' | os >/dev/null
  [ "$again" = 1 ] && [ "${out%% *}" = done ] && CODE_AGAIN=1
  finish code "${out%% *}" "${out#* }"
}

# Stages data, workspace and product_loop: Contrast.Setup runs the body and the verify. AGAIN 1 (stage product_loop in
# a start where stage code loaded a changed build) runs a done stage's body again when its verify fails.
stage_class() {
  local out
  out=$(setup_call "do ##class(Contrast.Setup).RunStage(\"$1\",${2:-0})")
  case $out in error*) finish "$1" failed "${out#error }" ;; esac
  finish "$1" "${out%% *}" "${out#* }"
}

[ "${1:-}" = --health ] && health
[ "${1:-}" = --digest ] && { digest; exit; }
[ "${1:-}" = --built-from ] && { built_from "${2:-}"; exit; }

# A new start: the marks of an earlier start of this container are cleared.
rm -f /tmp/contrast-start-ready /tmp/contrast-start-stopped
trap on_exit EXIT
trap 'exit 1' TERM INT HUP
echo "contrast starting"

# IRIS answers within 60 seconds, or the start fails before any row can be written.
T0=$SECONDS
until printf '%s\n' 'write !,"contrast-up",!' 'halt' | os 2>/dev/null | grep -q '^contrast-up'; do
  if [ $(( SECONDS - T0 )) -ge "$WAIT" ]; then
    line instance failed "$WAIT" "IRIS did not answer in $WAIT s: give Docker at least 4 GB of memory for Contrast (docker compose logs contrast holds the lines of IRIS itself)"
    stopped instance
    start_id >"$STOPPED_MARK"
    exit 1
  fi
  sleep 2
done

# On a later start the settings are stored again before any stage reads them, so a setting changed in .env is the
# one in force from the first stage on, not only after stage code; on a first start they are stored once stage code
# has loaded the module.
begin instance; have_setup && store_settings instance; stage_script instance
begin ipm; stage_script ipm
begin code; stage_code
begin data; store_settings data; wait_gateway
begin data; stage_class data
begin workspace; stage_class workspace
begin product_loop; stage_class product_loop "$CODE_AGAIN"
printf '%s\n' 'kill ^Contrast.Install("runner")' 'halt' | os >/dev/null
# AtStart returns its failure as one sentence for the reader, printed as it is, without the status code before it.
AT="after the stages"
mark_log
out=$(setup_call 'set sc=##class(Contrast.Setup).AtStart() write !,"contrast-result: ",$select(sc:"ok",1:"failed "_$system.Status.GetErrorText(sc)),!')
if [ "$out" = ok ]; then
  # The ready line only once every readiness check passes; the answer that passed is the one stored for the route.
  ready_guard
  start_id >"$READY_MARK"
  printf 'contrast ready: open http://%s:%s/contrast/\n' "$(address_host)" "${CONTRAST_WEB_PORT:-8080}"
  # The start is ready and marked so; what follows only tells the reader what the four contest tasks answer.
  task_lines
  exit 0
fi
why=$(printf '%s' "${out#failed }" | sed -e 's/^ERROR #[0-9]*: //' -e 's/^error //' -e 's/[. ]*$//')
print_log "$why"
tail="; run $AGAIN"
printf '%s%s\n' "$(fit 'contrast stopped after the stages: ' "$why" $(( LINEMAX - ${#tail} )))" "$tail"
end_stopped
