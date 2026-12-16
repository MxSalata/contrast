/// <p><b>In short.</b> Answers the shortage routes: the list, one episode with its evidence, its packs, its analysis,
/// the decision on it and the retry of a failed decision. The routes of <class>Contrast.API.Dispatch</class> enter by
/// <method>listShortages</method>, <method>getShortage</method>, <method>getShortagePacks</method>,
/// <method>analyseShortage</method>, <method>decideShortage</method> and <method>retryShortage</method>. The analysis
/// and the decision never call the product inside the request, and a refusal is never stored for an idempotency
/// key.</p>
/// The shortage routes of <code>/contrast/api/v1</code>: the list of shortage episodes, one episode with its evidence,
/// the analysis of an episode, Sam's decision on it, and another attempt at a decision whose analysis failed.
/// <p>Every handler resolves the workspace first and answers every refusal through <class>Contrast.API.Errors</class>.
/// The analysis and the decision call nothing of the product: they answer <code>202</code> with an operation, and the
/// work that talks to the product runs after the commit, in the hand-off worker and the analysis process. The retry
/// reads the product's issue before it takes the workspace lock, and when it asks for a new analysis of that issue it
/// does so after the commit, with the lock released.</p>
/// <p>The two reads answer <code>private, no-cache</code> with an entity tag. The tag is the workspace's plan id and
/// revision followed by a digest of the answer itself, so a callback that moves a decision issue (analysing, awaiting
/// a decision, decided) changes the tag although it moves neither the plan nor the workspace revision. Each decision
/// issue in them carries <code>productSteps</code>, the three steps it has taken in the product, read from our stored
/// rows (<method>Steps</method>).</p>
/// <p>The three changes take the idempotency key. In order: their own parameters and body, the stored answer of the key
/// (given back whatever the production's state, so a success lost on the way never turns into a refusal), the readiness
/// guard (a stopped production refuses the change) and the request's generation, the workspace lock, the stored answer
/// again, then under the lock the workspace's state and generation, and one transaction that does the work and stores
/// the <code>202</code> for the key. The lock is released on every path. A refusal is never stored for the key: it is
/// sent once the lock is released, so a retry with the same key runs the checks again.</p>
Class Contrast.API.Shortages [ Abstract ]
{

/// The default number of episodes on a page of the list.
Parameter DEFAULTLIMIT = 50;

/// The largest number of episodes on a page of the list.
Parameter MAXLIMIT = 200;

/// The longest comment a decision may carry, in characters.
Parameter MAXCOMMENT = 500;

/// <code>GET /shortages</code>: the shortage episodes of the workspace's current generation in part id order, a page
/// at a time. Query parameters: <code>state</code> (one of the three episode states), <code>limit</code> (1 to
/// <parameter>MAXLIMIT</parameter>, default <parameter>DEFAULTLIMIT</parameter>) and <code>cursor</code>, the opaque
/// text of the previous page's <code>nextCursor</code>. A cursor minted for another workspace or generation, or not
/// minted here, answers <code>400 bad_request</code> naming <code>cursor</code>.
ClassMethod listShortages() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario,state,limit,cursor") Quit $$$OK

	Set state = ..Parameter("state")
	If ..GivenEmpty("state") Quit ..BadRequest("state", "malformed")
	If (state '= "") && '$ListFind($ListBuild("decision_required", "action_outstanding", "resolved"), state) {
		Quit ..BadRequest("state", "out_of_range")
	}
	Set limit = ..Parameter("limit", ..#DEFAULTLIMIT)
	If '$Match(limit, "[0-9]{1,6}") Quit ..BadRequest("limit", "malformed")
	Set limit = +limit
	If (limit < 1) || (limit > ..#MAXLIMIT) Quit ..BadRequest("limit", "out_of_range")
	Set afterPartId = ""
	Set cursor = ..Parameter("cursor")
	If (cursor '= "") || ..GivenEmpty("cursor") {
		Set afterPartId = ..CursorPart(cursor, ws.workspaceId, ws.generation)
		If afterPartId = "" {
			Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "cursor", "reason": "malformed"}, "This page of the list belongs to an earlier view of it; load the list from the start.")
		}
	}

	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = ##class(Contrast.Shortage).List(ws.workspaceId, ws.generation, state, limit, afterPartId, .items, .nextPartId, .total)
	If $$$ISERR(sc) Quit ##class(Contrast.Engine).SendError(sc)
	Set iter = items.%GetIterator(), sc = $$$OK
	While iter.%GetNext(, .item) {
		Set sc = ..WithSteps(ws.workspaceId, item)
		If $$$ISERR(sc) Quit
	}
	If $$$ISERR(sc) Quit ..StepsFailed(sc)

	Set page = {}
	Do page.%Set("limit", limit, "number")
	If nextPartId = "" {
		Do page.%Set("nextCursor", "", "null")
	} Else {
		Do page.%Set("nextCursor", ..Cursor(ws.workspaceId, ws.generation, nextPartId))
	}
	Do page.%Set("total", +total, "number")
	Set data = {}
	Do data.%Set("items", items)
	Do data.%Set("page", page)
	Quit ..Answer(context, data)
}

/// <code>GET /shortages/{episodeId}</code>: one episode of the workspace's current generation with its evidence
/// (the blocked orders by due group, the part's lots, the undelivered shipments, the options, the rules' pick and the
/// proposal). An episode of another workspace or generation, or none, answers <code>404 not_found</code>.
ClassMethod getShortage(episodeId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	If '..IsEpisodeId(episodeId) Quit ..NoEpisode()

	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = ##class(Contrast.Shortage).Read(ws.workspaceId, ws.generation, episodeId, 1, .shortage, .evidence)
	If $$$ISERR(sc) {
		If ##class(Contrast.Engine).ErrorCode(sc) = "not_found" Quit ..NoEpisode()
		Quit ##class(Contrast.Engine).SendError(sc)
	}
	Set sc = ..WithSteps(ws.workspaceId, shortage)
	If $$$ISERR(sc) Quit ..StepsFailed(sc)

	Set data = {}
	Do data.%Set("shortage", shortage)
	Do data.%Set("evidence", evidence)
	Quit ..Answer(context, data)
}

/// The largest quantity <code>GET /shortages/{episodeId}/packs</code> reads: the engine judges it against the shipment.
Parameter LARGESTPACKS = 1000000;

/// <code>GET /shortages/{episodeId}/packs</code>: how many packs of a shipment are enough. For the undelivered
/// shipment <code>shipmentId</code> of the query and the episode's part, the effect of receiving every whole quantity
/// of the part from 0 to the shipment's units of it, the other lines in full (<code>packs</code>); for the order
/// <code>orderId</code>, when given, the fewest units that make it ready (<code>order</code>, else null); and the
/// orders made ready and short at one quantity (<code>at</code>): <code>quantity</code> when given, else the fewest
/// that make the order ready, else the full quantity. Query parameters: <code>shipmentId</code> (required),
/// <code>orderId</code>, <code>quantity</code> (a whole number), <code>scenario</code>. An episode this workspace does
/// not have, or a shipment that is not in its data, answers <code>404 not_found</code>; a shipment that is not on its
/// way or carries none of the part, or a quantity above its units, <code>400 bad_request</code>. Nothing is recorded.
/// <p>The answer is given only on a context that still holds once it is worked out, so its figures and its context
/// belong to one plan: when the plan moved meanwhile (a receipt, a release, a reset of the plan), it is worked out again
/// for the plan that holds, up to <parameter>PACKSTRIES</parameter> times in all, and only a plan that moved every time
/// answers <code>409 plan_changed</code>. A move of the generation answers <code>409 generation_ended</code>.</p>
/// <p>Each new plan has the packs of the open shortages' shipments worked out by a job of the instance's own
/// (<method>Contrast.Engine:PacksAhead</method>); a read of a shipment that job or another read is working on waits for
/// it, up to 50 seconds, instead of working it out a second time. A read that would work a shipment out itself does so
/// only while no other read works one out for the same workspace (<method>PacksSweep</method>): a second one meanwhile
/// waits for the first, up to <parameter>PACKSSWEEPWAIT</parameter> seconds, so one workspace never has two sweeps of
/// this route at once; only one whose wait ran out, for the other sweep or for the same shipment, answers
/// <code>503 workspace_busy</code>.</p>
/// The answer's <code>Server-Timing</code> header says where its time went: <code>wait</code> for those sweeps, the
/// <code>sweep</code> worked out by this read (0 when it was found kept) and the figures <code>at</code> one quantity.
ClassMethod getShortagePacks(episodeId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario,shipmentId,orderId,quantity") Quit $$$OK
	If '..IsEpisodeId(episodeId) Quit ..NoEpisode()
	Set before = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(before) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = ##class(Contrast.Shortage).Read(ws.workspaceId, ws.generation, episodeId, 0, .shortage)
	If $$$ISERR(sc) {
		If ##class(Contrast.Engine).ErrorCode(sc) = "not_found" Quit ..NoEpisode()
		Quit ##class(Contrast.Engine).SendError(sc)
	}
	Set shipmentId = ..Parameter("shipmentId"), orderId = ..Parameter("orderId"), quantity = ..Parameter("quantity")
	If shipmentId = "" Quit ..BadRequest("shipmentId", $Select(..GivenEmpty("shipmentId"): "malformed", 1: "missing"))
	If ..GivenEmpty("orderId") Quit ..BadRequest("orderId", "malformed")
	If ..GivenEmpty("quantity") || ((quantity '= "") && '$Match(quantity, "[0-9]{1,7}")) Quit ..BadRequest("quantity", "malformed")
	If (quantity '= "") && (+quantity > ..#LARGESTPACKS) Quit ..BadRequest("quantity", "out_of_range")
	Set data = "", context = before, waited = 0, timing = {"sweepMs": 0, "atMs": 0}
	Try {
		// Worked out again, for the plan that holds, while the plan moves under it: a changed plan is not an error.
		For attempt = 1:1:..#PACKSTRIES {
			If attempt > 1 Set context = ##class(Contrast.Workspace).Context(ws.workspaceId) Quit:'$IsObject(context)
			If context.generation '= ws.generation {
				$$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+context.generation)}, "the workspace is in another generation"))
			}
			Set result = "", failed = $$$OK
			Try {
				Set result = ..PacksOnce(ws, context.planId, shipmentId, shortage.partId, orderId, quantity, .timing, .waited)
				Do ##class(Contrast.Evidence).TestMove(ws.workspaceId, "packs")
			} Catch inner {
				Set failed = inner.AsStatus()
			}
			// An error met on a context that moved meanwhile (a shipment a new plan has received, say) is the move's.
			If ##class(Contrast.Evidence).Unchanged(ws.workspaceId, context) {
				If $$$ISERR(failed) $$$ThrowStatus(failed)
				If result.planId = context.planId Set data = ..PacksAnswer(result, orderId) Quit
			}
		}
		If '$IsObject(data) {
			Set now = ##class(Contrast.Workspace).Context(ws.workspaceId)
			$$$ThrowStatus(##class(Contrast.Engine).Error("plan_changed", {"currentPlanId": ($Select($IsObject(now): now.planId, 1: ""))}, "the plan changed while the packs were worked out, each time they were worked out"))
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Quit ##class(Contrast.Engine).SendError(sc)
	Do ##class(Contrast.API.Errors).Put("Server-Timing", "wait;dur="_waited_", sweep;dur="_timing.sweepMs_", at;dur="_timing.atMs)
	Quit ..Answer(context, data)
}

