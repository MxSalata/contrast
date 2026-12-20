/// The production item that tidies up: it expires and purges the demo's visitor workspaces, trims what every
/// workspace no longer needs, and removes what would otherwise grow without end.
/// <p>The production calls it every <code>CallInterval</code> seconds (300) through its adapter, and each call makes one
/// pass (<method>Pass</method>) with the clock as now. A test makes one pass with a time of its own choosing through
/// <method>TestRun</method>.</p>
Class Contrast.BS.Housekeeping Extends Ens.BusinessService
{

/// The inbound adapter calls the service every <code>CallInterval</code> seconds.
Parameter ADAPTER = "Ens.InboundAdapter";

/// A visitor's workspace lives at most this many hours from its creation, whatever its activity; and an expired
/// workspace, or an ended generation, is removed at the latest this many hours after it ended, whatever its hand-offs.
Parameter LIFETIMEHOURS = 24;

/// Days a visitor's row is kept after the visitor expired.
Parameter VISITORKEEPDAYS = 7;

/// Days before the current UTC date that a day's counter is kept.
Parameter COUNTKEEPDAYS = 8;

/// Minutes a preview is kept past its expiry.
Parameter PREVIEWKEEPMINUTES = 60;

/// Minutes a visitor's ended plan refresh is kept: the page follows a refresh for seconds.
Parameter REFRESHKEEPMINUTES = 10;

/// Minutes a visitor's stored answer is kept: the page sends a request again with its key within seconds.
Parameter ANSWERKEEPMINUTES = 60;

/// The tables whose rows belong to one workspace, by its <code>workspaceId</code>: every table of ours but
/// <code>Workspace</code>, <code>Visitor</code>, <code>WeatherObservation</code>, <code>ExposureEpisode</code> and
/// <code>InstallStage</code>.
Parameter WORKSPACETABLES = "AiRecord,AuditEvent,BoardFigure,DecisionIssue,Handoff,LotEligibility,Operation,PackingTask,PlanLine,PlanRun,Preview,Receipt,ReceiptLine,Release,RequestKey,Reservation,ShortageEpisode,ShortageState,Pick,ScenarioRun";

/// The tables whose rows of an ended generation the base and Monday workspaces remove; they keep the rest as history.
Parameter HISTORYTABLES = "PlanLine,Preview,RequestKey,Operation";

/// The globals that hold nodes of one workspace under its id as their first subscript.
Parameter WORKSPACEGLOBALS = "^Contrast.Effect,^Contrast.OrderRelease,^Contrast.Seq,^Contrast.ProductRecord,^Contrast.RaiseAsked,^Contrast.AiAsked";

/// One call of the adapter: nothing while the install has not switched the production's triggers on, otherwise one
/// pass with the clock as now. Each failure of a pass has already been logged by the pass as
/// <code>housekeeping_failed</code>, once, so the call writes no second line for it; the next call tries again. The
/// call itself always answers OK, so the production keeps calling.
Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
	Set pOutput = ""
	If $Get(^Contrast.Config("triggers")) '= 1 Quit $$$OK
	Do ..Pass("", .done)
	Quit $$$OK
}

