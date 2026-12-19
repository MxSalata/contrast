/// <p><b>In short.</b> Answers the workspace routes: the caller's workspace, its description, its reset, a plan made
/// again, an operation's state and the audit record. The routes of <class>Contrast.API.Dispatch</class> enter by
/// <method>createWorkspace</method>, <method>getWorkspace</method>, <method>resetWorkspace</method>,
/// <method>refreshPlan</method>, <method>getOperation</method> and <method>listAudit</method>. It never works out
/// itself which workspace a request belongs to: <class>Contrast.Workspace</class> does.</p>
/// The workspace routes of <code>/contrast/api/v1</code>: <code>POST /workspace</code>, which hands the caller its
/// workspace; <code>GET /workspace</code>, which describes it for the page's header and its "How this was
/// calculated" drawer; <code>POST /workspace/reset</code>, which starts its next generation;
/// <code>POST /plan/refresh</code>, which plans it again on its current rows;
/// <code>GET /operations/{operationId}</code>, which the page follows after a <code>202</code>; and
/// <code>GET /audit</code>, its record.
/// <p>On a local install every route serves the base workspace. On the demo <code>POST /workspace</code> gives each
/// visitor a workspace of their own and its cookie, and the other routes serve the workspace that cookie and the
/// <code>scenario</code> parameter name (<method>Contrast.Workspace.Resolve</method>).</p>
Class Contrast.API.Workspace [ Abstract ]
{

/// The example of the lot API that the page links to.
Parameter LOTAPIEXAMPLE = "/contrast/api/v1/lots/next?part=PART004&quantity=1";

/// The warehouse dashboard's page, under the dashboard's web application.
Parameter DASHBOARDPAGE = "/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Contrast/Warehouse.dashboard";

/// The product's worklist page, under the namespace's web application.
Parameter WORKLISTPAGE = "EnsPortal.WFWorklist.zen";

/// The notices the page always shows, by id, in the order it shows them. The first holds on the Friday scenario only.
Parameter NOTICES = "friday_snapshot,material_ready_not_a_promise,expected_not_stock,priority_rule";

/// <code>POST /workspace</code>. It is not a workspace route, so it runs its own checks: the change marker
/// (<code>403 csrf</code>), no query parameter, and a body that is absent or the empty object
/// (<code>400 bad_request</code>).
/// <p>Local mode: <code>200 {"created": false, "visitorId": null, "context"}</code> with the base workspace's context
/// and no cookie, or <code>503 not_ready</code> while the base workspace has no row, naming check <code>data</code>
/// before stage <code>data</code> is done and check <code>plan</code> after. It creates nothing.</p>
/// <p>Demo mode (<method>Visit</method>): a visitor whose cookie still holds a live visit is answered <code>200
/// {"created": false, "visitorId", "context"}</code> with its <code>friday</code> workspace, made again if it is
/// missing, and no new cookie. Anyone else becomes a new visitor: <code>201 {"created": true, "visitorId",
/// "context"}</code> with the cookie <code>contrast_visitor</code>, or <code>429 quota_exceeded</code> when the demo
/// cannot admit them. It takes no idempotency key and is not limited per visitor.</p>
ClassMethod createWorkspace() As %Status
{
	If ..Header("X-Contrast-Request") '= "1" Quit ##class(Contrast.API.Errors).Send("csrf")
	If '..OnlyParameters("") Quit $$$OK
	If '..EmptyBody() Quit $$$OK
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1" Quit ..Visit()
	If '##class(Contrast.Data.Workspace).KeyIdxExists("base") {
		Set stage = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		Set failed = $Select($IsObject(stage) && (stage.state = "done"): "plan", 1: "data")
		Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": [(failed)]})
	}
	Quit ..Created("base")
}

/// <code>POST /workspace</code> on the demo. A cookie that names an active visitor whose <code>friday</code> workspace is not gone
/// (<method>Contrast.Workspace.Gone</method>) is answered with that workspace, made by
/// <method>Contrast.Workspace.VisitorWorkspace</method> when it is missing. Every other request (no cookie, a token
/// that names no visitor, an expired or purged visitor, a workspace past its lifetime, or a visitor found expired
/// while its workspace was being made) gets a new visitor from <method>Contrast.Workspace.IssueVisitor</method>, under
/// the client's address. Whenever a visitor's row was written, the cookie is set, also on the error answer when its
/// workspace could not be made, so the next call finds the visitor. A new visitor is counted in the day's
/// <code>visits</code> once answered <code>201</code>.
ClassMethod Visit() As %Status [ Private ]
{
	Set cid = $Get(^||Contrast.Request("cid"))
	If ##class(Contrast.Workspace).CookieVisitor(.visitorId, .state) && (state = "active") && '##class(Contrast.Workspace).Gone("v-"_visitorId_"-friday") {
		Set sc = ##class(Contrast.Workspace).VisitorWorkspace(visitorId, "friday", cid, .workspaceId)
		If $$$ISOK(sc) Quit ..Created(workspaceId)
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
		If code '= "workspace_expired" Quit ##class(Contrast.API.Errors).Send(code, details, message)
	}
	Set sc = ##class(Contrast.Workspace).IssueVisitor(##class(Contrast.API.Client).Address(), cid, .visitorId, .token, .planId)
	If token '= "" Do ..SetCookie(token)
	If $$$ISERR(sc) {
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
		Quit ##class(Contrast.API.Errors).Send(code, details, message)
	}
	Set sc = ..Created("v-"_visitorId_"-friday", 1)
	// Only a visit answered 201 is counted: a new workspace with no context yet is answered 503 and not counted.
	If $$$ISOK(sc) && ($Piece(%response.Status, " ") = "201") Do ##class(Contrast.Workspace).AddCount("visits")
	Quit sc
}