/// How many times <method>getShortagePacks</method> works its answer out while the plan moves under it.
Parameter PACKSTRIES = 3;

/// The packs of <var>shipmentId</var> once, under plan <var>planId</var> of workspace <var>ws</var>, as
/// <method>Contrast.Engine:Packs</method> answers them. The sweep of the plan is worked out once: when the instance's own
/// job (or another read) is working it out, this read waits for it and then finds it kept. A read that has to work it
/// out itself takes the workspace's one place for that (<method>PacksSweep</method>), waiting while another read holds
/// it for what is left of <parameter>PACKSSWEEPWAIT</parameter> seconds after its wait for the same shipment; when that
/// wait runs out, or when the wait for the same shipment ran out while it was still being worked out, it throws
/// <code>workspace_busy</code> and works nothing out. <var>timing</var> takes the engine's timing, and <var>waited</var>
/// the milliseconds waited, added up over the calls.
ClassMethod PacksOnce(ws As %DynamicObject, planId As %String, shipmentId As %String, partId As %String, orderId As %String, quantity As %String, ByRef timing As %DynamicObject, ByRef waited As %Integer) As %DynamicObject [ Private ]
{
	Set held = 0, sweeping = 0, result = "", sc = $$$OK
	Try {
		Set started = $ZHorolog
		Set held = ##class(Contrast.Engine).PacksHold(ws.workspaceId, ws.generation, planId, shipmentId, partId)
		Set waited = waited + ##class(Contrast.Engine).Milliseconds(started)
		If '..PacksKept(ws.workspaceId, ws.generation, planId, shipmentId, partId) {
			If 'held $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy", , "the packs of this shipment are still being worked out"))
			Set left = ..#PACKSSWEEPWAIT - (##class(Contrast.Engine).Milliseconds(started) \ 1000), place = $ZHorolog
			Set sweeping = ..PacksSweep(ws.workspaceId, ws.generation, $Select(left > 0: left, 1: 0))
			Set waited = waited + ##class(Contrast.Engine).Milliseconds(place)
			If 'sweeping $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy", , "another read is still working out packs for this workspace"))
		}
		Set result = ##class(Contrast.Engine).Packs(ws.workspaceId, ws.generation, shipmentId, partId, orderId, $Select(quantity = "": "", 1: +quantity), .timing)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If sweeping Lock -^Contrast.PacksSweep(ws.workspaceId, ws.generation)
	If held Do ##class(Contrast.Engine).PacksFree(ws.workspaceId, ws.generation, planId, shipmentId, partId)
	If $$$ISERR(sc) $$$ThrowStatus(sc)
	Quit result
}