/// The test hook: one pass with <var>nowUtc</var> (<code>YYYY-MM-DDThh:mm:ssZ</code>) as now, or with the clock when
/// it is "". Its first step is the gate of every test hook: unless <code>CONTRAST_TEST_MODE</code> is 1 it answers
/// <code>not_found</code> and reads and writes nothing more. A time in another form answers <code>bad_request</code>,
/// <code>details.field</code> <code>nowUtc</code> and <code>reason</code> <code>malformed</code>. Otherwise it answers
/// as <method>Pass</method> does, and <var>done</var> holds the pass's counts.
ClassMethod TestRun(nowUtc As %String = "", Output done As %DynamicObject) As %Status
{
	Set done = ""
	Set mode = ""
	Try {
		Set mode = ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE")
	} Catch {
		Set mode = ""
	}
	If mode '= "1" Quit ##class(Contrast.Engine).Error("not_found", , "test hooks are off (CONTRAST_TEST_MODE is not 1)")
	If (nowUtc '= "") && (..Seconds(nowUtc) = "") Quit ##class(Contrast.Engine).Error("bad_request", {"field": "nowUtc", "reason": "malformed"})
	Quit ..Pass(nowUtc, .done)
}

/// One pass, with <var>nowUtc</var> (<code>YYYY-MM-DDThh:mm:ssZ</code>) as now, or the clock when it is "", in three
/// stages:
/// <ol><li>The visitors first: each active visitor whose <code>expiresAt</code> has come, or one of whose workspaces
/// was made 24 hours ago, is expired by one conditional update, committed before any workspace's lock is asked for, so
/// a renewal that lands first leaves the visitor as it is.</li>
/// <li>Then each workspace that is not purged, one at a time, under its lock asked without waiting: a workspace whose
/// lock is busy waits for the next pass. In one transaction: every refresh still marked running is ended as
/// interrupted, since its owner would hold the lock; a visitor's workspace is expired and then purged when each is due
/// (<method>Expire</method>, <method>Purge</method>); the clean-up of each reset still running is ended when its undo
/// hand-offs have all ended; and the conditional effects of every ended generation are removed. Then, each in a
/// transaction of its own under the same lock, the trims of the workspace's old generations, old plans and old
/// previews, and in a visitor's workspace of its old refreshes and stored answers (<method>TrimVisit</method>).</li>
/// <li>Last, what belongs to no workspace: live weather readings older than <code>CONTRAST_WEATHER_KEEP_DAYS</code>,
/// visitors' rows seven days after they expired, day counters more than eight days old, and the rate limit's minutes
/// before the one before now.</li></ol>
/// <p>After the three stages, outside any transaction, the runs of Supply Chain Orchestrator's Scenario Analysis are read
/// again, timed out and cleaned (<method>Contrast.SAM.Runs.Sweep</method>), which never fails the pass.</p>
/// <p>Nothing about the database's size is stored. A workspace whose steps fail is rolled back and left for the next
/// pass, and the pass goes on with the others. Each failure, of a stage or of one workspace, is logged once as
/// <code>housekeeping_failed</code> (with the workspace's id when it is one workspace's), and the first is answered at
/// the end, after every stage has run. <var>done</var> counts what the pass did: <code>visitorsExpired</code>, <code>expired</code> and
/// <code>purged</code> (workspaces), <code>trimmed</code> (rows), <code>rateMinutes</code>, <code>cleanupsEnded</code>,
/// <code>visitorsRemoved</code>, <code>countersRemoved</code>, <code>refreshesEnded</code>, <code>effectsRemoved</code>
/// (generations' caches) and <code>busy</code> (workspaces left for the next pass). It refuses, changing nothing,
/// inside an open transaction.</p>
ClassMethod Pass(nowUtc As %String = "", Output done As %DynamicObject) As %Status
{
	Set done = {"visitorsExpired": 0, "expired": 0, "purged": 0, "trimmed": 0, "rateMinutes": 0, "cleanupsEnded": 0, "visitorsRemoved": 0, "countersRemoved": 0, "refreshesEnded": 0, "effectsRemoved": 0, "busy": 0}
	If $TLevel > 0 Quit ##class(Contrast.Engine).Error("server_error", , "a housekeeping pass does not run inside a transaction")
	If nowUtc = "" {
		Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1)
	} Else {
		Set t = ..Seconds(nowUtc)
		If t = "" Quit ##class(Contrast.Engine).Error("bad_request", {"field": "nowUtc", "reason": "malformed"})
	}
	Set first = $$$OK, cid = ##class(Contrast.API.Errors).NewCid()
	Try {
		Set sc = ..ExpireVisitors(t, done)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Set first = ..Failed(sc, first, cid)
	Try {
		Set ids = ""
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.Workspace WHERE state <> 'purged' ORDER BY id")
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		While rs.%Next() { Set ids = ids_$ListBuild(rs.%GetData(1)) }
		Set p = 0
		While $ListNext(ids, p, ws) {
			Set sc = ..Workspace(ws, t, cid, done)
			If $$$ISERR(sc) Set first = ..Failed(sc, first, cid, ws)
		}
	} Catch ex {
		Set first = ..Failed(ex.AsStatus(), first, cid)
	}
	While $TLevel > 0 { TRollback 1 }
	Try {
		Set sc = ..Shared(t, done)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Set first = ..Failed(sc, first, cid)
	Do ##class(Contrast.SAM.Runs).Sweep()
	Quit first
}

/// Logs failure <var>sc</var> of a pass once as <code>housekeeping_failed</code>, with workspace <var>ws</var> when it
/// is one workspace's, and answers the pass's first failure: <var>first</var> when it already holds one, else
/// <var>sc</var>.
ClassMethod Failed(sc As %Status, first As %Status, cid As %String, ws As %String = "") As %Status [ Private ]
{
	Do ##class(Contrast.Log).Write("error", "housekeeping_failed", $Extract($System.Status.GetErrorText(sc), 1, 400), cid, ws)
	Quit $Select($$$ISERR(first): first, 1: sc)
}

/// The first stage of a pass: each active visitor due is expired by one conditional update, each committed at once,
/// outside any transaction and lock. A visitor is due when its <code>expiresAt</code> is at or before now, or when a
/// workspace of it was made <parameter>LIFETIMEHOURS</parameter> hours ago or more, since both of a visitor's workspaces
/// expire together. The update matches the row only while it is still active and still due, so a renewal that moved
/// <code>expiresAt</code> first leaves it active.
ClassMethod ExpireVisitors(t As %Integer, done As %DynamicObject) As %Status [ Private ]
{
	Set now = ..Stamp(t), born = ..Stamp(t - (3600 * ..#LIFETIMEHOURS))
	Set ids = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT visitorId FROM Contrast_Data.Visitor WHERE state = 'active' AND expiresAt <= ?", now)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() { Set ids = ids_$ListBuild(rs.%GetData(1)) }
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT visitorId FROM Contrast_Data.Workspace WHERE kind = 'visitor' AND state = 'active' AND createdAt <= ? AND visitorId IS NOT NULL", born)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() { Set ids = ids_$ListBuild(rs.%GetData(1)) }
	Set p = 0
	While $ListNext(ids, p, visitorId) {
		&sql(UPDATE Contrast_Data.Visitor SET state = 'expired' WHERE visitorId = :visitorId AND state = 'active' AND (expiresAt <= :now OR visitorId IN (SELECT visitorId FROM Contrast_Data.Workspace WHERE kind = 'visitor' AND visitorId = :visitorId AND createdAt <= :born)))
		If SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(SQLCODE, $Get(%msg))
		If SQLCODE = 0 Set done.visitorsExpired = done.visitorsExpired + %ROWCOUNT
	}
	Quit $$$OK
}

/// The second stage of a pass for workspace <var>ws</var>: its lock asked for without waiting (busy: counted in
/// <code>done.busy</code>, and nothing done), then its steps in one transaction and its trims, each in a transaction of
/// its own, under that lock. An error rolls back what the failing transaction wrote and is answered; what committed
/// before it stays.
ClassMethod Workspace(ws As %String, t As %Integer, cid As %String, done As %DynamicObject) As %Status [ Private ]
{
	If '..TryLock(ws) {
		Set done.busy = done.busy + 1
		Quit $$$OK
	}
	Set sc = $$$OK, entry = $TLevel
	Try {
		Set row = ..Row(ws)
		If row = "" Quit
		TStart
		Set before = ..Value("SELECT COUNT(*) FROM Contrast_Data.Operation WHERE workspaceId = ? AND kind = 'plan_refresh' AND state = 'running'", ws)
		If before > 0 {
			$$$ThrowOnError(##class(Contrast.API.Workspace).EndInterrupted(ws))
			Set done.refreshesEnded = done.refreshesEnded + before - ..Value("SELECT COUNT(*) FROM Contrast_Data.Operation WHERE workspaceId = ? AND kind = 'plan_refresh' AND state = 'running'", ws)
		}
		If (row.kind = "visitor") && (row.state = "active") && ..ExpireDue(row, t) {
			$$$ThrowOnError(..Expire(ws, row.generation, row.visitorId, t, cid))
			Set done.expired = done.expired + 1
			Set row = ..Row(ws)
		}
		If (row.kind = "visitor") && (row.state = "expired") && ..PurgeDue(ws, row.expiredAt, t) {
			$$$ThrowOnError(..Purge(ws, row.generation, row.visitorId, t, cid))
			Set done.purged = done.purged + 1
			TCommit
			Quit
		}
		Set gens = ""
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT generation FROM Contrast_Data.Operation WHERE workspaceId = ? AND kind = 'reset' AND state = 'running'", ws)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		While rs.%Next() { Set gens = gens_$ListBuild(rs.%GetData(1)) }
		Set p = 0
		While $ListNext(gens, p, g) {
			$$$ThrowOnError(##class(Contrast.Workspace).EndCleanup(ws, g))
			If ..Value("SELECT COUNT(*) FROM Contrast_Data.Operation WHERE workspaceId = ? AND generation = ? AND kind = 'reset' AND state = 'running'", ws, g) = 0 Set done.cleanupsEnded = done.cleanupsEnded + 1
		}
		Set g = ""
		For {
			Set g = $Order(^Contrast.Effect(ws, g))
			If (g = "") || (+g >= +row.generation) Quit
			Kill ^Contrast.Effect(ws, g)
			Set done.effectsRemoved = done.effectsRemoved + 1
		}
		If ..Failing(ws) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the test point stopped the housekeeping step of workspace "_ws))
		TCommit
		Set done.trimmed = done.trimmed + ..TrimGenerations(ws, row, t)
		Set done.trimmed = done.trimmed + ..TrimPlans(ws, row.generation)
		Set done.trimmed = done.trimmed + ..TrimPreviews(ws, t)
		If row.kind = "visitor" Set done.trimmed = done.trimmed + ..TrimVisit(ws, row.generation, t)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > entry { TRollback 1 }
	Do ..Unlock(ws)
	Quit sc
}

/// The test point of a workspace's step, in test mode only: 1 while a test has set
/// <code>^Contrast.Test("fail", "housekeeping", ws)</code>, so the step of workspace <var>ws</var> fails just before
/// its commit and what it wrote is rolled back, as any failure of the step is. Without test mode it is never 1.
ClassMethod Failing(ws As %String) As %Boolean [ Private ]
{
	If '$Data(^Contrast.Test("fail", "housekeeping", ws)) Quit 0
	Quit ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1"
}

/// 1 when the active visitor workspace of <var>row</var> is due to expire at <var>t</var>: its visitor is no longer
/// active or its row is gone, or the workspace was made <parameter>LIFETIMEHOURS</parameter> hours ago or more. A
/// workspace that names no visitor expires by its lifetime only.
ClassMethod ExpireDue(row As %DynamicObject, t As %Integer) As %Boolean [ Private ]
{
	Set born = ..SecondsOf(row.createdAt)
	If (born '= "") && (born <= (t - (3600 * ..#LIFETIMEHOURS))) Quit 1
	If row.visitorId = "" Quit 0
	Quit ..Value("SELECT state FROM Contrast_Data.Visitor WHERE visitorId = ?", row.visitorId) '= "active"
}

/// 1 when expired workspace <var>ws</var>, expired at <var>expiredAt</var>, is due to be purged at <var>t</var>:
/// <code>CONTRAST_PURGE_AFTER_HOURS</code> after its expiry with no hand-off of it queued or running, or
/// <parameter>LIFETIMEHOURS</parameter> hours after it whatever its hand-offs. A workspace with no expiry time is due.
ClassMethod PurgeDue(ws As %String, expiredAt As %String, t As %Integer) As %Boolean [ Private ]
{
	If expiredAt = "" Quit 1
	Set ended = ..SecondsOf(expiredAt)
	If ended <= (t - (3600 * ..#LIFETIMEHOURS)) Quit 1
	If ended > (t - (3600 * ##class(Contrast.Setup).Setting("CONTRAST_PURGE_AFTER_HOURS"))) Quit 0
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND state IN ('queued', 'running')", ws) = 0
}

/// TX-EXPIRE of visitor workspace <var>ws</var> in its generation <var>generation</var>, inside the pass's transaction
/// and under the workspace's lock: the workspace <code>expired</code> at now; the expiry's form of
/// <method>Contrast.Workspace.UndoProductSide</method>, which cancels every <code>queued</code> hand-off of it but the
/// two cancel kinds (a running one is left to the worker, which records it as no longer wanted) and then writes, with
/// the note <code>Contrast: expired</code>, a <code>packing_task_cancel</code> of each packing task still pending or
/// open and a <code>decision_task_cancel</code> of each decision issue whose product side may still be open, in every
/// generation of the visit, each naming its object's generation, so neither the trim of that generation nor the purge
/// removes the last row that names an open product issue while its cancel waits; each decision issue of the current
/// generation not final (raising, analysing, awaiting a decision, deciding or failed) <code>cancelled</code>, so none
/// can be retried; the audit row <code>workspace_expired</code> and its log line.
ClassMethod Expire(ws As %String, generation As %Integer, visitorId As %String, t As %Integer, cid As %String) As %Status [ Private ]
{
	Set now = ..Stamp(t)
	&sql(UPDATE Contrast_Data.Workspace SET state = 'expired', expiredAt = :now WHERE id = :ws AND state = 'active')
	If SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(SQLCODE, $Get(%msg))
	$$$ThrowOnError(##class(Contrast.Workspace).UndoProductSide(ws, generation, generation, "Contrast: expired", cid, .count))
	&sql(UPDATE Contrast_Data.DecisionIssue SET state = 'cancelled', closedAt = :now WHERE workspaceId = :ws AND generation = :generation AND state IN ('raising', 'analysing', 'awaiting_decision', 'deciding', 'failed'))
	If SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(SQLCODE, $Get(%msg))
	$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, generation, "workspace_expired", "system", cid, "workspace", ws, {"cancelHandoffs": (count)}))
	Do ##class(Contrast.Log).Write("info", "workspace_expired", "visitor "_visitorId, cid, ws, generation)
	Quit $$$OK
}

/// TX-PURGE of expired visitor workspace <var>ws</var>, inside the pass's transaction and under the workspace's lock:
/// every row of it in the tables of <parameter>WORKSPACETABLES</parameter> deleted, and every node of it in the globals
/// of <parameter>WORKSPACEGLOBALS</parameter> (among them the product's records Contrast kept for it) killed; the
/// workspace <code>purged</code> at now, its own row kept with its totals. When no workspace of its visitor is left
/// unpurged, the visitor's row is <code>purged</code> too and its address hash cleared; the token's hash stays. Its log
/// line names the hand-offs it removed undelivered, as a warning when there were any.
ClassMethod Purge(ws As %String, generation As %Integer, visitorId As %String, t As %Integer, cid As %String) As %Status [ Private ]
{
	Set now = ..Stamp(t)
	Set undelivered = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND state IN ('queued', 'running')", ws)
	Do ##class(Contrast.SAM.Runs).Retire(ws, generation, "expired")
	For i = 1:1:$Length(..#WORKSPACETABLES, ",") {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data."_$Piece(..#WORKSPACETABLES, ",", i)_" WHERE workspaceId = ?", ws)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	}
	For i = 1:1:$Length(..#WORKSPACEGLOBALS, ",") {
		Set node = $Name(@$Piece(..#WORKSPACEGLOBALS, ",", i)@(ws))
		Kill @node
	}
	&sql(UPDATE Contrast_Data.Workspace SET state = 'purged', purgedAt = :now WHERE id = :ws)
	If SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(SQLCODE, $Get(%msg))
	If (visitorId '= "") && (..Value("SELECT COUNT(*) FROM Contrast_Data.Workspace WHERE visitorId = ? AND state <> 'purged'", visitorId) = 0) {
		&sql(UPDATE Contrast_Data.Visitor SET state = 'purged', sourceHash = NULL WHERE visitorId = :visitorId AND state <> 'purged')
		If SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(SQLCODE, $Get(%msg))
	}
	Do ##class(Contrast.Log).Write($Select(undelivered > 0: "warn", 1: "info"), "workspace_purged", undelivered_" undelivered hand-offs", cid, ws, generation)
	Quit $$$OK
}

/// The trim of workspace <var>ws</var>'s ended generations, one transaction per generation: a generation below the
/// current one is due <code>CONTRAST_PURGE_AFTER_HOURS</code> after the reset that ended it when none of its
/// hand-offs (those written in it, and those written to undo it) is queued or running and, in a visitor's workspace,
/// it leaves nothing open in the product (<method>LeavesOpen</method>), and <parameter>LIFETIMEHOURS</parameter> hours
/// after it whatever they are. A visitor's workspace then deletes every row
/// of that generation and its nodes in the globals; the base and Monday workspaces delete only its rows of
/// <parameter>HISTORYTABLES</parameter> and keep the rest as history. The reset's time is its clean-up operation's, or
/// its audit row's, or else the start of the current generation, which is never earlier. Answers the rows deleted.
ClassMethod TrimGenerations(ws As %String, row As %DynamicObject, t As %Integer) As %Integer [ Private ]
{
	Set deleted = 0, current = +row.generation
	Set tables = $Select(row.kind = "visitor": ..#WORKSPACETABLES, 1: ..#HISTORYTABLES)
	Kill old
	For i = 1:1:$Length(tables, ",") {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT generation FROM Contrast_Data."_$Piece(tables, ",", i)_" WHERE workspaceId = ? AND generation < ?", ws, current)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		While rs.%Next() { Set old(+rs.%GetData(1)) = "" }
	}
	Set purgeAfter = 3600 * ##class(Contrast.Setup).Setting("CONTRAST_PURGE_AFTER_HOURS")
	Set g = ""
	For {
		Set g = $Order(old(g))
		If g = "" Quit
		Set ended = ..Value("SELECT MIN(createdAt) FROM Contrast_Data.Operation WHERE workspaceId = ? AND generation = ? AND kind = 'reset'", ws, g + 1)
		If ended = "" Set ended = ..Value("SELECT MIN(""at"") FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND type = 'workspace_reset'", ws, g + 1)
		If ended = "" Set ended = row.generationStartedAt
		If ended = "" Continue
		Set ended = ..SecondsOf(ended)
		If ended > (t - purgeAfter) Continue
		If (ended > (t - (3600 * ..#LIFETIMEHOURS))) && (..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND (generation = ? OR targetGeneration = ?) AND state IN ('queued', 'running')", ws, g, g) > 0) Continue
		If (row.kind = "visitor") && (ended > (t - (3600 * ..#LIFETIMEHOURS))) && ..LeavesOpen(ws, g) Continue
		TStart
		For i = 1:1:$Length(tables, ",") {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data."_$Piece(tables, ",", i)_" WHERE workspaceId = ? AND generation = ?", ws, g)
			If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
			Set deleted = deleted + rs.%ROWCOUNT
		}
		If row.kind = "visitor" {
			Kill ^Contrast.Effect(ws, g), ^Contrast.OrderRelease(ws, g), ^Contrast.Seq(ws, g), ^Contrast.ProductRecord(ws, g), ^Contrast.AiAsked(ws, g)
			Set id = "ho-"_g_"-"
			For {
				Set id = $Order(^Contrast.RaiseAsked(ws, id))
				If $Extract(id, 1, $Length(g) + 4) '= ("ho-"_g_"-") Quit
				Kill ^Contrast.RaiseAsked(ws, id)
			}
		}
		TCommit
	}
	Quit deleted
}

/// 1 when generation <var>generation</var> of visitor workspace <var>ws</var> still leaves an object open in the product
/// whose undo has not been delivered (<method>Contrast.Workspace.StillOpen</method>), for example one whose cancel
/// failed. Its rows are then kept, the object's own row and the rows that name its cancel, so the next reset or the
/// expiry still finds it and writes its undo again.
ClassMethod LeavesOpen(ws As %String, generation As %Integer) As %Boolean [ Private ]
{
	Set list = ##class(Contrast.Workspace).StillOpen(ws, generation, "visitor"), p = 0
	While $ListNext(list, p, item) {
		If +$List(item, 4) = +generation Return 1
	}
	Quit 0
}

/// The trim of workspace <var>ws</var>'s plans in its current generation <var>generation</var>, in one transaction: the
/// plan lines of every plan but the newest <code>CONTRAST_PLAN_KEEP</code> by plan revision, and never the current
/// plan's, are deleted with the plans' conditional effects. The plans' own rows are kept. Answers the rows deleted.
ClassMethod TrimPlans(ws As %String, generation As %Integer) As %Integer [ Private ]
{
	Set deleted = 0, keep = +##class(Contrast.Setup).Setting("CONTRAST_PLAN_KEEP")
	Set current = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Set plans = "", n = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND generation = ? ORDER BY planRevision DESC", ws, generation)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() {
		Set n = n + 1
		If (n > keep) && (rs.%GetData(1) '= current) Set plans = plans_$ListBuild(rs.%GetData(1))
	}
	If plans = "" Quit 0
	TStart
	Set p = 0
	While $ListNext(plans, p, planId) {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ?", ws, planId)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		Set deleted = deleted + rs.%ROWCOUNT
		Kill ^Contrast.Effect(ws, generation, planId)
	}
	TCommit
	Quit deleted
}

/// The trim of workspace <var>ws</var>'s previews, in one transaction: each preview <code>expired</code>, or past its
/// <code>expiresAt</code> by more than <parameter>PREVIEWKEEPMINUTES</parameter> minutes, is deleted unless a release
/// was made from it. Answers the rows deleted.
ClassMethod TrimPreviews(ws As %String, t As %Integer) As %Integer [ Private ]
{
	Set cutoff = ..Stamp(t - (60 * ..#PREVIEWKEEPMINUTES))
	TStart
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Preview p WHERE p.workspaceId = ? AND (p.state = 'expired' OR p.expiresAt < ?) AND p.state <> 'used' AND p.usedByReleaseId IS NULL AND NOT EXISTS (SELECT 1 FROM Contrast_Data.Release r WHERE r.workspaceId = p.workspaceId AND r.previewId = p.id)", ws, cutoff)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set deleted = rs.%ROWCOUNT
	TCommit
	Quit deleted
}

/// The trim of what visitor workspace <var>ws</var> gathers while it lives, in one transaction, so a visitor who sends
/// the same requests again and again cannot fill the database before the workspace expires:
/// <ul><li>its plan refreshes of current generation <var>generation</var> that ended (<code>succeeded</code> or
/// <code>failed</code>) more than <parameter>REFRESHKEEPMINUTES</parameter> minutes ago are deleted, all but the
/// newest refresh of the generation, which is always kept, ended or not; a refresh still running is never deleted;</li>
/// <li>its stored answers (<code>RequestKey</code>) made more than <parameter>ANSWERKEEPMINUTES</parameter> minutes ago
/// are deleted, with their stored bodies; a request sent again with such a key is then checked and answered as a new
/// one.</li></ul>
/// Its other operations, and the refreshes of ended generations, are left to their own trims. Answers the rows deleted.
ClassMethod TrimVisit(ws As %String, generation As %Integer, t As %Integer) As %Integer [ Private ]
{
	Set deleted = 0, ended = ..Stamp(t - (60 * ..#REFRESHKEEPMINUTES)), stored = ..Stamp(t - (60 * ..#ANSWERKEEPMINUTES))
	Set newest = ..Value("SELECT TOP 1 %ID FROM Contrast_Data.Operation WHERE workspaceId = ? AND generation = ? AND kind = 'plan_refresh' ORDER BY createdAt DESC, %ID DESC", ws, generation)
	TStart
	If newest '= "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Operation WHERE workspaceId = ? AND generation = ? AND kind = 'plan_refresh' AND state IN ('succeeded', 'failed') AND createdAt < ? AND (endedAt IS NULL OR endedAt < ?) AND %ID <> ?", ws, generation, ended, ended, newest)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		Set deleted = deleted + rs.%ROWCOUNT
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.RequestKey WHERE workspaceId = ? AND createdAt < ?", ws, stored)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set deleted = deleted + rs.%ROWCOUNT
	TCommit
	Quit deleted
}

/// The third stage of a pass, which takes no workspace's lock: live weather readings older than
/// <code>CONTRAST_WEATHER_KEEP_DAYS</code> deleted (the fixture's are kept); visitors' rows expired or purged whose
/// <code>expiresAt</code> is more than <parameter>VISITORKEEPDAYS</parameter> days past deleted; the nodes of
/// <code>^Contrast.Count(name, utcDate)</code> whose date is more than <parameter>COUNTKEEPDAYS</parameter> days before
/// the current UTC date killed; and each <code>^Contrast.Rate(visitorId, minute)</code> minute before the one before
/// the current UTC minute killed, so each minute is kept one minute past its own.
ClassMethod Shared(t As %Integer, done As %DynamicObject) As %Status [ Private ]
{
	Set keep = ..Stamp(t - (86400 * ##class(Contrast.Setup).Setting("CONTRAST_WEATHER_KEEP_DAYS")))
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.WeatherObservation WHERE source = 'live' AND observedAt < ?", keep)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set done.trimmed = done.trimmed + rs.%ROWCOUNT
	Set gone = ..Stamp(t - (86400 * ..#VISITORKEEPDAYS))
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Visitor WHERE state IN ('expired', 'purged') AND expiresAt < ?", gone)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set done.visitorsRemoved = done.visitorsRemoved + rs.%ROWCOUNT
	Set oldest = (t \ 86400) - ..#COUNTKEEPDAYS
	Set name = ""
	For {
		Set name = $Order(^Contrast.Count(name))
		If name = "" Quit
		Set day = ""
		For {
			Set day = $Order(^Contrast.Count(name, day))
			If day = "" Quit
			If day '? 4N1"-"2N1"-"2N Continue
			Set h = ""
			Try {
				Set h = $ZDateH(day, 3)
			} Catch {
				Set h = ""
			}
			If (h '= "") && (h < oldest) {
				Kill ^Contrast.Count(name, day)
				Set done.countersRemoved = done.countersRemoved + 1
			}
		}
	}
	Set before = $Extract($ZDateTime(((t - 60) \ 86400)_","_((t - 60) # 86400), 3, 1, 0), 1, 16)
	Set before = $Extract(before, 1, 10)_"T"_$Extract(before, 12, 16)
	Set visitorId = ""
	For {
		Set visitorId = $Order(^Contrast.Rate(visitorId))
		If visitorId = "" Quit
		Set minute = ""
		For {
			Set minute = $Order(^Contrast.Rate(visitorId, minute))
			If minute = "" Quit
			If '(before ]] minute) Quit
			Kill ^Contrast.Rate(visitorId, minute)
			Set done.rateMinutes = done.rateMinutes + 1
		}
	}
	Quit $$$OK
}

/// Takes the lock of workspace <var>ws</var> without waiting (<method>Contrast.Workspace:Lock</method> with no wait),
/// so the writers that check for the lock see it held: 1 when it is granted, 0 when another process holds it, with
/// nothing taken. Matched by one <method>Unlock</method>.
ClassMethod TryLock(ws As %String) As %Boolean [ Private ]
{
	Quit ##class(Contrast.Workspace).Lock(ws, , , 0)
}

/// Releases what <method>TryLock</method> took.
ClassMethod Unlock(ws As %String) [ Private ]
{
	Do ##class(Contrast.Workspace).Unlock(ws)
}

/// The columns of workspace <var>ws</var> that a pass reads, as an object, or "" when it has no row.
ClassMethod Row(ws As %String) As %DynamicObject [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT kind, state, visitorId, generation, createdAt, expiredAt, generationStartedAt FROM Contrast_Data.Workspace WHERE id = ?", ws)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	If 'rs.%Next() Quit ""
	Quit {"kind": (rs.%Get("kind")), "state": (rs.%Get("state")), "visitorId": (rs.%Get("visitorId")), "generation": (rs.%Get("generation")), "createdAt": (rs.%Get("createdAt")), "expiredAt": (rs.%Get("expiredAt")), "generationStartedAt": (rs.%Get("generationStartedAt"))}
}

/// The first column of the first row of <var>sql</var> with its arguments, or "" when there is no row.
ClassMethod Value(sql As %String, args...) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The seconds since 1840 (UTC) of <var>nowUtc</var>, given as <code>YYYY-MM-DDThh:mm:ssZ</code>, or "" when it is not
/// a time of that form.
ClassMethod Seconds(nowUtc As %String) As %String
{
	If nowUtc '? 4N1"-"2N1"-"2N1"T"2N1":"2N1":"2N1"Z" Quit ""
	Quit ..SecondsOf($Translate($Extract(nowUtc, 1, 19), "T", " "))
}

/// The seconds since 1840 (UTC) of the <code>%TimeStamp</code> <var>stamp</var>, or "" when it is not a valid one.
ClassMethod SecondsOf(stamp As %String) As %String [ Private ]
{
	Set h = ""
	Try {
		Set h = $ZDateTimeH($Extract(stamp, 1, 19), 3, 1)
	} Catch {
		Set h = ""
	}
	If h = "" Quit ""
	Quit (+h * 86400) + ($Piece(h, ",", 2) \ 1)
}

/// <var>seconds</var> since 1840 (UTC) as a <code>%TimeStamp</code>, <code>YYYY-MM-DD hh:mm:ss</code>.
ClassMethod Stamp(seconds As %Integer) As %String [ Private ]
{
	Quit $ZDateTime((seconds \ 86400)_","_(seconds # 86400), 3, 1, 0)
}

}