/// Sets the visitor's cookie: <code>contrast_visitor</code> holding <var>token</var>, for the application's paths
/// only, kept seven days by the browser, out of reach of scripts, sent with this site's own requests only, and over
/// HTTPS only, since the cookie is set on the demo alone.
ClassMethod SetCookie(token As %String) [ Private ]
{
	Do ##class(Contrast.API.Errors).Put("Set-Cookie", "contrast_visitor="_token_"; Path=/contrast/; Max-Age=604800; HttpOnly; SameSite=Strict"_$Select(##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1": "; Secure", 1: ""))
}

/// Answers with the context of workspace <var>workspaceId</var>: <code>200</code> when it existed already,
/// <code>201</code> when <var>created</var> is 1.
ClassMethod Created(workspaceId As %String, created As %Boolean = 0) As %Status [ Private ]
{
	Set context = ##class(Contrast.Workspace).Context(workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	If created Set %response.Status = "201 Created"
	Set answer = {}
	Do answer.%Set("created", ''created, "boolean")
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
	If $IsObject(row) && (row.visitorId '= "") {
		Do answer.%Set("visitorId", row.visitorId)
	} Else {
		Do answer.%Set("visitorId", "", "null")
	}
	Do answer.%Set("context", context)
	Write answer.%ToJSON()
	Quit $$$OK
}

/// <code>GET /workspace</code>: the workspace's <code>context</code> and what the page shows beside the board. It
/// takes the parameter <code>scenario</code> only, and writes nothing.
/// <p>While the workspace's current plan has no row yet (its first plan still being written) it answers <code>503
/// workspace_busy</code>, which the page asks again, and never a server error.</p>
/// <p>The answer is workspace data: <code>private, no-cache</code> with the entity tag of <method>Tag</method>, and a
/// request whose <code>If-None-Match</code> holds that tag is answered <code>304</code> with no body. Its fields are
/// those of <method>Info</method>.</p>
ClassMethod getWorkspace() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	// A current plan with no row yet is a plan still being written: the read is busy for that moment, never a fault.
	If context.%GetTypeOf("planRevision") = "null" Quit ##class(Contrast.API.Errors).Send("workspace_busy")
	// The switches, the model's mode, humidity and the links change while the plan stands, so the tag is made from
	// the whole body and a 304 is answered only once the body is worked out.
	Set info = ..Info(ws.workspaceId, context)
	Set tag = ..Tag(context, info)
	Do ..Cached(tag)
	If ##class(Contrast.API.Health).Matches($Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH")), tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Write info.%ToJSON()
	Quit $$$OK
}

/// The entity tag of the body <var>info</var>: the plan's id and revision of <var>context</var> followed by a short
/// digest of every other member of the body, as the shortage reads make theirs
/// (<method>Contrast.API.Shortages.Tag</method>), so a change of any part answers the new body.
ClassMethod Tag(context As %DynamicObject, info As %DynamicObject) As %String
{
	Set rest = {}, iter = info.%GetIterator()
	While iter.%GetNext(.name, .value) {
		If name = "context" Continue
		Set type = info.%GetTypeOf(name)
		If $ListFind($ListBuild("null", "boolean", "number", "string"), type) {
			Do rest.%Set(name, value, type)
		} Else {
			Do rest.%Set(name, value)
		}
	}
	Quit ##class(Contrast.API.Shortages).Tag(context, rest)
}

/// <code>POST /workspace/reset</code>: starts the workspace's next generation and answers <code>200 {context,
/// previousGeneration, cleanupOperation}</code> (<method>Contrast.Workspace.Reset</method>). It needs an
/// <code>Idempotency-Key</code>, takes the parameter <code>scenario</code> only and no body or the empty object. The
/// key is looked up before the generation is judged, so the same reset sent again replays its answer, also when it
/// still carries the generation it ended; any other request of an ended generation is refused as
/// <code>409 generation_ended</code>. A refusal is sent once the lock is released and is never stored for the key.
ClassMethod resetWorkspace() As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	Set iter = body.%GetIterator()
	If iter.%GetNext(.name) Do ..BadBody(name, "unknown") Quit $$$OK
	Set sc = ##class(Contrast.Workspace).Reset(ws, body, .answer, .answered)
	If $$$ISERR(sc) {
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details)
		Quit ##class(Contrast.API.Errors).Send(code, details)
	}
	If answered Quit $$$OK
	Write answer.%ToJSON()
	Quit $$$OK
}