/// Whether the sweep of <var>shipmentId</var> and <var>partId</var> is kept under plan <var>planId</var>, where
/// <method>Contrast.Engine:Packs</method> keeps it, so that a read finds it there instead of working it out.
ClassMethod PacksKept(workspaceId As %String, generation As %Integer, planId As %String, shipmentId As %String, partId As %String) As %Boolean [ Private ]
{
	Quit ($Data(^Contrast.Effect(workspaceId, generation, planId, ##class(Contrast.Engine).#PACKSNODE, shipmentId, partId)) # 2) = 1
}

/// How long a read of the packs waits, in seconds, for another read's sweep of the same workspace before it answers
/// busy (<method>PacksSweep</method>), the wait for the same shipment counted in. A sweep took 8 to 19 seconds where it
/// was measured, and the web gateway gives up on an answer after 60 seconds, so a read that waited has the time left to
/// work its own sweep out.
Parameter PACKSSWEEPWAIT = 30;

/// Takes the one place a read of this route has to work out a sweep for workspace <var>workspaceId</var>, waiting up
/// to <var>wait</var> seconds while another read holds it, so that two reads never work out two sweeps at once for one
/// workspace; answers whether it was granted. The lock goes with the process, so a stop never leaves it; the caller
/// lets it go.
ClassMethod PacksSweep(workspaceId As %String, generation As %Integer, wait As %Integer = 0) As %Boolean [ Private ]
{
	Lock +^Contrast.PacksSweep(workspaceId, generation):wait
	Quit $Test
}

/// The members of the packs answer from <method>Contrast.Engine:Packs</method>'s <var>result</var>: the sweep with the
/// effect's basis and without the engine's own bookkeeping, the order <var>orderId</var> asked about (null when none
/// is asked; its figures null when no quantity makes it ready), and the one quantity.
ClassMethod PacksAnswer(result As %DynamicObject, orderId As %String) As %DynamicObject [ Private ]
{
	Set sweep = result.sweep, packs = {}
	For key = "shipmentId", "partId", "partName", "fullQuantity", "otherLines" { Do ..CopyMember(sweep, packs, key) }
	Do packs.%Set("basis", "verified_receipt_with_expiry")
	For key = "steps", "firstLoss", "lossAtEveryQuantityFrom", "eachAlone" { Do ..CopyMember(sweep, packs, key) }
	Set order = ""
	If orderId '= "" {
		Set order = {"orderId": (orderId), "position": null, "customerName": null, "fewest": null, "readyFrom": null}
		Set iter = sweep.orders.%GetIterator()
		While iter.%GetNext(, .entry) {
			If entry.orderId = orderId Set order = entry Quit
		}
	}
	Set at = result.at
	For key = "shipmentId", "partId", "fullQuantity", "label", "labelText" { Do at.%Remove(key) }
	Set data = {"packs": (packs)}
	If $IsObject(order) { Do data.%Set("order", order) } Else { Do data.%Set("order", "", "null") }
	Do data.%Set("at", at)
	Quit data
}

/// Copies member <var>key</var> of <var>from</var> into <var>to</var> with its JSON type, null kept as null.
ClassMethod CopyMember(from As %DynamicObject, to As %DynamicObject, key As %String) [ Private ]
{
	Set type = from.%GetTypeOf(key)
	If (type = "object") || (type = "array") {
		Do to.%Set(key, from.%Get(key))
	} Else {
		Do to.%Set(key, from.%Get(key), type)
	}
}

/// <code>POST /shortages/{episodeId}/analyse</code>: makes sure the episode's current evidence revision has a decision
/// issue and its analysis, and answers <code>202</code> with the analysis operation. The body is empty or
/// <code>{}</code>. Concurrent calls join the one operation; a resolved episode, or one whose action is outstanding,
/// answers <code>409 invalid_state</code>.
ClassMethod analyseShortage(episodeId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	Quit ..Analysis(ws, episodeId, body)
}

/// The analyse route's work once the request's workspace <var>ws</var> is resolved, as <method>analyseShortage</method>
/// does it: the episode's id, the empty body, then the keyed change. Public so that the route's work can be run for a
/// workspace given as <method>Contrast.Workspace:Resolve</method> gives it.
ClassMethod Analysis(ws As %DynamicObject, episodeId As %String, body As %DynamicObject) As %Status
{
	If '..IsEpisodeId(episodeId) Quit ..NoEpisode()
	Set iter = body.%GetIterator()
	If iter.%GetNext(.name) Quit ..BadRequest(name, "unknown")
	Quit ..Change(ws, "analyse", episodeId, body)
}

/// <code>POST /shortages/{episodeId}/decide</code>: records Sam's choice for the episode's current decision issue and
/// answers <code>202</code> with the decision operation; the product is told after the commit. The body is
/// <code>{"decisionIssueId", "evidenceRevision", "optionId", "comment"}</code>, the comment optional and at most
/// <parameter>MAXCOMMENT</parameter> characters. A decision already made answers <code>409 already_decided</code>,
/// and the same request sent again with the same key gets its first answer back without deciding twice. A workspace
/// at its limit on a generation's events (<code>events</code>, every workspace but <code>base</code> and
/// <code>monday</code>) answers <code>429 quota_exceeded</code> and records nothing.
ClassMethod decideShortage(episodeId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	Quit ..Decision(ws, episodeId, body)
}

/// The decide route's work once the request's workspace <var>ws</var> is resolved, as <method>decideShortage</method>
/// does it: the episode's id, the body's checks, then the keyed change. Public so that the route's work can be run for
/// a workspace given as <method>Contrast.Workspace:Resolve</method> gives it.
ClassMethod Decision(ws As %DynamicObject, episodeId As %String, body As %DynamicObject) As %Status
{
	If '..IsEpisodeId(episodeId) Quit ..NoEpisode()
	If '..DecideBody(body) Quit $$$OK
	Quit ..Change(ws, "decide", episodeId, body)
}

/// <code>POST /shortages/{episodeId}/retry</code>: tries again the episode's decision issue whose analysis failed,
/// the page's "Try again", and answers <code>202</code> with a fresh operation that the page follows to a decision
/// task that is ready, or to a failure. The body is <code>{"decisionIssueId", "evidenceRevision"}</code>. The issue
/// is read in the product first; then the row reconnects to its decision task when the product still has it open,
/// asks for one new analysis of the same issue when its last one failed or was terminated, or raises the issue
/// again through the issue API (<method>Contrast.Operator:RetryPlan</method> has the whole table). A decision issue
/// that has not failed answers <code>409 invalid_state</code>; the same request sent again with the same key gets its
/// first answer back without trying twice.
ClassMethod retryShortage(episodeId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	If '..IsEpisodeId(episodeId) Quit ..NoEpisode()
	If '..Known(body, $ListBuild("decisionIssueId", "evidenceRevision")) Quit $$$OK
	If '..IssueFields(body, "Only a shortage decision can be tried again here.") Quit $$$OK
	Quit ..Change(ws, "retry", episodeId, body)
}

/// The checks of the decide body, in the order of its fields after any field it does not know. Returns 1 when the
/// body is good; otherwise it has answered <code>400 bad_request</code> naming the first bad field.
ClassMethod DecideBody(body As %DynamicObject) As %Boolean [ Private ]
{
	If '..Known(body, $ListBuild("decisionIssueId", "evidenceRevision", "optionId", "comment")) Quit 0
	If '..IssueFields(body, "Only a shortage decision can be made here.") Quit 0

	Set type = body.%GetTypeOf("optionId")
	If type = "unassigned" Quit ..Refused("optionId", "missing")
	If type '= "string" Quit ..Refused("optionId", "malformed")
	If '$ListFind($ListBuild("ask_dock", "chase_supplier", "hold_review"), body.optionId) Quit ..Refused("optionId", "out_of_range")

	Set type = body.%GetTypeOf("comment")
	If type = "unassigned" Quit 1
	If type '= "string" Quit ..Refused("comment", "malformed")
	If $Length(body.comment) > ..#MAXCOMMENT {
		Quit ..Refused("comment", "out_of_range", "A comment can be at most 500 characters.")
	}
	Quit 1
}

/// Whether every field of <var>body</var> is one of <var>known</var>. Otherwise it has answered
/// <code>400 bad_request</code> naming the first field that is not.
ClassMethod Known(body As %DynamicObject, known As %List) As %Boolean [ Private ]
{
	// A flag, not the name, says an unknown one was met: an empty name is a name the route does not take too.
	Set iter = body.%GetIterator(), name = "", unknown = 0
	While iter.%GetNext(.name) {
		If '$ListFind(known, name) Set unknown = 1 Quit
	}
	If unknown Quit ..Refused(name, "unknown")
	Quit 1
}

/// The checks of the two fields that name a shortage's decision issue, <code>decisionIssueId</code> then
/// <code>evidenceRevision</code>. A humidity decision's id is refused with <var>humidity</var>, the sentence that
/// says where it belongs. Returns 1 when both are good; otherwise it has answered <code>400 bad_request</code>.
ClassMethod IssueFields(body As %DynamicObject, humidity As %String) As %Boolean [ Private ]
{
	Set type = body.%GetTypeOf("decisionIssueId")
	If type = "unassigned" Quit ..Refused("decisionIssueId", "missing")
	If (type '= "string") || '$Match(body.decisionIssueId, "di-[0-9]+-PART[0-9]{3}-[0-9]+-r[0-9]+") {
		// A humidity decision is made on its own route; any other id that is not a shortage decision's is just malformed.
		Set message = $Select((type = "string") && ($Extract(body.decisionIssueId, 1, 3) = "dh-"): humidity, 1: "")
		Quit ..Refused("decisionIssueId", "malformed", message)
	}

	Set type = body.%GetTypeOf("evidenceRevision")
	If type = "unassigned" Quit ..Refused("evidenceRevision", "missing")
	If (type '= "number") || '$Match(body.evidenceRevision, "-?[0-9]{1,18}") Quit ..Refused("evidenceRevision", "malformed")
	If body.evidenceRevision < 1 Quit ..Refused("evidenceRevision", "out_of_range")
	Quit 1
}

/// The keyed part of the three changes, after their own parameters and body passed: the stored answer of the key, the
/// readiness guard with the request's generation, for the retry the read of the product's issue, the workspace lock,
/// the work under the lock, and the lock released on every path; for the retry, a new analysis asked of the product
/// after that. Whatever the request gets, a refusal or the <code>202</code>, is written once the lock is released.
ClassMethod Change(ws As %DynamicObject, action As %String, episodeId As %String, body As %DynamicObject) As %Status [ Private ]
{
	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	// The production's state comes from the stored readiness answer only, read before the lock so that no lock is held
	// while a fresh answer is made; a stopped production changes nothing.
	If '##class(Contrast.Workspace).Guard("production", ws, 1) Quit $$$OK
	Set workspaceId = ws.workspaceId, read = "", after = ""
	If action = "retry" {
		// The product is asked before the lock is taken, so no lock is held while it answers.
		Set sc = ##class(Contrast.Operator).RetryRead(workspaceId, body.decisionIssueId, $Get(^||Contrast.Request("cid")), .read, episodeId)
		If $$$ISERR(sc) {
			Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
			Quit ##class(Contrast.API.Errors).Send(code, details, message)
		}
	}
	If '##class(Contrast.Workspace).Lock(workspaceId, .generation, .revision) {
		Quit ##class(Contrast.API.Errors).Send("workspace_busy")
	}
	Set level = $TLevel, answer = "", refusal = ""
	Try {
		Set answer = ..UnderLock(ws, generation, action, episodeId, body, .refusal, read, .after)
	} Catch ex {
		While $TLevel > level { TRollback 1 }
		Do ##class(Contrast.Log).Write("error", "server_error", "the "_action_" route raised "_ex.Name_" at "_ex.Location)
		Set answer = "", refusal = ..Refusal("server_error")
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $IsObject(refusal) Quit ##class(Contrast.API.Errors).Send(refusal.code, refusal.details, refusal.message)
	If '$IsObject(answer) Quit $$$OK
	If after '= "" Do ##class(Contrast.Operator).RetryAfter(workspaceId, body.decisionIssueId, after, $Get(^||Contrast.Request("cid")), answer.operation.operationId)

	Set %response.Status = "202 "_##class(Contrast.API.Errors).Reason(202)
	Do ##class(Contrast.API.Errors).Put("Location", "/contrast/api/v1/operations/"_answer.operation.operationId)
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The work of a change under the workspace lock. Returns the <code>202</code> body once it is committed and stored
/// for the key. Returns "" otherwise: with <var>refusal</var> (<code>code</code>, <code>details</code>,
/// <code>message</code>) for the caller to send once the lock is released, or with no refusal when the stored answer
/// of the key has been given back. For the retry, <var>read</var> is what the product answered before the lock, and
/// <var>after</var> the issue to ask a new analysis for once the lock is released ("" for none).
ClassMethod UnderLock(ws As %DynamicObject, generation As %Integer, action As %String, episodeId As %String, body As %DynamicObject, Output refusal As %DynamicObject, read As %DynamicObject = "", Output after As %String) As %DynamicObject [ Private ]
{
	Set refusal = "", after = ""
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

	Set cid = $Get(^||Contrast.Request("cid"))
	TStart
	If action = "decide" {
		// The limit on a generation's events, before the decision is made: the decision's move of the revision is its
		// take. It is counted here, where the page's decision is asked, so an answer the product's worklist gives for
		// the same issue is never refused for it.
		Set utcDate = $ZDate($ZTimeStamp, 3)
		Set sc = ##class(Contrast.Workspace).Quota(ws, "events", utcDate)
		If $$$ISERR(sc) {
			TRollback 1
			Set code = ##class(Contrast.Engine).ErrorCode(sc, .details)
			Set refusal = ..Refusal(code, $Get(details))
			Quit ""
		}
	}
	If action = "analyse" {
		Set sc = ##class(Contrast.Shortage).Analyse(workspaceId, generation, episodeId, cid, .operation)
	} ElseIf action = "retry" {
		Set sc = ##class(Contrast.Operator).RetryUnderLock(workspaceId, generation, episodeId, body.decisionIssueId, body.evidenceRevision, read, cid, .operation, .after)
	} Else {
		Set actor = $Select(ws.kind = "visitor": "visitor", 1: "local")
		Set comment = $Select(body.%GetTypeOf("comment") = "string": body.comment, 1: "")
		Set sc = ##class(Contrast.Shortage).Decide(workspaceId, generation, episodeId, body.decisionIssueId, body.evidenceRevision, body.optionId, comment, actor, "panel", cid, .operation)
	}
	If $$$ISERR(sc) {
		TRollback 1
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message), after = ""
		If action = "retry" {
			// The retry's refusals carry the sentence the person reads.
			Set refusal = ..Refusal(code, $Get(details), $Get(message))
		} ElseIf code '= "not_found" {
			Set refusal = ..Refusal(code, $Get(details))
		} ElseIf (action = "decide") && ..EpisodeExists(workspaceId, generation, episodeId) {
			Set refusal = ..Refusal("not_found", , "That decision is not open for this shortage.")
		} Else {
			Set refusal = ..Refusal("not_found", , "No shortage by that name in this workspace.")
		}
		Quit ""
	}
	Set answer = {}
	Do answer.%Set("operation", operation)
	Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
	Set sc = ##class(Contrast.Workspace).Remember(202, answer)
	If $$$ISERR(sc) {
		TRollback 1
		Do ##class(Contrast.Log).Write("error", "server_error", "the answer of the "_action_" route could not be stored for its key")
		Set refusal = ..Refusal("server_error"), after = ""
		Quit ""
	}
	TCommit
	Quit answer
}

/// A refusal to send later: its error code, its details ("" for none) and its sentence ("" for the code's own).
ClassMethod Refusal(code As %String, details As %DynamicObject = "", message As %String = "") As %DynamicObject [ Private ]
{
	Set refusal = {"code": (code), "message": (message)}
	Do refusal.%Set("details", details)
	Quit refusal
}

/// Whether the workspace's generation has the episode, read without its evidence.
ClassMethod EpisodeExists(workspaceId As %String, generation As %Integer, episodeId As %String) As %Boolean [ Private ]
{
	Quit $$$ISOK(##class(Contrast.Shortage).Read(workspaceId, generation, episodeId, 0, .shortage, .evidence))
}

/// Writes a read's answer: <code>context</code> first, then the members of <var>data</var>, with
/// <code>private, no-cache</code> and the entity tag, or <code>304</code> with no body when the request's
/// <code>If-None-Match</code> names that tag.
ClassMethod Answer(context As %DynamicObject, data As %DynamicObject) As %Status [ Private ]
{
	Set answer = {}
	Do answer.%Set("context", context)
	Set iter = data.%GetIterator()
	While iter.%GetNext(.name) { Do ..CopyMember(data, answer, name) }
	Set tag = ..Tag(context, data)
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-cache")
	Do ##class(Contrast.API.Errors).Put("ETag", tag)
	If ##class(Contrast.API.Health).Matches($Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH")), tag) {
		Set %response.Status = "304 "_##class(Contrast.API.Errors).Reason(304)
		Quit $$$OK
	}
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The entity tag of a read: <code>"&lt;planId&gt;.&lt;revision&gt;.&lt;digest&gt;"</code>, the workspace's current
/// plan and revision, and the first 16 hexadecimal characters of the SHA-256 of the answer's own members (everything
/// but <code>context</code>). A decision issue's state, its task and the proposal change through the analysis
/// process without a new plan or revision; they change the digest, so a page that polls is never told that a moved
/// decision is not modified.
ClassMethod Tag(context As %DynamicObject, data As %DynamicObject) As %String
{
	Set digest = $System.Encryption.SHAHash(256, $ZConvert(data.%ToJSON(), "O", "UTF8"))
	Set hex = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD(digest), "L")
	Quit """"_context.planId_"."_context.revision_"."_$Extract(hex, 1, 16)_""""
}

/// The Business KPI of the product that raises a shortage's decision issue on the KPI's route: the one
/// <class>Contrast.Product.Kpi</class> names and posts, read from there so the two never differ.
Parameter DECISIONKPI As COSEXPRESSION = "##class(Contrast.Product.Kpi).#DECISIONKPI";

/// The decision issue states in which the issue is still moving through the product.
Parameter LIVESTATES = ",raising,analysing,awaiting_decision,deciding,";

/// Adds <code>simulated</code>, <code>productSteps</code> and <code>failureCause</code> to the decision issue of the
/// shortage <var>shortage</var> of workspace <var>workspaceId</var>, when it has one: whether the issue is simulated,
/// where the profile simulates a visitor's issues, what the three steps of Supply Chain Orchestrator show, from our
/// stored rows only (<method>Steps</method>), and why a failed issue failed (<method>FailureCause</method>). Nothing is
/// asked of the product on a read. The fields are required of every decision
/// issue the API sends, so a decision issue whose row cannot be found is an error (<code>server_error</code>), never
/// an answer without them.
ClassMethod WithSteps(workspaceId As %String, shortage As %DynamicObject) As %Status
{
	If '$IsObject(shortage) || (shortage.%GetTypeOf("decisionIssue") '= "object") Quit $$$OK
	Set issue = shortage.decisionIssue
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, issue.decisionIssueId)
	If '$IsObject(row) {
		Quit ##class(Contrast.Engine).Error("server_error", , "the decision issue "_issue.decisionIssueId_" of a shortage has no row to read its steps from")
	}
	Do issue.%Set("simulated", ''row.simulated, "boolean")
	If row.simulated {
		// A simulated issue was never sent to the product, so it carries no id the product would have issued.
		Do issue.%Set("productIssueUid", "", "null"), issue.%Set("workflowTaskId", "", "null")
	} Else {
		// The product's ids are text, also when they are all digits (a task id such as 4).
		Do ..SetText(issue, "productIssueUid", row.productIssueUid), ..SetText(issue, "workflowTaskId", row.workflowTaskId)
	}
	Do issue.%Set("productSteps", ..Steps(row))
	Do ..SetText(issue, "failureCause", ..FailureCause(row.workspaceId, row.generation, row.id, row.state))
	Quit $$$OK
}

