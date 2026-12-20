/// <p><b>In short.</b> Resolves the workspace a request is served from, holds the workspace lock and stores the answers
/// of idempotency keys; it also creates and resets a workspace. Handlers enter by <method>Resolve</method>,
/// <method>Lock</method>, <method>Unlock</method>, <method>Replay</method>, <method>Remember</method>,
/// <method>Create</method> and <method>Reset</method>. A handler never reads the request's values from the
/// process-private global: it takes them from the output of <method>Resolve</method>.</p>
/// A request's workspace, the workspace lock, and the stored answers of idempotency keys.
/// <p>The request being answered is held in the process-private global <code>^||Contrast.Request</code>:
/// <code>("cid")</code>, set by <class>Contrast.API.Dispatch</class>; <code>("workspaceId")</code>,
/// <code>("generation")</code>, <code>("carried")</code> (the generation the request carries: its
/// <code>X-Contrast-Generation</code>, or the generation read when it sent none), <code>("key")</code> and
/// <code>("requestHash")</code>, set by <method>Resolve</method>; and <code>("locked")</code>, with the levels held in
/// <code>("levels", workspaceId)</code>, set by <method>Lock</method> and cleared by the <method>Unlock</method> of
/// the last level. A handler reads these values from <method>Resolve</method>'s output, never from the global.</p>
Class Contrast.Workspace [ Abstract ]
{

/// The longest stored answer, in characters. A longer one is stored cut to this length and marked truncated.
Parameter MAXANSWER = 131072;

/// The supplied snapshot every workspace is made from.
Parameter SNAPSHOTID = "crunchco-2026-12-11";

/// The absolute lifetime of a visitor's workspace, in seconds from its creation, whatever its activity.
Parameter VISITORLIFETIME = 86400;

/// What a new visitor reads when the demo as a whole has admitted all the new visitors it may in the last hour: the
/// limit is the demo's, not the visitor's address.
Parameter MANYVISITORS = "Many people have opened the demo in the last hour; please come back within the hour.";

/// The most plan lines the instance holds before the demo admits no new visitor, below what it can hold.
Parameter MAXPLANLINES = 1500000;

/// The sentence of a read answered busy while a reset of its workspace is under way.
Parameter RESETTING = "This workspace is being reset; try again in a moment.";

/// The sentence of a plan refresh or a preview refused while another plan refresh or preview of the same workspace is
/// still being worked out.
Parameter COMPUTING = "This workspace is still working out an earlier request; try again once it has answered.";

/// How long, in seconds, a release or receipt preview waits for a plan refresh or another preview of its workspace to
/// end before it answers busy: a refresh takes a few tenths of a second, so a preview asked meanwhile from another tab
/// is mostly answered, not refused.
Parameter PREVIEWWAIT = 0.5;

/// One address may take at most this share of each limit every visitor shares (open issues, issues a day, packing
/// tasks a day): the limit divided by it, and at least one.
Parameter ADDRESSSHARE = 4;

/// The limits <method>Quota</method> takes, by the short name a refusal gives in <code>details.limit</code>.
Parameter QUOTALIMITS = "issues,open_issues,daily_issues,analyses,events,releases,daily_tasks,resets,runs";

/// Creates a workspace and publishes its first plan: the one way a workspace is made. Called under the caller's
/// <method>Lock</method> of <var>workspaceId</var> and inside the caller's open transaction, which the caller ends; a
/// workspace that exists already is refused. This build creates the base workspace and a visitor's workspace of
/// scenario <code>friday</code> (<var>visitorId</var> required); any other kind or scenario is refused, nothing written.
/// <p><var>settings</var> holds the five rule settings (<code>planningDate</code> as <code>YYYY-MM-DD</code>,
/// <code>shelfLifeDays</code> as a number, <code>priorityRule</code>, <code>overdueBasis</code>,
/// <code>timeZone</code>), <code>shelfLifeLastDay</code> (<code>counts</code> when absent) and <code>aiPreference</code>. In order it writes: the workspace row at generation 1,
/// revision 0, plan revision 0 and current plan <code>pl-1-1</code>, with the rules digest of its settings; the audit
/// row <code>workspace_created</code>; for the base workspace the audit row <code>import_completed</code>, pointing at
/// stage <code>data</code>; then the plan and its publication. <var>planId</var> is the published plan's id.</p>
/// <p><var>step</var> names the part that was under way when it failed, so the caller can say which operation
/// failed: <code>row</code>, <code>audit</code>, <code>plan</code> or <code>publication</code>; "" on success.
/// <var>input</var> is the plan's input the publication was made from.</p>
ClassMethod Create(workspaceId As %String, kind As %String, scenario As %String, settings As %DynamicObject, visitorId As %String, correlationId As %String, actor As %String, Output planId As %String, Output step As %String, Output input As %String) As %Status
{
	Set planId = "", sc = $$$OK, step = "row", input = ""
	Try {
		Set served = (kind = "base") || ((kind = "visitor") && (scenario = "friday") && (visitorId '= ""))
		If 'served {
			Set what = "a workspace of kind "_kind_" and scenario "_scenario_$Select((kind = "visitor") && (visitorId = ""): " with no visitor", 1: "")
			Do ##class(Contrast.Log).Write("error", "create_not_built", what_" cannot be created on this installation", correlationId, workspaceId)
			Set sc = ##class(Contrast.Engine).Error("server_error", , what_" cannot be created on this installation")
			Quit
		}
		If ($TLevel = 0) || ($Get(^||Contrast.Request("locked")) '= workspaceId) {
			Set sc = $$$ERROR($$$GeneralError, "a workspace is created only under its lock and inside the caller's transaction")
			Quit
		}
		If ##class(Contrast.Data.Workspace).KeyIdxExists(workspaceId) {
			Set sc = $$$ERROR($$$GeneralError, "workspace "_workspaceId_" exists already")
			Quit
		}
		Set generation = 1, now = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Set row = ##class(Contrast.Data.Workspace).%New()
		Set row.id = workspaceId, row.kind = kind, row.scenario = scenario, row.visitorId = visitorId
		Set row.generation = generation, row.revision = 0, row.planRevision = 0, row.currentPlanId = "pl-"_generation_"-1"
		Set row.state = "active", row.snapshotId = ..#SNAPSHOTID
		Set row.planningDate = $ZDateH(settings.planningDate, 3, , , , , , , "")
		Set row.shelfLifeDays = settings.shelfLifeDays, row.priorityRule = settings.priorityRule
		Set row.shelfLifeLastDay = ##class(Contrast.Stage.Workspace).LastDay(settings.shelfLifeLastDay)
		Set row.overdueBasis = settings.overdueBasis, row.timeZone = settings.timeZone, row.aiPreference = settings.aiPreference
		Set row.rulesHash = ##class(Contrast.Engine).RulesHash(settings)
		Set row.issuesRaised = 0, row.analysesRun = 0, row.resetTimes = "[]"
		Set row.releasesTotal = 0, row.decisionsTotal = 0, row.resetsTotal = 0
		Set row.createdAt = now, row.generationStartedAt = now
		Set sc = row.%Save()
		If $$$ISERR(sc) Quit
		Set step = "audit"
		Set sc = ##class(Contrast.Engine).Audit(workspaceId, generation, "workspace_created", actor, correlationId, "workspace", workspaceId, {"kind": (kind), "scenario": (scenario)})
		If $$$ISERR(sc) Quit
		// The import is the system's act and belongs to the base workspace alone; it points at stage data's record.
		If kind = "base" {
			Set sc = ##class(Contrast.Engine).Audit(workspaceId, generation, "import_completed", "system", correlationId, "", "", {"stage": "data"})
			If $$$ISERR(sc) Quit
		}
		Set step = "plan"
		Set sc = ##class(Contrast.Engine).Plan(workspaceId, generation, correlationId, .plan, .durationMs, .input)
		If $$$ISERR(sc) Quit
		Set step = "publication"
		Set sc = ##class(Contrast.Engine).Publish(plan, workspaceId, generation, correlationId, 0, .planId, durationMs, input, "create")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) {
		Set planId = ""
	} Else {
		Set step = ""
	}
	Quit sc
}

/// The <code>context</code> every answer about a workspace carries, read from its row and its current plan. It writes
/// nothing. "" when the workspace has no row.
ClassMethod Context(workspaceId As %String) As %DynamicObject
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
	If '$IsObject(row) Quit ""
	Set context = {"workspaceId": (row.id), "kind": (row.kind), "scenario": (row.scenario), "state": (row.state)}
	Do context.%Set("generation", row.generation, "number")
	Do context.%Set("revision", row.revision, "number")
	Do context.%Set("planId", row.currentPlanId)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT planRevision FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", row.id, row.currentPlanId)
	If rs.%Next() {
		Do context.%Set("planRevision", rs.%Get("planRevision"), "number")
	} Else {
		Do context.%Set("planRevision", "", "null")
	}
	Do context.%Set("planningDate", $ZDate(row.planningDate, 3))
	Do context.%Set("rulesHash", row.rulesHash)
	Do context.%Set("snapshotId", row.snapshotId)
	Set readOnly = (row.kind = "base") && (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	Do context.%Set("readOnly", readOnly, "boolean")
	Set expiresAt = ""
	If (row.kind = "visitor") && (row.visitorId '= "") {
		Set visitor = ##class(Contrast.Data.Visitor).KeyIdxOpen(row.visitorId)
		If $IsObject(visitor) && (visitor.expiresAt '= "") Set expiresAt = $Translate($Piece(visitor.expiresAt, "."), " ", "T")_"Z"
	}
	If expiresAt = "" {
		Do context.%Set("expiresAt", "", "null")
	} Else {
		Do context.%Set("expiresAt", expiresAt)
	}
	Quit context
}

/// The first line of every workspace route's handler. It runs, in this order: the change marker on a method other
/// than GET (<code>403 csrf</code>); when <var>keyed</var> is 1, the <code>Idempotency-Key</code> header; the
/// <code>scenario</code> parameter; the body (<code>application/json</code>, a JSON object, and one the canonical
/// function accepts); the form of <code>X-Contrast-Generation</code>; a base or monday workspace that has no row yet
/// (<code>503 not_ready</code>); and, unless <var>checkGeneration</var> is 0, that header against the workspace's
/// current generation (<code>409 generation_ended</code>). A GET while a reset of the workspace is under way, its row
/// moved on and its new plan not yet published (<method>Settling</method>), waits for that plan up to
/// <code>CONTRAST_LOCK_WAIT_SECONDS</code> and goes on with the row read again; still waiting then, it is answered
/// <code>503 workspace_busy</code> with the sentence <parameter>RESETTING</parameter>. On a local install it writes no
/// row and never creates a workspace.
/// <p>On the demo the request belongs to a visitor, named by the cookie <code>contrast_visitor</code>, and more is
/// checked, in this order: before the change marker, the visitor's token (none, or one that names no visitor:
/// <code>401 visitor_required</code>) and whether the visitor and the workspace asked for are still there
/// (<code>410 workspace_expired</code>); after it, <code>scenario=base</code>, which reads the shared base workspace
/// on GET and answers <code>403 read_only</code> on any other method; then the visitor's requests in the current UTC
/// minute (<code>429 rate_limited</code>), every request counted, one sent again included. The scenario names the
/// visitor's own workspace, <code>v-&lt;visitorId&gt;-&lt;scenario&gt;</code>, made here by
/// <method>VisitorWorkspace</method> on its first use; then the visitor's last call is noted
/// (<method>Seen</method>), which answers <code>410 workspace_expired</code> when the visitor's time has run out
/// meanwhile. The token is read from the cookie only and never logged, answered or kept.</p>
/// <p>Returns 1 to go on, with <var>ws</var> (<code>workspaceId</code>, <code>kind</code>, <code>scenario</code>,
/// <code>state</code>, <code>generation</code>, <code>revision</code>, <code>readOnly</code>, and
/// <code>visitorId</code>, the visitor asking on the demo and "" on a local install) and <var>body</var> (the parsed body, or
/// an empty object). Returns 0 when it has answered; the handler then quits $$$OK.</p>
ClassMethod Resolve(keyed As %Boolean = 0, Output ws As %DynamicObject, Output body As %DynamicObject, checkGeneration As %Boolean = 1) As %Boolean
{
	Set ws = {}, body = {}, ok = 0
	Try {
		Set ok = ..Checks(keyed, .ws, .body, checkGeneration)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "server_error", "the workspace of the request could not be resolved: "_ex.Name_" at "_ex.Location)
		Do ##class(Contrast.API.Errors).Send("server_error")
		Set ok = 0
	}
	Quit ok
}

/// The checks of <method>Resolve</method>, which answers what they throw.
ClassMethod Checks(keyed As %Boolean, Output ws As %DynamicObject, Output body As %DynamicObject, checkGeneration As %Boolean) As %Boolean [ Private ]
{
	Set ws = {}, body = {}, visitorId = ""
	Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	Set method = $ZConvert(%request.Method, "U")
	Set scenario = $Select($Data(%request.Data("scenario", 1)): %request.Data("scenario", 1), 1: "friday")
	If demo {
		// Who is asking, and whether what they had is still there, before anything else is read.
		If '..CookieVisitor(.visitorId, .state) Quit ..Refuse("visitor_required")
		If state '= "active" Quit ..Refuse("workspace_expired")
		If ((scenario = "friday") || (scenario = "monday")) && ..Gone("v-"_visitorId_"-"_scenario) Quit ..Refuse("workspace_expired")
	}
	If (method '= "GET") && (..Header("X-Contrast-Request") '= "1") Quit ..Refuse("csrf")
	If demo {
		// The base workspace is shared by every visitor: it is read, never changed.
		If (scenario = "base") && (method '= "GET") Quit ..Refuse("read_only")
		If '..Rate(visitorId) Quit 0
	}

	Set key = ""
	If keyed {
		Set key = ..Header("Idempotency-Key")
		If key = "" Quit ..Refuse("idempotency_key_required")
		If '$Match(key, "[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}") {
			Quit ..Refuse("bad_request", "Idempotency-Key", "malformed")
		}
	}

	// The scenario names the workspace. Local mode: friday is the base workspace, monday its own. Demo: each scenario
	// is the visitor's own workspace, and base the shared one, read only.
	Set readOnly = 0
	If demo && (scenario = "base") {
		Set workspaceId = "base", readOnly = 1
	} Else {
		If (scenario '= "friday") && (scenario '= "monday") Quit ..Refuse("bad_request", "scenario", "out_of_range")
		Set enabled = "," _ $Translate(##class(Contrast.Setup).Setting("CONTRAST_SCENARIOS"), " ") _ ","
		If enabled '[ (","_scenario_",") Quit ..Refuse("not_found")
		If demo {
			Set workspaceId = "v-"_visitorId_"-"_scenario
		} Else {
			Set workspaceId = $Select(scenario = "friday": "base", 1: "monday")
		}
	}

	// The body: JSON, an object, and canonical (no number with a fraction or an exponent).
	Set text = ..Body(.hasBody)
	If hasBody {
		Set header = $Get(%request.CgiEnvs("CONTENT_TYPE"))
		Set type = $ZConvert($ZStrip($Piece(header, ";", 1), "<>W"), "L")
		Set charset = $ZConvert($ZStrip($Piece($Piece($ZConvert(header, "L"), "charset=", 2), ";", 1), "<>W", """"), "L")
		If (type '= "application/json") || ((charset '= "") && (charset '= "utf-8")) Quit ..Refuse("bad_request", "Content-Type", "malformed")
		Try {
			Set body = ##class(%DynamicAbstractObject).%FromJSON($ZConvert(text, "I", "UTF8"))
		} Catch {
			Set body = ""
		}
		If '$IsObject(body) || ($ClassName(body) '= "%Library.DynamicObject") {
			Set body = {}
			Quit ..Refuse("bad_request", "body", "malformed")
		}
	}
	If hasBody || keyed {
		Set hash = ..RequestHash(method, $Piece(%request.URL, "?", 1), scenario, $Select(hasBody: body, 1: ""), .refused)
		If refused {
			Set body = {}
			Quit ..Refuse("bad_request", "body", "malformed")
		}
		If keyed Set ^||Contrast.Request("key") = key, ^||Contrast.Request("requestHash") = hash
	}

	// The generation the page believes is current: optional on a change, and a positive integer when sent.
	Set sent = $Select(method = "GET": "", 1: ..Header("X-Contrast-Generation"))
	If (sent '= "") && '$Match(sent, "[1-9][0-9]{0,17}") Quit ..Refuse("bad_request", "X-Contrast-Generation", "malformed")

	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
	If '$IsObject(row) && (visitorId '= "") && (workspaceId '= "base") {
		// A visitor's workspace is made on its first use; a visitor whose time ran out meanwhile gets none.
		Set sc = ..VisitorWorkspace(visitorId, scenario, $Get(^||Contrast.Request("cid")), .workspaceId)
		If $$$ISERR(sc) {
			Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
			Do ##class(Contrast.API.Errors).Send(code, details, message)
			Quit 0
		}
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
	}
	If '$IsObject(row) {
		// Only the first start creates the base and monday workspaces; until then every workspace route waits.
		Set stage = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		Set failed = $Select($IsObject(stage) && (stage.state = "done"): "plan", 1: "data")
		Quit ..Refuse("not_ready", , , {"failedChecks": [(failed)]})
	}
	If (visitorId '= "") && '..Seen(visitorId) Quit ..Refuse("workspace_expired")
	// A read while a reset of this workspace is under way finds the row in its next generation with a plan of the ended
	// one, since the reset has not published yet. It waits for the new plan as a change waits for the lock, and reads
	// the row again; if the plan is still not there it is answered busy, which the page asks again by itself, and never
	// with a plan of the wrong generation.
	If (method = "GET") && ..Settling(row) {
		Kill row
		Set tries = 10 * +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
		For i = 1:1:tries {
			Hang 0.1
			Quit:'..Settling(, workspaceId)
		}
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
		If '$IsObject(row) || ..Settling(row) {
			Do ##class(Contrast.API.Errors).Send("workspace_busy", , ..#RESETTING)
			Quit 0
		}
	}
	Set ^||Contrast.Request("workspaceId") = workspaceId, ^||Contrast.Request("generation") = row.generation
	Set ^||Contrast.Request("carried") = $Select(sent '= "": +sent, 1: row.generation)
	If checkGeneration && (sent '= "") && (+sent '= row.generation) {
		Quit ..Refuse("generation_ended", , , {"currentGeneration": (row.generation)})
	}

	Set ws = {"workspaceId": (row.id), "kind": (row.kind), "scenario": (row.scenario), "state": (row.state)}
	Do ws.%Set("generation", row.generation, "number")
	Do ws.%Set("revision", row.revision, "number")
	Do ws.%Set("readOnly", readOnly, "boolean")
	Do ws.%Set("visitorId", visitorId)
	Quit 1
}

/// Whether the workspace row <var>row</var>, or the row of <var>workspaceId</var> read now when no row is given, is
/// between a reset's move to its next generation and the publication of that generation's first plan: its current
/// plan's id names another generation. A row with no plan yet is not, nor a workspace with no row.
ClassMethod Settling(row As Contrast.Data.Workspace = "", workspaceId As %String = "") As %Boolean [ Private ]
{
	If $IsObject(row) {
		Set generation = row.generation, planId = row.currentPlanId
	} Else {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		If 'rs.%Next() Quit 0
		Set generation = rs.%GetData(1), planId = rs.%GetData(2)
	}
	If planId = "" Quit 0
	Quit $Piece(planId, "-", 2) '= generation
}

/// The visitor named by the request's cookie <code>contrast_visitor</code>: 1 when it holds a token of 43 base64url
/// characters whose SHA-256 is a <code>Visitor</code> row's, with that row's <var>visitorId</var> and
/// <var>state</var>; 0 otherwise (no cookie, another form, or a token that names no row, one never issued or one whose
/// row was removed after its visitor expired). <var>state</var> is <code>expired</code> also for a row still
/// <code>active</code> whose <code>expiresAt</code> has passed: its time is up, whether or not the clean-up has marked
/// it yet. It writes nothing, and the token goes nowhere but into its hash.
ClassMethod CookieVisitor(Output visitorId As %String, Output state As %String) As %Boolean
{
	Set visitorId = "", state = ""
	If '$IsObject($Get(%request)) Quit 0
	Set token = $Get(%request.Cookies("contrast_visitor", 1))
	If ($Length(token) '= 43) || '$Match(token, "[A-Za-z0-9_-]{43}") Quit 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT visitorId, state, expiresAt FROM Contrast_Data.Visitor WHERE tokenHash = ?", ..Hex(token, 64))
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	If 'rs.%Next() Quit 0
	Set visitorId = rs.%GetData(1), state = rs.%GetData(2)
	If (state = "active") && '(rs.%GetData(3) ]] $ZDateTime($ZTimeStamp, 3, 1, 0)) Set state = "expired"
	Quit 1
}

/// 1 when the visitor's workspace <var>workspaceId</var> is gone: <code>expired</code> or <code>purged</code>, or
/// past its absolute lifetime (<parameter>VISITORLIFETIME</parameter> from its creation) whatever its activity. 0
/// when it is live or has no row yet.
ClassMethod Gone(workspaceId As %String) As %Boolean
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, createdAt FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	If 'rs.%Next() Quit 0
	If (rs.%GetData(1) = "expired") || (rs.%GetData(1) = "purged") Quit 1
	Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1)
	Quit '(rs.%GetData(2) ]] ..Stamp(t - ..#VISITORLIFETIME))
}

/// Counts the visitor's request in the current UTC minute, <code>^Contrast.Rate(visitorId, "YYYY-MM-DDThh:mm")</code>,
/// and returns 1 while the count is within <code>CONTRAST_RATE_LIMIT_PER_MINUTE</code>. Over it, answers
/// <code>429 rate_limited</code> with the limit and the window, and <code>Retry-After</code> to the minute's end, and
/// returns 0. Every request is counted, a replay too; outside any transaction, so nothing gives a count back.
ClassMethod Rate(visitorId As %String) As %Boolean [ Private ]
{
	Set minute = $Extract($Translate($ZDateTime($ZTimeStamp, 3, 1, 0), " ", "T"), 1, 16)
	Set count = $Increment(^Contrast.Rate(visitorId, minute))
	Set limit = +##class(Contrast.Setup).Setting("CONTRAST_RATE_LIMIT_PER_MINUTE")
	If count > limit Quit ..Refuse("rate_limited", , , {"limit": (limit), "windowSeconds": 60})
	Quit 1
}

/// Notes the visitor's call: when its last call is more than 60 seconds old, moves <code>lastSeenAt</code> to now and
/// <code>expiresAt</code> to now plus <code>CONTRAST_VISITOR_TTL_HOURS</code>, by one conditional update outside any
/// transaction and without a lock, that changes only a visitor still <code>active</code>, not yet expired, and last
/// seen before now, so its times never move backwards. When that update changes nothing, the row is read again: still
/// active with time left, a later call has renewed it and 1 is returned; otherwise the visitor's time ran out
/// meanwhile and 0 is returned, which the request answers as expired.
ClassMethod Seen(visitorId As %String) As %Boolean [ Private ]
{
	Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1)
	Set now = ..Stamp(t), minuteAgo = ..Stamp(t - 60)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, expiresAt, lastSeenAt FROM Contrast_Data.Visitor WHERE visitorId = ?", visitorId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	If 'rs.%Next() Quit 0
	If (rs.%GetData(1) = "active") && (rs.%GetData(2) ]] now) && '(minuteAgo ]] rs.%GetData(3)) Quit 1
	Set until = ..Stamp(t + (3600 * ##class(Contrast.Setup).Setting("CONTRAST_VISITOR_TTL_HOURS")))
	&sql(UPDATE Contrast_Data.Visitor SET lastSeenAt = :now, expiresAt = :until
		WHERE visitorId = :visitorId AND state = 'active' AND expiresAt > :now AND lastSeenAt < :now)
	If SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(SQLCODE, $Get(%msg))
	If (SQLCODE = 0) && (%ROWCOUNT = 1) Quit 1
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, expiresAt FROM Contrast_Data.Visitor WHERE visitorId = ?", visitorId)
	Quit rs.%Next() && (rs.%GetData(1) = "active") && (rs.%GetData(2) ]] now)
}

/// Adds 1 to the demo's count <var>name</var> of the current UTC date, <code>^Contrast.Count(name, "YYYY-MM-DD")</code>,
/// and returns the new count: <code>visits</code> (a new visitor) and <code>releases</code> only, after the caller's
/// commit and outside any transaction. Neither is a limit. On a local install, and for any other name, it adds nothing
/// and returns 0.
ClassMethod AddCount(name As %String) As %Integer
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" Quit 0
	If (name '= "visits") && (name '= "releases") Quit 0
	Quit $Increment(^Contrast.Count(name, $ZDate($ZTimeStamp, 3)))
}

/// Answers a refusal and returns 0. With <var>field</var>, the details are those of a bad request.
ClassMethod Refuse(code As %String, field As %String = "", reason As %String = "", details As %DynamicObject = "") As %Boolean [ Private ]
{
	If field '= "" Set details = {"field": (field), "reason": (reason)}
	Do ##class(Contrast.API.Errors).Send(code, details)
	Quit 0
}

/// A request header, by its name as the API writes it (for example <code>Idempotency-Key</code>).
ClassMethod Header(name As %String) As %String [ Private ]
{
	Quit $Get(%request.CgiEnvs("HTTP_"_$ZConvert($Translate(name, "-", "_"), "U")))
}

/// The request body as received (bytes), and whether there is one.
ClassMethod Body(Output hasBody As %Boolean) As %String [ Private ]
{
	Set hasBody = 0, text = ""
	Set content = %request.Content
	If $IsObject(content) {
		Do content.Rewind()
		While 'content.AtEnd { Set text = text_content.Read(32000) }
		Do content.Rewind()
	}
	Set hasBody = ($Length(text) > 0) || (+$Get(%request.CgiEnvs("CONTENT_LENGTH")) > 0)
	Quit text
}

/// <code>requestHash</code>: the SHA-256, lower-case hex, of the canonical JSON of
/// <code>{"method", "path", "scenario", "body"}</code>, where <code>body</code> is the parsed body or null.
/// <var>refused</var> is 1 when the canonical function refuses the body (a number with a fraction or an exponent).
ClassMethod RequestHash(method As %String, path As %String, scenario As %String, body As %DynamicObject, Output refused As %Boolean) As %String
{
	Set refused = 0
	Set request = {"method": (method), "path": (path), "scenario": (scenario)}
	If $IsObject(body) {
		Do request.%Set("body", body)
	} Else {
		Do request.%Set("body", "", "null")
	}
	Set canonical = ##class(Contrast.Engine).Module().canonical
	Try {
		Set hash = canonical."digest_json"(request.%ToJSON())
	} Catch ex {
		// The canonical function's refusal is a bad body; any other failure is ours and is thrown on.
		If ex.DisplayString() '[ "CanonicalError" Throw ex
		Set refused = 1, hash = ""
	}
	Quit hash
}

/// Takes the workspace lock <code>^Contrast.Lock(workspaceId)</code>, waiting at most <var>wait</var> seconds, or
/// <code>CONTRAST_LOCK_WAIT_SECONDS</code> when it is not given; 0 asks once without waiting, as housekeeping does.
/// Granted: returns 1 with the workspace's <var>generation</var> and <var>revision</var> read under the lock (both ""
/// when the workspace has no row yet). Not granted: returns 0 and answers nothing; the caller decides (a route answers
/// <code>workspace_busy</code>). Each Lock is matched by one <method>Unlock</method>; a process that already holds the
/// lock takes it again, one level more, and the levels it holds are counted in
/// <code>^||Contrast.Request("levels", workspaceId)</code>.
ClassMethod Lock(workspaceId As %String, Output generation As %Integer, Output revision As %Integer, wait As %Integer = "") As %Boolean
{
	Set generation = "", revision = ""
	Set wait = $Select(wait = "": +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS"), 1: +wait)
	Lock +^Contrast.Lock(workspaceId):wait
	If '$Test Quit 0
	Set ^||Contrast.Request("locked") = workspaceId
	Set ^||Contrast.Request("levels", workspaceId) = $Get(^||Contrast.Request("levels", workspaceId)) + 1
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, revision FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If rs.%Next() Set generation = rs.%Get("generation"), revision = rs.%Get("revision")
	Quit 1
}

/// Releases one level of the workspace lock that <method>Lock</method> took. Inside a transaction the lock is held
/// until the transaction ends. The mark that the lock is held, which the writers check, stays while an outer level
/// is still held, so a caller that took the lock before a nested Lock and Unlock still holds it, and goes with the
/// last level.
ClassMethod Unlock(workspaceId As %String)
{
	Lock -^Contrast.Lock(workspaceId)
	Set levels = $Get(^||Contrast.Request("levels", workspaceId)) - 1
	If (levels > 0) && ($Get(^||Contrast.Request("locked")) = workspaceId) {
		Set ^||Contrast.Request("levels", workspaceId) = levels
		Quit
	}
	Kill ^||Contrast.Request("levels", workspaceId), ^||Contrast.Request("locked")
}

/// The stored answer of the request's idempotency key, looked up in the workspace's current generation, read afresh
/// from its row at each call, so a call under the lock sees a reset that committed meanwhile.
/// <p>A request that carries the current generation (<method>Carried</method>) replays the row stored for its key, or
/// conflicts with it. A request that carries an earlier generation replays one thing only: the stored success of the
/// reset that ended that very generation, sent with the same key and the same request, which is the one row whose
/// <code>requestGeneration</code> names an earlier generation than its own. For any other row it goes on, answered
/// nothing, so its own generation check refuses it as ended; it is never told of a key used again in the new
/// generation.</p>
/// <p>Returns 1 to go on: the request has no key, or the key is not stored yet, or not for it. Returns 0 when it has
/// answered: the stored answer again, with <code>Idempotency-Replayed: true</code> and the first answer's
/// <code>Location</code> (<method>ReplayLocation</method>); <code>409 idempotency_conflict</code> when the key was
/// stored for another request; <code>500 server_error</code> when the stored answer was cut.
/// A keyed route calls it before <method>Lock</method> and again under the lock.</p>
ClassMethod Replay() As %Boolean
{
	Set key = $Get(^||Contrast.Request("key")), workspaceId = $Get(^||Contrast.Request("workspaceId"))
	If (key = "") || (workspaceId = "") Quit 1
	Set generation = $Get(^||Contrast.Request("generation"))
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If rs.%Next() Set generation = rs.%Get("generation")
	Set row = ##class(Contrast.Data.RequestKey).KeyIdxOpen(workspaceId, generation, key)
	If '$IsObject(row) Quit 1
	Set carried = ..Carried()
	If (carried '= "") && (carried '= generation) {
		Set stored = $Select(row.requestGeneration '= "": row.requestGeneration, 1: row.generation)
		If (stored '= carried) || (row.requestHash '= $Get(^||Contrast.Request("requestHash"))) Quit 1
	}
	If row.requestHash '= $Get(^||Contrast.Request("requestHash")) {
		Do ##class(Contrast.API.Errors).Send("idempotency_conflict")
		Quit 0
	}
	If row.truncated {
		Do ##class(Contrast.Log).Write("error", "replay_truncated", "the stored answer of an idempotency key was cut when it was stored and cannot be replayed")
		Do ##class(Contrast.API.Errors).Send("server_error")
		Quit 0
	}
	Set text = ""
	Do row.responseBody.Rewind()
	While 'row.responseBody.AtEnd { Set text = text_row.responseBody.Read(32000) }

	// The first answer, byte for byte. Its correlation id is the first request's, so the header carries the same.
	Set %response.Status = row.httpStatus_" "_##class(Contrast.API.Errors).Reason(row.httpStatus)
	Set %response.ContentType = "application/json"
	Set %response.CharSet = "utf-8"
	Do ##class(Contrast.API.Errors).Put("X-Content-Type-Options", "nosniff")
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "no-store")
	Do ##class(Contrast.API.Errors).Put("Idempotency-Replayed", "true")
	Set cid = "", location = ""
	Try {
		Set stored = ##class(%DynamicAbstractObject).%FromJSON(text)
		If $IsObject(stored) && ($ClassName(stored) = "%Library.DynamicObject") {
			If stored.%GetTypeOf("correlationId") = "string" Set cid = stored.correlationId
			Set location = ..ReplayLocation(row.httpStatus, stored)
		}
	} Catch {
	}
	Do ##class(Contrast.API.Errors).Put("X-Correlation-Id", $Select(cid '= "": cid, 1: $Get(^||Contrast.Request("cid"))))
	Do:location'="" ##class(Contrast.API.Errors).Put("Location", location)
	Write text
	Quit 0
}

/// The generation the request carries: its <code>X-Contrast-Generation</code> when it sent one, else the workspace's
/// generation as <method>Resolve</method> read it; "" when neither is known.
ClassMethod Carried() As %String [ Private ]
{
	Quit $Get(^||Contrast.Request("carried"), $Get(^||Contrast.Request("generation")))
}

/// The <code>Location</code> of a stored answer, which the stored answer does not keep, rebuilt from its body so a
/// request sent again gets the headers of the first: a <code>201</code> whose body holds a release names the release,
/// a <code>202</code> whose body holds an operation names the operation; "" for every other answer.
ClassMethod ReplayLocation(httpStatus As %Integer, stored As %DynamicObject) As %String [ Private ]
{
	If (httpStatus = 201) && (stored.%GetTypeOf("release") = "object") && (stored.release.releaseId '= "") {
		Quit "/contrast/api/v1/releases/"_stored.release.releaseId
	}
	If (httpStatus = 202) && (stored.%GetTypeOf("operation") = "object") && (stored.operation.operationId '= "") {
		Quit "/contrast/api/v1/operations/"_stored.operation.operationId
	}
	Quit ""
}

/// Stores the answer of the request's idempotency key, so a repeat of the request gets it again. Only a success
/// (<code>2xx</code>) is stored: for any other status it does nothing, so a refused request sent again with its key is
/// checked again. It also does nothing when the request has no key, or when a row is already stored for the key. The
/// caller holds the workspace lock. Inside the caller's open transaction the row is written in it; otherwise in a
/// transaction of its own. An answer longer than 131,072 characters is stored cut to that length and marked truncated.
/// <var>generation</var>, the generation the row is written in, defaults to the request's; a reset passes its new
/// one. The row also records the generation the request carried (<method>Carried</method>), as
/// <code>requestGeneration</code>, which <method>Replay</method> reads.
ClassMethod Remember(httpStatus As %Integer, body As %DynamicObject, generation As %Integer = "") As %Status
{
	If (httpStatus < 200) || (httpStatus > 299) Quit $$$OK
	Set key = $Get(^||Contrast.Request("key")), workspaceId = $Get(^||Contrast.Request("workspaceId"))
	If key = "" Quit $$$OK
	If (workspaceId = "") || ($Get(^||Contrast.Request("locked")) '= workspaceId) {
		Quit $$$ERROR($$$GeneralError, "an answer is stored only under the workspace lock of the request's workspace")
	}
	If generation = "" Set generation = $Get(^||Contrast.Request("generation"))
	If ##class(Contrast.Data.RequestKey).KeyIdxExists(workspaceId, generation, key) Quit $$$OK

	Set whole = ##class(%Stream.TmpCharacter).%New()
	If $IsObject(body) {
		Do body.%ToJSON(whole)
	} Else {
		Do whole.Write(body)
	}
	Set row = ##class(Contrast.Data.RequestKey).%New()
	Set row.workspaceId = workspaceId, row.generation = generation, row.key = key
	Set row.requestGeneration = ..Carried()
	Set row.requestHash = $Get(^||Contrast.Request("requestHash"))
	Set row.method = $ZConvert(%request.Method, "U"), row.path = $Extract($Piece(%request.URL, "?", 1), 1, 200)
	Set row.httpStatus = httpStatus, row.truncated = (whole.Size > ..#MAXANSWER)
	Set row.createdAt = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Do whole.Rewind()
	Set left = ..#MAXANSWER
	While 'whole.AtEnd && (left > 0) {
		Set part = whole.Read($Select(left < 32000: left, 1: 32000))
		Do row.responseBody.Write(part)
		Set left = left - $Length(part)
	}
	If $TLevel > 0 Quit row.%Save()
	TStart
	Set sc = row.%Save()
	If $$$ISOK(sc) {
		TCommit
	} Else {
		TRollback 1
	}
	Quit sc
}

/// Writes an <code>Operation</code> row: the one writer of that table. It takes no lock and opens no transaction of
/// its own, so it runs under its caller's lock and inside its caller's transaction, and a rollback there undoes it.
/// <p>With <var>operationId</var> empty it adds a row <code>op-&lt;generation&gt;-&lt;n&gt;</code>, <var>n</var> from
/// <code>^Contrast.Seq(workspaceId, generation, "op")</code>, created now, and returns its id in
/// <var>operationId</var>. With an id it moves that row of the workspace: its <var>state</var>, its
/// <var>result</var> when one is given, and its <var>errorCode</var>; <var>kind</var>, <var>objectType</var>,
/// <var>objectId</var> and <var>correlationId</var> stay as the row was created. Either way <code>startedAt</code>
/// is set when the state is <code>running</code>, and <code>endedAt</code> when it is <code>succeeded</code> or
/// <code>failed</code>.</p>
/// <p>Refusals, as error statuses of <class>Contrast.Engine</class>: a <var>kind</var>, <var>state</var>,
/// <var>objectType</var> or <var>errorCode</var> the table does not take, or a result longer than the column, is a
/// <code>server_error</code>, since only our own code calls this; an id with no row in this workspace and generation is
/// <code>not_found</code>; a row already <code>succeeded</code> or <code>failed</code> does not move again
/// (<code>invalid_state</code>, with the row's state).</p>
ClassMethod RecordOperation(workspaceId As %String, generation As %Integer, ByRef operationId As %String, kind As %String, objectType As %String, objectId As %String, state As %String, correlationId As %String, result As %DynamicObject = "", errorCode As %String = "") As %Status
{
	Set sc = $$$OK
	Try {
		If '..OperationTakes("state", state) {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "an operation cannot be in state "_$Extract(state, 1, 32))
			Quit
		}
		If (errorCode '= "") && '..OperationTakes("errorCode", errorCode) {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "an operation cannot end with error code "_$Extract(errorCode, 1, 32))
			Quit
		}
		Set text = ""
		If $IsObject(result) {
			Set text = result.%ToJSON()
			If $Length(text) > 16000 {
				Set sc = ##class(Contrast.Engine).Error("server_error", , "an operation's result is longer than 16000 characters")
				Quit
			}
		}
		Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
		If operationId = "" {
			If '..OperationTakes("kind", kind) {
				Set sc = ##class(Contrast.Engine).Error("server_error", , "an operation cannot be of kind "_$Extract(kind, 1, 32))
				Quit
			}
			If '..OperationTakes("objectType", objectType) {
				Set sc = ##class(Contrast.Engine).Error("server_error", , "an operation cannot be about a "_$Extract(objectType, 1, 32))
				Quit
			}
			Set row = ##class(Contrast.Data.Operation).%New()
			Set row.workspaceId = workspaceId, row.generation = generation
			Set row.id = "op-"_generation_"-"_$Increment(^Contrast.Seq(workspaceId, generation, "op"))
			Set row.kind = kind, row.objectType = objectType, row.objectId = objectId
			Set row.correlationId = correlationId, row.createdAt = now
		} Else {
			Set row = ##class(Contrast.Data.Operation).KeyIdxOpen(workspaceId, operationId)
			If '$IsObject(row) || (row.generation '= generation) {
				Set sc = ##class(Contrast.Engine).Error("not_found", , "no operation "_$Extract(operationId, 1, 32)_" in workspace "_workspaceId_" generation "_generation)
				Quit
			}
			If (row.state = "succeeded") || (row.state = "failed") {
				Set sc = ##class(Contrast.Engine).Error("invalid_state", {"state": (row.state)}, "operation "_operationId_" has ended")
				Quit
			}
		}
		Set row.state = state, row.errorCode = errorCode
		If $IsObject(result) Set row.result = text
		If (state = "running") && (row.startedAt = "") Set row.startedAt = now
		If (state = "succeeded") || (state = "failed") Set row.endedAt = now
		Set sc = row.%Save()
		If $$$ISOK(sc) Set operationId = row.id
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The view of an operation that waits on no hand-off and no decision issue (a plan refresh, a reset), from its row
/// <var>row</var>: a null step and a null deadline, since none is enforced for either, and one second to the next
/// poll until it has ended.
ClassMethod OperationView(row As Contrast.Data.Operation) As %DynamicObject
{
	Set view = {"operationId": (row.id), "kind": (row.kind), "state": (row.state)}
	Do view.%Set("subject", {"type": (row.objectType), "id": (row.objectId)})
	Do view.%Set("step", "", "null")
	Set updated = $Select(row.endedAt '= "": row.endedAt, row.startedAt '= "": row.startedAt, 1: row.createdAt)
	Do view.%Set("createdAt", $Translate($Extract(row.createdAt, 1, 19), " ", "T")_"Z")
	Do view.%Set("updatedAt", $Translate($Extract(updated, 1, 19), " ", "T")_"Z")
	Do view.%Set("deadlineAt", "", "null")
	Set ended = (row.state = "succeeded") || (row.state = "failed")
	Do view.%Set("pollAfterSeconds", $Select(ended: 0, 1: 1), "number")
	If row.result = "" {
		Do view.%Set("result", "", "null")
	} Else {
		Do view.%Set("result", ##class(%DynamicObject).%FromJSON(row.result))
	}
	If row.errorCode = "" {
		Do view.%Set("error", "", "null")
	} Else {
		Do view.%Set("error", {"code": (row.errorCode), "message": (##class(Contrast.API.Errors).Sentence(row.errorCode))})
	}
	Do view.%Set("correlationId", row.correlationId)
	Quit view
}

/// <code>POST /workspace/reset</code>'s work: starts the workspace's next generation, in the shape of
/// <method>Contrast.Release.Approve</method>. In this order: the stored answer of the request's key
/// (<method>Replay</method>); the lock (not granted: <code>workspace_busy</code>); the stored answer again, so a
/// reset sent again while the first runs waits for it and gets its answer, and so a reset sent again with the
/// generation it ended still replays; then the workspace (no row: <code>not_ready</code>; not active:
/// <code>workspace_expired</code>) and the generation the request carries against the one read under the lock
/// (<code>generation_ended</code> with <code>currentGeneration</code>). A reset is served for the base workspace and a
/// visitor's <code>friday</code> workspace: another is refused as a server error, and nothing is written.
/// <p>Then, in one transaction: first the demo's limit on resets (<method>Quota</method>, <code>resets</code>: at the
/// limit <code>quota_exceeded</code>, nothing written); then the workspace row moves to the next generation, with revision 0, plan revision 0, the
/// current plan's id left as it was until the publication below moves it to the new plan once that plan's rows are
/// written (a read meanwhile finds a plan of the ended generation, and <method>Checks</method> answers it busy), the
/// rule settings of the environment, the counters of a generation at 0, the reset's own instant first in
/// <code>resetTimes</code> (the last 20 kept) and <code>resetsTotal</code> plus 1; the old generation's shortage
/// figures stop being current; the hand-offs that undo what every ended generation still leaves open in the product
/// are written in the new generation and the old generation's open hand-offs are cancelled
/// (<method>UndoProductSide</method>); the clean-up
/// operation of kind <code>reset</code> is written, <code>running</code> while any undo hand-off is to run, or a cancel
/// of an earlier generation that was running when the reset came (<method>Inherited</method>), else
/// <code>succeeded</code> at once; the audit row <code>workspace_reset</code>, naming the old generation; and plan
/// revision 1 of the new generation, planned and published with the cause <code>reset</code>. The answer
/// <code>{context, previousGeneration, cleanupOperation}</code> is stored for the key in the same transaction, in the
/// new generation, recording the generation the request carried, so a reset sent again with that generation replays
/// it. After the commit and the unlock the old generation's effect cache is removed, and in the base workspace the
/// damp spell still active raises its humidity decision in the new generation (<method>RaiseHumidity</method>).</p>
/// <p><var>answered</var> is 1 when a stored answer was sent; the route then writes nothing. On any refusal or error
/// the transaction is rolled back to its entry level and the lock released before it returns, so the route sends the
/// refusal with the lock released and nothing is stored for the key.</p>
ClassMethod Reset(ws As %DynamicObject, body As %DynamicObject, Output answer As %DynamicObject, Output answered As %Boolean) As %Status
{
	Set answer = "", answered = 0, entry = $TLevel, locked = 0, sc = $$$OK, workspaceId = ws.workspaceId
	Set oldGeneration = "", generation = "", count = 0, operationId = ""
	Set cid = $Get(^||Contrast.Request("cid"))
	If cid = "" Set cid = ##class(Contrast.API.Errors).NewCid()
	Try {
		If '..Replay() {
			Set answered = 1
			Quit
		}
		If '..Lock(workspaceId, .oldGeneration) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1
		If '..Replay() {
			Set answered = 1
			Quit
		}
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
		If '$IsObject(row) || (oldGeneration = "") $$$ThrowStatus(##class(Contrast.Engine).Error("not_ready", {"failedChecks": ["plan"]}))
		If row.state '= "active" $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_expired"))
		If ..Carried() '= oldGeneration $$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+oldGeneration)}))
		If (row.kind '= "base") && ((row.kind '= "visitor") || (row.scenario '= "friday")) {
			Do ##class(Contrast.Log).Write("error", "reset_refused_kind", "a reset is served for the base workspace and a visitor's friday workspace only, and this one is of kind "_row.kind_" and scenario "_row.scenario, cid, workspaceId, oldGeneration)
			$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a reset is served for the base workspace and a visitor's friday workspace only, and this one is of kind "_row.kind_" and scenario "_row.scenario))
		}
		// Friday's rule settings are the environment's, for the base workspace and a visitor's alike.
		Set settings = ##class(Contrast.Stage.Workspace).Settings()
		Set generation = oldGeneration + 1, now = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Set times = ..ResetTimes(row.resetTimes, now), planId = "pl-"_generation_"-1"
		Set planningDate = $ZDateH(settings.planningDate, 3, , , , , , , "")
		Set shelfLifeDays = settings.shelfLifeDays, priorityRule = settings.priorityRule, overdueBasis = settings.overdueBasis
		Set shelfLifeLastDay = ##class(Contrast.Stage.Workspace).LastDay(settings.shelfLifeLastDay)
		Set timeZone = settings.timeZone, aiPreference = settings.aiPreference
		Set rulesHash = ##class(Contrast.Engine).RulesHash(settings)
		Set actor = $Select(row.kind = "visitor": "visitor", 1: "local")
		// The row is changed by SQL below; an object left open would give the answer's context its old values.
		Kill row

		TStart
		// The demo's limit on resets, before any write: the reset's own instant in resetTimes is its take.
		Set utcDate = $ZDate($ZTimeStamp, 3)
		$$$ThrowOnError(..Quota(ws, "resets", utcDate))
		// The current plan's id is not moved here: a read in another process sees this row before the commit, and an id
		// that names a plan with no row yet answered a server error and an empty board. The publication moves it.
		&sql(UPDATE Contrast_Data.Workspace SET generation = :generation, revision = 0, planRevision = 0,
			planningDate = :planningDate, shelfLifeDays = :shelfLifeDays, shelfLifeLastDay = :shelfLifeLastDay, priorityRule = :priorityRule, overdueBasis = :overdueBasis,
			timeZone = :timeZone, aiPreference = :aiPreference, rulesHash = :rulesHash, issuesRaised = 0, analysesRun = 0,
			resetTimes = :times, resetsTotal = resetsTotal + 1, generationStartedAt = :now WHERE id = :workspaceId)
		If (SQLCODE '= 0) || (%ROWCOUNT '= 1) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row was not moved to its next generation: SQLCODE "_SQLCODE))
		// A shortage figure of an ended generation is history: the cube counts only the current generation's.
		&sql(UPDATE Contrast_Data.ShortageState SET isCurrent = 0 WHERE workspaceId = :workspaceId AND generation < :generation AND isCurrent = 1)
		If SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the old shortage figures were not marked: SQLCODE "_SQLCODE))
		Do ##class(Contrast.SAM.Runs).Retire(workspaceId, oldGeneration, "reset")
		Do ..TestHold("reset_moved")

		$$$ThrowOnError(..UndoProductSide(workspaceId, oldGeneration, generation, "Contrast: reset", cid, .count))
		$$$ThrowOnError(..RecordOperation(workspaceId, generation, .operationId, "reset", "workspace", workspaceId, "running", cid))
		If (count = 0) && (..Inherited(workspaceId, generation) = 0) $$$ThrowOnError(..RecordOperation(workspaceId, generation, .operationId, "reset", "workspace", workspaceId, "succeeded", cid))
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "workspace_reset", actor, cid, "workspace", workspaceId, {"previousGeneration": (+oldGeneration), "undoHandoffs": (count), "cleanupOperationId": (operationId)}))

		$$$ThrowOnError(##class(Contrast.Engine).Plan(workspaceId, generation, cid, .plan, .durationMs, .input))
		$$$ThrowOnError(##class(Contrast.Engine).Publish(plan, workspaceId, generation, cid, 0, .published, durationMs, input, "reset"))
		If published '= planId $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the reset published "_published_" where it names "_planId))
		// On the demo, a visitor's new generation has its shortages' analysis started before the answer is stored.
		If actor = "visitor" Do ##class(Contrast.Shortage).RaiseAhead(workspaceId, generation, input, cid)

		Set answer = {}
		Do answer.%Set("context", ..Context(workspaceId))
		Do answer.%Set("previousGeneration", +oldGeneration, "number")
		Do answer.%Set("cleanupOperation", ..OperationView(##class(Contrast.Data.Operation).KeyIdxOpen(workspaceId, operationId)))
		$$$ThrowOnError(..Remember(200, answer, generation))
		TCommit
		// Readiness checks the base workspace's plan: no answer computed while this reset was under way is served now.
		If workspaceId = ##class(Contrast.Stage.Workspace).#WORKSPACE Do ##class(Contrast.Health).Moved()
		Do ##class(Contrast.Log).Write("info", "workspace_reset", "generation "_oldGeneration_" to "_generation_", "_count_" undo hand-offs", cid, workspaceId, generation)
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ..Unlock(workspaceId)
	// The effects of the ended generation's plans are a cache no plan of the new one reads.
	If $$$ISOK(sc) && 'answered && (oldGeneration '= "") Kill ^Contrast.Effect(workspaceId, oldGeneration)
	// So is the product's record as last read for the ended generation's decision issues.
	If $$$ISOK(sc) && 'answered && (oldGeneration '= "") Kill ^Contrast.ProductRecord(workspaceId, oldGeneration)
	// The base workspace's new generation gets the damp spell's decision at once, not at the next weather read.
	If $$$ISOK(sc) && 'answered && (workspaceId = ##class(Contrast.Stage.Workspace).#WORKSPACE) Do ..RaiseHumidity(cid, workspaceId, generation)
	Quit sc
}

/// Raises the humidity decision of the damp spell still active in the base workspace's new generation
/// <var>generation</var>, right after its reset has committed and let go of the lock, so the humidity alert offers
/// Inspect and Dismiss again without waiting up to ten minutes for the weather service's next pass. It is the same
/// raise the pass makes (<method>Contrast.Weather.Alert:Raise</method>), under the lock in a transaction of its own,
/// so a pass running beside it raises nothing twice. A raise that is not made (no active spell, a busy workspace, or a
/// fault) leaves the reset as it is and the next pass raises it; a fault writes one warning line.
ClassMethod RaiseHumidity(correlationId As %String, workspaceId As %String, generation As %Integer) [ Private ]
{
	Try {
		Set sc = ##class(Contrast.Weather.Alert).Raise(correlationId, .decisionIssueId, .outcome)
		If $$$ISERR(sc) Do ##class(Contrast.Log).Write("warn", "humidity_alert_not_raised", "the damp spell's decision was not raised after the reset ("_$Extract($System.Status.GetErrorText(sc), 1, 200)_"); the weather service's next pass raises it", correlationId, workspaceId, generation)
	} Catch ex {
		Do ##class(Contrast.Log).Write("warn", "humidity_alert_not_raised", "the damp spell's decision was not raised after the reset ("_$Extract(ex.DisplayString(), 1, 200)_"); the weather service's next pass raises it", correlationId, workspaceId, generation)
	}
}

/// The workspace's <code>resetTimes</code> after a reset at <var>now</var> (<code>YYYY-MM-DD hh:mm:ss</code>, UTC):
/// the JSON array of <var>before</var> with that instant first, newest first. It keeps the last 20, and beyond them
/// every instant of the last 60 minutes, however many, so the limit on resets in an hour is reached whatever its
/// value.
ClassMethod ResetTimes(before As %String, now As %String) As %String [ Private ]
{
	Set times = [($Translate(now, " ", "T")_"Z")]
	Set h = $ZDateTimeH(now, 3, 1), t = (+h * 86400) + ($Piece(h, ",", 2) \ 1) - 3600
	Set since = $Translate(..Stamp(t), " ", "T")_"Z"
	Try {
		Set old = ##class(%DynamicArray).%FromJSON($Select(before '= "": before, 1: "[]"))
	} Catch {
		Set old = []
	}
	Set iter = old.%GetIterator()
	While iter.%GetNext(, .instant) {
		If (times.%Size() < 20) || (instant ] since) Do times.%Push(instant)
	}
	Quit times.%ToJSON()
}

/// Writes in generation <var>generation</var> the hand-offs that undo what the workspace still leaves open in the
/// product (<method>StillOpen</method>), each with the generation of its object as <code>targetGeneration</code>. Two
/// forms, told apart by <var>oldGeneration</var>: a reset's, with <var>oldGeneration</var> the generation it ends,
/// below <var>generation</var>, which undoes what every ended generation up to and including it leaves open; and an
/// expiry's, with <var>oldGeneration</var> equal to <var>generation</var>, the workspace's own, which undoes what every
/// generation of it leaves open, the current one included. Any other pair is refused.
/// <p>The reset's form first cancels every hand-off of the ended generations still <code>queued</code> (not yet
/// claimed by the worker); each is written again below while its object still needs it. A running undo (a cancel, a
/// withdrawal, a mirror of reservations or of a receipt, or a flag sync) is never cancelled: while it runs the worker claims no other row of its object,
/// so one object's calls never overlap. A running cancel of ours goes on to its end after the reset
/// (<method>Contrast.BS.HandoffWorker.Live</method>), so its object counts as covered and gets no second row, and the
/// reset's clean-up waits for it to end (<method>EndCleanup</method>); if it fails an attempt, its own retry applies. A running mirror or flag sync stops at its next check, since it writes an
/// ended generation's value, and the row written again for its object waits until it has stopped. Any other hand-off
/// of <var>oldGeneration</var> still running is cancelled, as before.</p>
/// <p>The expiry's form first cancels every <code>queued</code> hand-off of the workspace but the two cancel kinds
/// (<code>packing_task_cancel</code>, <code>decision_task_cancel</code>), whatever its generation; a running one is
/// left to the worker, which records it as no longer wanted. Then it writes those two cancel kinds only, with the note
/// <var>note</var> (<code>Contrast: expired</code>), in that order, so the rows it writes are never cancelled by
/// itself. A packing task or a decision issue whose cancel is still queued or running is covered by it.</p>
/// <p>The undo hand-offs: <code>packing_task_cancel</code> for every packing task still <code>pending</code> or
/// <code>open</code>; <code>decision_task_cancel</code> with the note <var>note</var> for every decision issue in
/// <code>raising</code>, <code>analysing</code>, <code>awaiting_decision</code>, <code>deciding</code> or
/// <code>failed</code>, and for a humidity decision issue <code>decided</code> with <code>inspect</code>, whose
/// inspection task is withdrawn. In the base workspace, for a reset, also: <code>reservation_mirror</code> for every
/// product lot with an <code>active</code> reservation, so the product's reserved quantity follows the new
/// generation's (none); <code>receipt_mirror</code> for every lot of a dock receipt, so the product no longer holds
/// it; <code>decision_flag_sync</code> for every part whose episode wanted a decision; and, on the
/// KPI's route, <code>humidity_flag_sync</code> for the warehouse location while a humidity decision issue wanted its
/// flag. Each sync writes what the new generation's rows want when it runs, so one row per lot, part or location is
/// enough.</p>
/// <p>An object of an earlier generation is written again only while no undo of it has been delivered: the undo the
/// reset before this one wrote may have been cancelled here before it ran, or have failed. The calls each kind makes
/// are safe to repeat: a cancel reads the issue first and closes it only while it is open, and ends or withdraws only
/// a task still open; a packing task's withdrawal acts only on an open task; a mirror or a flag sync writes the value
/// the current rows want, not a change to it.</p>
/// <p><var>count</var> is the number of hand-offs written: <method>Contrast.Handoff.Enqueue</method> writes none for a
/// packing task's kind while Contrast keeps the packing list itself, nor for the mirror while it is off. Called under
/// the caller's lock and inside its transaction, which an error rolls back.</p>
ClassMethod UndoProductSide(workspaceId As %String, oldGeneration As %Integer, generation As %Integer, note As %String, correlationId As %String, Output count As %Integer) As %Status
{
	Set count = 0, sc = $$$OK
	Try {
		If (oldGeneration = "") || (generation = "") || (+oldGeneration > +generation) {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "the product side is undone for a reset, from an earlier generation, or for an expiry, in the workspace's own generation")
			Quit
		}
		If ($TLevel = 0) || ($Get(^||Contrast.Request("locked")) '= workspaceId) {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "the product side is undone only under the workspace lock and inside the caller's transaction")
			Quit
		}
		Set expiry = (+oldGeneration = +generation), cancels = $ListBuild("packing_task_cancel", "decision_task_cancel")
		If expiry {
			&sql(UPDATE Contrast_Data.Handoff SET state = 'cancelled' WHERE workspaceId = :workspaceId AND state = 'queued' AND kind NOT IN ('packing_task_cancel', 'decision_task_cancel'))
		} Else {
			&sql(UPDATE Contrast_Data.Handoff SET state = 'cancelled' WHERE workspaceId = :workspaceId AND generation <= :oldGeneration AND (state = 'queued' OR (state = 'running' AND generation = :oldGeneration AND kind NOT IN ('packing_task_cancel', 'decision_task_cancel', 'reservation_mirror', 'receipt_mirror', 'decision_flag_sync', 'humidity_flag_sync'))))
		}
		If SQLCODE < 0 {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "the workspace's open hand-offs were not cancelled: SQLCODE "_SQLCODE)
			Quit
		}
		Set kind = ..Value("SELECT kind FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		Set todo = ..StillOpen(workspaceId, oldGeneration, kind, 1)
		For i = 1:1:$ListLength(todo) {
			Set item = $List(todo, i), payload = {}
			// The expiry writes the two cancels only, as the reset of a visitor's workspace does: such a workspace holds
			// none of the base workspace's lots, parts or location.
			If expiry && '$ListFind(cancels, $List(item, 1)) Continue
			If $List(item, 1) = "decision_task_cancel" Set payload = {"note": (note)}
			Set id = ##class(Contrast.Handoff).Enqueue(workspaceId, generation, $List(item, 1), $List(item, 2), $List(item, 3), payload, correlationId, $List(item, 4))
			If id '= "" Set count = count + 1
		}
	} Catch ex {
		Set sc = ex.AsStatus(), count = 0
	}
	Quit sc
}

/// What workspace <var>workspaceId</var> (of kind <var>workspaceKind</var>) still leaves open in the product from its
/// generations up to and including <var>through</var>, as a list of
/// <code>$ListBuild(kind, objectType, objectId, generation)</code>: the hand-off kind that undoes the object, and the
/// generation the object belongs to (for a lot, a part or the location, the earliest of those that still want it
/// undone). Everything is read before the caller writes anything.
/// <p>The objects are those <method>UndoProductSide</method> lists, in every one of those generations: packing tasks
/// <code>pending</code> or <code>open</code>, decision issues not final and humidity decisions to inspect, decision
/// issues closed in our tables (<code>superseded</code> or <code>cancelled</code>) whose cancel of ours was written
/// and none of it delivered (a reset may have cancelled it before it ran), and in the
/// base workspace the lots with an active reservation, the lots of dock receipts, the parts whose episode wanted a decision and, on the KPI's
/// route, the warehouse location while a humidity decision issue wanted its flag. An object is left out once a
/// hand-off of its kind on it was delivered in a later generation than its own: written after its generation ended,
/// that hand-off closed it, or for a mirror or a flag sync wrote a later generation's value over it. With
/// <var>skipPending</var> 1 a packing task or a decision issue is left out too while a cancel of ours on it is still
/// queued or running: that cancel goes on to its end. A lot, a part or the location is never left out for a running
/// mirror or flag sync, which stops at its next check once its generation has ended.</p>
ClassMethod StillOpen(workspaceId As %String, through As %Integer, workspaceKind As %String, skipPending As %Boolean = 0) As %List
{
	Set out = "", pending = ''skipPending
	If +through < 1 Quit out
	// What leaves a packing task or a decision issue out: an undo of it delivered after its generation ended, and with
	// skipPending also a cancel of it still to run.
	Set also = $Select(pending: " OR h.state IN ('queued', 'running')", 1: "")
	Set out = out_..Unclosed("packing_task_cancel", "packing_task", "SELECT p.id, p.generation FROM Contrast_Data.PackingTask p WHERE p.workspaceId = ? AND p.generation <= ? AND p.state IN ('pending', 'open') AND NOT EXISTS (SELECT h.id FROM Contrast_Data.Handoff h WHERE h.workspaceId = p.workspaceId AND h.kind = 'packing_task_cancel' AND h.objectId = p.id AND h.objectType = 'packing_task' AND ((h.state = 'delivered' AND h.generation > p.generation)"_also_")) ORDER BY p.generation, p.id", workspaceId, through)
	// A decision issue's product side: open while the row is not final (or a humidity decision to inspect) and no cancel
	// was delivered after its generation ended; and while a row closed in our tables (superseded or cancelled) has a
	// cancel of ours written for it of which none was delivered, whatever became of that cancel (still to run, failed,
	// or cancelled before it ran). A final row with no cancel of ours was never ours to close and is left out.
	Set on = "h.workspaceId = d.workspaceId AND h.kind = 'decision_task_cancel' AND h.objectId = d.id AND h.objectType = 'decision_issue'"
	Set open = "(d.state IN ('raising', 'analysing', 'awaiting_decision', 'deciding', 'failed') OR (d.subjectKind = 'humidity' AND d.state = 'decided' AND d.selectedOption = 'inspect')) AND NOT EXISTS (SELECT h.id FROM Contrast_Data.Handoff h WHERE "_on_" AND ((h.state = 'delivered' AND h.generation > d.generation)"_also_"))"
	Set closed = "d.state IN ('superseded', 'cancelled') AND EXISTS (SELECT h.id FROM Contrast_Data.Handoff h WHERE "_on_") AND NOT EXISTS (SELECT h.id FROM Contrast_Data.Handoff h WHERE "_on_" AND (h.state = 'delivered'"_also_"))"
	Set out = out_..Unclosed("decision_task_cancel", "decision_issue", "SELECT d.id, d.generation FROM Contrast_Data.DecisionIssue d WHERE d.workspaceId = ? AND d.generation <= ? AND (("_open_") OR ("_closed_")) ORDER BY d.generation, d.id", workspaceId, through)
	If workspaceKind '= "base" Quit out
	// A lot's uid exactly as it is stored: the column's default collation gives it in upper case, and the product refuses
	// a write to a lot named in another case than its own uid.
	Set out = out_..Unclosed("reservation_mirror", "product_lot", "SELECT %EXACT(r.lotId), MIN(r.generation) FROM Contrast_Data.Reservation r WHERE r.workspaceId = ? AND r.generation <= ? AND r.state = 'active' AND r.lotId IN (SELECT uid FROM SC_Data.ProductInventory) AND NOT EXISTS (SELECT h.id FROM Contrast_Data.Handoff h WHERE h.workspaceId = r.workspaceId AND h.kind = 'reservation_mirror' AND h.objectId = r.lotId AND h.objectType = 'product_lot' AND (h.state = 'delivered' AND h.generation > r.generation)) GROUP BY %EXACT(r.lotId) ORDER BY 1", workspaceId, through)
	// The lots added to the product for the dock receipts of those generations: each is taken out again. A lot whose
	// write never ran is asked for all the same, and the product's 404 counts as gone.
	Set uid = ##class(Contrast.Handoff.ReceiptMirror).UidOf("l.lotId")
	Set out = out_..Unclosed("receipt_mirror", "product_lot", "SELECT "_uid_", l.generation FROM Contrast_Data.ReceiptLine l, Contrast_Data.Receipt r WHERE r.workspaceId = l.workspaceId AND r.id = l.receiptId AND r.kind = 'dock' AND l.workspaceId = ? AND l.generation <= ? AND NOT EXISTS (SELECT h.id FROM Contrast_Data.Handoff h WHERE h.workspaceId = l.workspaceId AND h.kind = 'receipt_mirror' AND h.objectType = 'product_lot' AND h.objectId = "_uid_" AND h.state = 'delivered' AND h.generation > l.generation) ORDER BY l.generation, l.lotId", workspaceId, through)
	Set out = out_..Unclosed("decision_flag_sync", "product_part", "SELECT e.partId, MIN(e.generation) FROM Contrast_Data.ShortageEpisode e WHERE e.workspaceId = ? AND e.generation <= ? AND e.state = 'decision_required' AND NOT EXISTS (SELECT h.id FROM Contrast_Data.Handoff h WHERE h.workspaceId = e.workspaceId AND h.kind = 'decision_flag_sync' AND h.objectId = e.partId AND h.objectType = 'product_part' AND (h.state = 'delivered' AND h.generation > e.generation)) GROUP BY e.partId ORDER BY 1", workspaceId, through)
	If ##class(Contrast.Weather.Alert).RouteInForce() '= "kpi" Quit out
	// One flag of one location: the generations from the one of its last delivered sync on, each asked in turn.
	Set location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
	Set first = ..Value("SELECT MIN(generation) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND subjectKind = 'humidity' AND generation <= ?", workspaceId, through)
	Set last = ..Value("SELECT MAX(generation) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'humidity_flag_sync' AND objectType = 'product_location' AND objectId = ? AND state = 'delivered'", workspaceId, location)
	If first = "" Quit out
	If (last '= "") && (+last > +first) Set first = last
	For g = +first:1:+through {
		If ##class(Contrast.Weather.Alert).WantedIn(workspaceId, g, location) {
			Set out = out_$ListBuild($ListBuild("humidity_flag_sync", "product_location", location, g))
			Quit
		}
	}
	Quit out
}

/// One undo of <var>kind</var> on objects of <var>objectType</var> for each row the query <var>sql</var> finds with
/// its arguments (the object's id, then its generation), as a list of
/// <code>$ListBuild(kind, objectType, id, generation)</code>.
ClassMethod Unclosed(kind As %String, objectType As %String, sql As %String, args...) As %List [ Private ]
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() {
		Set id = rs.%GetData(1)
		If id '= "" Set out = out_$ListBuild($ListBuild(kind, objectType, id, +rs.%GetData(2)))
	}
	Quit out
}

/// What became of the object of the cancelled undo hand-off of row id <var>rowId</var> (of <var>kind</var>, on
/// <var>objectType</var> <var>objectId</var> of generation <var>target</var>, in workspace <var>workspaceId</var>):
/// <code>done</code> once a hand-off of that kind on it was delivered in a later generation than <var>target</var>:
/// written after the object's generation ended, it closed the object, or for a mirror or a flag sync wrote a later
/// generation's value over it; otherwise, by the hand-offs of that kind on it written after the row, <code>open</code>
/// while one is queued or running, <code>failed</code> when one failed and none is left to run, and <code>open</code>
/// while none was written yet.
ClassMethod Afterwards(workspaceId As %String, kind As %String, objectType As %String, objectId As %String, rowId As %Integer, target As %Integer) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ID, state, generation FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND objectId = ? AND objectType = ?", workspaceId, kind, objectId, objectType)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set (done, pending, failed) = 0
	While rs.%Next() {
		Set state = rs.%GetData(2)
		If (state = "delivered") && (+rs.%GetData(3) > +target) Set done = 1
		Continue:(+rs.%GetData(1) <= +rowId)
		If (state = "queued") || (state = "running") Set pending = 1
		If state = "failed" Set failed = 1
	}
	Quit $Select(done: "done", pending: "open", failed: "failed", 1: "open")
}

/// The first column of the first row of <var>sql</var> with its arguments, or "" when there is no row.
ClassMethod Value(sql As %String, args...) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Ends the clean-up operation of the reset that started generation <var>generation</var> of workspace
/// <var>workspaceId</var> (its one operation of kind <code>reset</code>) once every object one of its undo hand-offs
/// (those of that generation whose <code>targetGeneration</code> is below it) was to undo has an end:
/// <code>succeeded</code> when each is undone, <code>failed</code> with the error code
/// <code>product_call_failed</code> when one is not and nothing is left to try it.
/// <p>An undo hand-off <code>delivered</code> has undone its object, and one <code>failed</code> has not. One
/// <code>cancelled</code> did not finish its work, so it counts by the other hand-offs of the same kind on the same
/// object (a later reset writes it again, and a later mirror or flag sync replaces one): its object is undone once one
/// of them was delivered in a later generation than the object's own; otherwise it is still to end while one written
/// after it is queued or running, or while none was written after it yet, and not undone when one written after it
/// failed and none is left to run.</p>
/// <p>It also waits for every cancel of an earlier generation still queued or running (<method>Inherited</method>): one
/// that was running when the reset came goes on to its end, and the reset wrote no second undo for its object, so the
/// clean-up has ended well only once that cancel has. Such a cancel that failed since leaves its object open, and the
/// clean-up ends <code>failed</code> unless an undo of that object was delivered after it: its failure is the one
/// recorded in this generation or a later one (the worker's audit row <code>handoff_failed</code>), so a cancel that
/// failed before the reset, whose object the reset wrote again, does not count.</p>
/// <p>It does nothing and answers OK when the generation has no such operation, when it has ended already, or while
/// an object is still to end, so the operation ends once whoever asks. An earlier generation's operation is not
/// touched. It writes through <method>RecordOperation</method> only, under the caller's lock and inside the caller's
/// transaction.</p>
ClassMethod EndCleanup(workspaceId As %String, generation As %Integer) As %Status
{
	Set sc = $$$OK
	Try {
		If ($TLevel = 0) || ($Get(^||Contrast.Request("locked")) '= workspaceId) {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "a reset's clean-up is ended only under the workspace lock and inside the caller's transaction")
			Quit
		}
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, state FROM Contrast_Data.Operation WHERE workspaceId = ? AND generation = ? AND kind = 'reset' AND objectType = 'workspace' ORDER BY createdAt, id", workspaceId, generation)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		If 'rs.%Next() Quit
		Set operationId = rs.%GetData(1), state = rs.%GetData(2)
		If (state = "succeeded") || (state = "failed") Quit
		Set open = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = ? AND targetGeneration < ? AND state IN ('queued', 'running')", workspaceId, generation, generation)
		If open > 0 Quit
		If ..Inherited(workspaceId, generation) > 0 Quit
		Set failed = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = ? AND targetGeneration < ? AND state = 'failed'", workspaceId, generation, generation)
		// A cancel of an earlier generation that failed after this reset came, its object not undone since.
		Set failed = failed + ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff h WHERE h.workspaceId = ? AND h.generation < ? AND h.kind IN ('packing_task_cancel', 'decision_task_cancel') AND h.state = 'failed' AND EXISTS (SELECT a.id FROM Contrast_Data.AuditEvent a WHERE a.workspaceId = h.workspaceId AND a.generation >= ? AND a.type = 'handoff_failed' AND a.objectType = 'handoff' AND a.objectId = h.id) AND NOT EXISTS (SELECT d.id FROM Contrast_Data.Handoff d WHERE d.workspaceId = h.workspaceId AND d.kind = h.kind AND d.objectType = h.objectType AND d.objectId = h.objectId AND d.state = 'delivered' AND d.generation > h.targetGeneration)", workspaceId, generation, generation)
		// A cancelled undo never counts as done by itself, only by what the other undos of its object did.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ID, kind, objectType, objectId, targetGeneration FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = ? AND targetGeneration < ? AND state = 'cancelled'", workspaceId, generation, generation)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		Set waiting = 0
		While 'waiting && rs.%Next() {
			Set fate = ..Afterwards(workspaceId, rs.%GetData(2), rs.%GetData(3), rs.%GetData(4), rs.%GetData(1), rs.%GetData(5))
			If fate = "open" Set waiting = 1
			If fate = "failed" Set failed = failed + 1
		}
		If waiting Quit
		Set end = $Select(failed > 0: "failed", 1: "succeeded")
		Set sc = ..RecordOperation(workspaceId, generation, .operationId, "reset", "workspace", workspaceId, end, "", , $Select(failed > 0: "product_call_failed", 1: ""))
		If $$$ISOK(sc) Do ##class(Contrast.Log).Write("info", "reset_cleanup_ended", operationId_" "_end, , workspaceId, generation)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// How many cancels of ours (<code>packing_task_cancel</code>, <code>decision_task_cancel</code>) of workspace
/// <var>workspaceId</var>'s generations before <var>generation</var> are still queued or running. A reset cancels every
/// queued hand-off of the generations it ends and leaves a running cancel to finish, so once generation
/// <var>generation</var> has begun such a cancel is one that was running when its reset came, or that one put back to
/// try again: the reset wrote no second undo for its object, and its clean-up waits for it.
ClassMethod Inherited(workspaceId As %String, generation As %Integer) As %Integer [ Private ]
{
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation < ? AND kind IN ('packing_task_cancel', 'decision_task_cancel') AND state IN ('queued', 'running')", workspaceId, generation)
}

/// Checks one limit of the demo and takes one from it, in one step. <var>limit</var> is one of
/// <parameter>QUOTALIMITS</parameter>; <var>utcDate</var> (<code>YYYY-MM-DD</code>) is the one UTC date the caller read
/// for its transaction, the date a daily limit is charged to. It is called under the workspace lock of <var>ws</var>
/// and inside the caller's open transaction, after the request's stored answer was looked up, so a request sent again
/// is never counted, and before any write of the caller's own.
/// <p>Which workspaces a limit applies to: <code>events</code> to every workspace but <code>base</code> and
/// <code>monday</code>, in either mode; every other limit to a visitor's workspace in demo mode only. Where a limit does
/// not apply it answers OK and takes nothing, so on a local install nothing but a created scenario's events is
/// counted.</p>
/// <p>Where a limit has a counter of its own (<code>issues</code>, <code>analyses</code>, <code>daily_issues</code>,
/// <code>daily_tasks</code>), it reads the count afresh under the counter's lock and takes one, which the caller's
/// rollback gives back. Where the count is the caller's own write (<code>events</code>: the move of
/// the revision; <code>releases</code>: the release's row; <code>runs</code>: the run's row in
/// <class>Contrast.Data.ScenarioRun</class>; <code>resets</code>: the reset's instant;
/// <code>open_issues</code>: the decision issue written or moved back into an open state), it only checks, and the
/// caller's write is the take.</p>
/// <p>The two counters every visitor's analysis shares, <code>open_issues</code> and <code>daily_issues</code>, are
/// locked for the counting only, never to the end of the caller's transaction, so visitors who ask for an analysis at
/// one moment do not wait for one another's transactions (<method>SharedTake</method>). A take of theirs counts for
/// every other request from the moment it is made, while its transaction is still open, and stops counting only when
/// that transaction rolls back: a request that meets the limit while such a take is open is refused at once. The lock
/// of <code>daily_tasks</code> is held to the end of the caller's transaction, so a second request reads that count
/// only once the first has committed or rolled back.</p>
/// <p>The three limits every visitor shares (<code>open_issues</code>, <code>daily_issues</code>,
/// <code>daily_tasks</code>) are also counted by the visitor's address (<method>Address</method>), so a few visitors
/// from one address cannot hold a whole pool: one address takes at most <method>AddressShare</method> of each.</p>
/// <p>At the limit it answers <code>quota_exceeded</code> with <code>details.limit</code> and
/// <code>details.value</code>, the limit's value in force (at an address's share, that share), and takes nothing. A counter's lock not granted within
/// <code>CONTRAST_LOCK_WAIT_SECONDS</code>: <code>workspace_busy</code>. A name not in the list, or a call outside the
/// lock or a transaction: <code>server_error</code>. It never throws.</p>
ClassMethod Quota(ws As %DynamicObject, limit As %String, utcDate As %String) As %Status
{
	Set sc = $$$OK
	Try {
		If '..QuotaKnown(limit) {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "no such limit: "_limit)
			Quit
		}
		If '..QuotaApplies(ws, limit) Quit
		Set workspaceId = ws.workspaceId
		If ($TLevel = 0) || ($Get(^||Contrast.Request("locked")) '= workspaceId) {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "a limit is taken only under the workspace lock and inside the caller's transaction")
			Quit
		}
		If (limit = "open_issues") || (limit = "daily_issues") {
			Set sc = ..SharedTake(limit, utcDate, ..Address(ws))
			Quit
		}
		If '..CounterLock(limit, utcDate, .sc) Quit
		Set value = +##class(Contrast.Setup).Setting(..QuotaSetting(limit))
		Set count = ..QuotaCount(workspaceId, limit, utcDate)
		If count >= value {
			Set sc = ##class(Contrast.Engine).Error("quota_exceeded", {"limit": (limit), "value": (value)})
			Quit
		}
		// The day's packing tasks are shared by every visitor: one address takes its share of them at most.
		Set address = $Select(limit = "daily_tasks": ..Address(ws), 1: "")
		If address '= "" {
			Set share = ..AddressShare(value)
			If +$Get(^Contrast.Count("tasks", utcDate, "address", address)) >= share {
				Set sc = ..AddressRefused(limit, share)
				Quit
			}
		}
		Set new = count + 1
		If limit = "issues" {
			&sql(UPDATE Contrast_Data.Workspace SET issuesRaised = :new WHERE id = :workspaceId)
		} ElseIf limit = "analyses" {
			&sql(UPDATE Contrast_Data.Workspace SET analysesRun = :new WHERE id = :workspaceId)
		} ElseIf limit = "daily_tasks" {
			Set ^Contrast.Count("tasks", utcDate) = new
			If address '= "" Set ^Contrast.Count("tasks", utcDate, "address", address) = $Get(^Contrast.Count("tasks", utcDate, "address", address)) + 1
		}
		If ((limit = "issues") || (limit = "analyses")) && ((SQLCODE '= 0) || (%ROWCOUNT '= 1)) {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "the count of "_limit_" was not taken: SQLCODE "_SQLCODE)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The check and the take of <code>open_issues</code> or <code>daily_issues</code>, inside the caller's transaction:
/// the counter's lock is taken, the count read, one taken, and the lock let go at once, before the caller goes on.
/// <p><code>daily_issues</code>: the day's count is the figure <code>^Contrast.Count("issues", utcDate)</code> may
/// hold (the count of a day that began on an earlier build, which kept one figure) plus one node for each take under
/// <code>^Contrast.Count("issues", utcDate, "take")</code>. A take writes its own node, numbered by a sequence that
/// is never given back, so the caller's rollback removes that take alone and no other request's.</p>
/// <p><code>open_issues</code>: the count is the open decision issues plus the takes whose transactions are still
/// open and whose row is not written yet. A take is the node
/// <code>^Contrast.Count("open_issues taking", $Job)</code>, written here with a lock of the same name that
/// lasts to the end of the caller's transaction (a name beside the counter's own, not beneath it: a lock beneath
/// <code>^Contrast.Count("open_issues")</code> would keep every other request from the counter's lock). The caller's rollback removes the node; the caller that has written
/// its row says so (<method>OpenIssueWritten</method>) and the node goes then, the row counting from there on; a node
/// whose lock is free belongs to a transaction that has ended, and is not counted.</p>
/// <p>A visitor's take is also counted for its address <var>address</var> (the visitor's <code>sourceHash</code>;
/// "" counts no address): each take node holds the address it was taken for, and one address may hold at most
/// <method>AddressShare</method> of the limit (<method>AddressCount</method>).</p>
/// <p>At the limit, or at the address's share of it: <code>quota_exceeded</code> with <code>details.limit</code> and
/// <code>details.value</code>, the value that was reached (at the share, <method>AddressRefused</method>), nothing taken. The counter's lock not granted within
/// <code>CONTRAST_LOCK_WAIT_SECONDS</code>: <code>workspace_busy</code>. It never throws.</p>
ClassMethod SharedTake(limit As %String, utcDate As %String, address As %String = "") As %Status [ Private ]
{
	If '..CounterLock(limit, utcDate, .sc, 1) Quit sc
	Try {
		Set value = +##class(Contrast.Setup).Setting(..QuotaSetting(limit))
		Set count = ..QuotaCount("", limit, utcDate)
		Set share = ..AddressShare(value)
		If count >= value {
			Set sc = ##class(Contrast.Engine).Error("quota_exceeded", {"limit": (limit), "value": (value)})
		} ElseIf (address '= "") && (..AddressCount(limit, utcDate, address) >= share) {
			Set sc = ..AddressRefused(limit, share)
		} ElseIf limit = "daily_issues" {
			// Each take holds the address it was taken for, so an address's own count is read from the same nodes.
			Set ^Contrast.Count("issues", utcDate, "take", $Increment(^Contrast.Count("issues", utcDate, "take"))) = address
		} Else {
			// Locked and let go in one breath: inside the transaction the lock lasts to its end, whichever way it ends.
			Lock +^Contrast.Count("open_issues taking", $Job)
			Lock -^Contrast.Count("open_issues taking", $Job)
			Set ^Contrast.Count("open_issues taking", $Job) = address
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	// Let go now, not at the end of the transaction.
	If limit = "open_issues" {
		Lock -^Contrast.Count("open_issues")#"I"
	} Else {
		Lock -^Contrast.Count("issues", utcDate)#"I"
	}
	Quit sc
}

/// The caller that took <code>open_issues</code> in this transaction has written its decision issue, or moved it
/// back into an open state: the row counts from here on, so the take it was counted by until now goes. A caller that
/// took nothing loses nothing.
ClassMethod OpenIssueWritten()
{
	Kill ^Contrast.Count("open_issues taking", $Job)
}

/// What <code>open_issues</code> or <code>daily_issues</code> holds now on UTC date <var>utcDate</var>, counted as
/// <method>Quota</method> counts it (<method>QuotaCount</method>), or with <var>address</var> what that address holds of
/// it (<method>AddressCount</method>); 0 for any other limit. It takes no lock and writes nothing but the removal of a
/// take whose transaction has ended (<method>OpenIssuesTaking</method>).
ClassMethod SharedCount(limit As %String, utcDate As %String, address As %String = "") As %Integer
{
	If (limit '= "open_issues") && (limit '= "daily_issues") Quit 0
	If address '= "" Quit ..AddressCount(limit, utcDate, address)
	Quit ..QuotaCount("", limit, utcDate)
}

/// The visitors' issues counted on UTC date <var>utcDate</var> (<code>YYYY-MM-DD</code>) for the limit
/// <code>daily_issues</code>: the figure the day's node may hold plus its takes, those of transactions still open
/// among them. It only reads.
ClassMethod DailyIssues(utcDate As %String) As %Integer
{
	Set count = +$Get(^Contrast.Count("issues", utcDate)), take = ""
	For {
		Set take = $Order(^Contrast.Count("issues", utcDate, "take", take))
		Quit:take=""
		Set count = count + 1
	}
	Quit count
}

/// The takes of <code>open_issues</code> whose transactions are still open, this process's own left out. A take
/// whose lock is granted at once belongs to a transaction that has ended without the take being let go: its node is
/// removed and it is not counted. With <var>address</var>, only the takes made for that address are counted.
ClassMethod OpenIssuesTaking(address As %String = "") As %Integer [ Private ]
{
	Set count = 0, job = ""
	For {
		Set job = $Order(^Contrast.Count("open_issues taking", job), 1, takenFor)
		Quit:job=""
		Continue:job=$Job
		Continue:(address '= "")&&(takenFor '= address)
		Lock +^Contrast.Count("open_issues taking", job):0
		If $Test {
			Lock -^Contrast.Count("open_issues taking", job)#"I"
			Kill ^Contrast.Count("open_issues taking", job)
		} Else {
			Set count = count + 1
		}
	}
	Quit count
}

/// Takes the lock of <code>daily_tasks</code> of <var>utcDate</var> when that limit is among <var>limits</var> (short
/// names, comma separated) and applies to <var>ws</var>, and holds it to the end of the caller's transaction, so the
/// <method>Quota</method> line that follows is granted it at once. Every other limit takes no lock here: one counted
/// under the workspace's own lock needs none, and <code>open_issues</code> and <code>daily_issues</code> are locked
/// by <method>Quota</method> itself, for their counting only. It is called inside the caller's
/// transaction, right after <var>utcDate</var> is read and before any count is read or any write is made, by a
/// transaction that takes from several limits. It reads and writes no count. A lock not granted within
/// <code>CONTRAST_LOCK_WAIT_SECONDS</code>: <code>workspace_busy</code>, and the caller rolls back. A name not in
/// <parameter>QUOTALIMITS</parameter>: <code>server_error</code>. It never throws.
ClassMethod QuotaLocks(ws As %DynamicObject, limits As %String, utcDate As %String) As %Status
{
	Set sc = $$$OK
	Try {
		For i = 1:1:$Length(limits, ",") {
			Set limit = $ZStrip($Piece(limits, ",", i), "<>W")
			If '..QuotaKnown(limit) {
				Set sc = ##class(Contrast.Engine).Error("server_error", , "no such limit: "_limit)
				Quit
			}
			If ..QuotaApplies(ws, limit) Set wanted(limit) = ""
		}
		If $$$ISERR(sc) || '$Data(wanted) Quit
		If $TLevel = 0 {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "the counters' locks are taken only inside the caller's transaction")
			Quit
		}
		If $Data(wanted("daily_tasks")) Do ..CounterLock("daily_tasks", utcDate, .sc)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Whether <var>limit</var> is one of <parameter>QUOTALIMITS</parameter>.
ClassMethod QuotaKnown(limit As %String) As %Boolean [ Private ]
{
	Quit (limit '= "") && ((","_..#QUOTALIMITS_",") [ (","_limit_","))
}

/// Whether <var>limit</var> applies to workspace <var>ws</var>: <code>events</code> to every workspace but
/// <code>base</code> and <code>monday</code>; any other limit to a visitor's workspace in demo mode only. The kind is
/// read from the workspace's row when <var>ws</var> does not carry it.
ClassMethod QuotaApplies(ws As %DynamicObject, limit As %String) As %Boolean [ Private ]
{
	Set workspaceId = ws.workspaceId
	If limit = "events" Quit (workspaceId '= "base") && (workspaceId '= "monday")
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" Quit 0
	Set kind = ws.kind
	If kind = "" Set kind = ..Value("SELECT kind FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	Quit kind = "visitor"
}

/// The setting that holds the value of <var>limit</var>.
ClassMethod QuotaSetting(limit As %String) As %String [ Private ]
{
	Quit $Case(limit,
		"issues": "CONTRAST_MAX_ISSUES_PER_WORKSPACE", "open_issues": "CONTRAST_MAX_OPEN_VISITOR_ISSUES",
		"daily_issues": "CONTRAST_MAX_VISITOR_ISSUES_PER_DAY", "analyses": "CONTRAST_MAX_ANALYSES_PER_WORKSPACE",
		"events": "CONTRAST_MAX_EVENTS_PER_GENERATION", "releases": "CONTRAST_MAX_RELEASES_PER_GENERATION",
		"daily_tasks": "CONTRAST_MAX_VISITOR_TASKS_PER_DAY", "resets": "CONTRAST_MAX_RESETS_PER_HOUR",
		"runs": "CONTRAST_MAX_SCO_RUNS_PER_GENERATION")
}

/// Takes the lock of a shared counter for <var>limit</var>, waiting at most <code>CONTRAST_LOCK_WAIT_SECONDS</code>,
/// and returns 1; a limit with no shared counter takes none. With <var>keep</var> 0 the lock is let go at once, which
/// inside a transaction IRIS defers to the transaction's end, so it is held until the caller commits or rolls back.
/// With <var>keep</var> 1 it stays with the caller, who lets it go. Not granted: 0, with <var>sc</var>
/// <code>workspace_busy</code>.
ClassMethod CounterLock(limit As %String, utcDate As %String, Output sc As %Status, keep As %Boolean = 0) As %Boolean [ Private ]
{
	Set sc = $$$OK, granted = 1
	If (limit '= "open_issues") && (limit '= "daily_issues") && (limit '= "daily_tasks") Quit 1
	If (limit '= "open_issues") && '$Match(utcDate, "\d{4}-\d{2}-\d{2}") {
		Set sc = ##class(Contrast.Engine).Error("server_error", , "a daily limit needs the transaction's UTC date as YYYY-MM-DD")
		Quit 0
	}
	Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	If limit = "open_issues" {
		Lock +^Contrast.Count("open_issues"):wait
		Set granted = $Test
		If granted && 'keep Lock -^Contrast.Count("open_issues")
	} Else {
		Set name = $Select(limit = "daily_issues": "issues", 1: "tasks")
		Lock +^Contrast.Count(name, utcDate):wait
		Set granted = $Test
		If granted && 'keep Lock -^Contrast.Count(name, utcDate)
	}
	If 'granted Set sc = ##class(Contrast.Engine).Error("workspace_busy")
	Quit granted
}

/// The count of <var>limit</var> as it stands, read afresh: for a daily limit on <var>utcDate</var>; for a limit of a
/// generation, in the workspace's current generation; for <code>resets</code>, the resets of the last 60 minutes; for
/// <code>open_issues</code>, the decision issues of visitors' workspaces, in their current generation, not simulated,
/// in <code>raising</code>, <code>analysing</code>, <code>awaiting_decision</code> or <code>deciding</code>, and the
/// takes of other requests whose row is not written yet (<method>OpenIssuesTaking</method>).
ClassMethod QuotaCount(workspaceId As %String, limit As %String, utcDate As %String) As %Integer [ Private ]
{
	If limit = "issues" Quit +..Value("SELECT issuesRaised FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If limit = "analyses" Quit +..Value("SELECT analysesRun FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If limit = "events" Quit +..Value("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If limit = "releases" Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.Release r, Contrast_Data.Workspace w WHERE w.id = ? AND r.workspaceId = w.id AND r.generation = w.generation", workspaceId)
	If limit = "resets" Quit ..RecentResets(..Value("SELECT resetTimes FROM Contrast_Data.Workspace WHERE id = ?", workspaceId))
	If limit = "daily_issues" Quit ..DailyIssues(utcDate)
	If limit = "daily_tasks" Quit +$Get(^Contrast.Count("tasks", utcDate))
	If limit = "runs" Quit ##class(Contrast.SAM.Runs).CountOf(workspaceId, +..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", workspaceId))
	Quit ..OpenIssuesTaking() + ..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue d, Contrast_Data.Workspace w WHERE w.kind = 'visitor' AND d.workspaceId = w.id AND d.generation = w.generation AND d.simulated = 0 AND d.state IN ('raising', 'analysing', 'awaiting_decision', 'deciding')")
}

/// The address a limit every visitor shares is counted by, for workspace <var>ws</var>: its visitor's
/// <code>sourceHash</code>, or "" for a workspace of no visitor or a visitor with no address kept.
ClassMethod Address(ws As %DynamicObject) As %String [ Private ]
{
	Quit ..Value("SELECT v.sourceHash FROM Contrast_Data.Visitor v, Contrast_Data.Workspace w WHERE w.id = ? AND v.visitorId = w.visitorId", ws.workspaceId)
}

/// The most of a shared limit of value <var>value</var> that one address may take: a share of
/// <parameter>ADDRESSSHARE</parameter>, rounded down, and at least one.
ClassMethod AddressShare(value As %Integer) As %Integer
{
	Set share = (+value) \ ..#ADDRESSSHARE
	Quit $Select(share < 1: 1, 1: share)
}

/// The refusal of a limit every visitor shares, <var>limit</var>, at one address's share <var>share</var> of it:
/// <code>quota_exceeded</code> with <code>details.value</code> the share and <code>details.scope</code>
/// <code>address</code>, so the visitor reads that their address holds its share, not that the demo as a whole is full
/// (<method>Contrast.API.Errors:QuotaSentence</method>).
ClassMethod AddressRefused(limit As %String, share As %Integer) As %Status
{
	Quit ##class(Contrast.Engine).Error("quota_exceeded", {"limit": (limit), "value": (share), "scope": "address"})
}

/// What address <var>address</var> holds of <code>open_issues</code> or <code>daily_issues</code> now: for
/// <code>daily_issues</code>, the takes of UTC date <var>utcDate</var> made for it; for <code>open_issues</code>, the
/// open decision issues of the visitors' workspaces of that address, counted as <method>QuotaCount</method> counts them
/// all, and the takes made for it whose transactions are still open. It only reads.
ClassMethod AddressCount(limit As %String, utcDate As %String, address As %String) As %Integer [ Private ]
{
	If limit = "daily_issues" {
		Set count = 0, take = ""
		For {
			Set take = $Order(^Contrast.Count("issues", utcDate, "take", take), 1, takenFor)
			Quit:take=""
			If takenFor = address Set count = count + 1
		}
		Quit count
	}
	Quit ..OpenIssuesTaking(address) + ..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue d, Contrast_Data.Workspace w, Contrast_Data.Visitor v WHERE w.kind = 'visitor' AND d.workspaceId = w.id AND d.generation = w.generation AND v.visitorId = w.visitorId AND v.sourceHash = ? AND d.simulated = 0 AND d.state IN ('raising', 'analysing', 'awaiting_decision', 'deciding')", address)
}

/// How many instants of <var>times</var>, a workspace's <code>resetTimes</code>, fall within the last 60 minutes.
ClassMethod RecentResets(times As %String) As %Integer [ Private ]
{
	Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) - 3600
	Set since = $Translate($ZDateTime((t \ 86400)_","_(t # 86400), 3, 1, 0), " ", "T")_"Z"
	Try {
		Set list = ##class(%DynamicArray).%FromJSON($Select(times '= "": times, 1: "[]"))
	} Catch {
		Set list = []
	}
	Set count = 0, iter = list.%GetIterator()
	While iter.%GetNext(, .instant) {
		If instant ] since Set count = count + 1
	}
	Quit count
}

/// Admits a new visitor of the demo from client address <var>address</var>, the form
/// <method>Contrast.API.Client:Address</method> gives (an IPv6 client by its first 64 bits), and makes the visitor's
/// <code>friday</code> workspace. The admission checks, in this order, each answering <code>quota_exceeded</code> with
/// <code>details.limit</code> and <code>details.value</code>: <code>visitors</code> (the active visitors against
/// <code>CONTRAST_MAX_VISITORS</code>); <code>new_visitors</code> from this address in the last 60 minutes, then from
/// every address (that one with the sentence <parameter>MANYVISITORS</parameter>, since the visitor's address is not the
/// cause); <code>storage</code> (the database's size in MB against <code>CONTRAST_DB_LIMIT_MB</code>, then the
/// plan lines against <parameter>MAXPLANLINES</parameter>, both read now; a size that cannot be read refuses too, and
/// the log's line names which of the three refused). Storage is a threshold checked at admission
/// with room below what the instance holds, not a reservation for the workspace that follows. The checks and the
/// <code>Visitor</code> row are one transaction under the lock <code>^Contrast.Count("visitors")</code>, so two
/// requests at an admission limit cannot both pass; the lock goes at the row's commit, before the workspace's lock is
/// asked for.
/// <p>A request with no address is refused as a quota of new visitors, with a sentence that says why; nothing is
/// written. Otherwise <var>visitorId</var> is 16 lower-case hex characters and <var>token</var> 43 base64url
/// characters, both from the system's random source; only the token's SHA-256 is stored, and the token goes to the
/// cookie only, never to a log. The address is kept only as <code>sourceHash</code>, the first 16 hex characters of
/// the SHA-256 of the installation's salt and the address. Once the row has committed, <var>visitorId</var> and
/// <var>token</var> stay set even when making the workspace then fails, so the caller can still set the cookie and a
/// later call makes the workspace. <var>planId</var> is the workspace's current plan once it is made.</p>
ClassMethod IssueVisitor(address As %String, correlationId As %String, Output visitorId As %String, Output token As %String, Output planId As %String) As %Status
{
	Set visitorId = "", token = "", planId = "", sc = $$$OK, locked = 0, entry = $TLevel
	Try {
		If address = "" {
			Do ##class(Contrast.Log).Write("warn", "no_client_address", "no client address; no visitor workspace created", correlationId)
			Set sc = ##class(Contrast.Engine).Error("quota_exceeded", {"limit": "new_visitors", "value": (+##class(Contrast.Setup).Setting("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR"))}, "The demo cannot tell where this request came from, so it cannot open a workspace for it.")
			Quit
		}
		Set salt = $Get(^Contrast.Config("addressSalt"))
		If salt = "" {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "the installation has no address salt, so no visitor can be admitted")
			Quit
		}
		Set sourceHash = ..Hex(salt_address, 16)
		Lock +^Contrast.Count("visitors"):+##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
		If '$Test {
			Set sc = ##class(Contrast.Engine).Error("workspace_busy")
			Quit
		}
		Set locked = 1
		TStart
		Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1)
		Set now = ..Stamp(t), hourAgo = ..Stamp(t - 3600)
		Set refusal = "", said = "", why = ""
		Set value = +##class(Contrast.Setup).Setting("CONTRAST_MAX_VISITORS")
		If +..Value("SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE state = 'active'") >= value Set refusal = {"limit": "visitors", "value": (value)}
		If refusal = "" {
			Set value = +##class(Contrast.Setup).Setting("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR")
			If +..Value("SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE sourceHash = ? AND createdAt > ?", sourceHash, hourAgo) >= value Set refusal = {"limit": "new_visitors", "value": (value)}
		}
		If refusal = "" {
			Set value = +##class(Contrast.Setup).Setting("CONTRAST_NEW_VISITORS_PER_HOUR")
			If +..Value("SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE createdAt > ?", hourAgo) >= value {
				// The whole demo's hourly limit says so: the visitor's own address is not the cause.
				Set refusal = {"limit": "new_visitors", "value": (value)}, said = ..#MANYVISITORS, why = "every address"
			}
		}
		If refusal = "" {
			Set value = +##class(Contrast.Setup).Setting("CONTRAST_DB_LIMIT_MB")
			// The log names which storage figure refused, so the two causes, and a size that cannot be read, are told apart.
			If '##class(Contrast.Health).DatabaseMb(.mb) {
				Set why = "the database's size could not be read"
			} ElseIf mb > value {
				Set why = "the database holds "_mb_" MB"
			} Else {
				Set lines = +..Value("SELECT COUNT(*) FROM Contrast_Data.PlanLine")
				If lines >= ..#MAXPLANLINES Set why = "the plan lines number "_lines
			}
			If why '= "" Set refusal = {"limit": "storage", "value": (value)}
		}
		If refusal '= "" {
			Do ##class(Contrast.Log).Write("warn", "visitor_refused", "limit "_refusal.limit_$Select(why '= "": ": "_why, 1: ""), correlationId)
			Set sc = ##class(Contrast.Engine).Error("quota_exceeded", refusal, said)
			Quit
		}
		Set id = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(8)), "L")
		Set secret = $Translate($ZStrip($System.Encryption.Base64Encode($System.Encryption.GenCryptRand(32), 1), ">", "="), "+/", "-_")
		Set row = ##class(Contrast.Data.Visitor).%New()
		Set row.visitorId = id, row.tokenHash = ..Hex(secret, 64), row.state = "active", row.sourceHash = sourceHash
		Set row.createdAt = now, row.lastSeenAt = now
		Set row.expiresAt = ..Stamp(t + (3600 * ##class(Contrast.Setup).Setting("CONTRAST_VISITOR_TTL_HOURS")))
		$$$ThrowOnError(row.%Save())
		TCommit
		Lock -^Contrast.Count("visitors")
		Set locked = 0, visitorId = id, token = secret
		Do ##class(Contrast.Log).Write("info", "visitor_issued", "visitor "_visitorId, correlationId)
		Set sc = ..VisitorWorkspace(visitorId, "friday", correlationId, .workspaceId)
		If $$$ISOK(sc) Set planId = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > entry { TRollback 1 }
	If locked Lock -^Contrast.Count("visitors")
	Quit sc
}

/// Makes the workspace <code>v-&lt;visitorId&gt;-&lt;scenario&gt;</code> of visitor <var>visitorId</var> when it has no
/// row, as its one writer: under the workspace's lock (not granted: <code>workspace_busy</code>), checking again under
/// the lock that no row exists (one made meanwhile is taken as made), then in TX-CREATE it reads the visitor again and
/// makes nothing for a visitor no longer <code>active</code> or past its <code>expiresAt</code>
/// (<code>workspace_expired</code>); otherwise <method>Create</method> makes it. OK, and nothing written, when the row
/// exists. <var>workspaceId</var> is the workspace's id.
ClassMethod VisitorWorkspace(visitorId As %String, scenario As %String, correlationId As %String, Output workspaceId As %String) As %Status
{
	Set workspaceId = "v-"_visitorId_"-"_scenario, sc = $$$OK, entry = $TLevel
	If ##class(Contrast.Data.Workspace).KeyIdxExists(workspaceId) Quit $$$OK
	If '..Lock(workspaceId) Quit ##class(Contrast.Engine).Error("workspace_busy")
	Try {
		If ##class(Contrast.Data.Workspace).KeyIdxExists(workspaceId) Quit
		TStart
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, expiresAt FROM Contrast_Data.Visitor WHERE visitorId = ?", visitorId)
		If 'rs.%Next() || (rs.%GetData(1) '= "active") || (rs.%GetData(2) ']] $ZDateTime($ZTimeStamp, 3, 1, 0)) {
			Set sc = ##class(Contrast.Engine).Error("workspace_expired")
			Quit
		}
		Set sc = ..Create(workspaceId, "visitor", scenario, ##class(Contrast.Stage.Workspace).Settings(), visitorId, correlationId, "visitor", .planId, .step, .input)
		// On the demo, the shortages' analysis is started before the commit, so the page's first read finds it.
		If $$$ISOK(sc) Do ##class(Contrast.Shortage).RaiseAhead(workspaceId, 1, input, correlationId)
		If $$$ISOK(sc) TCommit
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > entry { TRollback 1 }
	Do ..Unlock(workspaceId)
	Quit sc
}

/// The first <var>length</var> lower-case hex characters of the SHA-256 of <var>text</var> in UTF-8.
ClassMethod Hex(text As %String, length As %Integer) As %String [ Private ]
{
	Quit $Extract($ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, $ZConvert(text, "O", "UTF8"))), "L"), 1, length)
}

/// <var>seconds</var> since 1840 (UTC) as a <code>%TimeStamp</code>, <code>YYYY-MM-DD hh:mm:ss</code>.
ClassMethod Stamp(seconds As %Integer) As %String [ Private ]
{
	Quit $ZDateTime((seconds \ 86400)_","_(seconds # 86400), 3, 1, 0)
}

/// The readiness guard of a route: the line after <method>Resolve</method> (called with <var>checkGeneration</var> 0),
/// so that a stack that is not ready says so before the generation check and before the lock. It takes no lock and
/// writes nothing. Returns 1 to go on; 0 when it has answered, and the handler then quits $$$OK.
/// <p><var>checks</var> is a comma list of readiness check ids (<code>data</code>, <code>python</code>,
/// <code>plan</code>, <code>production</code>), or "" for none. It reads the readiness answer of
/// <class>Contrast.Health</class>, which is at most a few seconds old, and answers:</p>
/// <ul><li><code>503 not_ready</code> with <code>details.failedChecks</code>, the asked checks that do not pass, in
/// the answer's order. <code>production</code> is listed only when its check fails and its figure
/// <code>running</code> is not a JSON boolean (a production that is not built yet, or whose state cannot be read);
/// with <code>running</code> true the route goes on whatever the check says, since an item held or disabled on a
/// running production is a state the route works in. When no answer can be had it names every asked check other
/// than <code>production</code> (or <code>production</code> when it is the only one asked);</li>
/// <li>otherwise <code>503 production_stopped</code> when <code>production</code> is asked and its figure
/// <code>running</code> is JSON false;</li>
/// <li>then, unless <var>checkGeneration</var> is 0, <code>409 generation_ended</code> for an
/// <code>X-Contrast-Generation</code> on a change that is not the workspace's generation, as <method>Resolve</method>
/// would have.</li></ul>
ClassMethod Guard(checks As %String, ws As %DynamicObject, checkGeneration As %Boolean = 1) As %Boolean
{
	Set asked = $ListFromString($Translate(checks, " "), ",")
	If checks = "" Set asked = ""
	If asked '= "" {
		Set answer = ""
		Try {
			Set answer = ##class(Contrast.Health).Answer()
		} Catch ex {
			Do ##class(Contrast.Log).Write("error", "readiness_unread", "the readiness answer could not be read for a route: "_ex.Name)
			Set answer = ""
		}
		Set entries = ""
		If $IsObject(answer) && (answer.%GetTypeOf("checks") = "array") Set entries = answer.checks
		If '$IsObject(entries) {
			Set failed = []
			For i = 1:1:$ListLength(asked) {
				If $ListGet(asked, i) '= "production" Do failed.%Push($ListGet(asked, i))
			}
			If failed.%Size() = 0 Do failed.%Push("production")
			Quit ..Refuse("not_ready", , , {"failedChecks": (failed)})
		}
		// Each asked check's entry, by id; an asked check the answer does not list has not passed.
		Kill state, running
		Set iterator = entries.%GetIterator()
		While iterator.%GetNext(, .entry) {
			If '$IsObject(entry) || (entry.%GetTypeOf("id") '= "string") || (entry.id = "") Continue
			Set state(entry.id) = entry.state
			If (entry.id = "production") && (entry.%GetTypeOf("figures") = "object") && (entry.figures.%GetTypeOf("running") = "boolean") {
				Set running = entry.figures.running
			}
		}
		// A production that says whether it runs is never counted as not ready: stopped is answered as
		// production_stopped, and running lets the route go on. Only a production with no such figure is not ready.
		Set known = $Data(running), stopped = known && (running = 0)
		Set failed = [], seen = ""
		Set iterator = entries.%GetIterator()
		While iterator.%GetNext(, .entry) {
			If '$IsObject(entry) || (entry.%GetTypeOf("id") '= "string") || (entry.id = "") Continue
			Set id = entry.id
			If ((id = "production") && known) || '$ListFind(asked, id) || $ListFind(seen, id) Continue
			Set seen = seen_$ListBuild(id)
			If $Get(state(id)) '= "pass" Do failed.%Push(id)
		}
		For i = 1:1:$ListLength(asked) {
			Set id = $ListGet(asked, i)
			If ((id '= "production") || 'known) && '$ListFind(seen, id) Do failed.%Push(id) Set seen = seen_$ListBuild(id)
		}
		If failed.%Size() > 0 Quit ..Refuse("not_ready", , , {"failedChecks": (failed)})
		If $ListFind(asked, "production") && stopped Quit ..Refuse("production_stopped")
	}
	If checkGeneration && ($ZConvert(%request.Method, "U") '= "GET") {
		Set sent = ..Header("X-Contrast-Generation")
		If (sent '= "") && (+sent '= ws.generation) {
			Quit ..Refuse("generation_ended", , , {"currentGeneration": (ws.generation)})
		}
	}
	Quit 1
}

/// The settings event: changes one or more rule settings of a workspace and publishes the plan they give. It is the
/// one way a workspace's settings change. Called outside any transaction and without the workspace lock, since it
/// takes both itself; <var>correlationId</var> "" gives a new one. <var>planId</var> is the published plan's id, or ""
/// when nothing changed.
/// <p><var>settings</var> holds any of <code>planningDate</code> (<code>YYYY-MM-DD</code>, a calendar date),
/// <code>shelfLifeDays</code> (a whole JSON number from 0 to 365), <code>shelfLifeLastDay</code> (<code>counts</code>,
/// <code>too_soon</code>), <code>priorityRule</code>
/// (<code>committed_placed_id</code>, <code>requested_placed_id</code>), <code>overdueBasis</code>
/// (<code>past_committed</code>, <code>past_eta</code>), <code>timeZone</code> (1 to 64 characters) and
/// <code>aiPreference</code> (<code>live</code>, <code>rules</code>). The scenario is not a setting that changes.</p>
/// <p>In order: the lock (not granted: <code>workspace_busy</code>); the workspace (none: <code>not_found</code>; not
/// active: <code>invalid_state</code>); the settings (the first fault: <code>bad_request</code> with its field and
/// reason); when no value differs from the workspace's it writes nothing. Else, in one transaction: the changed
/// settings, revision plus 1, the audit row <code>settings_changed</code> with the changed keys' values before and
/// after, the plan, the workspace's rules digest taken from that plan, and its publication. Any error rolls back to
/// the level it was entered at and releases the lock.</p>
ClassMethod ChangeSettings(workspaceId As %String, settings As %DynamicObject, actor As %String = "system", correlationId As %String = "", Output planId As %String) As %Status
{
	Set planId = ""
	If $TLevel > 0 Quit ##class(Contrast.Engine).Error("server_error", , "the settings event opens its own transaction and is not called inside one")
	If correlationId = "" Set correlationId = ##class(Contrast.API.Errors).NewCid()
	If '..Lock(workspaceId, .generation) Quit ##class(Contrast.Engine).Error("workspace_busy")
	Set sc = $$$OK
	Try {
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
		If '$IsObject(row) {
			Set sc = ##class(Contrast.Engine).Error("not_found", , "no workspace "_workspaceId)
			Quit
		}
		If row.state '= "active" {
			Set sc = ##class(Contrast.Engine).Error("invalid_state", {"state": (row.state)}, "workspace "_workspaceId_" is "_row.state)
			Quit
		}
		Set sc = ..ReadSettings(settings, .new)
		If $$$ISERR(sc) Quit

		// The values that differ from the workspace's, with what they were.
		Set before = {}, after = {}, key = ""
		For {
			Set key = $Order(new(key))
			Quit:(key = "")
			Set old = $Property(row, key)
			If key = "planningDate" Set old = $ZDate(old, 3)
			If key = "shelfLifeLastDay" Set old = ##class(Contrast.Stage.Workspace).LastDay(old)
			If old = new(key) Continue
			If key = "shelfLifeDays" {
				Do before.%Set(key, +old, "number"), after.%Set(key, +new(key), "number")
			} Else {
				Do before.%Set(key, old, "string"), after.%Set(key, new(key), "string")
			}
		}
		If after.%Size() = 0 Quit

		TStart
		Set iterator = after.%GetIterator()
		While iterator.%GetNext(.key, .value) {
			Set $Property(row, key) = $Select(key = "planningDate": $ZDateH(value, 3), 1: value)
		}
		Set row.revision = row.revision + 1
		Set sc = row.%Save()
		If $$$ISERR(sc) Quit
		Set sc = ##class(Contrast.Engine).Audit(workspaceId, row.generation, "settings_changed", actor, correlationId, "workspace", workspaceId, {"before": (before), "after": (after)})
		If $$$ISERR(sc) Quit
		Set sc = ##class(Contrast.Engine).Plan(workspaceId, row.generation, correlationId, .plan, .durationMs, .input)
		If $$$ISERR(sc) Quit
		// The workspace takes the rules digest of the plan its settings give, which the publication then confirms.
		Set row.rulesHash = plan.rulesHash
		Set sc = row.%Save()
		If $$$ISERR(sc) Quit
		Set sc = ##class(Contrast.Engine).Publish(plan, workspaceId, row.generation, correlationId, 0, .planId, durationMs, input, "settings")
		If $$$ISERR(sc) Quit
		TCommit
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) {
		While $TLevel > 0 { TRollback 1 }
		Set planId = ""
	}
	Do ..Unlock(workspaceId)
	Quit sc
}

/// Reads the settings of <method>ChangeSettings</method> into <var>new(key)</var>, each as text
/// (<code>shelfLifeDays</code> as a number), or returns the first fault as a <code>bad_request</code> status.
ClassMethod ReadSettings(settings As %DynamicObject, Output new) As %Status [ Private ]
{
	Kill new
	If '$IsObject(settings) || 'settings.%IsA("%Library.DynamicObject") || (settings.%Size() = 0) {
		Quit ..BadSetting("settings", "missing")
	}
	Set sc = $$$OK, iterator = settings.%GetIterator()
	While iterator.%GetNext(.key, .value) {
		Set type = settings.%GetTypeOf(key)
		If key = "shelfLifeDays" {
			If (type '= "number") || (value '= (value \ 1)) Set sc = ..BadSetting(key, "malformed") Quit
			If (value < 0) || (value > 365) Set sc = ..BadSetting(key, "out_of_range") Quit
			Set new(key) = +value
			Continue
		}
		Set allowed = $Case(key, "priorityRule": ",committed_placed_id,requested_placed_id,", "overdueBasis": ",past_committed,past_eta,", "shelfLifeLastDay": ",counts,too_soon,", "aiPreference": ",live,rules,", "planningDate": "", "timeZone": "", : "unknown")
		If allowed = "unknown" Set sc = ..BadSetting(key, "unknown") Quit
		If type '= "string" Set sc = ..BadSetting(key, "malformed") Quit
		If key = "planningDate" {
			If '$Match(value, "[0-9]{4}-[0-9]{2}-[0-9]{2}") Set sc = ..BadSetting(key, "malformed") Quit
			If ($ZDateH(value, 3, , , , , , , "") = "") || ($ZDate($ZDateH(value, 3, , , , , , , ""), 3) '= value) Set sc = ..BadSetting(key, "out_of_range") Quit
		} ElseIf key = "timeZone" {
			If ($Length(value) < 1) || ($Length(value) > 64) Set sc = ..BadSetting(key, "out_of_range") Quit
		} ElseIf allowed '[ (","_value_",") {
			Set sc = ..BadSetting(key, "out_of_range") Quit
		}
		Set new(key) = value
	}
	If $$$ISERR(sc) Kill new
	Quit sc
}

/// A <code>bad_request</code> status for the setting <var>field</var>.
ClassMethod BadSetting(field As %String, reason As %String) As %Status [ Private ]
{
	Quit ##class(Contrast.Engine).Error("bad_request", {"field": (field), "reason": (reason)}, "setting "_$Extract(field, 1, 64)_": "_reason)
}

/// Test hook: the settings event for <var>settings</var>, as <method>ChangeSettings</method> with the actor
/// <code>system</code>. Only with <code>CONTRAST_TEST_MODE</code> 1; otherwise refused as <code>not_found</code>,
/// and nothing is read or written. The new plan's id is the workspace's <code>currentPlanId</code>. It is no route.
ClassMethod TestSettings(workspaceId As %String, settings As %DynamicObject) As %Status
{
	Set sc = ..TestGate()
	If $$$ISERR(sc) Quit sc
	Quit ..ChangeSettings(workspaceId, settings, "system", "")
}

/// Test hook: another process holds the workspace lock for <var>seconds</var> (1 to 120), so a test can send requests
/// meanwhile. It returns once that process holds the lock, and holds nothing itself. Only with
/// <code>CONTRAST_TEST_MODE</code> 1, else refused as <code>not_found</code>. Refusals: <code>bad_request</code>
/// (<code>seconds</code>), <code>not_found</code> (no such workspace), <code>workspace_busy</code> (the lock was not
/// granted within <code>CONTRAST_LOCK_WAIT_SECONDS</code>), <code>server_error</code> (the process did not start
/// within 10 seconds). It is no route.
ClassMethod TestPause(workspaceId As %String, seconds As %Integer) As %Status
{
	Set sc = ..TestGate()
	If $$$ISERR(sc) Quit sc
	If (seconds '= (seconds \ 1)) || (seconds < 1) || (seconds > 120) {
		Quit ##class(Contrast.Engine).Error("bad_request", {"field": "seconds", "reason": "out_of_range"}, "seconds: out_of_range")
	}
	If '##class(Contrast.Data.Workspace).KeyIdxExists(workspaceId) Quit ##class(Contrast.Engine).Error("not_found", , "no workspace "_workspaceId)
	Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	Set sc = $$$OK
	Try {
		// The started process signals this one's own process event, so nothing is written for the signal.
		Do $SYSTEM.Event.Clear($Job)
		Job ##class(Contrast.Workspace).PauseHolder(workspaceId, seconds, wait, $Job)::10
		If '$Test {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "the process that holds the lock did not start within 10 seconds")
			Quit
		}
		Set signal = $SYSTEM.Event.WaitMsg("", wait + 10)
		Set word = $ListGet(signal, 2)
		If ($ListGet(signal, 1) '= 1) || (word = "busy") {
			Set sc = ##class(Contrast.Engine).Error("workspace_busy", , "the pause did not get the lock of "_workspaceId)
		} ElseIf word '= "held" {
			Set sc = ##class(Contrast.Engine).Error("server_error", , "the process that holds the lock sent no signal")
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The process <method>TestPause</method> starts: takes the workspace lock, signals <code>held</code> to the process
/// <var>caller</var> (or <code>busy</code> when the lock is not granted within <var>wait</var> seconds), holds it for
/// <var>seconds</var>, then releases it and ends. It runs the hooks' gate first and takes nothing outside test mode,
/// and it holds the lock for 1 to 120 seconds whatever it is given, since it can be started without
/// <method>TestPause</method>.
ClassMethod PauseHolder(workspaceId As %String, seconds As %Integer, wait As %Integer, caller As %Integer)
{
	If $$$ISERR(..TestGate()) {
		Do $SYSTEM.Event.Signal(caller, "busy")
		Quit
	}
	Set seconds = $Select(+seconds < 1: 1, +seconds > 120: 120, 1: +seconds \ 1)
	Set wait = $Select(+wait < 0: 0, +wait > 120: 120, 1: +wait)
	Lock +^Contrast.Lock(workspaceId):wait
	If '$Test {
		Do $SYSTEM.Event.Signal(caller, "busy")
		Quit
	}
	Do $SYSTEM.Event.Signal(caller, "held")
	Hang seconds
	Lock -^Contrast.Lock(workspaceId)
}

/// The gate of every test hook of this class: OK only when <code>CONTRAST_TEST_MODE</code> is 1. Otherwise, or when
/// the setting cannot be read, a <code>not_found</code> status, as for a thing that does not exist.
ClassMethod TestGate() As %Status [ Private ]
{
	Set mode = ""
	Try {
		Set mode = ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE")
	} Catch {
		Set mode = ""
	}
	If mode = "1" Quit $$$OK
	Quit ##class(Contrast.Engine).Error("not_found", , "test hooks are off (CONTRAST_TEST_MODE is not 1)")
}

/// 1 when <var>value</var> is not empty and is one of the values the <code>Operation</code> column
/// <var>property</var> takes, by that column's own validation.
ClassMethod OperationTakes(property As %String, value As %String) As %Boolean [ Private ]
{
	If value = "" Quit 0
	Quit $$$ISOK($ClassMethod("Contrast.Data.Operation", property_"IsValid", value))
}

/// Takes the mark that a plan refresh or a preview (of a release or of a receipt) is being worked out for workspace
/// <var>workspaceId</var>, waiting at most <var>wait</var> seconds (none by default): 1 when taken, 0 when another of
/// those requests holds it. The mark is a lock of its own, <code>^Contrast.Computing(workspaceId)</code>, beside the
/// workspace lock: a change that holds the workspace lock is waited for as before, and only a second calculation is
/// refused, at once or after its short wait, instead of waiting behind the first to run again. Each mark taken is let
/// go by <method>Computed</method>, on every path of the route, or with the process.
ClassMethod Computing(workspaceId As %String, wait As %Numeric = 0) As %Boolean
{
	Lock +^Contrast.Computing(workspaceId):wait
	Quit $Test
}

/// Lets go of the mark <method>Computing</method> took for workspace <var>workspaceId</var>, at once, also inside a
/// transaction.
ClassMethod Computed(workspaceId As %String)
{
	Lock -^Contrast.Computing(workspaceId)#"I"
}

/// Answers a plan refresh or a preview that <method>Computing</method> refused: <code>503 workspace_busy</code>,
/// retried after a second, with the sentence <parameter>COMPUTING</parameter>.
ClassMethod SendComputing() As %Status
{
	Quit ##class(Contrast.API.Errors).Send("workspace_busy", , ..#COMPUTING)
}

/// Test hook: holds the process at the named <var>point</var> of a change while
/// <code>^Contrast.TestFailAt("holds", point)</code> is set, at most 60 seconds, so a test can read the workspace from
/// another process meanwhile. On arriving it sets <code>^Contrast.TestFailAt("holds", point, "reached")</code> to its
/// process id. Only with <code>CONTRAST_TEST_MODE</code> 1; otherwise, and when no hold is set, it returns at once.
/// The point <code>reset_moved</code> is in <method>Reset</method>, right after the workspace row has moved to its next
/// generation and before the new plan is made.
ClassMethod TestHold(point As %String) [ Private ]
{
	If '$Data(^Contrast.TestFailAt("holds", point)) Quit
	If $$$ISERR(..TestGate()) Quit
	Set ^Contrast.TestFailAt("holds", point, "reached") = $Job
	Set until = $ZHorolog + 60
	While $Data(^Contrast.TestFailAt("holds", point)) && ($ZHorolog < until) {
		Hang 0.1
	}
}

}