/// <code>POST /plan/refresh</code>: plans the workspace again on its current rows and publishes the plan when its
/// digest differs from the current plan's. It takes no idempotency key, since a repeat only calculates again, the
/// parameter <code>scenario</code> only, and no body or the empty object; it needs the readiness checks
/// <code>data</code> and <code>python</code> only, so a change made in the product since the plan never stops it.
/// <p>A refresh holds the workspace lock from its start to its publication, so the lock is what shows that it is
/// alive. A request that cannot get the lock while a refresh of the workspace's current generation is running answers
/// <code>202 {operation, context}</code> with that operation and its <code>Location</code>, and ends nothing; with
/// none running it answers <code>503 workspace_busy</code>.</p>
/// <p>Before the lock, one calculation at a time for the workspace (<method>Contrast.Workspace.Computing</method>):
/// while a refresh or a preview of a release or of a receipt is being worked out, a refresh does not wait to run again
/// behind it. It answers at once: <code>202</code> as above when a refresh of the current generation is running, else
/// <code>503 workspace_busy</code> with a sentence that says an earlier request is still being worked out.</p>
/// <p>A request that gets the lock first ends, as failed, every refresh of the workspace still marked running (its
/// owner has died: <method>EndInterrupted</method>). Then: <code>409 generation_ended</code> when the generation read
/// under the lock is not the request's; the refresh's operation, <code>running</code>, committed at once so a second
/// request sees it; the plan; and in one transaction, with the operation and the generation read again, the
/// publication (skipped when the plan is unchanged) and the operation <code>succeeded</code>:
/// <code>200 {published, previousPlanId, operationId, context}</code>. A generation that has moved meanwhile answers
/// <code>409 generation_ended</code>, and an error of the plan or of its publication is answered with its code; in
/// both cases nothing is published and the operation is failed. The lock is released on every path. No deadline is
/// sent: while its owner holds the lock a refresh is alive however long it takes.</p>
ClassMethod refreshPlan() As %Status
{
	// Readiness is answered before the generation, as on the other guarded routes: the guard checks the generation.
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	Set iter = body.%GetIterator()
	If iter.%GetNext(.name) Do ..BadBody(name, "unknown") Quit $$$OK
	If '##class(Contrast.Workspace).Guard("data,python", ws) Quit $$$OK
	Set workspaceId = ws.workspaceId, cid = $Get(^||Contrast.Request("cid"))
	If '##class(Contrast.Workspace).Computing(workspaceId) {
		Set row = ..RunningRefresh(workspaceId)
		If '$IsObject(row) Quit ##class(Contrast.Workspace).SendComputing()
		Quit ..Running(workspaceId, row)
	}
	If '##class(Contrast.Workspace).Lock(workspaceId, .generation) {
		Do ##class(Contrast.Workspace).Computed(workspaceId)
		Set row = ..RunningRefresh(workspaceId)
		If '$IsObject(row) Quit ##class(Contrast.API.Errors).Send("workspace_busy")
		Quit ..Running(workspaceId, row)
	}
	Set level = $TLevel, answer = "", code = "", details = "", operationId = ""
	Try {
		Set answer = ..Refresh(ws, generation, cid, .operationId, .code, .details)
	} Catch ex {
		While $TLevel > level { TRollback 1 }
		Do ##class(Contrast.Log).Write("error", "server_error", "the plan refresh raised "_ex.Name_" at "_ex.Location)
		Set answer = "", code = "server_error", details = ""
		If operationId '= "" {
			Try {
				Do ..EndRefresh(workspaceId, generation, operationId, "server_error")
			} Catch {
				Do ##class(Contrast.Log).Write("error", "server_error", "the plan refresh "_operationId_" could not be ended as failed")
			}
		}
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Do ##class(Contrast.Workspace).Computed(workspaceId)
	If code '= "" Quit ##class(Contrast.API.Errors).Send(code, details)
	Write answer.%ToJSON()
	Quit $$$OK
}

/// Answers <code>202 {operation, context}</code> for the refresh <var>row</var> of workspace <var>workspaceId</var>
/// that is running, with its <code>Location</code>; <code>503 not_ready</code> when the workspace has no context.
ClassMethod Running(workspaceId As %String, row As Contrast.Data.Operation) As %Status [ Private ]
{
	Set context = ##class(Contrast.Workspace).Context(workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set answer = {}
	Do answer.%Set("operation", ..View(row))
	Do answer.%Set("context", context)
	Set %response.Status = "202 "_##class(Contrast.API.Errors).Reason(202)
	Do ##class(Contrast.API.Errors).Put("Location", "/contrast/api/v1/operations/"_row.id)
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The refresh under the workspace lock, taken with <var>generation</var> read under it. Returns the
/// <code>200</code> body once the operation has succeeded and is committed. Returns "" with the error's
/// <var>code</var> and <var>details</var> otherwise, the operation (if it was written) failed. <var>operationId</var>
/// is the refresh's operation from the moment it is written.
ClassMethod Refresh(ws As %DynamicObject, generation As %Integer, cid As %String, Output operationId As %String, Output code As %String, Output details As %DynamicObject) As %DynamicObject [ Private ]
{
	Set operationId = "", code = "", details = "", workspaceId = ws.workspaceId
	$$$ThrowOnError(..EndInterrupted(workspaceId))
	If generation '= ws.generation {
		Set code = "generation_ended", details = {"currentGeneration": (+generation)}
		Quit ""
	}
	Set context = ##class(Contrast.Workspace).Context(workspaceId)
	If '$IsObject(context) {
		Set code = "not_ready", details = {"failedChecks": ["plan"]}
		Quit ""
	}
	If (context.state = "expired") || (context.state = "purged") {
		Set code = "workspace_expired"
		Quit ""
	}
	// Written and committed before the plan is made, so a request that cannot get the lock meanwhile finds it.
	$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "plan_refresh", "workspace", workspaceId, "running", cid))

	Set sc = ##class(Contrast.Engine).Plan(workspaceId, generation, cid, .plan, .durationMs, .input)
	If $$$ISERR(sc) {
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details)
		$$$ThrowOnError(..EndRefresh(workspaceId, generation, operationId, "server_error"))
		Quit ""
	}
	TStart
	// Neither can change while the lock is held; both are read again all the same before anything is published.
	Set state = ..Column("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", workspaceId, operationId)
	Set now = ..Column("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If now '= generation {
		TRollback 1
		$$$ThrowOnError(..EndRefresh(workspaceId, generation, operationId, "generation_ended"))
		Set code = "generation_ended", details = {"currentGeneration": (+now)}
		Quit ""
	}
	If state '= "running" {
		TRollback 1
		Do ##class(Contrast.Log).Write("error", "server_error", "the plan refresh "_operationId_" was "_state_" before its publication", cid, workspaceId, generation)
		Set code = "server_error"
		Quit ""
	}
	Set previous = ..Column("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	Set sc = ##class(Contrast.Engine).Publish(plan, workspaceId, generation, cid, 1, .planId, durationMs, input, "refresh")
	If $$$ISERR(sc) {
		TRollback 1
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details)
		$$$ThrowOnError(..EndRefresh(workspaceId, generation, operationId, "server_error"))
		Quit ""
	}
	Set result = {}
	Do result.%Set("published", planId '= "", "boolean")
	Do result.%Set("previousPlanId", $Select(planId '= "": previous, 1: ""), $Select(planId '= "": "string", 1: "null"))
	$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "plan_refresh", "workspace", workspaceId, "succeeded", cid, result))
	TCommit
	Set answer = {}
	Do answer.%Set("published", result.published, "boolean")
	Do answer.%Set("previousPlanId", result.previousPlanId, result.%GetTypeOf("previousPlanId"))
	Do answer.%Set("operationId", operationId)
	Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
	Quit answer
}

