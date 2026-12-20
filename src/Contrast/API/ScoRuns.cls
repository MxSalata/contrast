/// <p><b>In short.</b> Answers the two routes of a shortage's run in Supply Chain Orchestrator's Scenario Analysis:
/// <method>startScoRun</method> asks the product to try the deliveries the shortage view shows, and
/// <method>getLatestScoRun</method> reads the newest run back beside Contrast's own figures. Both answer the API's
/// <code>ScoRunAnswer</code>, built by <method>Contrast.SAM.Runs.Answer</method>.</p>
/// <code>POST /shortages/{episodeId}/sco-runs</code> and <code>GET /shortages/{episodeId}/sco-runs/latest</code> of
/// <code>/contrast/api/v1</code>.
/// <p>The start takes the idempotency key and goes as the shortage routes' changes go
/// (<class>Contrast.API.Shortages</class>): its own parameters and body, the stored answer of the key, the readiness
/// guard, whether runs are on, the workspace lock, and under it one transaction that checks the workspace, the episode
/// and its deliveries, takes from the limits and writes the run's row, then stores the <code>202</code> for the key. The
/// product is asked by a job started once the row is committed and the lock released, so the request never waits for
/// it. A refusal is never stored for the key.</p>
/// <p>The read holds no workspace lock. It reads the product at most every 2 seconds, for 2 seconds at most, and answers
/// <code>private, no-store</code>.</p>
Class Contrast.API.ScoRuns [ Abstract ]
{

/// The most shipments one run tries.
Parameter MAXSHIPMENTS = 2;

/// The longest text the shipments may make, joined by commas: a context value of the product holds 128 characters.
Parameter MAXJOINED = 128;

/// <code>POST /shortages/{episodeId}/sco-runs</code> (<code>startScoRun</code>): asks Supply Chain Orchestrator to try
/// the one or two deliveries named in <code>{"shipmentIds": [...]}</code>, in the order the shortage view shows them,
/// and answers <code>202</code> with the run as <method>getLatestScoRun</method> would give it now (state
/// <code>requested</code>, or <code>failed</code> when the job that asks the product could not start).
ClassMethod startScoRun(episodeId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	If '$Match(episodeId, "se-[0-9]+-PART[0-9]{3}-[0-9]+") Quit ..NoEpisode()
	If '..StartBody(body) Quit $$$OK
	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	If '##class(Contrast.Workspace).Guard("production", ws, 1) Quit $$$OK
	If '##class(Contrast.SAM.Runs).Enabled() Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["scenario_template"]})

	Set workspaceId = ws.workspaceId
	If '##class(Contrast.Workspace).Lock(workspaceId, .generation, .revision) Quit ##class(Contrast.API.Errors).Send("workspace_busy")
	Set level = $TLevel, answer = "", refusal = "", rowId = ""
	Try {
		Set answer = ..UnderLock(ws, generation, episodeId, body.shipmentIds, .refusal, .rowId)
	} Catch ex {
		While $TLevel > level { TRollback 1 }
		Do ##class(Contrast.Log).Write("error", "server_error", "the run route raised "_ex.Name_" at "_ex.Location)
		Set answer = "", refusal = ..Refusal("server_error")
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $IsObject(refusal) Quit ##class(Contrast.API.Errors).Send(refusal.code, refusal.details, refusal.message)
	If '$IsObject(answer) Quit $$$OK

	// The product is asked once the row is committed and the lock released; a job that cannot start fails the row now.
	If '##class(Contrast.SAM.Runs).Spawn(rowId) {
		Set sc = ##class(Contrast.SAM.Runs).Answer(ws, episodeId, .after)
		If $$$ISOK(sc) && $IsObject(after) Set answer = after
	}
	Set %response.Status = "202 "_##class(Contrast.API.Errors).Reason(202)
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-store")
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The work of the start under the workspace lock. Returns the <code>202</code> body once the run's row is committed
/// and the answer stored for the key, with the row's id in <var>rowId</var>. Returns "" otherwise: with
/// <var>refusal</var> (<code>code</code>, <code>details</code>, <code>message</code>) to send once the lock is released,
/// or with none when the stored answer of the key has been given back.
ClassMethod UnderLock(ws As %DynamicObject, generation As %Integer, episodeId As %String, shipmentIds As %DynamicArray, Output refusal As %DynamicObject, Output rowId As %String) As %DynamicObject [ Private ]
{
	Set refusal = "", rowId = ""
	// A double click: the first request has finished while this one waited for the lock.
	If '##class(Contrast.Workspace).Replay() Quit ""
	Set workspaceId = ws.workspaceId
	Set context = ##class(Contrast.Workspace).Context(workspaceId)
	If '$IsObject(context) {
		Set refusal = ..Refusal("not_ready", {"failedChecks": ["plan"]})
		Quit ""
	}
	If (context.state = "expired") || (context.state = "purged") {
		Set refusal = ..Refusal("workspace_expired")
		Quit ""
	}
	If generation '= ws.generation {
		Set refusal = ..Refusal("generation_ended", {"currentGeneration": (generation)})
		Quit ""
	}
	Set partId = ##class(Contrast.SAM.Runs).EpisodePart(workspaceId, generation, episodeId)
	If partId = "" {
		Set refusal = ..Refusal("not_found", , "No shortage by that name in this workspace.")
		Quit ""
	}
	Set iter = shipmentIds.%GetIterator(), away = ""
	While iter.%GetNext(.key, .shipmentId) {
		If '##class(Contrast.SAM.Runs).OnItsWay(workspaceId, generation, partId, shipmentId) Set away = shipmentId Quit
	}
	If away '= "" {
		Set refusal = ..Refusal("not_found", , "That delivery is not on its way for this shortage.")
		Quit ""
	}
	// The run names its workspace in a context value of the product, which holds 128 characters.
	If $Length(workspaceId) >= ..#MAXJOINED {
		Set refusal = ..Refusal("invalid_state", {"state": "workspace_id_too_long"})
		Quit ""
	}

	Set cid = $Get(^||Contrast.Request("cid"))
	TStart
	Set sc = ##class(Contrast.Workspace).Quota(ws, "runs", $ZDate($ZTimeStamp, 3))
	If $$$ISERR(sc) {
		TRollback 1
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details)
		Set refusal = ..Refusal(code, $Get(details))
		Quit ""
	}
	Set active = ##class(Contrast.SAM.Runs).ActiveOf(workspaceId)
	If active '= "" {
		TRollback 1
		Set refusal = ..Refusal("run_active", {"runId": (active)})
		Quit ""
	}
	If '##class(Contrast.SAM.Runs).TakeCap(.count, .sc) {
		TRollback 1
		If $$$ISERR(sc) {
			Set refusal = ..Refusal(##class(Contrast.Engine).ErrorCode(sc))
		} Else {
			Set details = {}
			Do details.%Set("activeRuns", +count, "number"), details.%Set("cap", ##class(Contrast.SAM.Runs).Cap(), "number")
			Set refusal = ..Refusal("product_busy", details)
		}
		Quit ""
	}
	Set sc = ##class(Contrast.SAM.Runs).Create(ws, generation, episodeId, shipmentIds, cid, .rowId)
	If $$$ISOK(sc) Set sc = ##class(Contrast.SAM.Runs).Answer(ws, episodeId, .answer)
	If $$$ISOK(sc) Set sc = ##class(Contrast.Workspace).Remember(202, answer)
	If $$$ISERR(sc) {
		TRollback 1
		Do ##class(Contrast.Log).Write("error", "server_error", "the run was not recorded: "_$Extract($System.Status.GetErrorText(sc), 1, 300))
		Set refusal = ..Refusal("server_error"), rowId = ""
		Quit ""
	}
	TCommit
	Quit answer
}