/// The causes a failed decision issue is read with, as its failure's audit line names them.
Parameter FAILURECAUSES = "deadline,raise,decision,reported,evidence,analysis_refused,analysis_unanswered,worklist";

/// Why decision issue <var>decisionIssueId</var> of workspace <var>workspaceId</var> failed, the
/// <code>failureCause</code> of a shortage's decision issue and of the humidity decision: "" (sent as null) unless
/// <var>state</var> is <code>failed</code>; otherwise the cause the newest <code>handoff_failed</code> audit of the row
/// in generation <var>generation</var> names, one of <parameter>FAILURECAUSES</parameter>, and "" for a failed row
/// whose failure named none. Only a failed row is read, so a read of a live row costs nothing; it is read as committed
/// data (<method>Committed</method>), so a failure not yet committed is not read.
ClassMethod FailureCause(workspaceId As %String, generation As %Integer, decisionIssueId As %String, state As %String) As %String
{
	If state '= "failed" Quit ""
	Quit ..Cause(..Committed(..#COMMITTEDWAIT, .held, "SELECT TOP 1 detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND type = 'handoff_failed' AND objectType = 'decision_issue' AND objectId = ? ORDER BY seq DESC", workspaceId, generation, decisionIssueId))
}

/// The cause the detail <var>text</var> of a failure's audit line names, when it is one of
/// <parameter>FAILURECAUSES</parameter>; "" otherwise.
ClassMethod Cause(text As %String) As %String [ Private ]
{
	If text = "" Quit ""
	Try {
		Set cause = {}.%FromJSON(text).cause
	} Catch {
		Set cause = ""
	}
	If (cause = "") || '$ListFind($ListFromString(..#FAILURECAUSES), cause) Quit ""
	Quit cause
}

/// Answers <code>500 server_error</code> for a read whose decision issue's steps could not be added, with one error
/// line saying why.
ClassMethod StepsFailed(sc As %Status) As %Status [ Private ]
{
	Do ##class(Contrast.Log).Write("error", "server_error", "a shortage read was not answered: "_$Extract($System.Status.GetErrorText(sc), 1, 200))
	Quit ##class(Contrast.API.Errors).Send("server_error")
}

/// The three steps of the decision issue row <var>row</var> in the product, in order:
/// <ul>
/// <li><code>raise</code>: the issue raised by the Business KPI (route <code>kpi</code>) or created through the issue
/// API (route <code>api</code>). <code>at</code> is when the product is first known to have held it
/// (<method>RaisedAt</method>): the product's analysis process bringing it to us, or on route <code>api</code> the
/// raise hand-off delivered, whichever came first. <code>issueUid</code> is the issue's id from then on, and
/// <code>kpiName</code> the KPI's own name on route <code>kpi</code>;</li>
/// <li><code>analyse</code>: the analysis by the product's analysis process. <code>at</code> is when the analysis
/// completed and is given only once it has; <code>processName</code> is the process's name once it has called us;</li>
/// <li><code>task</code>: the decision task in the product's worklist, <code>workflowTaskId</code> its id once the
/// product gave it, and <code>at</code> the time of the choice once one is stored. The step is done once the choice
/// stands (<code>deciding</code> or <code>decided</code>); an issue that fails after the choice shows it failed, and
/// one cancelled after it shows it not reached, still with the choice's time.</li>
/// </ul>
/// <p>Each step's <code>state</code>: <code>done</code>; <code>in_progress</code> for the step the issue stands at
/// while it moves (for the task, waiting for the planner's choice); <code>waiting</code> for a later step while it
/// moves; <code>failed</code> for the step the issue stood at when it failed; <code>not_reached</code> for every step
/// an issue that ended (failed, replaced by newer evidence, cancelled) did not reach.</p>
/// <p>A simulated issue shows the states its simulation gives, the time it was made once its raise is done, and no
/// id or name of the product's: neither the issue's, the task's, the KPI's nor the process's.</p>
ClassMethod Steps(row As Contrast.Data.DecisionIssue) As %DynamicObject
{
	Set state = row.state, live = (..#LIVESTATES [ (","_state_","))
	// A simulated issue moves by the simulation's states alone: the product holds none of its facts.
	Set sim = row.simulated
	// The two facts are read as committed data; once one is found held, the other is read without waiting.
	Set held = 0, raisedAt = $Select(sim: "", 1: ..RaisedAt(row, .held)), analysedAt = ..AnalysedAt(row, .held)
	// A step is done when its fact is stored or the issue's state is past it; a later step done implies the earlier.
	// The task is done only once the choice stands (deciding or decided): an issue that failed or was cancelled after
	// the choice was stored never had it told to the product, so its task step is failed or not reached.
	Set chosen = (row.selectedOption '= "")
	Set done(3) = (state = "deciding") || (state = "decided")
	Set done(2) = done(3) || chosen || (analysedAt '= "") || ($ListFind($ListBuild("awaiting_decision", "deciding", "decided"), state) > 0)
	Set done(1) = done(2) || (raisedAt '= "") || (state = "analysing")
	Set reached = 0
	For i = 1:1:3 {
		If done(i) {
			Set step(i) = "done"
		} ElseIf 'reached {
			Set reached = 1, step(i) = $Select(live: "in_progress", state = "failed": "failed", 1: "not_reached")
		} Else {
			Set step(i) = $Select(live: "waiting", 1: "not_reached")
		}
	}
	Set raise = {"state": (step(1))}
	Do ..SetTime(raise, "at", $Select('done(1): "", sim: row.raisedAt, 1: raisedAt))
	Do ..SetText(raise, "issueUid", $Select(sim || 'done(1): "", 1: row.productIssueUid))
	Do ..SetText(raise, "kpiName", $Select(sim: "", row.route = "kpi": ..#DECISIONKPI, 1: ""))
	Set analyse = {"state": (step(2))}
	Do ..SetTime(analyse, "at", $Select(done(2): analysedAt, 1: ""))
	Do ..SetText(analyse, "processName", $Select(sim: "", row.linkedAt '= "": ##class(Contrast.Handoff.DecisionIssueRaise).#PROCESS, 1: ""))
	Set task = {"state": (step(3))}
	Do ..SetTime(task, "at", $Select(chosen || done(3): row.decidedAt, 1: ""))
	Do ..SetText(task, "workflowTaskId", $Select(sim: "", 1: row.workflowTaskId))
	Quit {"raise": (raise), "analyse": (analyse), "task": (task)}
}

/// When the product is first known to have held the issue of <var>row</var>: the earlier of the time the product's
/// analysis process brought it to us (the link) and, on route <code>api</code>, the delivery of its raise hand-off,
/// which ends only once the product has the issue (and may end after the analysis); "" before either. The delivery is
/// read as committed data (<method>Committed</method>), with no wait once <var>held</var> is 1, and <var>held</var> set to
/// 1 when it is found held.
ClassMethod RaisedAt(row As Contrast.Data.DecisionIssue, ByRef held As %Boolean = 0) As %String [ Private ]
{
	Set at = row.linkedAt
	If row.route = "api" {
		Set delivered = ..Committed($Select(held: 0, 1: ..#COMMITTEDWAIT), .found, "SELECT deliveredAt FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_issue_raise' AND objectId = ? AND state = 'delivered' ORDER BY deliveredAt", row.workspaceId, row.id)
		If (delivered '= "") && ((at = "") || (delivered ']] at)) Set at = delivered
		If found Set held = 1
	}
	Quit at
}

/// When the analysis of <var>row</var> completed, as audited (<code>analysis_completed</code>) and committed
/// (<method>Committed</method>), with no wait once <var>held</var> is 1, and <var>held</var> set to 1 when it is found
/// held; "" before.
ClassMethod AnalysedAt(row As Contrast.Data.DecisionIssue, ByRef held As %Boolean = 0) As %String [ Private ]
{
	Set at = ..Committed($Select(held: 0, 1: ..#COMMITTEDWAIT), .found, "SELECT ""at"" AS completedAt FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'analysis_completed' AND generation = ? AND objectType = 'decision_issue' AND objectId = ? ORDER BY ""at""", row.workspaceId, row.generation, row.id)
	If found Set held = 1
	Quit at
}

/// The wait, in whole seconds, of a read of committed data for a row another process's open transaction holds: the
/// SQL lock timeout counts whole seconds, and 0 does not wait at all.
Parameter COMMITTEDWAIT = 1;

/// The first column of the first row <var>sql</var> answers with <var>args</var>, read as committed data: at READ
/// COMMITTED, so a row another process has written in a transaction not yet committed is never read. Such a row is
/// waited for <var>wait</var> seconds at most; a row still held then (SQLCODE -114) reads as not there yet, "", with
/// <var>held</var> 1, no error and no log line, and the next read shows it. The process's isolation and lock timeout
/// are restored after, also when the read fails; any other SQL error is thrown. Public so that the restore on a thrown
/// error can be tested.
ClassMethod Committed(wait As %Integer, Output held As %Boolean, sql As %String, args...) As %String
{
	Set isolation = $System.SQL.Util.GetOption("IsolationMode"), timeout = $System.SQL.Util.GetOption("ProcessLockTimeout")
	Do $System.SQL.Util.SetOption("IsolationMode", 1), $System.SQL.Util.SetOption("ProcessLockTimeout", wait)
	Set value = "", held = 0
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
		If (rs.%SQLCODE = 0) && rs.%Next(.sc) Set value = rs.%GetData(1)
		If rs.%SQLCODE = -114 Set held = 1
		If (rs.%SQLCODE < 0) && 'held Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	} Catch ex {
		Do $System.SQL.Util.SetOption("IsolationMode", isolation), $System.SQL.Util.SetOption("ProcessLockTimeout", timeout)
		// A row still held when the wait ends is not there yet; any other fault is the caller's to answer.
		If ex.%IsA("%Exception.SQL") && (ex.Code = -114) Set held = 1 Quit
		Throw ex
	}
	Do $System.SQL.Util.SetOption("IsolationMode", isolation), $System.SQL.Util.SetOption("ProcessLockTimeout", timeout)
	Quit value
}

/// Sets <var>key</var> of <var>object</var> to the instant of the stored UTC time <var>timestamp</var>, or null.
ClassMethod SetTime(object As %DynamicObject, key As %String, timestamp As %String) [ Private ]
{
	If timestamp = "" Do object.%Set(key, "", "null") Quit
	Do object.%Set(key, $Translate($Extract(timestamp, 1, 19), " ", "T")_"Z")
}

/// Sets <var>key</var> of <var>object</var> to the text <var>value</var>, or null when it is empty.
ClassMethod SetText(object As %DynamicObject, key As %String, value As %String) [ Private ]
{
	Do object.%Set(key, value, $Select(value = "": "null", 1: "string"))
}

/// The opaque cursor of the page that starts after part <var>partId</var>: base64url, with no padding, of
/// <code>&lt;workspaceId&gt;.&lt;generation&gt;.&lt;partId&gt;</code>.
ClassMethod Cursor(workspaceId As %String, generation As %Integer, partId As %String) As %String
{
	Set text = $System.Encryption.Base64Encode($ZConvert(workspaceId_"."_generation_"."_partId, "O", "UTF8"), 1)
	Quit $Translate(text, "+/=", "-_")
}

/// The part id a cursor starts after, or "" when the cursor was not minted by <method>Cursor</method> for this
/// workspace and generation.
ClassMethod CursorPart(cursor As %String, workspaceId As %String, generation As %Integer) As %String
{
	If '$Match(cursor, "[A-Za-z0-9_-]{1,512}") Quit ""
	Set text = $Translate(cursor, "-_", "+/")
	Set text = text_$Extract("===", 1, (4 - ($Length(text) # 4)) # 4)
	Try {
		Set plain = $ZConvert($System.Encryption.Base64Decode(text), "I", "UTF8")
	} Catch {
		Set plain = ""
	}
	Set pieces = $Length(plain, ".")
	If pieces < 3 Quit ""
	Set partId = $Piece(plain, ".", pieces), gen = $Piece(plain, ".", pieces - 1)
	Set ws = $Piece(plain, ".", 1, pieces - 2)
	If (ws '= workspaceId) || (gen '= generation) || '$Match(partId, "PART[0-9]{3}") Quit ""
	If ..Cursor(workspaceId, generation, partId) '= cursor Quit ""
	Quit partId
}

/// Whether every query parameter of the request is one of <var>names</var> (comma separated) and none is given
/// twice. Otherwise it has answered <code>400 bad_request</code> naming the first parameter that is not.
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

/// Whether the request gives query parameter <var>name</var> with an empty value.
ClassMethod GivenEmpty(name As %String) As %Boolean [ Private ]
{
	Quit $Data(%request.Data(name, 1)) && ($Get(%request.Data(name, 1)) = "")
}

/// The value of query parameter <var>name</var>, or <var>default</var> when the request does not give it.
ClassMethod Parameter(name As %String, default As %String = "") As %String [ Private ]
{
	Quit $Get(%request.Data(name, 1), default)
}

/// Whether <var>episodeId</var> has the form of a shortage episode's id.
ClassMethod IsEpisodeId(episodeId As %String) As %Boolean [ Private ]
{
	Quit $Match(episodeId, "se-[0-9]+-PART[0-9]{3}-[0-9]+")
}

/// Answers <code>404 not_found</code> for an episode this workspace does not have, in the person's words.
ClassMethod NoEpisode() As %Status [ Private ]
{
	Quit ##class(Contrast.API.Errors).Send("not_found", , "No shortage by that name in this workspace.")
}

/// Answers <code>400 bad_request</code> naming <var>field</var> and <var>reason</var>; a handler quits with it.
ClassMethod BadRequest(field As %String, reason As %String) As %Status [ Private ]
{
	Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": (field), "reason": (reason)})
}

/// Answers <code>400 bad_request</code> naming <var>field</var> and <var>reason</var>, with <var>message</var> when
/// given, and returns 0, for the checks that answer whether to go on.
ClassMethod Refused(field As %String, reason As %String, message As %String = "") As %Boolean [ Private ]
{
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (field), "reason": (reason)}, message)
	Quit 0
}

}