/// Ends every refresh of workspace <var>workspaceId</var>, in any generation, that is still marked running: called
/// only by the holder of the workspace lock, who would be its owner, so its owner has died. Each is failed with
/// <code>server_error</code> in a transaction of its own, after its state is read again, and one warning line
/// <code>refresh_interrupted</code> names it.
ClassMethod EndInterrupted(workspaceId As %String) As %Status
{
	Set sc = $$$OK, ids = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, generation FROM Contrast_Data.Operation WHERE workspaceId = ? AND kind = 'plan_refresh' AND state = 'running' ORDER BY createdAt, id", workspaceId)
	If rs.%SQLCODE < 0 Quit ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message).AsStatus()
	While rs.%Next() { Set ids = ids_$ListBuild($ListBuild(rs.%Get("id"), rs.%Get("generation"))) }
	For i = 1:1:$ListLength(ids) {
		Set id = $ListGet($ListGet(ids, i), 1), generation = $ListGet($ListGet(ids, i), 2)
		Set sc = ..EndRefresh(workspaceId, generation, id, "server_error", .ended)
		If $$$ISERR(sc) Quit
		If ended Do ##class(Contrast.Log).Write("warn", "refresh_interrupted", id_" interrupted", , workspaceId, generation)
	}
	Quit sc
}

/// Fails the refresh <var>operationId</var> of <var>workspaceId</var> in <var>generation</var> with
/// <var>errorCode</var>, in a transaction of its own, when it is still running once read again; <var>ended</var>
/// says whether it did. The caller holds the workspace lock.
ClassMethod EndRefresh(workspaceId As %String, generation As %Integer, operationId As %String, errorCode As %String, Output ended As %Boolean) As %Status [ Private ]
{
	Set ended = 0, sc = $$$OK, level = $TLevel
	Try {
		TStart
		If ..Column("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", workspaceId, operationId) = "running" {
			Set sc = ##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "plan_refresh", "workspace", workspaceId, "failed", "", "", errorCode)
			Set ended = $$$ISOK(sc)
		}
		If $$$ISOK(sc) {
			TCommit
		}
	} Catch ex {
		Set sc = ex.AsStatus(), ended = 0
	}
	If $$$ISERR(sc) {
		Set ended = 0
		While $TLevel > level { TRollback 1 }
	}
	Quit sc
}

/// The newest refresh of the current generation of workspace <var>workspaceId</var> that is marked running, as its
/// row, or "" when there is none.
ClassMethod RunningRefresh(workspaceId As %String) As Contrast.Data.Operation [ Private ]
{
	Set generation = ..Column("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If generation = "" Quit ""
	Set id = ..Column("SELECT TOP 1 id FROM Contrast_Data.Operation WHERE workspaceId = ? AND generation = ? AND kind = 'plan_refresh' AND state = 'running' ORDER BY createdAt DESC, id DESC", workspaceId, generation)
	If id = "" Quit ""
	Quit ##class(Contrast.Data.Operation).KeyIdxOpen(workspaceId, id)
}

/// The first column of the first row of <var>sql</var> with its arguments, or "" when there is no row.
ClassMethod Column(sql As %String, args...) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// <code>GET /operations/{operationId}</code>: one operation of the caller's workspace, which the page follows after a
/// <code>202</code> until it has <code>succeeded</code> or <code>failed</code>. It takes the parameter
/// <code>scenario</code> only, writes nothing, and is never cached (<code>no-store</code>, no entity tag).
/// <p>Answers <code>200 {"operation", "context"}</code>; <code>409 generation_ended</code> for an operation of this
/// workspace written before its last reset; <code>404 not_found</code> for an id that is not of the form
/// <code>op-&lt;generation&gt;-&lt;n&gt;</code>, that names no row of this workspace, or that belongs to another
/// workspace.</p>
/// <p>An operation about a decision issue (an analysis, a decision) is shown as the shortage logic shows it, with the
/// issue's state as its step and its deadline. A packing operation (an approval's, a start's, a packing task sent
/// again) is shown as the release logic shows it, with the state of the packing hand-off it waits on as its step. A
/// plan refresh or a reset is shown from its row (<method>View</method>), with no step and no deadline. A refresh
/// still marked running is answered as it stands: a read never ends an operation. Once it has ended the page is told
/// to poll no more.</p>
ClassMethod getOperation(operationId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	Set unknown = "No operation by that name in this workspace."
	If '$Match(operationId, "op-[0-9]{1,12}-[0-9]{1,12}") Quit ##class(Contrast.API.Errors).Send("not_found", , unknown)
	Set row = ##class(Contrast.Data.Operation).KeyIdxOpen(ws.workspaceId, operationId)
	If '$IsObject(row) Quit ##class(Contrast.API.Errors).Send("not_found", , unknown)
	If row.generation '= ws.generation {
		Quit ##class(Contrast.API.Errors).Send("generation_ended", {"currentGeneration": (ws.generation)})
	}
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})

	If row.objectType = "decision_issue" {
		Set view = ##class(Contrast.Shortage).OperationView(ws.workspaceId, row.id)
	} ElseIf row.kind = "handoff" {
		Set view = ##class(Contrast.Release).OperationView(ws.workspaceId, row.id)
	} Else {
		Set view = ..View(row)
	}
	If '$IsObject(view) Quit ##class(Contrast.API.Errors).Send("not_found", , unknown)
	If (view.state = "succeeded") || (view.state = "failed") Do view.%Set("pollAfterSeconds", 0, "number")
	Set answer = {}
	Do answer.%Set("operation", view)
	Do answer.%Set("context", context)
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The view of an operation that waits on no hand-off and no decision issue (a plan refresh, a reset), from its row
/// <var>row</var>, as <method>Contrast.Workspace.OperationView</method> gives it: a null step and a null deadline,
/// since none is enforced for either, and one second to the next poll until it has ended.
ClassMethod View(row As Contrast.Data.Operation) As %DynamicObject [ Private ]
{
	Quit ##class(Contrast.Workspace).OperationView(row)
}