/// <code>GET /shortages/{episodeId}/sco-runs/latest</code> (<code>getLatestScoRun</code>): the newest run of the
/// shortage in the workspace, read back from the product beside Contrast's own figures; state <code>idle</code> when
/// there is none, and <code>off</code> when runs are switched off on this instance. An episode the workspace's current
/// generation does not have answers <code>404 not_found</code>.
ClassMethod getLatestScoRun(episodeId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	If '$Match(episodeId, "se-[0-9]+-PART[0-9]{3}-[0-9]+") Quit ..NoEpisode()
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	If ##class(Contrast.SAM.Runs).EpisodePart(ws.workspaceId, context.generation, episodeId) = "" Quit ..NoEpisode()
	Set sc = ##class(Contrast.SAM.Runs).Answer(ws, episodeId, .answer)
	If $$$ISERR(sc) Quit ##class(Contrast.Engine).SendError(sc)
	// Each answer is read now or within the last two seconds: none may be kept by a browser or a cache on the way.
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-store")
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The checks of the start's body, in order: a member it does not take, then <code>shipmentIds</code>, an array of one
/// or two different ids whose text joined by commas holds at most <parameter>MAXJOINED</parameter> characters. Returns 1
/// when the body is good; otherwise it has answered <code>400 bad_request</code> with <code>field</code>.
ClassMethod StartBody(body As %DynamicObject) As %Boolean [ Private ]
{
	Set iter = body.%GetIterator(), name = "", unknown = 0
	While iter.%GetNext(.name) {
		If name '= "shipmentIds" Set unknown = 1 Quit
	}
	If unknown Quit ..Refused(name, "unknown")
	Set type = body.%GetTypeOf("shipmentIds")
	If type = "unassigned" Quit ..Refused("shipmentIds", "missing")
	If type '= "array" Quit ..Refused("shipmentIds", "malformed")
	Set ids = body.shipmentIds, count = ids.%Size()
	If (count = 0) || (count > ..#MAXSHIPMENTS) Quit ..Refused("shipmentIds", "out_of_range", "Name one or two deliveries.")
	Set joined = "", bad = 0
	Kill seen
	For i = 0:1:count - 1 {
		If (ids.%GetTypeOf(i) '= "string") || (ids.%Get(i) = "") Set bad = 1 Quit
		If $Data(seen(ids.%Get(i))) Set bad = 2 Quit
		Set seen(ids.%Get(i)) = "", joined = joined_$Select(i = 0: "", 1: ",")_ids.%Get(i)
	}
	If bad = 1 Quit ..Refused("shipmentIds", "malformed")
	If bad = 2 Quit ..Refused("shipmentIds", "malformed", "Name each delivery once.")
	If $Length(joined) > ..#MAXJOINED Quit ..Refused("shipmentIds", "out_of_range")
	Quit 1
}

/// A refusal to send later: its error code, its details ("" for none) and its sentence ("" for the code's own).
ClassMethod Refusal(code As %String, details As %DynamicObject = "", message As %String = "") As %DynamicObject [ Private ]
{
	Set refusal = {"code": (code), "message": (message)}
	Do refusal.%Set("details", details)
	Quit refusal
}

/// Whether every query parameter is one of <var>names</var> (a comma list), each given once. Otherwise it has answered
/// <code>400 bad_request</code> naming the first parameter that is not.
ClassMethod OnlyParameters(names As %String) As %Boolean [ Private ]
{
	Set name = ""
	For {
		Set name = $Order(%request.Data(name))
		If name = "" Quit
		If '$ListFind($ListFromString(names), name) Quit
		If $Order(%request.Data(name, 1)) '= "" Quit
	}
	If name = "" Quit 1
	Quit ..Refused(name, $Select($ListFind($ListFromString(names), name): "malformed", 1: "unknown"))
}

/// Answers <code>404 not_found</code> for an episode this workspace does not have, in the person's words.
ClassMethod NoEpisode() As %Status [ Private ]
{
	Quit ##class(Contrast.API.Errors).Send("not_found", , "No shortage by that name in this workspace.")
}

/// Answers <code>400 bad_request</code> naming <var>field</var> and <var>reason</var>, with <var>message</var> when
/// given, and returns 0.
ClassMethod Refused(field As %String, reason As %String, message As %String = "") As %Boolean [ Private ]
{
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (field), "reason": (reason)}, message)
	Quit 0
}

}