/// <code>GET /audit</code>: the record of the caller's workspace in its current generation, newest first (by the time
/// recorded, then by the audit id's number), a page at a time. It takes <code>scenario</code>, <code>type</code> (one
/// audit event type), <code>subject</code> (the id of the object an event is about: one of ours or the product's;
/// the workspace's own id also finds the events that name no object), <code>limit</code> (1 to 200, default 50) and
/// <code>cursor</code>, the <code>nextCursor</code> of the page before. It writes nothing. A filter that matches
/// nothing is answered with an empty list. Only this workspace's rows are ever read.
/// <p>Each item is <code>{auditId, type, at, planningDate, actor, subject, summary, correlationId}</code>: the subject
/// is the object the event names, or the workspace itself for an event that names none, and the summary holds only
/// the ids and whole numbers the event recorded: a member named as an id whose value has an id's form, or a whole
/// number. Codes, dates, flags and any text a caller gave stay on the row. <code>page.total</code> counts every
/// event that matches the filters. The total and the page come from one read of committed rows, so they agree, and an
/// event whose transaction has not ended is in neither.</p>
/// <p>A parameter that is not valid answers <code>400 bad_request</code> naming it; so does a cursor that is not well
/// formed, or that was made for another workspace, generation or filter. A cursor only says where its page starts, in
/// the caller's own list. The answer is workspace data, <code>private, no-cache</code>; its entity
/// tag covers the items too, since an event can be recorded without a new plan or revision, and a matching
/// <code>If-None-Match</code> is answered <code>304</code> with no body.</p>
ClassMethod listAudit() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario,type,subject,limit,cursor") Quit $$$OK
	Set type = $Get(%request.Data("type", 1)), subject = $Get(%request.Data("subject", 1))
	Set limit = $Get(%request.Data("limit", 1), 50), cursor = $Get(%request.Data("cursor", 1))
	If $Data(%request.Data("type", 1)) {
		If type = "" Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "type", "reason": "malformed"})
		If ($Length(type) > 24) || $$$ISERR(##class(Contrast.Data.AuditEvent).typeIsValid(type)) Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "type", "reason": "out_of_range"})
	}
	If $Data(%request.Data("subject", 1)) {
		If subject = "" Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "subject", "reason": "malformed"})
		If $Length(subject) > 128 Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "subject", "reason": "out_of_range"})
	}
	If '$Match(limit, "[0-9]{1,6}") Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "limit", "reason": "malformed"})
	Set limit = +limit
	If (limit < 1) || (limit > 200) Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "limit", "reason": "out_of_range"})
	// A cursor is base64url of "<workspace>.<generation>.<filter>.<time>.<n>": a digest of the type and subject it was
	// minted under, and the time (digits only) and audit id number of the last item of the page before, which the next
	// page starts after.
	Set filter = $ZHex($ZCRC($ZConvert(type_$Char(0)_subject, "O", "UTF8"), 7)), before = "", afterAt = ""
	If $Data(%request.Data("cursor", 1)) {
		Set text = $Translate(cursor, "-_", "+/")
		Set text = text_$Extract("===", 1, (4 - ($Length(text) # 4)) # 4)
		Try {
			Set plain = $ZConvert($System.Encryption.Base64Decode(text), "I", "UTF8")
		} Catch {
			Set plain = ""
		}
		Set pieces = $Length(plain, "."), before = $Piece(plain, ".", pieces), stamp = $Piece(plain, ".", pieces - 1)
		If (pieces < 5) || ($Piece(plain, ".", 1, pieces - 4) '= ws.workspaceId) || ($Piece(plain, ".", pieces - 3) '= ws.generation) || ($Piece(plain, ".", pieces - 2) '= filter) || '$Match(stamp, "[0-9]{14}") || '$Match(before, "[1-9][0-9]{0,17}") Set before = ""
		If before '= "" {
			Set afterAt = $Extract(stamp, 1, 4)_"-"_$Extract(stamp, 5, 6)_"-"_$Extract(stamp, 7, 8)_" "_$Extract(stamp, 9, 10)_":"_$Extract(stamp, 11, 12)_":"_$Extract(stamp, 13, 14)
			If $ZDateTimeH(afterAt, 3, 1, , , , , , , "") = "" Set before = ""
		}
		If (before '= "") && ($Translate($System.Encryption.Base64Encode($ZConvert(plain, "O", "UTF8"), 1), "+/=", "-_") '= cursor) Set before = ""
		If before = "" Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "cursor", "reason": "malformed"})
	}
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})

	// One read of the committed rows that match the filters gives both the total and the page, so the two always agree,
	// and an event of a transaction still open, which may yet be rolled back, is in neither.
	Set where = "workspaceId = ? AND generation = ?", args = 2, args(1) = ws.workspaceId, args(2) = ws.generation
	If type '= "" Set where = where_" AND type = ?", args = args + 1, args(args) = type
	If subject = ws.workspaceId {
		// The list shows an event that names no object as about the workspace, so the workspace's id finds it too.
		Set where = where_" AND (objectId = ? OR (objectType IS NULL AND objectId IS NULL))", args = args + 1, args(args) = subject
	} ElseIf subject '= "" {
		Set where = where_" AND objectId = ?", args = args + 1, args(args) = subject
	}
	Set sql = "SELECT id, seq, type, ""at"", %ODBCOUT(planningDate) AS planned, actor, objectType, objectId, detail, correlationId FROM Contrast_Data.AuditEvent WHERE "_where_" ORDER BY ""at"" DESC, seq DESC"
	Set after = $Translate(afterAt, "- :"), items = [], last = "", lastAt = "", more = 0, total = 0
	Set isolation = $System.SQL.Util.GetOption("IsolationMode")
	Do $System.SQL.Util.SetOption("IsolationMode", 1)
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		While rs.%Next() {
			Set total = total + 1
			Set at = $Translate($Extract(rs.%GetData(4), 1, 19), "- :")
			// The page starts after the cursor's last item, in the list's order: an earlier time, or the same with a lower n.
			If (before '= "") && '((at < after) || ((at = after) && (rs.%Get("seq") < before))) Continue
			If items.%Size() = limit Set more = 1 Continue
			Do items.%Push(..AuditItem(rs, ws.workspaceId))
			Set last = rs.%Get("seq"), lastAt = at
		}
	} Catch ex {
		Do $System.SQL.Util.SetOption("IsolationMode", isolation)
		Throw ex
	}
	Do $System.SQL.Util.SetOption("IsolationMode", isolation)
	Set page = {}
	Do page.%Set("limit", limit, "number")
	If more {
		Set next = $Translate($System.Encryption.Base64Encode($ZConvert(ws.workspaceId_"."_ws.generation_"."_filter_"."_lastAt_"."_last, "O", "UTF8"), 1), "+/=", "-_")
		Do page.%Set("nextCursor", next)
	} Else {
		Do page.%Set("nextCursor", "", "null")
	}
	Do page.%Set("total", total, "number")
	Set data = {}
	Do data.%Set("items", items)
	Do data.%Set("page", page)
	Set tag = ##class(Contrast.API.Shortages).Tag(context, data)
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-cache")
	Do ##class(Contrast.API.Errors).Put("ETag", tag)
	If ##class(Contrast.API.Health).Matches($Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH")), tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Set answer = {}
	Do answer.%Set("context", context)
	Do answer.%Set("items", items)
	Do answer.%Set("page", page)
	Write answer.%ToJSON()
	Quit $$$OK
}

/// One item of the audit list from the current row of <var>rs</var>, the event of workspace
/// <var>workspaceId</var>.
ClassMethod AuditItem(rs As %SQL.StatementResult, workspaceId As %String) As %DynamicObject [ Private ]
{
	Set item = {"auditId": (rs.%Get("id")), "type": (rs.%Get("type"))}
	Do item.%Set("at", $Translate($Extract(rs.%GetData(4), 1, 19), " ", "T")_"Z")
	Do item.%Set("planningDate", rs.%Get("planned"))
	Do item.%Set("actor", rs.%Get("actor"))
	If rs.%Get("objectType") = "" {
		Do item.%Set("subject", {"type": "workspace", "id": (workspaceId)})
	} Else {
		Do item.%Set("subject", {"type": (rs.%Get("objectType")), "id": (rs.%Get("objectId"))})
	}
	// Only ids and whole numbers reach the summary: a string only when its member is named as an id and it has an id's
	// form, so a reason or a note a caller typed, a code or a date stays on the row.
	Set summary = {}, detail = ##class(%DynamicObject).%FromJSON(rs.%Get("detail")), iter = detail.%GetIterator()
	While iter.%GetNext(.name, .value) {
		Set kind = detail.%GetTypeOf(name)
		If (kind = "string") && $Match(name, "id|[a-z][A-Za-z0-9]*Id([A-Z][A-Za-z0-9]*)?") && $Match(value, "[A-Za-z0-9][A-Za-z0-9._:-]{0,63}") {
			Do summary.%Set(name, value)
		} ElseIf (kind = "number") && (value = (value \ 1)) {
			Do summary.%Set(name, value, "number")
		}
	}
	Do item.%Set("summary", summary)
	Do item.%Set("correlationId", rs.%Get("correlationId"))
	Quit item
}

/// Sets the caching headers of workspace data with the entity tag <var>tag</var>.
ClassMethod Cached(tag As %String) [ Private ]
{
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-cache")
	Do ##class(Contrast.API.Errors).Put("ETag", tag)
}

/// The body of <code>GET /workspace</code> for the workspace <var>workspaceId</var>, whose <var>context</var> is
/// given. It reads and writes nothing else than it names:
/// <ul>
/// <li><code>mode</code>: <code>demo</code> when <code>CONTRAST_DEMO</code> is 1, else <code>local</code>;
/// <code>scenarios</code>: <code>CONTRAST_SCENARIOS</code> in its order;</li>
/// <li><code>rules</code>: the workspace's rule settings, the stock window's boundary of its current plan, and the
/// engine version the installation recorded in <code>^Contrast.Config("engineVersion")</code>;</li>
/// <li><code>ai</code>: the AI mode in force for this workspace and its reason
/// (<method>Contrast.AI.Proposal:EffectiveMode</method>), and the workspace's preference;</li>
/// <li><code>humidity</code>: null until the weather service has reported once, so the header shows nothing for it;
/// after that the humidity status of <method>Contrast.Weather.Status.Read</method>;</li>
/// <li><code>switches</code>: each fallback switch away from its default, as check <code>mode</code> lists them, with
/// its value;</li>
/// <li><code>simulatedEvents</code>: the simulated receipts of the workspace's current generation, none on
/// Friday;</li>
/// <li><code>startOrderId</code>: <code>CONTRAST_START_ORDER</code>; <code>links</code>: the lot API example and, on
/// a local install, the warehouse dashboard once it answers (<method>DashboardAnswers</method>) and the product's
/// worklist (<method>Worklist</method>), each null otherwise and on the demo;</li>
/// <li><code>dashboardSignIn</code>: on a local install whose dashboard is linked, the user name and password of the
/// dashboard's read-only account <code>contrast_viewer</code> (<method>Contrast.Stage.Code:ViewerPassword</method>);
/// left out when the password cannot be read, and always on the demo;</li>
/// <li><code>worklistSignIn</code>: on a local install whose worklist is linked, the user name and password of the
/// worklist's own account <code>contrast_worklist</code>, which lists the open tasks and nothing more
/// (<method>Contrast.Stage.Code:WorklistPassword</method>); left out when the password cannot be read, and always on the
/// demo;</li>
/// <li><code>limits</code>: a visitor workspace's issues raised and allowed, null for any other;
/// <code>notices</code>: the ids of the sentences always on screen;</li>
/// <li><code>parts</code>: the ingredients of the supplied data, each with its name (<method>Parts</method>).</li>
/// </ul>
ClassMethod Info(workspaceId As %String, context As %DynamicObject) As %DynamicObject
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
	If '$IsObject(row) $$$ThrowStatus($$$ERROR($$$GeneralError, "workspace "_workspaceId_" has no row"))
	Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	Set info = {}
	Do info.%Set("context", context)
	Do info.%Set("mode", $Select(demo: "demo", 1: "local"))
	Set scenarios = [], listed = $Translate(##class(Contrast.Setup).Setting("CONTRAST_SCENARIOS"), " ")
	For i = 1:1:$Length(listed, ",") {
		Set one = $Piece(listed, ",", i)
		If one '= "" Do scenarios.%Push(one)
	}
	Do info.%Set("scenarios", scenarios)
	Do info.%Set("rules", ..Rules(row))

	// The AI mode in force for this workspace: the installation's switch, then the provider and its key, then the
	// workspace's own preference, the budget and the price, in that order.
	Do ##class(Contrast.Health).ReadyMode(.detail, .figures, .mode)
	Set ai = {}
	Do ai.%Set("effectiveMode", ##class(Contrast.AI.Proposal).EffectiveMode(workspaceId, .fallbackReason))
	If fallbackReason = "" {
		Do ai.%Set("fallbackReason", "", "null")
	} Else {
		Do ai.%Set("fallbackReason", fallbackReason)
	}
	Do ai.%Set("preference", row.aiPreference)
	Do info.%Set("ai", ai)
	Set h = ##class(Contrast.Weather.Status).Header(workspaceId)  If h = "" { Do info.%Set("humidity", "", "null") } Else { Do info.%Set("humidity", h) }
	Set switches = [], iter = mode.changedSwitches.%GetIterator()
	While iter.%GetNext(, .name) {
		Do switches.%Push({"name": (name), "value": (##class(Contrast.Setup).Setting(name))})
	}
	Do info.%Set("switches", switches)
	Do info.%Set("simulatedEvents", ..SimulatedEvents(row.id, row.generation))
	Do info.%Set("startOrderId", ##class(Contrast.Setup).Setting("CONTRAST_START_ORDER"))
	Set links = {"lotApiExample": (..#LOTAPIEXAMPLE)}
	Set dashboard = $Select(demo: "", ..DashboardAnswers(##class(Contrast.Health).Stored(1)): ##class(Contrast.Stage.Code).#BIAPP_..#DASHBOARDPAGE, 1: "")
	Do links.%Set("biDashboard", dashboard, $Select(dashboard = "": "null", 1: "string"))
	// A visitor of the demo has no sign-in to the product, so the worklist is linked on a local install only.
	Set worklist = $Select(demo: "", 1: ..Worklist())
	Do links.%Set("worklist", worklist, $Select(worklist = "": "null", 1: "string"))
	Do info.%Set("links", links)
	// On a local install the board needs no sign-in, so the dashboard's read-only account is shown beside its link and
	// the dashboard is one press away. The demo never carries the field: its visitors have no sign-in to the product.
	If 'demo && (dashboard '= "") {
		Set password = ##class(Contrast.Stage.Code).ViewerPassword()
		If password '= "" Do info.%Set("dashboardSignIn", {"userName": "contrast_viewer", "password": (password)})
	}
	// The same for the product's worklist: its own user, limited to the worklist, so the administrator's password is
	// not needed to see the tasks listed. Never on the demo, which links no worklist.
	If 'demo && (worklist '= "") {
		Set password = ##class(Contrast.Stage.Code).WorklistPassword()
		If password '= "" Do info.%Set("worklistSignIn", {"userName": "contrast_worklist", "password": (password)})
	}
	If row.kind = "visitor" {
		Set limits = {}
		Do limits.%Set("issuesUsed", +row.issuesRaised, "number")
		Do limits.%Set("issuesAllowed", +##class(Contrast.Setup).Setting("CONTRAST_MAX_ISSUES_PER_WORKSPACE"), "number")
		Do info.%Set("limits", limits)
	} Else {
		Do info.%Set("limits", "", "null")
	}
	Set notices = []
	For i = 1:1:$Length(..#NOTICES, ",") {
		Set id = $Piece(..#NOTICES, ",", i)
		If (id = "friday_snapshot") && (row.scenario '= "friday") Continue
		Do notices.%Push(id)
	}
	Do info.%Set("notices", notices)
	Do info.%Set("parts", ..Parts())
	Quit info
}

/// The ingredients of the supplied data, <code>[{partId, partName}]</code> by part id: every product the catalogue
/// holds as a part, with its id and name, as the engine's input names them.
ClassMethod Parts() As %DynamicArray [ Private ]
{
	Set parts = []
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, name FROM SC_Data.Product WHERE type = 'Part' ORDER BY uid")
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() {
		If (rs.%GetData(1) = "") || (rs.%GetData(2) = "") Continue
		Do parts.%Push({"partId": (rs.%GetData(1)), "partName": (rs.%GetData(2))})
	}
	Quit parts
}

/// Whether the dashboard answers, as the readiness answer <var>answer</var> says: its check <code>bi</code> passed.
/// The route reads the last stored answer, however old, and never runs the check itself, which may take seconds; with
/// no stored answer, or one whose check <code>bi</code> did not pass, the page draws no dashboard link.
ClassMethod DashboardAnswers(answer As %DynamicObject) As %Boolean
{
	If '$IsObject(answer) || (answer.%GetTypeOf("checks") '= "array") Quit 0
	Set passed = 0, iter = answer.checks.%GetIterator()
	While iter.%GetNext(, .check) {
		If $IsObject(check) && (check.id = "bi") Set passed = (check.state = "pass") Quit
	}
	Quit passed
}

/// The product's worklist page in this namespace's web application, where its decision and packing tasks wait:
/// for example <code>/csp/sc/EnsPortal.WFWorklist.zen?$NAMESPACE=SC</code>. "" when the namespace has no web
/// application.
ClassMethod Worklist() As %String
{
	Set app = $System.CSP.GetDefaultApp($Namespace)
	If app = "" Quit ""
	Quit app_"/"_..#WORKLISTPAGE_"?$NAMESPACE="_$Namespace
}

/// The rules in force of the workspace row <var>row</var>. The boundary is the stock window's of its current plan,
/// as the plan's summary holds it.
ClassMethod Rules(row As Contrast.Data.Workspace) As %DynamicObject [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT summary FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", row.id, row.currentPlanId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	If 'rs.%Next() $$$ThrowStatus($$$ERROR($$$GeneralError, "the current plan "_row.currentPlanId_" of "_row.id_" has no row"))
	Set stock = {}.%FromJSON(rs.%Get("summary")).stock
	Set boundary = $Select($IsObject(stock): stock.boundaryDate, 1: "")
	If boundary = "" $$$ThrowStatus($$$ERROR($$$GeneralError, "the summary of plan "_row.currentPlanId_" holds no stock window boundary"))
	Set version = $Get(^Contrast.Config("engineVersion"))
	If version = "" $$$ThrowStatus($$$ERROR($$$GeneralError, "the installation recorded no engine version"))
	Set rules = {}
	Do rules.%Set("priorityRule", row.priorityRule)
	Do rules.%Set("shelfLifeDays", +row.shelfLifeDays, "number")
	Do rules.%Set("shelfLifeLastDay", ##class(Contrast.Stage.Workspace).LastDay(row.shelfLifeLastDay))
	Do rules.%Set("overdueBasis", row.overdueBasis)
	Do rules.%Set("timeZone", row.timeZone)
	Do rules.%Set("boundaryForPlanningDate", boundary)
	Do rules.%Set("engineVersion", version)
	Quit rules
}

/// The simulated receipts of workspace <var>workspaceId</var> in generation <var>generation</var>, oldest first, each
/// with its lines in part order.
ClassMethod SimulatedEvents(workspaceId As %String, generation As %Integer) As %DynamicArray [ Private ]
{
	Set events = []
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, kind, shipmentId, %ODBCOUT(receivedDate) AS received FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND kind = 'simulated' ORDER BY receivedDate, id", workspaceId, generation)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() {
		Set event = {"receiptId": (rs.id), "kind": (rs.kind), "shipmentId": (rs.shipmentId), "receivedDate": (rs.received)}
		Set lines = []
		Set ls = ##class(%SQL.Statement).%ExecDirect(, "SELECT partId, quantity, %ODBCOUT(expiryDate) AS expiry FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND receiptId = ? ORDER BY partId", workspaceId, rs.id)
		If ls.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(ls.%SQLCODE, ls.%Message)
		While ls.%Next() {
			Set line = {"partId": (ls.partId)}
			Do line.%Set("quantity", +ls.quantity, "number")
			Do line.%Set("expiryDate", ls.expiry)
			Do lines.%Push(line)
		}
		Do event.%Set("lines", lines)
		Do events.%Push(event)
	}
	Quit events
}

/// Whether every query parameter of the request is one of <var>names</var> (comma separated) and none is given
/// twice. Otherwise it has answered <code>400 bad_request</code> naming the first parameter that is not.
ClassMethod OnlyParameters(names As %String) As %Boolean [ Private ]
{
	Set name = "", known = $ListFromString(names)
	For {
		Set name = $Order(%request.Data(name))
		If name = "" Quit
		If '$ListFind(known, name) Quit
		If $Order(%request.Data(name, 1)) '= "" Quit
	}
	If name = "" Quit 1
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (name), "reason": ($Select($ListFind(known, name): "malformed", 1: "unknown"))})
	Quit 0
}

/// Whether the request has no body, or the empty JSON object as its body. Otherwise it has answered
/// <code>400 bad_request</code>: <code>Content-Type</code> when the body is not JSON in UTF-8, <code>body</code>
/// when it is not a JSON object, or the first field it names.
ClassMethod EmptyBody() As %Boolean [ Private ]
{
	Set text = "", content = %request.Content
	If $IsObject(content) {
		Do content.Rewind()
		While 'content.AtEnd { Set text = text_content.Read(32000) }
		Do content.Rewind()
	}
	If ($Length(text) = 0) && (+$Get(%request.CgiEnvs("CONTENT_LENGTH")) = 0) Quit 1
	Set header = $Get(%request.CgiEnvs("CONTENT_TYPE"))
	Set type = $ZConvert($ZStrip($Piece(header, ";", 1), "<>W"), "L")
	Set charset = $ZConvert($ZStrip($Piece($Piece($ZConvert(header, "L"), "charset=", 2), ";", 1), "<>W", """"), "L")
	If (type '= "application/json") || ((charset '= "") && (charset '= "utf-8")) Quit ..BadBody("Content-Type", "malformed")
	Try {
		Set body = ##class(%DynamicAbstractObject).%FromJSON($ZConvert(text, "I", "UTF8"))
	} Catch {
		Set body = ""
	}
	If '$IsObject(body) || ($ClassName(body) '= "%Library.DynamicObject") Quit ..BadBody("body", "malformed")
	Set iter = body.%GetIterator()
	If iter.%GetNext(.name) Quit ..BadBody(name, "unknown")
	Quit 1
}

/// Answers <code>400 bad_request</code> naming <var>field</var> and <var>reason</var>, and returns 0.
ClassMethod BadBody(field As %String, reason As %String) As %Boolean [ Private ]
{
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (field), "reason": (reason)})
	Quit 0
}

/// A request header, by its name as the API writes it (for example <code>X-Contrast-Request</code>).
ClassMethod Header(name As %String) As %String [ Private ]
{
	Quit $Get(%request.CgiEnvs("HTTP_"_$ZConvert($Translate(name, "-", "_"), "U")))
}

}
