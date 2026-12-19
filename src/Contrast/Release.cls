/// <p><b>In short.</b> Previews a selection of orders, approves it as a release with its reservations and its packing
/// task, and records dock receipts. The routes enter by <method>Preview</method>, <method>Approve</method>,
/// <method>List</method>, <method>Get</method>, <method>Cancel</method>, <method>StartPacking</method>,
/// <method>PreviewReceipt</method> and <method>Receive</method>, and answer an error with <method>Send</method>. It
/// never returns with a transaction open or the workspace lock held, and an approval never writes only some of its
/// rows: all of them are one transaction.</p>
/// Releases: the preview of a selection of orders, its approval, and the release record that the routes answer with.
/// <p><method>Preview</method> and <method>Approve</method> take the workspace lock, run the engine's release check and
/// write their rows; <method>List</method> and <method>Get</method> only read. Each returns $$$OK with its answer, or
/// an error status of ours (<class>Contrast.Engine</class>), which the route answers with <method>Send</method> once the
/// lock is released. On every return the transaction level is the one it was entered at and the lock is released.</p>
/// <p>One approval writes, in one transaction: the release, a reservation per pick, the packing task with its manifest,
/// the hand-offs, the operation of the packing hand-off, the preview's new state, the workspace's counters, the audit
/// event and the next plan.</p>
Class Contrast.Release [ Abstract ]
{

/// The most orders a preview may name, and the most a selection holds.
Parameter MAXORDERS = 504;

/// The default and the largest page of <code>GET /releases</code>.
Parameter PAGELIMIT = 50;

Parameter PAGEMAX = 200;

/// The first word of a list cursor, so a cursor of another list is never read as one of ours.
Parameter CURSORKIND = "releases";

/// Seconds from the first attempt of its hand-off by which the product must confirm a start of packing.
Parameter STARTSECONDS = 60;

/// The longest, in seconds from a receipt's commit, that a read leaves the effects to the receipt's job rather than
/// computing them itself.
Parameter EFFECTSWAIT = 60;


/// <code>POST /releases/preview</code>. <var>ws</var> and <var>body</var> are <code>Resolve</code>'s. The body holds
/// exactly one of <code>{"selection": "due_now"}</code> or <code>{"orderIds": [...]}</code> (1 to 504 order ids, each
/// once). Under the lock the engine's release check runs on the workspace as it is: an id that is not an open order
/// answers <code>not_found</code>, an order already released <code>already_released</code>, an order that is not ready
/// is left out and listed in <code>excluded</code>, and a selection with no ready order answers
/// <code>invalid_state</code> (<code>nothing_ready</code>). Otherwise it stores one valid preview, which reserves
/// nothing, and <var>answer</var> is <code>{context, previewToken, expiresAt, releaseDigest, totals, perPart, orders,
/// excluded}</code>.
ClassMethod Preview(ws As %DynamicObject, body As %DynamicObject, Output answer As %DynamicObject) As %Status
{
	Set answer = "", entry = $TLevel, locked = 0, sc = $$$OK, workspaceId = ws.workspaceId
	Kill ^||Contrast.ReleaseSay
	Try {
		Set request = ..PreviewRequest(body)
		If '##class(Contrast.Workspace).Lock(workspaceId, .generation) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1
		Do ..UnderLock(ws, generation)
		Set check = ##class(Contrast.Engine).ReleaseCheck(workspaceId, generation, request)

		// Refusals of named orders: a name that is no open order first, then an order already released.
		Set excluded = check.excluded, unknown = 0, released = [], releaseIds = []
		Set iter = check.refused.%GetIterator()
		While iter.%GetNext(.key, .item) {
			If (item.reason = "unknown") || (item.reason = "not_open") {
				Set unknown = 1
			} ElseIf item.reason = "already_released" {
				Do released.%Push(item.orderId)
				If '$Data(seen(" "_item.releaseId)) Set seen(" "_item.releaseId) = "" Do releaseIds.%Push(item.releaseId)
			} Else {
				Do excluded.%Push(item)
			}
		}
		If unknown $$$ThrowStatus(..Refuse("not_found", , "One of the chosen orders is not an open order of this workspace."))
		If released.%Size() $$$ThrowStatus(..Refuse("already_released", {"orderIds": (released), "releaseIds": (releaseIds)}, "One of the chosen orders is already in a release."))
		If check.accepted.%Size() = 0 {
			$$$ThrowStatus(..Refuse("invalid_state", {"state": "nothing_ready", "allowed": ["ready"]}, "None of the chosen orders is ready to pack."))
		}

		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
		If '$IsObject(row) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row could not be read under the lock"))
		Do ..Names(workspaceId, generation, .names)
		$$$ThrowOnError(..ManifestOf(.names, check.accepted, .orders, .perPart))
		Set now = ..Now(), ttl = +##class(Contrast.Setup).Setting("CONTRAST_PREVIEW_TTL_SECONDS")
		Set preview = ##class(Contrast.Data.Preview).%New()
		Set preview.workspaceId = workspaceId, preview.generation = generation, preview.id = ..NewToken()
		Set preview.state = "valid", preview.selection = $Select(check.%GetTypeOf("selection") = "string": check.selection, 1: "")
		Set preview.orderIds = ..AcceptedIds(check.accepted).%ToJSON()
		Do preview.excluded.Write(..StoredExcluded(excluded).%ToJSON())
		Do preview.picks.Write(..Picks(check.accepted).%ToJSON())
		Set preview.releaseDigest = check.releaseDigest, preview.rulesHash = check.rulesHash
		Set preview.planId = row.currentPlanId, preview.workspaceRevision = row.revision
		Set preview.orderCount = check.totals.orders, preview.basketCount = check.totals.baskets
		Set preview.unitCount = check.totals.units, preview.lotCount = check.totals.lots
		Set preview.createdAt = now, preview.expiresAt = ..Later(ttl)
		TStart
		$$$ThrowOnError(preview.%Save())
		TCommit

		Set answer = {}
		Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
		Do answer.%Set("previewToken", preview.id)
		Do answer.%Set("expiresAt", ..Instant(preview.expiresAt))
		Do answer.%Set("releaseDigest", preview.releaseDigest)
		Do answer.%Set("totals", ..Totals(check.totals))
		Do answer.%Set("perPart", perPart)
		Do answer.%Set("orders", orders)
		Do answer.%Set("excluded", ..ExcludedOf(.names, excluded))
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit sc
}

/// <code>POST /releases</code>, in this order: the body (<code>{"previewToken": "pv-..."}</code>); the stored answer of
/// the request's key; the lock; the stored answer again, so a second click waits for the first and gets its answer;
/// the workspace and its generation; then the preview: unknown in this generation or expired,
/// <code>preview_expired</code>; already used, <code>stale_preview</code>; an order of it already released,
/// <code>already_released</code>; the release check run again on the workspace as it is, whose digest must equal the
/// preview's, else <code>stale_preview</code> with what changed. Then one transaction writes the approval and
/// publishes the next plan. <var>answer</var> is <code>{context, release, handoffOperation}</code>, stored for the key
/// inside the transaction. <var>answered</var> is 1 when a stored answer was sent; the route then writes nothing.
ClassMethod Approve(ws As %DynamicObject, body As %DynamicObject, Output answer As %DynamicObject, Output answered As %Boolean) As %Status
{
	Set answer = "", answered = 0, entry = $TLevel, locked = 0, sc = $$$OK, workspaceId = ws.workspaceId
	Kill ^||Contrast.ReleaseSay
	Try {
		Set token = ..ApprovalToken(body)
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		If '##class(Contrast.Workspace).Lock(workspaceId, .generation) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		Do ..UnderLock(ws, generation)

		// The preview: known in this generation, not expired, not used.
		Set preview = ##class(Contrast.Data.Preview).KeyIdxOpen(workspaceId, token)
		If '$IsObject(preview) || (preview.generation '= generation) || (preview.state = "expired") || (..Now() ] preview.expiresAt) {
			$$$ThrowStatus(..Refuse("preview_expired"))
		}
		If preview.state = "used" {
			$$$ThrowStatus(..Refuse("stale_preview", {"changes": [], "previewState": "used"}, "The orders of this preview are already released; preview the release again."))
		}

		// No order of the preview may be in a release that stands.
		Set orderIds = ##class(%DynamicArray).%FromJSON(preview.orderIds), released = [], releaseIds = []
		Set iter = orderIds.%GetIterator()
		While iter.%GetNext(.key, .orderId) {
			Set releaseId = $Get(^Contrast.OrderRelease(workspaceId, generation, orderId))
			If releaseId = "" Continue
			Set release = ##class(Contrast.Data.Release).KeyIdxOpen(workspaceId, releaseId)
			If '$IsObject(release) || (release.state '= "released") Continue
			Do released.%Push(orderId)
			If '$Data(seen(" "_releaseId)) Set seen(" "_releaseId) = "" Do releaseIds.%Push(releaseId)
		}
		If released.%Size() $$$ThrowStatus(..Refuse("already_released", {"orderIds": (released), "releaseIds": (releaseIds)}, "One of these orders is already in a release."))

		// The engine again, on the workspace as it is now: the release goes ahead only when its digest is the preview's.
		Set check = ##class(Contrast.Engine).ReleaseCheck(workspaceId, generation, {"orderIds": (orderIds)})
		If (check.%GetTypeOf("releaseDigest") '= "string") || (check.releaseDigest '= preview.releaseDigest) {
			$$$ThrowStatus(..Refuse("stale_preview", {"changes": (..Changes(preview, check))}, "The orders changed since this preview; preview the release again."))
		}

		Set cid = $Get(^||Contrast.Request("cid"))
		If cid = "" Set cid = ##class(Contrast.API.Errors).NewCid()
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
		If '$IsObject(row) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row could not be read under the lock"))
		$$$ThrowOnError(..Manifest(workspaceId, generation, check.accepted, .orders, .perPart))
		Set approvedBy = $Select(ws.kind = "visitor": "visitor", 1: "local")
		Set route = ##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE")

		TStart
		// The demo's limits on releases, packing tasks a day and events, before any write: the release's row and the
		// move of the revision below are the takes of releases and events, the day's count of tasks is set here.
		Set utcDate = $ZDate($ZTimeStamp, 3)
		$$$ThrowOnError(##class(Contrast.Workspace).QuotaLocks(ws, "releases,daily_tasks,events", utcDate))
		$$$ThrowOnError(##class(Contrast.Workspace).Quota(ws, "releases", utcDate))
		$$$ThrowOnError(##class(Contrast.Workspace).Quota(ws, "daily_tasks", utcDate))
		$$$ThrowOnError(##class(Contrast.Workspace).Quota(ws, "events", utcDate))
		// Set, not $Increment, so a rolled-back approval gives its number back; the lock keeps it ours alone.
		Set n = $Get(^Contrast.Seq(workspaceId, generation, "rel")) + 1, ^Contrast.Seq(workspaceId, generation, "rel") = n
		Set releaseId = "rel-"_generation_"-"_n, taskId = "pk-"_generation_"-"_n
		Set planIdBefore = row.currentPlanId, planIdAfter = "pl-"_generation_"-"_(row.planRevision + 1), now = ..Now()
		Set planningDate = row.planningDate
		// The row is changed by SQL below; an object left open would give the answer's context its old values.
		Kill row

		Set release = ##class(Contrast.Data.Release).%New()
		Set release.workspaceId = workspaceId, release.generation = generation, release.id = releaseId
		Set release.state = "released", release.previewId = preview.id, release.orderIds = ..AcceptedIds(check.accepted).%ToJSON()
		Set release.orderCount = check.totals.orders, release.basketCount = check.totals.baskets
		Set release.unitCount = check.totals.units, release.lotCount = check.totals.lots
		Set release.releaseDigest = check.releaseDigest, release.rulesHash = check.rulesHash
		Set release.planningDate = planningDate, release.planIdBefore = planIdBefore, release.planIdAfter = planIdAfter
		Set release.approvedBy = approvedBy, release.idempotencyKey = $Get(^||Contrast.Request("key"))
		Set release.approvedAt = now, release.correlationId = cid
		$$$ThrowOnError(release.%Save())

		// A reservation per pick, and the release of each order.
		Set iter = check.accepted.%GetIterator()
		While iter.%GetNext(.key, .item) {
			Set picks = item.picks.%GetIterator()
			While picks.%GetNext(.k, .pick) {
				Set reservation = ##class(Contrast.Data.Reservation).%New()
				Set reservation.workspaceId = workspaceId, reservation.generation = generation, reservation.releaseId = releaseId
				Set reservation.orderId = item.orderId, reservation.lotId = pick.lotId, reservation.partId = pick.partId
				Set reservation.quantity = pick.quantity, reservation.state = "active", reservation.createdAt = now
				$$$ThrowOnError(reservation.%Save())
				Set lots(" "_pick.lotId) = pick.lotKind
			}
			Set ^Contrast.OrderRelease(workspaceId, generation, item.orderId) = releaseId
		}

		// The packing task with its manifest. Without the product's workflow it is open at once.
		Set task = ##class(Contrast.Data.PackingTask).%New()
		Set task.workspaceId = workspaceId, task.generation = generation, task.id = taskId, task.releaseId = releaseId
		Set task.subject = "Contrast packing "_workspaceId_"/"_taskId
		Set manifest = {"orders": (orders), "perPart": (perPart), "totals": (..Totals(check.totals))}
		Do task.manifest.Write(##class(Contrast.Engine).Module().canonical."canonical_json"(manifest.%ToJSON()))
		If route = "table" {
			Set task.state = "open", task.openedAt = now
		} Else {
			Set task.state = "pending"
		}
		$$$ThrowOnError(task.%Save())

		// The hand-offs: the packing task, and in the base workspace the product's reserved quantity of each supplied lot.
		Set handoffId = ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "packing_task_create", "packing_task", taskId, {}, cid)
		If ws.kind = "base" {
			Set lot = ""
			For {
				Set lot = $Order(lots(lot), 1, kind)
				Quit:lot=""
				If kind = "supplied" Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "reservation_mirror", "product_lot", $Extract(lot, 2, *), {}, cid)
				// A received lot's whole record, its reserved quantity with it, is written by the one kind that owns it.
				If kind = "receipt" Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "receipt_mirror", "product_lot", ##class(Contrast.Handoff.ReceiptMirror).ProductUid($Extract(lot, 2, *)), {}, cid)
			}
		}

		// The operation the page follows: done at once without the workflow, else the hand-off's handler moves it.
		Set operationId = ""
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "handoff", "packing_task", taskId, "pending", cid))
		If route = "table" {
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "handoff", "packing_task", taskId, "succeeded", cid))
		}

		Set preview.state = "used", preview.usedByReleaseId = releaseId
		$$$ThrowOnError(preview.%Save())
		&sql(UPDATE Contrast_Data.Workspace SET revision = revision + 1, releasesTotal = releasesTotal + 1 WHERE id = :workspaceId)
		If (SQLCODE '= 0) || (%ROWCOUNT '= 1) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row was not updated: SQLCODE "_SQLCODE))
		Set detail = {"previewId": (preview.id), "orders": (check.totals.orders), "baskets": (check.totals.baskets), "units": (check.totals.units), "lots": (check.totals.lots), "planIdBefore": (planIdBefore), "planIdAfter": (planIdAfter)}
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "release_approved", approvedBy, cid, "release", releaseId, detail))

		// The next plan, in the same transaction; it must be the plan the release names.
		$$$ThrowOnError(##class(Contrast.Engine).Plan(workspaceId, generation, cid, .plan, .durationMs, .input))
		$$$ThrowOnError(##class(Contrast.Engine).Publish(plan, workspaceId, generation, cid, 0, .planId, durationMs, input, "release"))
		If planId '= planIdAfter $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the release published "_planId_" where it names "_planIdAfter))
		Do ..CheckLots(workspaceId, generation, .lots)

		// A test can make the approval fail here, just before its commit.
		If ..FailAt("release_commit") {
			While $TLevel > entry {
				TRollback 1
			}
			Kill ^Contrast.TestFailAt("release_commit")
			Do ##class(Contrast.Workspace).Unlock(workspaceId)
			Set locked = 0
			Do ##class(Contrast.Log).Write("warn", "fail_point", "release_commit", cid, workspaceId, generation)
			$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the test fail point release_commit was reached"))
		}

		Set answer = {}
		Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
		Do answer.%Set("release", ..Record(workspaceId, releaseId, 1))
		Do answer.%Set("handoffOperation", ..Operation(workspaceId, operationId, handoffId))
		$$$ThrowOnError(##class(Contrast.Workspace).Remember(201, answer))
		TCommit
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit sc
}

/// <code>GET /releases</code>: <var>answer</var> is <code>{context, items, page}</code>, the releases of the
/// workspace's current generation, newest first, each without its orders; <var>state</var> is "" for every state, or
/// <code>released</code> or <code>cancelled</code>. <var>cursor</var> is "" for the first page, else the
/// <code>nextCursor</code> of the page before; a cursor this list did not make, or made for another workspace,
/// generation or filter, is refused as <code>bad_request</code>. No lock; it writes nothing.
ClassMethod List(ws As %DynamicObject, state As %String, limit As %Integer, cursor As %String, Output answer As %DynamicObject) As %Status
{
	Set answer = "", sc = $$$OK, workspaceId = ws.workspaceId, generation = ws.generation
	Kill ^||Contrast.ReleaseSay
	Try {
		Set before = ""
		If cursor '= "" {
			Set before = ..ReadCursor(cursor, workspaceId, generation, state)
			If before = "" $$$ThrowStatus(..Refuse("bad_request", {"field": "cursor", "reason": "malformed"}, "This page link is not valid any more; open the list again."))
		}
		If state = "" {
			Set rs = ..Rows("SELECT id FROM Contrast_Data.Release WHERE workspaceId = ? AND generation = ?", workspaceId, generation)
		} Else {
			Set rs = ..Rows("SELECT id FROM Contrast_Data.Release WHERE workspaceId = ? AND generation = ? AND state = ?", workspaceId, generation, state)
		}
		Set total = 0
		While rs.%Next() {
			Set id = rs.%GetData(1), found(+$Piece(id, "-", 3)) = id, total = total + 1
		}
		Set items = [], n = before, last = ""
		For {
			Set n = $Order(found(n), -1)
			Quit:n=""
			If items.%Size() = limit Quit
			Do items.%Push(..Record(workspaceId, found(n), 0))
			Set last = n
		}
		Set next = $Select((n '= "") && (last '= ""): ..MakeCursor(workspaceId, generation, state, last), 1: "")
		Set page = {}
		Do page.%Set("limit", limit, "number")
		If next = "" {
			Do page.%Set("nextCursor", "", "null")
		} Else {
			Do page.%Set("nextCursor", next)
		}
		Do page.%Set("total", total, "number")
		Set answer = {}
		Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
		Do answer.%Set("items", items)
		Do answer.%Set("page", page)
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	Quit sc
}

/// <code>GET /releases/{releaseId}</code>: <var>answer</var> is <code>{context, release}</code> with the whole
/// release, its manifest included. No release of that id in this workspace: <code>not_found</code>; a release of an
/// earlier generation: <code>generation_ended</code>. No lock; it writes nothing.
ClassMethod Get(ws As %DynamicObject, releaseId As %String, Output answer As %DynamicObject) As %Status
{
	Set answer = "", sc = $$$OK, workspaceId = ws.workspaceId
	Kill ^||Contrast.ReleaseSay
	Try {
		Set release = ..Record(workspaceId, releaseId, 1, .generation)
		If '$IsObject(release) $$$ThrowStatus(..Refuse("not_found", , "There is no release by that name in this workspace."))
		If generation '= ws.generation {
			$$$ThrowStatus(..Refuse("generation_ended", {"currentGeneration": (+ws.generation)}, "This release belongs to the workspace before its last reset."))
		}
		Set answer = {}
		Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
		Do answer.%Set("release", release)
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	Quit sc
}

/// <code>POST /releases/{releaseId}/cancel</code>, in this order: the body (none, <code>{}</code>, or
/// <code>{"reason": "..."}</code> with 0 to 500 characters); the stored answer of the request's key; the lock; the
/// stored answer again; the workspace and its generation; then the release: none of that id in this workspace,
/// <code>not_found</code>; of an earlier generation, <code>generation_ended</code>; already cancelled,
/// <code>invalid_state</code>; its packing started, <code>cancel_refused</code>.
/// <p>Then one transaction: first the limit on a generation's events, as the approval and the receipt take it
/// (<method>Quota</method> of <class>Contrast.Workspace</class>; at the limit <code>quota_exceeded</code> and nothing
/// changes), then the release <code>cancelled</code>, its reservations <code>released</code>, its orders
/// free to be released again, its packing task <code>cancelled</code>, the operations still waiting on that packing task
/// ended as <code>failed</code>, the hand-off that withdraws the product's task (none without the product's workflow),
/// in the base workspace the product's reserved quantity of each supplied lot it held, the workspace's revision, the
/// audit event and the next plan. <var>answer</var> is <code>{context, release}</code>, stored for the key inside the
/// transaction; <var>answered</var> is 1 when a stored answer was sent.</p>
/// <p>A release can be cancelled whatever became of the creation of its packing task, a failed one included: a hand-off
/// is tried again, an approval never.</p>
ClassMethod Cancel(ws As %DynamicObject, releaseId As %String, body As %DynamicObject, Output answer As %DynamicObject, Output answered As %Boolean) As %Status
{
	Set answer = "", answered = 0, entry = $TLevel, locked = 0, sc = $$$OK, workspaceId = ws.workspaceId
	Kill ^||Contrast.ReleaseSay
	Try {
		Set reason = ..CancelReason(body)
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		If '##class(Contrast.Workspace).Lock(workspaceId, .generation) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		Do ..UnderLock(ws, generation)

		Set release = ..Known(workspaceId, releaseId, generation)
		Set task = ##class(Contrast.Data.PackingTask).WsReleaseIdIdxOpen(workspaceId, releaseId)
		If (release.state = "cancelled") || ($IsObject(task) && (task.state = "cancelled")) {
			$$$ThrowStatus(..Refuse("invalid_state", {"state": "cancelled", "allowed": ["released"]}, "This release is already cancelled."))
		}
		If $IsObject(task) && (task.state = "started") {
			$$$ThrowStatus(..Refuse("cancel_refused", , "Packing has started for this release, so it can no longer be cancelled; record a correction instead."))
		}
		If '$IsObject(task) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the release "_releaseId_" has no packing task"))

		Set cid = $Get(^||Contrast.Request("cid"))
		If cid = "" Set cid = ##class(Contrast.API.Errors).NewCid()
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
		If '$IsObject(row) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row could not be read under the lock"))
		Set planIdBefore = row.currentPlanId, planIdAfter = "pl-"_generation_"-"_(row.planRevision + 1)
		Set planningDate = $ZDate(row.planningDate, 3)
		// The row is changed by SQL below; an object left open would give the answer's context its old values.
		Kill row
		Set cancelledBy = $Select(ws.kind = "visitor": "visitor", 1: "local")
		Set manifest = ##class(%DynamicObject).%FromJSON(..Text(task.manifest))
		Set taskId = task.id, stateBefore = task.state, now = ..Now()
		Do ..PendingOperations(workspaceId, generation, taskId, .waiting)

		TStart
		// The limit on a generation's events, before any row changes: the cancel's move of the revision is its take.
		Set utcDate = $ZDate($ZTimeStamp, 3)
		$$$ThrowOnError(##class(Contrast.Workspace).Quota(ws, "events", utcDate))
		Set release.state = "cancelled", release.cancelledAt = now, release.cancelledBy = cancelledBy
		$$$ThrowOnError(release.%Save())
		&sql(UPDATE Contrast_Data.Reservation SET state = 'released', releasedAt = :now WHERE workspaceId = :workspaceId AND releaseId = :releaseId AND state = 'active')
		If SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the reservations were not released: SQLCODE "_SQLCODE))

		// Its orders may be released again.
		Set orderIds = ##class(%DynamicArray).%FromJSON(release.orderIds)
		Set iter = orderIds.%GetIterator()
		While iter.%GetNext(.key, .orderId) {
			If $Get(^Contrast.OrderRelease(workspaceId, generation, orderId)) = releaseId Kill ^Contrast.OrderRelease(workspaceId, generation, orderId)
		}

		Set task.state = "cancelled", task.cancelledAt = now
		$$$ThrowOnError(task.%Save())
		// A page that follows the packing hand-off, or the start of packing, stops waiting.
		For i = 1:1:$Get(waiting) {
			Set operationId = waiting(i)
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "handoff", "packing_task", taskId, "failed", cid, {"packingTaskId": (taskId), "state": "cancelled"}, "invalid_state"))
		}

		// The product's task is withdrawn after the commit; in the base workspace the product's reserved quantities follow.
		Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "packing_task_cancel", "packing_task", taskId, {}, cid)
		If ws.kind = "base" {
			Set orders = manifest.orders.%GetIterator()
			While orders.%GetNext(.key, .order) {
				Set picks = order.picks.%GetIterator()
				While picks.%GetNext(.k, .pick) {
					If (pick.lotKind = "supplied") || (pick.lotKind = "receipt") Set lots(" "_pick.lotId) = pick.lotKind
				}
			}
			Set lot = ""
			For {
				Set lot = $Order(lots(lot), 1, kind)
				Quit:lot=""
				If kind = "supplied" Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "reservation_mirror", "product_lot", $Extract(lot, 2, *), {}, cid)
				If kind = "receipt" Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "receipt_mirror", "product_lot", ##class(Contrast.Handoff.ReceiptMirror).ProductUid($Extract(lot, 2, *)), {}, cid)
			}
		}

		&sql(UPDATE Contrast_Data.Workspace SET revision = revision + 1 WHERE id = :workspaceId)
		If (SQLCODE '= 0) || (%ROWCOUNT '= 1) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row was not updated: SQLCODE "_SQLCODE))
		Set detail = {"reason": (reason), "planningDate": (planningDate), "packingTaskId": (taskId), "packingStateBefore": (stateBefore), "planIdBefore": (planIdBefore), "planIdAfter": (planIdAfter)}
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "release_cancelled", cancelledBy, cid, "release", releaseId, detail))

		// The next plan, in the same transaction: the cancelled orders take stock again in queue order.
		$$$ThrowOnError(##class(Contrast.Engine).Plan(workspaceId, generation, cid, .plan, .durationMs, .input))
		$$$ThrowOnError(##class(Contrast.Engine).Publish(plan, workspaceId, generation, cid, 0, .planId, durationMs, input, "cancel"))
		If planId '= planIdAfter $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the cancel published "_planId_" where it names "_planIdAfter))

		Set answer = {}
		Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
		Do answer.%Set("release", ..Record(workspaceId, releaseId, 1))
		$$$ThrowOnError(##class(Contrast.Workspace).Remember(200, answer))
		TCommit
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit sc
}

/// <code>POST /releases/{releaseId}/packing/start</code>, called after the route's readiness guard, in this order:
/// the body (none, or <code>{}</code>); the stored answer of the request's key; the lock; the stored answer again; the
/// workspace and its generation; the release (<code>not_found</code>, <code>generation_ended</code>); its packing task
/// must be <code>open</code>, else <code>invalid_state</code> with the packing task's state. Nothing here changes the
/// workspace's revision.
/// <p>With the product's workflow, one transaction writes an operation and the hand-off that answers the product's task
/// <code>Started</code> after the commit; the packing process then records the start. A start already waiting for its
/// hand-off is answered with its own operation, so a second click never writes a second hand-off. <var>answer</var> is
/// <code>{operation, context}</code> and <var>httpStatus</var> 202.</p>
/// <p>Without it (<code>CONTRAST_PACKING_ROUTE</code> <code>table</code>) the packing task is marked
/// <code>started</code> at once: <var>answer</var> is <code>{context, release}</code> and <var>httpStatus</var> 200.
/// Either answer is stored for the key inside the transaction.</p>
ClassMethod StartPacking(ws As %DynamicObject, releaseId As %String, body As %DynamicObject, Output answer As %DynamicObject, Output httpStatus As %Integer, Output answered As %Boolean) As %Status
{
	Set answer = "", httpStatus = "", answered = 0, entry = $TLevel, locked = 0, sc = $$$OK, workspaceId = ws.workspaceId
	Kill ^||Contrast.ReleaseSay
	Try {
		If $IsObject(body) {
			Set iter = body.%GetIterator()
			If iter.%GetNext(.key) $$$ThrowStatus(..BadField("body", "unknown"))
		}
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		If '##class(Contrast.Workspace).Lock(workspaceId, .generation) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		Do ..UnderLock(ws, generation)

		Set release = ..Known(workspaceId, releaseId, generation)
		Set task = ##class(Contrast.Data.PackingTask).WsReleaseIdIdxOpen(workspaceId, releaseId)
		If '$IsObject(task) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the release "_releaseId_" has no packing task"))
		Set state = ..PackingState(task)
		If state '= "open" {
			Set say = $Case(state, "pending": "The packing task is not in the packing worklist yet; wait until it is open.",
				"failed": "The packing task was not sent to Supply Chain Orchestrator; send it again first.",
				"started": "Packing has already started for this release.", : "This release was cancelled, so packing cannot start.")
			$$$ThrowStatus(..Refuse("invalid_state", {"state": (state), "allowed": ["open"]}, say))
		}
		Set cid = $Get(^||Contrast.Request("cid"))
		If cid = "" Set cid = ##class(Contrast.API.Errors).NewCid()
		Set taskId = task.id

		If ##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE") = "table" {
			TStart
			Set task.state = "started", task.startedAt = ..Now()
			$$$ThrowOnError(task.%Save())
			Set detail = {"releaseId": (releaseId)}
			Do detail.%Set("workflowTaskId", "", "null")
			Do detail.%Set("route", "table")
			$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "packing_started", $Select(ws.kind = "visitor": "visitor", 1: "local"), cid, "packing_task", taskId, detail))
			Set answer = {}
			Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
			Do answer.%Set("release", ..Record(workspaceId, releaseId, 1))
			$$$ThrowOnError(##class(Contrast.Workspace).Remember(200, answer))
			TCommit
			Set httpStatus = 200
			Quit
		}

		// A start already waiting for its hand-off answers with that start's operation.
		Set handoffId = "", operationId = ""
		Set rs = ..Rows("SELECT id, payload FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = ? AND kind = 'packing_task_start' AND objectId = ? AND state IN ('queued', 'running')", workspaceId, generation, taskId)
		If rs.%Next() {
			Set handoffId = rs.%GetData(1), payload = ##class(%DynamicObject).%FromJSON(rs.%GetData(2))
			If payload.%GetTypeOf("operationId") = "string" Set operationId = payload.operationId
		}
		TStart
		If (handoffId = "") || (operationId = "") {
			Set operationId = ""
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "handoff", "packing_task", taskId, "pending", cid))
			Set handoffId = ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "packing_task_start", "packing_task", taskId, {"operationId": (operationId)}, cid)
		}
		Set answer = {}
		Do answer.%Set("operation", ..Operation(workspaceId, operationId, handoffId))
		Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
		$$$ThrowOnError(##class(Contrast.Workspace).Remember(202, answer))
		TCommit
		Set httpStatus = 202
	} Catch ex {
		Set sc = ex.AsStatus(), answer = "", httpStatus = ""
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit sc
}

/// <code>POST /releases/{releaseId}/packing/send</code>, called after the route's readiness guard, in this order: the
/// body (none, or <code>{}</code>); the stored answer of the request's key; the lock; the stored answer again; the
/// workspace and its generation; the release (<code>not_found</code>, <code>generation_ended</code>); its packing task
/// must read <code>failed</code> (<method>PackingState</method>), else <code>invalid_state</code> with the state it
/// reads. Nothing here changes the workspace's revision, and no release is approved again.
/// <p>One transaction then queues the packing task's create hand-off again as
/// <method>RetryHandoff</method> of <class>Contrast.Operator</class> does, with its attempts and both of its windows
/// started afresh and due from now (readiness's check <code>handoffs</code> then ages it from the send), and answers
/// with the operation the page follows: the one still waiting on the packing task when there is one, else a new
/// <code>pending</code> one. The packing process ends it as it ends the approval's: it succeeds when
/// the task is open in the product's worklist, and fails if the create hand-off fails again. <var>answer</var> is
/// <code>{operation, context}</code>, stored for the key inside the transaction; <var>answered</var> is 1 when a stored
/// answer was sent.</p>
ClassMethod SendPacking(ws As %DynamicObject, releaseId As %String, body As %DynamicObject, Output answer As %DynamicObject, Output answered As %Boolean) As %Status
{
	Set answer = "", answered = 0, entry = $TLevel, locks = 0, sc = $$$OK, workspaceId = ws.workspaceId
	Kill ^||Contrast.ReleaseSay
	Try {
		If $IsObject(body) {
			Set iter = body.%GetIterator()
			If iter.%GetNext(.key) $$$ThrowStatus(..BadField("body", "unknown"))
		}
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		If '##class(Contrast.Workspace).Lock(workspaceId, .generation) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locks = 1
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		Do ..UnderLock(ws, generation)

		Set release = ..Known(workspaceId, releaseId, generation)
		Set task = ##class(Contrast.Data.PackingTask).WsReleaseIdIdxOpen(workspaceId, releaseId)
		If '$IsObject(task) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the release "_releaseId_" has no packing task"))
		Set state = ..PackingState(task)
		If state '= "failed" {
			Set say = $Case(state, "pending": "The packing task is being sent to Supply Chain Orchestrator; wait for its answer.",
				"open": "The packing task is already in the packing worklist, so there is nothing to send again.",
				"started": "Packing has already started for this release.", : "This release was cancelled, so its packing task is not sent.")
			$$$ThrowStatus(..Refuse("invalid_state", {"state": (state), "allowed": ["failed"]}, say))
		}
		Set taskId = task.id
		Set row = ##class(Contrast.Handoff.PackingTaskCreate).CreateRow(workspaceId, generation, taskId)
		Set handoffId = row.id
		// The row is changed by SQL below; an object left open would give the answer its old state.
		Kill row
		Set cid = $Get(^||Contrast.Request("cid"))
		If cid = "" Set cid = ##class(Contrast.API.Errors).NewCid()
		Do ..PendingOperations(workspaceId, generation, taskId, .waiting)

		TStart
		$$$ThrowOnError(##class(Contrast.Operator).RetryHandoff(workspaceId, handoffId))
		// The retry takes and lets go of the lock we already hold; taking it once more keeps it marked as ours.
		If '##class(Contrast.Workspace).Lock(workspaceId) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locks = locks + 1
		// The row is due from the send, so readiness counts its wait from now, not from when it was last due.
		Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE workspaceId = ? AND id = ? AND state = 'queued'", $ZDateTime($ZTimeStamp, 3, 1, 0), workspaceId, handoffId)
		If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
		Set operationId = $Get(waiting(1))
		If operationId = "" {
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "handoff", "packing_task", taskId, "pending", cid))
		}
		Set answer = {}
		Do answer.%Set("operation", ..Operation(workspaceId, operationId, handoffId))
		Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
		$$$ThrowOnError(##class(Contrast.Workspace).Remember(202, answer))
		TCommit
		Do ##class(Contrast.Log).Write("info", "packing_task_sent_again", "the create hand-off "_handoffId_" of packing task "_taskId_" was queued again", cid, workspaceId, generation)
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	While $TLevel > entry {
		TRollback 1
	}
	For i = 1:1:locks {
		Do ##class(Contrast.Workspace).Unlock(workspaceId)
	}
	Quit sc
}

/// The packing process's first call, before it sends the product's task. Answers <code>go</code>, with the task's
/// <var>subject</var> and the stored <var>manifest</var> text, only when the generation is current, the release stands,
/// the packing task is <code>pending</code> and no task with its subject exists in the product's worklist, open or
/// answered; it then writes nothing. Otherwise <code>stop</code> (with the audit event <code>late_work_refused</code>),
/// or <code>retry</code> when the workspace lock was not granted.
ClassMethod BeginPacking(workspaceId As %String, generation As %Integer, packingTaskId As %String, Output subject As %String, Output manifest As %String) As %String
{
	Set subject = "", manifest = "", answer = "retry", locked = 0, entry = $TLevel
	Try {
		// The product's worklist is read before the lock, never inside our transaction.
		Set found = ..TaskWithSubject(workspaceId, packingTaskId)
		If '##class(Contrast.Workspace).Lock(workspaceId, .current) Quit
		Set locked = 1
		Set answer = ..Gate("begin_packing", workspaceId, generation, packingTaskId, current, .task, .release, .cid)
		If answer '= "" Quit
		If (release.state '= "released") || (task.state = "cancelled") {
			Set answer = ..Late("begin_packing", workspaceId, current, generation, packingTaskId, "cancelled", cid)
		} ElseIf found '= "" {
			Set answer = ..Late("begin_packing", workspaceId, current, generation, packingTaskId, "task_exists", cid)
		} ElseIf task.state '= "pending" {
			Set answer = ..Late("begin_packing", workspaceId, current, generation, packingTaskId, "not_pending", cid)
		} Else {
			Set subject = task.subject, manifest = ..Text(task.manifest), answer = "go"
		}
	} Catch ex {
		Set answer = ..CallbackFailed("begin_packing", ex, workspaceId, generation, packingTaskId)
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit answer
}

/// The packing process's call once it has sent the product's task. When the packing task is still
/// <code>pending</code> and its release stands: <code>open</code>, opened now, with the id of the product's task found
/// by its subject, and the approval's packing operation <code>succeeded</code>; then <code>go</code>. The workflow
/// operation creates that task a moment after the send, so the worklist is read up to ten times, 0.2 s apart, before
/// the task is opened without its id; the create hand-off's next pass then stores it (<method>PackingTaskFound</method>). Already <code>open</code> or <code>started</code>: <code>go</code>,
/// with nothing written. A cancelled release or packing task, or an ended generation: <code>stop</code> with the audit
/// event <code>late_work_refused</code>. The lock not granted: <code>retry</code>.
ClassMethod PackingTaskCreated(workspaceId As %String, generation As %Integer, packingTaskId As %String) As %String
{
	Set answer = "retry", locked = 0, entry = $TLevel
	Try {
		// The product's worklist is read before the lock and outside any transaction, a few times, because the
		// workflow operation creates the task a moment after the send.
		For try = 1:1:10 {
			Set found = ..TaskWithSubject(workspaceId, packingTaskId)
			Quit:found'=""
			Hang 0.2
		}
		If '##class(Contrast.Workspace).Lock(workspaceId, .current) Quit
		Set locked = 1
		Set answer = ..Gate("packing_task_created", workspaceId, generation, packingTaskId, current, .task, .release, .cid)
		If answer '= "" Quit
		If (release.state '= "released") || (task.state = "cancelled") {
			Set answer = ..Late("packing_task_created", workspaceId, current, generation, packingTaskId, "cancelled", cid)
			Quit
		}
		If task.state '= "pending" {
			Set answer = "go"
			Quit
		}
		Do ..PendingOperations(workspaceId, generation, packingTaskId, .waiting)
		TStart
		Do ..Opened(task, found, cid, .waiting)
		TCommit
		Set answer = "go"
	} Catch ex {
		Set answer = ..CallbackFailed("packing_task_created", ex, workspaceId, generation, packingTaskId)
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit answer
}

/// The create hand-off's call when its pass finds the product's task <var>workflowTaskId</var> of a packing task that
/// was opened before the worklist showed it. An <code>open</code> or <code>started</code> packing task with no
/// <code>workflowTaskId</code> gets this one, in a short transaction of its own, and nothing else changes; then
/// <code>go</code>, also when there was nothing to store. A refusal of <method>Gate</method>: <code>stop</code>. The
/// lock not granted: <code>retry</code>. Called after the product read, never during it.
ClassMethod PackingTaskFound(workspaceId As %String, generation As %Integer, packingTaskId As %String, workflowTaskId As %String) As %String
{
	Set answer = "retry", locked = 0, entry = $TLevel
	Try {
		If '##class(Contrast.Workspace).Lock(workspaceId, .current) Quit
		Set locked = 1
		Set answer = ..Gate("packing_task_found", workspaceId, generation, packingTaskId, current, .task, .release, .cid)
		If answer '= "" Quit
		If (workflowTaskId '= "") && (task.workflowTaskId = "") && ((task.state = "open") || (task.state = "started")) {
			TStart
			Set task.workflowTaskId = workflowTaskId
			$$$ThrowOnError(task.%Save())
			TCommit
		}
		Set answer = "go"
	} Catch ex {
		Set answer = ..CallbackFailed("packing_task_found", ex, workspaceId, generation, packingTaskId)
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit answer
}

/// The packing process's call when the product's task was answered <code>Started</code>, from the product's worklist
/// or through our own start hand-off, which makes the same call before its row is delivered. An <code>open</code> packing task of a standing release becomes
/// <code>started</code>, started now, with <var>workflowTaskId</var> when it had none, the audit event
/// <code>packing_started</code>, and the operation of the start <code>succeeded</code>; then <code>go</code>. A
/// <code>pending</code> one (the answer came before the call that records the task) is opened and started in the one
/// transaction. Already <code>started</code>: <code>go</code>, nothing written. Cancelled before the start arrived:
/// <code>stop</code>, the packing task stays <code>cancelled</code>, and the audit event <code>late_work_refused</code>
/// keeps the moment the start arrived. The lock not granted: <code>retry</code>.
ClassMethod PackingStarted(workspaceId As %String, generation As %Integer, packingTaskId As %String, workflowTaskId As %String) As %String
{
	Set answer = "retry", locked = 0, entry = $TLevel
	Try {
		If '##class(Contrast.Workspace).Lock(workspaceId, .current) Quit
		Set locked = 1
		Set answer = ..Gate("packing_started", workspaceId, generation, packingTaskId, current, .task, .release, .cid)
		If answer '= "" Quit
		If task.state = "cancelled" {
			Set answer = ..Late("packing_started", workspaceId, current, generation, packingTaskId, "cancelled_before_start", cid)
			Quit
		}
		If task.state = "started" {
			Set answer = "go"
			Quit
		}
		If release.state '= "released" {
			Set answer = ..Late("packing_started", workspaceId, current, generation, packingTaskId, "cancelled", cid)
			Quit
		}
		Do ..PendingOperations(workspaceId, generation, packingTaskId, .waiting)
		TStart
		If task.state = "pending" Do ..Opened(task, workflowTaskId, cid, .waiting)
		Set task.state = "started", task.startedAt = ..Now()
		If task.workflowTaskId = "" Set task.workflowTaskId = workflowTaskId
		$$$ThrowOnError(task.%Save())
		Set detail = {"releaseId": (task.releaseId)}
		If task.workflowTaskId = "" {
			Do detail.%Set("workflowTaskId", "", "null")
		} Else {
			Do detail.%Set("workflowTaskId", task.workflowTaskId, "string")
		}
		Do detail.%Set("route", "workflow")
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "packing_started", "product", cid, "packing_task", packingTaskId, detail))
		For i = 1:1:$Get(waiting) {
			If $Data(waiting(i), operationId) # 2 = 0 Continue
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "handoff", "packing_task", packingTaskId, "succeeded", cid, {"packingTaskId": (packingTaskId), "state": "started"}))
		}
		TCommit
		Set answer = "go"
	} Catch ex {
		Set answer = ..CallbackFailed("packing_started", ex, workspaceId, generation, packingTaskId)
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit answer
}

/// Called by the hand-off worker inside its own transaction and lock, once it has recorded a hand-off row as
/// <code>failed</code>. For a <code>packing_task_create</code> row the approval's packing operation, and for a
/// <code>packing_task_start</code> row the operation that start named, become <code>failed</code> with
/// <code>product_call_failed</code>, so the page that follows it stops waiting; the packing task keeps its state, and
/// after a failed create row its release reads <code>failed</code> once nothing of it is in flight
/// (<method>PackingState</method>). A create row that failed while its request is still in flight leaves the operation
/// waiting: the packing process may still open the task, and its call then ends the operation as succeeded, so this
/// failure never fails an operation whose task the process is still opening. Should that request end without opening
/// the task, the release reads <code>failed</code> and a send answers with the waiting operation, which its own
/// attempts then end. An operation this failure did fail stays failed after a send opens the task: ended operations
/// do not move, and the send follows an operation of its own.
/// Any other row: nothing written. An error status makes the worker roll its record back.
ClassMethod PackingHandoffFailed(handoff As Contrast.Data.Handoff) As %Status
{
	If (handoff.kind '= "packing_task_create") && (handoff.kind '= "packing_task_start") Quit $$$OK
	Set sc = $$$OK
	Try {
		Set workspaceId = handoff.workspaceId, generation = handoff.generation, taskId = handoff.objectId, operationId = ""
		If handoff.kind = "packing_task_start" {
			Set payload = ##class(%DynamicObject).%FromJSON(handoff.payload)
			If payload.%GetTypeOf("operationId") = "string" {
				Set row = ##class(Contrast.Data.Operation).KeyIdxOpen(workspaceId, payload.operationId)
				If $IsObject(row) && (row.state = "pending") Set operationId = row.id
			}
		} Else {
			// A request still queued, or a process still running, may open the task after the row has failed: the
			// operation then stays waiting, so the call that opens the task ends it as succeeded.
			Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(workspaceId, taskId, 0)
			If $IsObject(task) && (task.state = "pending") && ##class(Contrast.Handoff.PackingTaskCreate).InFlight(workspaceId, generation, taskId) Quit
			Do ..PendingOperations(workspaceId, generation, taskId, .waiting)
			If $Get(waiting) Set operationId = waiting(1)
		}
		If operationId '= "" {
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "handoff", "packing_task", taskId, "failed", handoff.correlationId, "", "product_call_failed"))
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The cancel body: none or <code>{}</code> gives "", else <code>reason</code> must be a string of at most 500
/// characters and no other key may be sent. Throws the <code>bad_request</code> of the first fault.
ClassMethod CancelReason(body As %DynamicObject) As %String [ Private ]
{
	If '$IsObject(body) Quit ""
	Set reason = ""
	If body.%IsDefined("reason") {
		If body.%GetTypeOf("reason") '= "string" $$$ThrowStatus(..BadField("reason", "malformed"))
		Set reason = body.reason
		If $Length(reason) > 500 $$$ThrowStatus(..BadField("reason", "out_of_range"))
	}
	Set iter = body.%GetIterator()
	While iter.%GetNext(.key) {
		If key '= "reason" $$$ThrowStatus(..BadField("body", "unknown"))
	}
	Quit reason
}

/// The release a change names, read under the lock: none of that id in this workspace, <code>not_found</code>; of
/// another generation than <var>generation</var>, <code>generation_ended</code>. Throws the refusal.
ClassMethod Known(workspaceId As %String, releaseId As %String, generation As %Integer) As Contrast.Data.Release [ Private ]
{
	Set release = ##class(Contrast.Data.Release).KeyIdxOpen(workspaceId, releaseId)
	If '$IsObject(release) $$$ThrowStatus(..Refuse("not_found", , "There is no release by that name in this workspace."))
	If release.generation '= generation {
		$$$ThrowStatus(..Refuse("generation_ended", {"currentGeneration": (+generation)}, "This release belongs to the workspace before its last reset."))
	}
	Quit release
}

/// The operations of a packing task still waiting (<code>pending</code> or <code>running</code>), oldest first:
/// <code>waiting</code> is their count and <code>waiting(i)</code> their ids.
ClassMethod PendingOperations(workspaceId As %String, generation As %Integer, packingTaskId As %String, Output waiting) [ Private ]
{
	Kill waiting
	Set waiting = 0
	Set rs = ..Rows("SELECT id FROM Contrast_Data.Operation WHERE workspaceId = ? AND generation = ? AND kind = 'handoff' AND objectType = 'packing_task' AND objectId = ? AND state IN ('pending', 'running')", workspaceId, generation, packingTaskId)
	While rs.%Next() {
		Set id = rs.%GetData(1), byNumber(+$Piece(id, "-", 3)) = id
	}
	Set n = ""
	For {
		Set n = $Order(byNumber(n), 1, id)
		Quit:n=""
		Set waiting = waiting + 1, waiting(waiting) = id
	}
}

/// Inside the caller's transaction: a <code>pending</code> packing task becomes <code>open</code>, opened now, with
/// <var>workflowTaskId</var> when one is known, and the oldest waiting operation (the approval's) <code>succeeded</code>.
/// That operation is taken out of <var>waiting</var>.
ClassMethod Opened(task As Contrast.Data.PackingTask, workflowTaskId As %String, cid As %String, ByRef waiting) [ Private ]
{
	Set task.state = "open", task.openedAt = ..Now()
	If (task.workflowTaskId = "") && (workflowTaskId '= "") Set task.workflowTaskId = workflowTaskId
	$$$ThrowOnError(task.%Save())
	If '$Get(waiting) Quit
	Set operationId = waiting(1)
	Kill waiting(1)
	Set result = {"packingTaskId": (task.id), "state": "open"}
	If task.workflowTaskId = "" {
		Do result.%Set("workflowTaskId", "", "null")
	} Else {
		Do result.%Set("workflowTaskId", task.workflowTaskId, "string")
	}
	$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(task.workspaceId, task.generation, .operationId, "handoff", "packing_task", task.id, "succeeded", cid, result))
}

/// The checks every callback of the packing process makes under the lock, in this order: the workspace exists (else
/// <code>stop</code> with one <code>warn</code> line and no audit); it is active and <var>generation</var> is its
/// <var>current</var> one; the packing task exists in that generation. A refusal writes the audit event and returns
/// <code>stop</code>; otherwise "" with the packing task, its release and the correlation id to write with.
ClassMethod Gate(kind As %String, workspaceId As %String, generation As %Integer, packingTaskId As %String, current As %Integer, Output task As Contrast.Data.PackingTask, Output release As Contrast.Data.Release, Output cid As %String) As %String [ Private ]
{
	Set task = "", release = "", cid = ""
	Set rs = ..Rows("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If 'rs.%Next() {
		Do ##class(Contrast.Log).Write("warn", "late_work_refused", kind_" for packing task "_packingTaskId_" of a workspace that no longer exists", , workspaceId, generation)
		Quit "stop"
	}
	Set state = rs.%GetData(1)
	Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(workspaceId, packingTaskId)
	If $IsObject(task) Set release = ##class(Contrast.Data.Release).KeyIdxOpen(workspaceId, task.releaseId)
	If $IsObject(release) Set cid = release.correlationId
	If cid = "" Set cid = ##class(Contrast.API.Errors).NewCid()
	If (state '= "active") || (generation '= current) Quit ..Late(kind, workspaceId, current, generation, packingTaskId, "generation_ended", cid)
	If '$IsObject(task) || (task.generation '= generation) || '$IsObject(release) Quit ..Late(kind, workspaceId, current, generation, packingTaskId, "unknown", cid)
	Quit ""
}

/// Records that a callback of the packing process was refused, in the workspace's <var>current</var> generation, in a
/// transaction of its own under the caller's lock, and returns <code>stop</code>. <var>at</var> in the detail is the
/// moment the late call arrived.
ClassMethod Late(kind As %String, workspaceId As %String, current As %Integer, generation As %Integer, packingTaskId As %String, reason As %String, cid As %String) As %String [ Private ]
{
	Set detail = {"kind": (kind)}
	Do detail.%Set("generation", generation, "number")
	Do detail.%Set("reason", reason)
	Do detail.%Set("at", ..Instant(..Now()))
	TStart
	$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, current, "late_work_refused", "system", cid, "packing_task", packingTaskId, detail))
	TCommit
	Do ##class(Contrast.Log).Write("info", "late_work_refused", kind_" for packing task "_packingTaskId_": "_reason, cid, workspaceId, current)
	Quit "stop"
}

/// A callback that met an error of its own: one <code>error</code> line, and <code>retry</code>, so the packing process
/// calls again and gives up after its last try.
ClassMethod CallbackFailed(kind As %String, ex As %Exception.AbstractException, workspaceId As %String, generation As %Integer, packingTaskId As %String) As %String [ Private ]
{
	Set text = $Extract($System.Status.GetOneErrorText(ex.AsStatus()), 1, 300)
	Do ##class(Contrast.Log).Write("error", "callback_failed", kind_" for packing task "_packingTaskId_": "_text, , workspaceId, generation)
	Quit "retry"
}

/// The id of the product's newest task whose subject is this packing task's stored subject, open or answered, or ""
/// when there is none or the packing task does not exist. The one place the callbacks ask the product's worklist.
ClassMethod TaskWithSubject(workspaceId As %String, packingTaskId As %String) As %String [ Private ]
{
	Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(workspaceId, packingTaskId)
	Quit:'$IsObject(task) ""
	Quit ##class(Contrast.Product.Workflow).FindOpenTask(task.subject, "", 1)
}

/// The test hook that records a dock receipt of a supply shipment in a workspace, as the receipt route will once it
/// ships: <var>lines</var> is <code>[{"partId", "quantity", "expiryDate"}, ...]</code>, the quantity a whole number
/// and the expiry <code>YYYY-MM-DD</code>. It answers <code>not_found</code> unless <code>CONTRAST_TEST_MODE</code> is
/// 1, and then reads and writes nothing. Otherwise, under the workspace lock: the workspace must exist and be active,
/// <method>CheckReceipt</method> checks the shipment and the lines, and one transaction writes the receipt with
/// <method>RecordReceipt</method> and publishes the next plan. Any refusal or error rolls back and unlocks. Once the
/// lock is released, the effects the receipt left out are computed as <method>Receive</method> has them computed.
/// A test reads the new receipt by its workspace, generation and shipment.
ClassMethod TestReceipt(workspaceId As %String, shipmentId As %String, lines As %DynamicArray) As %Status
{
	If '..TestMode() Quit ##class(Contrast.Engine).Error("not_found", , "test hooks are off (CONTRAST_TEST_MODE is not 1)")
	Set entry = $TLevel, locked = 0, sc = $$$OK
	Try {
		If '##class(Contrast.Workspace).Lock(workspaceId, .generation) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
		If '$IsObject(row) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no workspace "_workspaceId))
		If row.state '= "active" $$$ThrowStatus(##class(Contrast.Engine).Error("invalid_state", {"state": (row.state)}, "the workspace is "_row.state))
		Kill row
		$$$ThrowOnError(..CheckReceipt(workspaceId, generation, shipmentId, lines, .checked))
		TStart
		Set cid = ##class(Contrast.API.Errors).NewCid()
		$$$ThrowOnError(..RecordReceipt(workspaceId, generation, shipmentId, checked, "system", cid, .receiptId, .planId, , .deferred))
		TCommit
		Set committed = 1
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $Get(committed) Do ..EffectsAfter(workspaceId, generation, planId, deferred, cid)
	Quit sc
}

/// <code>POST /receipts/preview</code>. <var>ws</var> and <var>body</var> are <code>Resolve</code>'s; the body's
/// form was checked by the route and is checked again here. Under the workspace lock, in this order: the generation,
/// the shipment, an earlier receipt of it and the lines against it (<method>CheckReceipt</method>), then the engine's
/// preview with the receipt <method>NextReceiptId</method> names, received on the planning date
/// (<method>ReceiptPreview</method> of <class>Contrast.Engine</class>); then the lock is released. It takes no key and
/// stores nothing: no receipt, no plan, no cached effect. <var>answer</var> is <code>{context, basis, shipment, lines,
/// change, conditionalEffect, productWrite}</code> (<method>ProductWrite</method>); <code>basedOnPlanId</code> in the body is not read.
ClassMethod PreviewReceipt(ws As %DynamicObject, body As %DynamicObject, Output answer As %DynamicObject) As %Status
{
	Set answer = "", entry = $TLevel, locked = 0, sc = $$$OK, workspaceId = ws.workspaceId
	Kill ^||Contrast.ReleaseSay
	Try {
		$$$ThrowOnError(##class(Contrast.API.Receipts).ReceiptBody(body))
		If '##class(Contrast.Workspace).Lock(workspaceId, .generation) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1
		Do ..UnderLock(ws, generation)
		$$$ThrowOnError(..CheckReceipt(workspaceId, generation, body.shipmentId, body.lines, .checked))
		Set answer = ##class(Contrast.Engine).ReceiptPreview(workspaceId, generation, ..ReceiptRequest(workspaceId, generation, body))
		Do answer.%Set("productWrite", ..ProductWrite(ws.kind))
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit sc
}

/// <code>POST /receipts</code>, in this order: the body's form; the stored answer of the request's key (in the
/// request's generation only, so a key sent again after a reset is refused as ended); the lock; the stored answer
/// again, so a second click waits for the first and gets its answer; the workspace and its generation; the shipment,
/// an earlier receipt of it and the lines against it, as the preview checks them (<method>CheckReceipt</method>);
/// <code>basedOnPlanId</code>, when given, must name the current plan (<code>plan_changed</code> with
/// <code>currentPlanId</code>). Still under the lock and before the transaction, the preview's own run on the same input
/// and request (<method>ReceiptPreview</method> of <class>Contrast.Engine</class>): its <code>change</code> is the
/// answer's, so the change is computed once. Then one transaction: <method>RecordReceipt</method> (the receipt, its
/// lines and lots, revision plus 1, <code>receipt_recorded</code>, the plan published with cause <code>receipt</code>
/// and the shortage step) and the answer stored for the key. Any refusal or failure rolls everything back and stores
/// nothing for the key. It releases nothing. Once the lock is released, the effects of the other shipments of each
/// part whose decision issue the receipt raised are computed by a job of their own (<method>EffectsAfter</method>).
/// <p><var>answer</var> is <code>{context, receipt, planId, previousPlanId, change, productWrite}</code>; in the base
/// workspace, with the switch on, each line's lot is queued to be added to the product's inventory (<method>RecordReceipt</method>). <var>answered</var> is 1
/// when a stored answer was sent; the route then writes nothing. The milliseconds from the lock to the commit are
/// written to the log as <code>receipt_timed</code>, with the share of each step.</p>
ClassMethod Receive(ws As %DynamicObject, body As %DynamicObject, Output answer As %DynamicObject, Output answered As %Boolean) As %Status
{
	Set answer = "", answered = 0, entry = $TLevel, locked = 0, sc = $$$OK, workspaceId = ws.workspaceId
	Kill ^||Contrast.ReleaseSay
	Try {
		$$$ThrowOnError(##class(Contrast.API.Receipts).ReceiptBody(body))
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		If '##class(Contrast.Workspace).Lock(workspaceId, .generation) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1, started = $ZHorolog
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		Do ..UnderLock(ws, generation)
		$$$ThrowOnError(..CheckReceipt(workspaceId, generation, body.shipmentId, body.lines, .checked))
		Set rs = ..Rows("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		If 'rs.%Next() $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row could not be read under the lock"))
		Set previousPlanId = rs.%GetData(1)
		If body.%IsDefined("basedOnPlanId") && (body.basedOnPlanId '= previousPlanId) {
			$$$ThrowStatus(..Refuse("plan_changed", {"currentPlanId": (previousPlanId)}, "The board changed since this preview."))
		}

		// The preview's own function, on the input the record starts from: its change is the answer's.
		Set request = ..ReceiptRequest(workspaceId, generation, body)
		Set preview = ##class(Contrast.Engine).ReceiptPreview(workspaceId, generation, request, .timing)
		Set previewed = $ZHorolog

		Set cid = $Get(^||Contrast.Request("cid"))
		If cid = "" Set cid = ##class(Contrast.API.Errors).NewCid()
		Set actor = $Select(ws.kind = "visitor": "visitor", 1: "local")
		TStart
		// The demo's limit on a generation's events, before any write: the receipt's move of the revision is its take.
		Set utcDate = $ZDate($ZTimeStamp, 3)
		$$$ThrowOnError(##class(Contrast.Workspace).Quota(ws, "events", utcDate))
		$$$ThrowOnError(..RecordReceipt(workspaceId, generation, body.shipmentId, checked, actor, cid, .receiptId, .planId, .steps, .deferred))
		If receiptId '= request.receiptId $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the receipt was recorded as "_receiptId_" where its preview named "_request.receiptId))
		Set recorded = $ZHorolog

		Set answer = {}
		Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
		Do answer.%Set("receipt", ..ReceiptView(workspaceId, receiptId))
		Do answer.%Set("planId", planId)
		Do answer.%Set("previousPlanId", previousPlanId)
		Do answer.%Set("change", preview.change)
		Do answer.%Set("productWrite", ..ProductWrite(ws.kind))
		$$$ThrowOnError(##class(Contrast.Workspace).Remember(201, answer))
		TCommit
		Set committed = 1
		Set ms = ##class(Contrast.Engine).Milliseconds(started)
		Set split = "input "_timing.inputMs_" ms, preview's run "_timing.engineMs_" ms, checks and preview "_((previewed - started) * 1000 \ 1)_" ms"
		Set split = split_", rows "_steps.rowsMs_" ms, plan "_steps.planMs_" ms, publish "_steps.publishMs_" ms (figures "_steps.publish.figuresMs_" ms, plan rows "_steps.publish.writeMs_" ms, shortage step "_steps.publish.stepMs_" ms)"
		Set split = split_", answer and commit "_(ms - ((recorded - started) * 1000 \ 1))_" ms"
		Do ##class(Contrast.Log).Write("info", "receipt_timed", receiptId_" recorded in "_ms_" ms under the lock: "_split, cid, workspaceId, generation)
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	While $TLevel > entry {
		TRollback 1
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If $Get(committed) Do ..EffectsAfter(workspaceId, generation, planId, deferred, cid)
	Quit sc
}

/// Whether recording a receipt in a workspace of kind <var>workspaceKind</var> also adds its lots to the product's
/// inventory (<class>Contrast.Handoff.ReceiptMirror</class>): <code>{writes, why}</code>, with <code>writes</code> true
/// and <code>why</code> null in the base workspace while the switch is on; otherwise <code>writes</code> false and
/// <code>why</code> <code>practice</code> for any other workspace, or <code>off</code> when the switch is off.
ClassMethod ProductWrite(workspaceKind As %String) As %DynamicObject
{
	Set why = $Select(workspaceKind '= "base": "practice", '##class(Contrast.Handoff.ReceiptMirror).On(): "off", 1: "")
	Set answer = {}
	Do answer.%Set("writes", (why = ""), "boolean"), answer.%Set("why", why, $Select(why = "": "null", 1: "string"))
	Quit answer
}

/// A receipt of the workspace as the API's <code>ReceiptView</code>: its id, kind, shipment and the supplier's name,
/// the date it was received, the instant it was recorded, its label (<code>Simulated event</code> for a simulated
/// receipt, else null) and its lines by part id, each with its lot, the part's name, the quantity and the expiry.
/// "" when the workspace has no receipt of that id. It writes nothing.
ClassMethod ReceiptView(workspaceId As %String, receiptId As %String) As %DynamicObject
{
	Set row = ##class(Contrast.Data.Receipt).KeyIdxOpen(workspaceId, receiptId)
	If '$IsObject(row) Quit ""
	Set rs = ..Rows("SELECT s.supplierId, p.name FROM SC_Data.SupplyShipment s LEFT JOIN SC_Data.Supplier p ON p.uid = s.supplierId WHERE s.uid = ?", row.shipmentId)
	Set supplierName = ""
	If rs.%Next() Set supplierName = $Select(rs.%GetData(2) '= "": rs.%GetData(2), 1: rs.%GetData(1))
	Set view = {"receiptId": (row.id), "kind": (row.kind), "shipmentId": (row.shipmentId), "supplierName": (supplierName)}
	Do view.%Set("receivedDate", $ZDate(row.receivedDate, 3))
	Do view.%Set("recordedAt", ..Instant(row.recordedAt))
	If row.kind = "simulated" {
		Do view.%Set("label", "Simulated event")
	} Else {
		Do view.%Set("label", "", "null")
	}
	Set lines = []
	Set rs = ..Rows("SELECT l.lotId, l.partId, p.name, l.quantity, %ODBCOUT(l.expiryDate) FROM Contrast_Data.ReceiptLine l LEFT JOIN SC_Data.Product p ON p.uid = l.partId WHERE l.workspaceId = ? AND l.receiptId = ? ORDER BY l.partId", workspaceId, receiptId)
	While rs.%Next() {
		Set line = {"lotId": (rs.%GetData(1)), "partId": (rs.%GetData(2)), "partName": ($Select(rs.%GetData(3) '= "": rs.%GetData(3), 1: rs.%GetData(2)))}
		Do line.%Set("quantity", rs.%GetData(4), "number")
		Do line.%Set("expiryDate", rs.%GetData(5))
		Do lines.%Push(line)
	}
	Do view.%Set("lines", lines)
	Quit view
}

/// The engine's request for a receipt's preview, under the caller's workspace lock: the receipt id
/// <method>NextReceiptId</method> gives, the body's shipment and lines as given, received on the planning date in force,
/// and the longest lists the answer may carry.
ClassMethod ReceiptRequest(workspaceId As %String, generation As %Integer, body As %DynamicObject) As %DynamicObject [ Private ]
{
	Set rs = ..Rows("SELECT %ODBCOUT(planningDate) FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If 'rs.%Next() $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row could not be read under the lock"))
	Set request = {"receiptId": (..NextReceiptId(workspaceId, generation)), "shipmentId": (body.shipmentId), "receivedOn": (rs.%GetData(1))}
	Do request.%Set("lines", body.lines)
	Do request.%Set("listLimit", 50, "number")
	Quit request
}

/// The checks of a dock receipt, under the caller's workspace lock; it writes nothing. The shipment must be a supply
/// shipment of the product with status <code>Shipped</code> (else <code>not_found</code>, or <code>invalid_state</code>
/// with its status), with no receipt yet in this generation (<code>invalid_state</code>, <code>received</code>, with
/// that receipt's <code>receiptId</code> and the instant it was recorded as <code>receivedAt</code>). Then
/// the form of <var>lines</var>, the first fault answered as <code>bad_request</code> with its field and reason; then
/// the lines against the shipment, every fault at once as <code>data_error</code>: a part that is not on the shipment,
/// a part given twice, more units than the shipment line holds, a date that is not on the calendar.
/// <var>checked</var> holds one <code>{partId, shipmentLineId, quantity, expiryDate}</code> per line, by part id.
ClassMethod CheckReceipt(workspaceId As %String, generation As %Integer, shipmentId As %String, lines As %DynamicArray, Output checked As %DynamicArray) As %Status
{
	Set checked = "", sc = $$$OK
	Try {
		Set rs = ..Rows("SELECT status FROM SC_Data.SupplyShipment WHERE uid = ?", shipmentId)
		If 'rs.%Next() $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no supply shipment "_shipmentId))
		Set status = rs.%GetData(1)
		If status '= "Shipped" $$$ThrowStatus(##class(Contrast.Engine).Error("invalid_state", {"state": (status)}, "the shipment's status is "_status))
		Set earlier = ##class(Contrast.Data.Receipt).WsGenShipmentIdIdxOpen(workspaceId, generation, shipmentId)
		If $IsObject(earlier) {
			Set details = {"state": "received", "receiptId": (earlier.id), "receivedAt": (..Instant(earlier.recordedAt))}
			$$$ThrowStatus(..Refuse("invalid_state", details, "This shipment was already received in this workspace."))
		}

		// The form of the lines: the first fault.
		If '$IsObject(lines) $$$ThrowStatus(..BadField("lines", "missing"))
		If $ClassName(lines) '= "%Library.DynamicArray" $$$ThrowStatus(..BadField("lines", "malformed"))
		If lines.%Size() = 0 $$$ThrowStatus(..BadField("lines", "missing"))
		Set iter = lines.%GetIterator()
		While iter.%GetNext(.index, .line) {
			Set at = "lines."_index
			If lines.%GetTypeOf(index) '= "object" $$$ThrowStatus(..BadField(at, "malformed"))
			For name = "partId", "quantity", "expiryDate" {
				If 'line.%IsDefined(name) || (line.%GetTypeOf(name) = "null") $$$ThrowStatus(..BadField(at_"."_name, "missing"))
			}
			If (line.%GetTypeOf("partId") '= "string") || (line.partId = "") $$$ThrowStatus(..BadField(at_".partId", "malformed"))
			If line.%GetTypeOf("quantity") '= "number" $$$ThrowStatus(..BadField(at_".quantity", "malformed"))
			If line.quantity '= (line.quantity \ 1) $$$ThrowStatus(..BadField(at_".quantity", "malformed"))
			If line.quantity < 1 $$$ThrowStatus(..BadField(at_".quantity", "out_of_range"))
			If (line.%GetTypeOf("expiryDate") '= "string") || '$Match(line.expiryDate, "\d{4}-\d{2}-\d{2}") $$$ThrowStatus(..BadField(at_".expiryDate", "malformed"))
		}

		// The lines against the shipment: every fault at once. A part on more than one line of the shipment may be
		// received up to the sum of those lines, under the first line's id.
		Set rs = ..Rows("SELECT uid, productId, quantityShipped FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? ORDER BY uid", shipmentId)
		While rs.%Next() {
			Set part = " "_rs.%GetData(2)
			If '$Data(shipped(part)) Set shipped(part) = 0, shipped(part, "line") = rs.%GetData(1)
			Set shipped(part) = shipped(part) + rs.%GetData(3)
		}
		Set errors = []
		Set iter = lines.%GetIterator()
		While iter.%GetNext(.index, .line) {
			Set part = " "_line.partId, id = shipmentId_"/"_line.partId
			If '$Data(shipped(part)) {
				Do errors.%Push(..LineError("unknown_reference", id, "partId", line.partId))
				Continue
			}
			If $Data(given(part)) {
				Do errors.%Push(..LineError("duplicate_id", id, "partId", line.partId))
				Continue
			}
			Set given(part) = ""
			If line.quantity > shipped(part) Do errors.%Push(..LineError("bad_receipt_quantity", id, "quantity", line.quantity))
			Set date = $ZDateH(line.expiryDate, 3, , , , , , , "")
			If date = "" Do errors.%Push(..LineError("invalid_date", id, "expiryDate", line.expiryDate))
			Set one = {"partId": (line.partId), "shipmentLineId": (shipped(part, "line"))}
			Do one.%Set("quantity", line.quantity, "number")
			Do one.%Set("expiryDate", line.expiryDate)
			Set by(part) = one
		}
		If errors.%Size() $$$ThrowStatus(##class(Contrast.Engine).Error("data_error", {"errors": (errors)}, "the receipt's lines do not match the shipment"))
		Set checked = [], part = ""
		For {
			Set part = $Order(by(part), 1, one)
			Quit:part=""
			Do checked.%Push(one)
		}
	} Catch ex {
		Set sc = ex.AsStatus(), checked = ""
	}
	Quit sc
}

/// The id the next dock receipt of the workspace's <var>generation</var> gets: <code>rc-&lt;generation&gt;-&lt;n&gt;</code>,
/// <var>n</var> one more than the last receipt's. It writes nothing, so a preview that runs under the workspace lock
/// names its receipt's lots with exactly the ids the record would give them; <method>RecordReceipt</method> takes the id
/// under the same lock and counts it.
ClassMethod NextReceiptId(workspaceId As %String, generation As %Integer) As %String
{
	Quit "rc-"_generation_"-"_($Get(^Contrast.Seq(workspaceId, generation, "rc")) + 1)
}

/// Records a checked dock receipt (<var>checked</var> from <method>CheckReceipt</method>), inside the caller's
/// transaction and under its workspace lock: the receipt <method>NextReceiptId</method> names, received on the
/// planning date in force, a line per part whose lot is <code>&lt;receiptId&gt;.&lt;partId&gt;</code> (in the base workspace with a
/// <code>receipt_mirror</code> hand-off for each, which adds the lot to the product), the workspace's
/// revision plus 1, the audit event <code>receipt_recorded</code> by <var>actor</var>, and the next plan published.
/// <var>receiptId</var> and <var>planId</var> are the new receipt's and the new plan's; <var>steps</var> the
/// milliseconds of the rows (<code>rowsMs</code>), of making the plan (<code>planMs</code>) and of its publication with
/// the shortage step (<code>publishMs</code>, and <code>publish</code> the split <method>Publish</method> of
/// <class>Contrast.Engine</class> gives). In test mode, <code>^Contrast.Test("fail", "receiptPlan")</code> set makes
/// it fail after the rows and before the plan, as a plan that cannot be made; the test that sets it removes it.
/// <p>The shortage step computes no effect here: <var>deferred</var> names the parts whose decision issues it raised
/// in the base workspace, or in any other workspace the short parts with an undelivered shipment, comma separated, and
/// once the caller has committed and released the lock it hands them to <method>EffectsAfter</method>, so the job of
/// one workspace computes and stores only that workspace's effects.</p>
ClassMethod RecordReceipt(workspaceId As %String, generation As %Integer, shipmentId As %String, checked As %DynamicArray, actor As %String, correlationId As %String, Output receiptId As %String, Output planId As %String, Output steps As %DynamicObject, Output deferred As %String) As %Status
{
	Set receiptId = "", planId = "", deferred = "", sc = $$$OK, steps = {}, started = $ZHorolog
	Try {
		If ($Get(^||Contrast.Request("locked")) '= workspaceId) || ($TLevel = 0) {
			$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a receipt is recorded only under the workspace lock and inside a transaction"))
		}
		Set rs = ..Rows("SELECT planningDate, kind FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		If 'rs.%Next() $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row could not be read under the lock"))
		Set planningDate = rs.%GetData(1), kind = rs.%GetData(2)
		// Set, not $Increment, so a rolled-back receipt gives its number back; the lock keeps it ours alone.
		Set receiptId = ..NextReceiptId(workspaceId, generation)
		Set ^Contrast.Seq(workspaceId, generation, "rc") = $Piece(receiptId, "-", 3)
		Set receipt = ##class(Contrast.Data.Receipt).%New()
		Set receipt.workspaceId = workspaceId, receipt.generation = generation, receipt.id = receiptId
		Set receipt.kind = "dock", receipt.shipmentId = shipmentId, receipt.receivedDate = planningDate
		Set receipt.planningDate = planningDate, receipt.recordedAt = ..Now()
		$$$ThrowOnError(receipt.%Save())
		Set iter = checked.%GetIterator()
		While iter.%GetNext(.key, .line) {
			Set one = ##class(Contrast.Data.ReceiptLine).%New()
			Set one.workspaceId = workspaceId, one.generation = generation, one.receiptId = receiptId
			Set one.partId = line.partId, one.shipmentLineId = line.shipmentLineId, one.lotId = receiptId_"."_line.partId
			Set one.quantity = line.quantity, one.expiryDate = $ZDateH(line.expiryDate, 3)
			$$$ThrowOnError(one.%Save())
			// In the warehouse's own workspace the received lot is added to the product's inventory after the commit.
			If kind = "base" Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "receipt_mirror", "product_lot", ##class(Contrast.Handoff.ReceiptMirror).ProductUid(one.lotId), {}, correlationId)
		}
		&sql(UPDATE Contrast_Data.Workspace SET revision = revision + 1 WHERE id = :workspaceId)
		If (SQLCODE '= 0) || (%ROWCOUNT '= 1) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace row was not updated: SQLCODE "_SQLCODE))
		Set detail = {"shipmentId": (shipmentId), "kind": "dock", "lines": (checked)}
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "receipt_recorded", actor, correlationId, "receipt", receiptId, detail))
		Do steps.%Set("rowsMs", ##class(Contrast.Engine).Milliseconds(started), "number")

		// A test can make the plan fail here, after the receipt's rows and before the plan is made with them.
		If ..TestMode() && ($Get(^Contrast.Test("fail", "receiptPlan")) '= "") {
			Do ##class(Contrast.Log).Write("warn", "fail_point", "receiptPlan", correlationId, workspaceId, generation)
			$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the test fail point receiptPlan was reached"))
		}
		Set started = $ZHorolog
		$$$ThrowOnError(##class(Contrast.Engine).Plan(workspaceId, generation, correlationId, .plan, .durationMs, .input))
		Do steps.%Set("planMs", ##class(Contrast.Engine).Milliseconds(started), "number")
		Set started = $ZHorolog
		$$$ThrowOnError(##class(Contrast.Engine).Publish(plan, workspaceId, generation, correlationId, 0, .planId, durationMs, input, "receipt", , .published, 1, .deferred))
		Do steps.%Set("publishMs", ##class(Contrast.Engine).Milliseconds(started), "number")
		Do steps.%Set("publish", published)
	} Catch ex {
		Set sc = ex.AsStatus(), receiptId = "", planId = "", deferred = ""
	}
	Quit sc
}

/// After a receipt is committed and its lock released: starts <method>ReceiptEffects</method> as a job of its own for
/// the parts <var>deferred</var> names under the plan <var>planId</var>, so the request does not wait for it. Nothing
/// is started for "". While the job runs, <code>^IRIS.Temp.ContrastEffectsDue($Namespace, workspaceId,
/// correlationId)</code> holds the generation, the plan, the parts it has still to do and the job's process id, so
/// whoever needs to can wait for it or, as the shortage's read does (<method>EffectsDue</method>), not wait for it;
/// the global lives in the temporary database, so a node a stop or restart cut short is gone with it. A job that cannot
/// start is logged once; the effects are then computed by the first read that needs them, as for any plan whose
/// effects are not cached.
ClassMethod EffectsAfter(workspaceId As %String, generation As %Integer, planId As %String, deferred As %String, correlationId As %String)
{
	If deferred = "" Quit
	Set ^IRIS.Temp.ContrastEffectsDue($Namespace, workspaceId, correlationId) = $ListBuild(generation, planId, deferred, "", ..Seconds())
	Job ##class(Contrast.Release).ReceiptEffects(workspaceId, generation, planId, deferred, correlationId)::10
	If $Test Quit
	Kill ^IRIS.Temp.ContrastEffectsDue($Namespace, workspaceId, correlationId)
	Do ##class(Contrast.Log).Write("error", "receipt_effects_failed", "the job for the effects of "_deferred_" under "_planId_" did not start", correlationId, workspaceId, generation)
}

/// The effects a receipt left out of its transaction: for each part of <var>parts</var> (comma separated) with an open
/// shortage episode, the episode's bundle (<method>ShortageBundle</method> of <class>Contrast.Evidence</class>), which
/// computes the effect of each undelivered shipment of the part on the current plan and stores it in the effect cache,
/// reading under the workspace lock and running the engine outside it. They are derived and can be computed again:
/// a read that finds none computes them itself. Logs <code>receipt_effects</code> with the time taken and the plan
/// current when the job ended (the effects are stored under the plan current at each bundle's read, a later one when
/// another change published first), or <code>receipt_effects_failed</code> once with the cause, and removes its node of
/// <code>^IRIS.Temp.ContrastEffectsDue</code>. A workspace reset, purged or removed while the job runs ends it quietly:
/// it starts no further part, stores nothing of the generation that ended (the store's own check under the lock), and
/// writes one line <code>effects_outdated</code>, the store's when it refused one, else its own.
ClassMethod ReceiptEffects(workspaceId As %String, generation As %Integer, planId As %String, parts As %String, correlationId As %String)
{
	Set started = $ZHorolog, done = "", moved = 0
	Kill ^||Contrast.EffectsOutdated
	Try {
		Do ..EffectsLeft(workspaceId, correlationId, parts, $Job)
		For i = 1:1:$Length(parts, ",") {
			Set partId = $Piece(parts, ",", i)
			If partId = "" Continue
			If ..Moved(workspaceId, generation) Set moved = 1 Quit
			Set episode = ##class(Contrast.Data.ShortageEpisode).WsGenOpenSlotIdxOpen(workspaceId, generation, partId)
			If $IsObject(episode) {
				$$$ThrowOnError(##class(Contrast.Evidence).ShortageBundle(workspaceId, generation, episode.id, .bundle))
				Set done = done_$Select(done = "": "", 1: ",")_partId
			}
			Do ..EffectsLeft(workspaceId, correlationId, $Piece(parts, ",", i + 1, *))
		}
		If 'moved Set moved = ..Moved(workspaceId, generation)
		If 'moved {
			Set current = "", rs = ..Rows("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
			If rs.%Next() Set current = rs.%GetData(1)
			Set under = $Select(current = planId: "under "_planId, 1: "after "_planId_", under the current plan "_current)
			Do ##class(Contrast.Log).Write("info", "receipt_effects", "the effects of "_$Select(done = "": "no part", 1: done)_" "_under_" computed in "_##class(Contrast.Engine).Milliseconds(started)_" ms", correlationId, workspaceId, generation)
		}
	} Catch ex {
		Set moved = ..Moved(workspaceId, generation)
		If 'moved Do ##class(Contrast.Log).Write("error", "receipt_effects_failed", "the effects of "_parts_" under "_planId_": "_$Extract($System.Status.GetOneErrorText(ex.AsStatus()), 1, 300), correlationId, workspaceId, generation)
	}
	If moved && '$Data(^||Contrast.EffectsOutdated) {
		Do ##class(Contrast.Log).Write("info", "effects_outdated", "the effects of "_parts_" under "_planId_" were not kept: the workspace was reset or removed while they were computed", correlationId, workspaceId, generation)
	}
	Kill ^||Contrast.EffectsOutdated
	Kill ^IRIS.Temp.ContrastEffectsDue($Namespace, workspaceId, correlationId)
}

/// Whether workspace <var>workspaceId</var> is no longer in generation <var>generation</var>: its row gone, in another
/// generation, or purged. A read that fails answers 0.
ClassMethod Moved(workspaceId As %String, generation As %Integer) As %Boolean [ Private ]
{
	Try {
		Set rs = ..Rows("SELECT generation, state FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		Set moved = $Select('rs.%Next(): 1, rs.%GetData(1) '= generation: 1, rs.%GetData(2) = "purged": 1, 1: 0)
	} Catch {
		Set moved = 0
	}
	Quit moved
}

/// Notes on the job's node of <code>^IRIS.Temp.ContrastEffectsDue</code> the parts it has still to do,
/// <var>parts</var>, and, when given, its process id <var>job</var>. Only the job writes its node once started, so this
/// is a plain set.
ClassMethod EffectsLeft(workspaceId As %String, correlationId As %String, parts As %String, job As %String = "") [ Private ]
{
	If '$Data(^IRIS.Temp.ContrastEffectsDue($Namespace, workspaceId, correlationId), node) Quit
	Set $List(node, 3) = parts
	If job '= "" Set $List(node, 4) = job
	Set ^IRIS.Temp.ContrastEffectsDue($Namespace, workspaceId, correlationId) = node
}

/// Whether a receipt's effects job (<method>ReceiptEffects</method>) is still to compute the effects of part
/// <var>partId</var> in generation <var>generation</var> of the workspace: a node of
/// <code>^IRIS.Temp.ContrastEffectsDue</code> names the part among those left, its job is alive (or not yet started,
/// a moment after the commit), and it began less than <parameter>EFFECTSWAIT</parameter> seconds ago. A job that died
/// or hangs therefore never holds a read back for long: past that, the read computes the effects itself.
ClassMethod EffectsDue(workspaceId As %String, generation As %Integer, partId As %String) As %Boolean
{
	Set now = ..Seconds(), cid = ""
	For {
		Set cid = $Order(^IRIS.Temp.ContrastEffectsDue($Namespace, workspaceId, cid), 1, node)
		Quit:cid=""
		If ($ListGet(node, 1) '= generation) || ((","_$ListGet(node, 3)_",") '[ (","_partId_",")) Continue
		If (now - $ListGet(node, 5)) >= ..#EFFECTSWAIT Continue
		Set job = $ListGet(node, 4)
		If (job = "") || $Data(^$JOB(job)) Return 1
	}
	Quit 0
}

/// The time now in whole seconds, the same in every process.
ClassMethod Seconds() As %Integer [ Private ]
{
	Set now = $ZTimeStamp
	Quit ($Piece(now, ",") * 86400) + ($Piece(now, ",", 2) \ 1)
}

/// One item of a receipt's <code>data_error</code>, in the engine's form for an error of the input: the offending
/// value always as text, a quantity too.
ClassMethod LineError(code As %String, id As %String, field As %String, value As %String) As %DynamicObject [ Private ]
{
	Set item = {"code": (code), "table": "receiptLines", "id": (id), "field": (field)}
	Do item.%Set("value", value, "string")
	Quit item
}

/// Answers the error status a method of this class returned, on the route being answered. A refusal of this class
/// goes with its own plain sentence; any other error with its code's default sentence, as
/// <method>SendError</method> of <class>Contrast.Engine</class> answers it.
ClassMethod Send(sc As %Status) As %Status
{
	Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
	Set say = $Get(^||Contrast.ReleaseSay)
	Kill ^||Contrast.ReleaseSay
	If (say '= "") && (message = say) Quit ##class(Contrast.API.Errors).Send(code, details, say)
	Quit ##class(Contrast.API.Errors).Send(code, details)
}

/// The <code>Release</code> object the routes answer with, read from the release, its packing task and the stored
/// manifest: <code>releaseId</code>, <code>state</code>, <code>approvedAt</code>, <code>approvedBy</code>,
/// <code>planningDate</code>, <code>rulesHash</code>, <code>releaseDigest</code>, <code>planId</code> (the plan the
/// release was taken from), <code>totals</code>, <code>perPart</code>, with <var>withOrders</var> 1 also
/// <code>orders</code> (each with its basket lines, <method>Contrast.API.Releases:Lines</method>), then
/// <code>packingTask</code> (its state as <method>PackingState</method> gives it, the
/// installation's packing route, <code>workflow</code> or <code>table</code>, as <code>route</code>, and the
/// product's own task as <method>WorkflowTask</method> reads it),
/// <code>cancelledAt</code>, <code>packingStartedAt</code> (when its packing task is <code>started</code>, else null)
/// and <code>correlationId</code>.
/// "" when the workspace has no release of that id; <var>generation</var> is the release's. It writes nothing.
ClassMethod Record(workspaceId As %String, releaseId As %String, withOrders As %Boolean, Output generation As %Integer) As %DynamicObject
{
	Set generation = ""
	Set row = ##class(Contrast.Data.Release).KeyIdxOpen(workspaceId, releaseId)
	If '$IsObject(row) Quit ""
	Set generation = row.generation
	Set task = ##class(Contrast.Data.PackingTask).WsReleaseIdIdxOpen(workspaceId, releaseId)
	Set manifest = {"orders": [], "perPart": []}
	If $IsObject(task) Set manifest = ##class(%DynamicObject).%FromJSON(..Text(task.manifest))

	Set release = {}
	Do release.%Set("releaseId", row.id)
	Do release.%Set("state", row.state)
	Do release.%Set("approvedAt", ..Instant(row.approvedAt))
	Do release.%Set("approvedBy", row.approvedBy)
	Do release.%Set("planningDate", $ZDate(row.planningDate, 3))
	Do release.%Set("rulesHash", row.rulesHash)
	Do release.%Set("releaseDigest", row.releaseDigest)
	Do release.%Set("planId", row.planIdBefore)
	Set totals = {}
	Do totals.%Set("orders", row.orderCount, "number")
	Do totals.%Set("baskets", row.basketCount, "number")
	Do totals.%Set("units", row.unitCount, "number")
	Do totals.%Set("lots", row.lotCount, "number")
	Do release.%Set("totals", totals)
	Do release.%Set("perPart", manifest.perPart)
	If withOrders {
		// Each order with its basket lines, read from the orders' own lines; the stored manifest stays as it is.
		$$$ThrowOnError(##class(Contrast.API.Releases).Lines(manifest.orders))
		Do release.%Set("orders", manifest.orders)
	}
	Set packing = {}
	If $IsObject(task) {
		Do packing.%Set("packingTaskId", task.id)
		Do packing.%Set("state", ..PackingState(task))
		If task.workflowTaskId = "" {
			Do packing.%Set("workflowTaskId", "", "null")
		} Else {
			Do packing.%Set("workflowTaskId", task.workflowTaskId, "string")
		}
		Do packing.%Set("subject", task.subject)
		// The installation's packing route, so the page says the list is kept here only where it is.
		Do packing.%Set("route", $Select(##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE") = "table": "table", 1: "workflow"))
		Set product = ..WorkflowTask(task)
		If $IsObject(product) {
			Do packing.%Set("workflowTask", product)
		} Else {
			Do packing.%Set("workflowTask", "", "null")
		}
	}
	Do release.%Set("packingTask", packing)
	If row.cancelledAt = "" {
		Do release.%Set("cancelledAt", "", "null")
	} Else {
		Do release.%Set("cancelledAt", ..Instant(row.cancelledAt))
	}
	// Set only once packing has started; a start that came after a cancel leaves it null.
	If $IsObject(task) && (task.state = "started") && (task.startedAt '= "") {
		Do release.%Set("packingStartedAt", ..Instant(task.startedAt))
	} Else {
		Do release.%Set("packingStartedAt", "", "null")
	}
	Do release.%Set("correlationId", row.correlationId)
	Quit release
}

/// The product's own task of packing task <var>task</var>, once the product has confirmed it:
/// <code>{taskId, state, role, releaseId}</code>, where <code>taskId</code> is the id of the product's task,
/// <code>state</code> its status and <code>role</code> the workflow role that holds it, both read from the product's
/// worklist, and <code>releaseId</code> the release the packing task belongs to. "" while the task is being made (no
/// id yet), on the route that keeps the packing list here, and whenever the product does not hold a task of that id
/// with the packing task's own subject, so no id is ever given as the product's task that the product did not confirm.
/// It reads the product's task and writes nothing.
ClassMethod WorkflowTask(task As Contrast.Data.PackingTask) As %DynamicObject
{
	If task.workflowTaskId = "" Quit ""
	Set state = ##class(Contrast.Product.Workflow).TaskState(task.workflowTaskId, .role, .subject)
	If (state = "") || (subject '= task.subject) Quit ""
	Set product = {}
	Do product.%Set("taskId", task.workflowTaskId, "string")
	Do product.%Set("state", state)
	Do product.%Set("role", role)
	Do product.%Set("releaseId", task.releaseId)
	Quit product
}

/// The state of packing task <var>task</var> as every read of its release shows it: its own state, except that a
/// <code>pending</code> one whose create hand-off has failed for good, with no request of it still in flight, reads
/// <code>failed</code>, so the page can say that the task was not sent and offer to send it again. While a request
/// is still queued or its process still runs, the product has it and may still open the task, so it reads
/// <code>pending</code>, as it does once that hand-off is queued again. It writes nothing.
ClassMethod PackingState(task As Contrast.Data.PackingTask) As %String
{
	If task.state '= "pending" Quit task.state
	Set row = ##class(Contrast.Handoff.PackingTaskCreate).CreateRow(task.workspaceId, task.generation, task.id)
	If '$IsObject(row) || (row.state '= "failed") Quit "pending"
	If ##class(Contrast.Handoff.PackingTaskCreate).InFlight(task.workspaceId, task.generation, task.id) Quit "pending"
	Quit "failed"
}

/// The manifest of the accepted orders of a release check (<var>accepted</var>, in queue position order), with the
/// names read from the product's tables. <var>orders</var>: one <code>{position, orderId, customerName, baskets, units,
/// lots, picks}</code> per order, each pick <code>{partId, lotId, quantity, expiry, lotKind}</code> in the plan's order,
/// where <code>expiry</code> is the supplied lot's or the receipt line's. <var>perPart</var>: one <code>{partId,
/// partName, units, lots, orders}</code> per part, by part id. It writes nothing.
ClassMethod Manifest(workspaceId As %String, generation As %Integer, accepted As %DynamicArray, Output orders As %DynamicArray, Output perPart As %DynamicArray) As %Status
{
	Set orders = [], perPart = [], sc = $$$OK
	Try {
		Do ..Names(workspaceId, generation, .names)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Quit sc
	Quit ..ManifestOf(.names, accepted, .orders, .perPart)
}

/// <method>Manifest</method> with the names already read by <method>Names</method>, so one request reads them once.
ClassMethod ManifestOf(ByRef names, accepted As %DynamicArray, Output orders As %DynamicArray, Output perPart As %DynamicArray) As %Status [ Private ]
{
	Set orders = [], perPart = [], sc = $$$OK
	Try {
		Set iter = accepted.%GetIterator()
		While iter.%GetNext(.key, .item) {
			Set picks = [], units = 0
			Kill orderLots
			Set each = item.picks.%GetIterator()
			While each.%GetNext(.k, .pick) {
				Set one = {}
				Do one.%Set("partId", pick.partId)
				Do one.%Set("lotId", pick.lotId)
				Do one.%Set("quantity", pick.quantity, "number")
				Set expiry = $Get(names("lot", " "_pick.lotId))
				If expiry = "" {
					Do one.%Set("expiry", "", "null")
				} Else {
					Do one.%Set("expiry", expiry)
				}
				Do one.%Set("lotKind", pick.lotKind)
				Do picks.%Push(one)
				Set units = units + pick.quantity, orderLots(" "_pick.lotId) = ""
				Set part = " "_pick.partId
				Set parts(part) = "", parts(part, "units") = $Get(parts(part, "units")) + pick.quantity
				Set parts(part, "lot", " "_pick.lotId) = "", parts(part, "order", " "_item.orderId) = ""
			}
			Set order = {}
			Do order.%Set("position", item.position, "number")
			Do order.%Set("orderId", item.orderId)
			Do order.%Set("customerName", $Get(names("order", " "_item.orderId)))
			Do order.%Set("baskets", item.remainingBaskets, "number")
			Do order.%Set("units", units, "number")
			Do order.%Set("lots", ..Count(.orderLots), "number")
			Do order.%Set("picks", picks)
			Do orders.%Push(order)
		}
		Set part = ""
		For {
			Set part = $Order(parts(part))
			Quit:part=""
			Kill partLots, partOrders
			Merge partLots = parts(part, "lot"), partOrders = parts(part, "order")
			Set total = {}
			Do total.%Set("partId", $Extract(part, 2, *))
			Do total.%Set("partName", $Get(names("part", part)))
			Do total.%Set("units", parts(part, "units"), "number")
			Do total.%Set("lots", ..Count(.partLots), "number")
			Do total.%Set("orders", ..Count(.partOrders), "number")
			Do perPart.%Push(total)
		}
	} Catch ex {
		Set sc = ex.AsStatus(), orders = [], perPart = []
	}
	Quit sc
}

/// The orders of a selection that are left out of its release (the release check's <code>excluded</code> items, and
/// the named orders it found not ready), as the preview answers them, in queue position order:
/// <code>{position, orderId, customerName, state, primaryBlocker}</code>, where <code>primaryBlocker</code> is the
/// blocker of the order's primary blocker part with that part's name, or null.
ClassMethod Excluded(workspaceId As %String, generation As %Integer, entries As %DynamicArray) As %DynamicArray
{
	Do ..Names(workspaceId, generation, .names)
	Quit ..ExcludedOf(.names, entries)
}

/// <method>Excluded</method> with the names already read by <method>Names</method>, so one request reads them once.
ClassMethod ExcludedOf(ByRef names, entries As %DynamicArray) As %DynamicArray [ Private ]
{
	Set iter = entries.%GetIterator()
	While iter.%GetNext(.key, .item) {
		Set entry = {}
		Do entry.%Set("position", item.position, "number")
		Do entry.%Set("orderId", item.orderId)
		Do entry.%Set("customerName", $Get(names("order", " "_item.orderId)))
		Do entry.%Set("state", item.state)
		If item.%GetTypeOf("blocker") = "object" {
			Set blocker = item.blocker, primary = {}
			Do primary.%Set("partId", blocker.partId)
			Do primary.%Set("partName", $Get(names("part", " "_blocker.partId)))
			Do primary.%Set("needed", blocker.needed, "number")
			Do primary.%Set("availableAtTurn", blocker.availableAtTurn, "number")
			Do primary.%Set("shortfall", blocker.shortfall, "number")
			Do primary.%Set("cause", blocker.cause)
			Do entry.%Set("primaryBlocker", primary)
		} Else {
			Do entry.%Set("primaryBlocker", "", "null")
		}
		Set sorted(+item.position) = entry
	}
	Set list = [], n = ""
	For {
		Set n = $Order(sorted(n), 1, entry)
		Quit:n=""
		Do list.%Push(entry)
	}
	Quit list
}

/// The body of a preview, checked, as the engine's request: <code>{"selection": "due_now"}</code> or
/// <code>{"orderIds": [...]}</code>. Throws <code>bad_request</code> with the field and the reason of the first fault.
ClassMethod PreviewRequest(body As %DynamicObject) As %DynamicObject [ Private ]
{
	Set keys = 0, other = 0
	Set iter = body.%GetIterator()
	While iter.%GetNext(.key, .value) {
		Set keys = keys + 1
		If (key '= "selection") && (key '= "orderIds") Set other = 1
	}
	If keys = 0 $$$ThrowStatus(..BadField("body", "missing"))
	If other || (keys > 1) $$$ThrowStatus(..BadField("body", "unknown"))
	If body.%IsDefined("selection") {
		If (body.%GetTypeOf("selection") '= "string") || (body.selection '= "due_now") $$$ThrowStatus(..BadField("selection", "out_of_range"))
		Quit {"selection": "due_now"}
	}
	If body.%GetTypeOf("orderIds") '= "array" $$$ThrowStatus(..BadField("orderIds", "malformed"))
	Set ids = body.orderIds, twice = 0
	Set iter = ids.%GetIterator()
	While iter.%GetNext(.key, .id) {
		If (ids.%GetTypeOf(key) '= "string") || '$Match(id, "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}") {
			$$$ThrowStatus(..BadField("orderIds", "malformed"))
		}
		If $Data(given(id)) Set twice = 1
		Set given(id) = ""
	}
	If (ids.%Size() = 0) || (ids.%Size() > ..#MAXORDERS) || twice $$$ThrowStatus(..BadField("orderIds", "out_of_range"))
	Quit {"orderIds": (ids)}
}

/// The preview token of an approval's body, checked. Throws <code>bad_request</code> with the field and the reason.
ClassMethod ApprovalToken(body As %DynamicObject) As %String [ Private ]
{
	Set other = 0
	Set iter = body.%GetIterator()
	While iter.%GetNext(.key, .value) {
		If key '= "previewToken" Set other = 1
	}
	If 'body.%IsDefined("previewToken") $$$ThrowStatus(..BadField("previewToken", "missing"))
	If (body.%GetTypeOf("previewToken") '= "string") || '$Match(body.previewToken, "pv-[0-9a-f]{32}") $$$ThrowStatus(..BadField("previewToken", "malformed"))
	If other $$$ThrowStatus(..BadField("body", "unknown"))
	Quit body.previewToken
}

/// The checks under the lock before anything is read for the request: the workspace is active, and its generation
/// read under the lock is the one the request was resolved in. Throws the refusal.
ClassMethod UnderLock(ws As %DynamicObject, generation As %Integer) [ Private ]
{
	If generation = "" $$$ThrowStatus(##class(Contrast.Engine).Error("not_ready", {"failedChecks": ["plan"]}))
	Set rs = ..Rows("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws.workspaceId)
	If rs.%Next() && (rs.%GetData(1) '= "active") $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_expired"))
	If generation '= ws.generation {
		$$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+generation)}))
	}
}

/// What changed between a preview and the release check run again for its orders, as the <code>changes</code> of a
/// <code>stale_preview</code>, sorted by order id: an order no longer ready (<code>state_changed</code>) or no longer
/// open (<code>no_longer_open</code>), an order whose picks moved (<code>picks_changed</code>, with the picks before
/// and after as <code>{partId, lotId, quantity}</code>), and, when no order changed, one <code>rules_changed</code>
/// with the old and the new rules hash.
/// <p>These cover every way the digest can move: it is made of the rules hash, the accepted order ids and their picks
/// alone, and the approval checks again exactly the preview's accepted ids, so an id that is no longer accepted is
/// among the refused, a new pick is a <code>picks_changed</code>, and with neither only the rules hash is left.</p>
ClassMethod Changes(preview As %DynamicObject, check As %DynamicObject) As %DynamicArray [ Private ]
{
	Set stored = ##class(%DynamicArray).%FromJSON(..Text(preview.picks))
	Set iter = stored.%GetIterator()
	While iter.%GetNext(.key, .pick) {
		Set index = $Increment(before(" "_pick.orderId))
		Set before(" "_pick.orderId, index) = {"partId": (pick.partId), "lotId": (pick.lotId), "quantity": (pick.quantity)}
	}
	Set iter = check.refused.%GetIterator()
	While iter.%GetNext(.key, .item) {
		Set change = {"orderId": (item.orderId)}
		If (item.reason = "unknown") || (item.reason = "not_open") {
			Do change.%Set("change", "no_longer_open"), change.%Set("before", "ready"), change.%Set("after", "", "null")
		} Else {
			Do change.%Set("change", "state_changed"), change.%Set("before", "ready")
			Do change.%Set("after", $Select(item.reason = "already_released": "released", 1: item.state))
		}
		Set changes(" "_item.orderId) = change
	}
	Set iter = check.accepted.%GetIterator()
	While iter.%GetNext(.key, .item) {
		Kill wasBy, isBy
		For i = 1:1:$Get(before(" "_item.orderId)) {
			Set one = before(" "_item.orderId, i)
			Set wasBy(" "_one.partId, " "_one.lotId, one.quantity) = one
		}
		Set picks = item.picks.%GetIterator()
		While picks.%GetNext(.k, .pick) {
			Set isBy(" "_pick.partId, " "_pick.lotId, pick.quantity) = {"partId": (pick.partId), "lotId": (pick.lotId), "quantity": (pick.quantity)}
		}
		Set was = ..Sorted(.wasBy), now = ..Sorted(.isBy)
		If was.%ToJSON() '= now.%ToJSON() {
			Set changes(" "_item.orderId) = {"orderId": (item.orderId), "change": "picks_changed", "before": (was), "after": (now)}
		}
	}
	Set list = [], id = ""
	For {
		Set id = $Order(changes(id), 1, change)
		Quit:id=""
		Do list.%Push(change)
	}
	If (list.%Size() = 0) && (check.rulesHash '= preview.rulesHash) {
		Set change = {"change": "rules_changed", "before": (preview.rulesHash), "after": (check.rulesHash)}
		Do change.%Set("orderId", "", "null")
		Do list.%Push(change)
	}
	Quit list
}

/// The objects of a three-level array by part, lot and quantity, in that order, as a JSON array.
ClassMethod Sorted(ByRef by) As %DynamicArray [ Private ]
{
	Set list = [], part = ""
	For {
		Set part = $Order(by(part))
		Quit:part=""
		Set lot = ""
		For {
			Set lot = $Order(by(part, lot))
			Quit:lot=""
			Set quantity = ""
			For {
				Set quantity = $Order(by(part, lot, quantity), 1, one)
				Quit:quantity=""
				Do list.%Push(one)
			}
		}
	}
	Quit list
}

/// The check after the approval's rows and plan: on each lot the release touches, the active reservations of this
/// generation do not exceed the lot's quantity. A lot over its quantity is a fault of ours: <code>server_error</code>,
/// and the caller's transaction is rolled back.
ClassMethod CheckLots(workspaceId As %String, generation As %Integer, ByRef lots) [ Private ]
{
	Set lot = ""
	For {
		Set lot = $Order(lots(lot), 1, kind)
		Quit:lot=""
		Set lotId = $Extract(lot, 2, *)
		If kind = "receipt" {
			Set rs = ..Rows("SELECT quantity FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND generation = ? AND lotId = ?", workspaceId, generation, lotId)
		} Else {
			Set rs = ..Rows("SELECT quantity FROM SC_Data.ProductInventory WHERE uid = ? AND "_##class(Contrast.Handoff.ReceiptMirror).NotOurs(), lotId)
		}
		Set held = $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
		Set rs = ..Rows("SELECT SUM(quantity) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND generation = ? AND lotId = ? AND state = 'active'", workspaceId, generation, lotId)
		Set reserved = $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
		If reserved > held $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "lot "_lotId_" would hold "_reserved_" reserved units of "_held))
	}
}

/// The view of operation <var>operationId</var> of the workspace <var>workspaceId</var> as
/// <code>GET /operations/{operationId}</code> answers it, for an operation of kind <code>handoff</code>: the start of
/// packing, the approval's packing task, or a packing task sent again. Its hand-off is the
/// <code>packing_task_start</code> row of the operation's packing task whose payload names this operation, else that
/// packing task's newest <code>packing_task_create</code> row, which the approval and every send write to; its state is
/// the view's <code>step</code>. "" when this workspace holds no operation of that id, whatever its form, so an id of
/// another workspace and one that never existed are answered alike. It reads only rows of this workspace and writes
/// nothing.
ClassMethod OperationView(workspaceId As %String, operationId As %String) As %DynamicObject
{
	If (workspaceId = "") || '$Match(operationId, "op-[0-9]{1,9}-[0-9]{1,12}") Quit ""
	Set row = ##class(Contrast.Data.Operation).KeyIdxOpen(workspaceId, operationId)
	If '$IsObject(row) || (row.kind '= "handoff") Quit ""
	Set handoffId = ""
	If row.objectType = "packing_task" {
		Set rs = ..Rows("SELECT id, payload FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY %ID DESC", workspaceId, row.generation, row.objectId)
		While (handoffId = "") && rs.%Next() {
			Try {
				Set payload = ##class(%DynamicObject).%FromJSON(rs.%GetData(2))
				If $IsObject(payload) && (payload.%GetTypeOf("operationId") = "string") && (payload.operationId = operationId) Set handoffId = rs.%GetData(1)
			} Catch {
			}
		}
		If handoffId = "" {
			Set create = ##class(Contrast.Handoff.PackingTaskCreate).CreateRow(workspaceId, row.generation, row.objectId)
			If $IsObject(create) Set handoffId = create.id
		}
	}
	Quit ..Operation(workspaceId, operationId, handoffId)
}

/// The view of an operation as the API answers it, for the packing hand-off of an approval: <code>step</code> is the
/// state of its hand-off row, or null when there is none (the packing list is kept here).
ClassMethod Operation(workspaceId As %String, operationId As %String, handoffId As %String) As %DynamicObject [ Private ]
{
	Set row = ##class(Contrast.Data.Operation).KeyIdxOpen(workspaceId, operationId)
	If '$IsObject(row) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the operation "_operationId_" was not written"))
	Set view = {}
	Do view.%Set("operationId", row.id)
	Do view.%Set("kind", row.kind)
	Do view.%Set("state", row.state)
	Do view.%Set("subject", {"type": (row.objectType), "id": (row.objectId)})
	Set handoff = $Select(handoffId '= "": ##class(Contrast.Data.Handoff).KeyIdxOpen(workspaceId, handoffId), 1: "")
	If $IsObject(handoff) {
		Do view.%Set("step", handoff.state)
	} Else {
		Do view.%Set("step", "", "null")
	}
	Do view.%Set("createdAt", ..Instant(row.createdAt))
	Set updated = $Select(row.endedAt '= "": row.endedAt, row.startedAt '= "": row.startedAt, 1: row.createdAt)
	Do view.%Set("updatedAt", ..Instant(updated))
	// Only a start of packing has a deadline, and it runs from the worker's first claim of its hand-off; every pass
	// of the worker fails a start past it (FailLateStarts).
	Set start = $IsObject(handoff) && (handoff.kind = "packing_task_start")
	If start && (handoff.firstAttemptAt '= "") {
		Do view.%Set("deadlineAt", ..Instant(..Shifted(handoff.firstAttemptAt, ..#STARTSECONDS)))
	} Else {
		Do view.%Set("deadlineAt", "", "null")
	}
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
		Set say = ##class(Contrast.API.Errors).Sentence(row.errorCode)
		If start && (handoff.lastError = ..StartLateError()) {
			Set say = "Supply Chain Orchestrator did not confirm the start of packing within "_..#STARTSECONDS_" seconds."
			// The way on is offered only while it is open: not once a later start has succeeded or the release is cancelled.
			Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(workspaceId, row.objectId, 0)
			If $IsObject(task) && (task.state = "open") Set say = say_" The packing task is still open: mark packing started again."
		}
		Do view.%Set("error", {"code": (row.errorCode), "message": (say)})
	}
	Do view.%Set("correlationId", row.correlationId)
	Quit view
}

/// The hand-off worker's call at the start of each pass. A start of packing the product has not confirmed within
/// <parameter>STARTSECONDS</parameter> of its hand-off's first attempt fails, unless the product's task already reads
/// answered (<method>ProductAnswered</method>, read before the lock): the row is then left for its next attempt, which
/// records a <code>Started</code> answer, or fails with the answer the task was given. Otherwise the start fails: its
/// row, queued for another attempt, is recorded <code>failed</code> with the audit event <code>handoff_failed</code>,
/// and the operation that start named fails with <code>product_call_failed</code>
/// (<method>PackingHandoffFailed</method>), in one transaction under the workspace lock. The packing task keeps its
/// state, <code>open</code>, so the start can be asked for again. A row
/// whose packing task is already <code>started</code> is left for its next attempt, which delivers it; a row of a
/// generation that has ended is <code>cancelled</code> with <code>late_work_refused</code>, as the worker cancels it.
/// A workspace whose lock is busy is left for the next pass, and an error on one row is logged and rolled back without
/// stopping the others. Refused inside a transaction; an error status means the late rows could not be read, and it is
/// logged here too, so the caller may go on without looking at it.
ClassMethod FailLateStarts() As %Status
{
	If $TLevel > 0 Quit $$$ERROR($$$GeneralError, "late starts of packing are not failed inside a transaction ($TLEVEL "_$TLevel_")")
	Set sc = $$$OK
	Try {
		Set cutoff = ..Shifted($ZDateTime($ZTimeStamp, 3, 1, 0), -..#STARTSECONDS)
		Set rs = ..Rows("SELECT %ID AS rid FROM Contrast_Data.Handoff WHERE state = 'queued' AND kind = 'packing_task_start' AND firstAttemptAt IS NOT NULL AND firstAttemptAt < ?", cutoff)
		While rs.%Next() { Set late(rs.rid) = "" }
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("warn", "late_starts_not_failed", "the starts of packing past their deadline could not be read ("_$Extract($System.Status.GetOneErrorText(sc), 1, 200)_"); the next pass tries again")
		Quit sc
	}
	Set late = ..StartLateError(), rid = ""
	For {
		Set rid = $Order(late(rid))
		Quit:(rid = "")
		Set handoff = ##class(Contrast.Data.Handoff).%OpenId(rid, 0)
		Continue:'$IsObject(handoff)
		Set ws = handoff.workspaceId, cid = handoff.correlationId
		// The product is asked first, outside the lock: a task it has already answered is a start that only waits to be
		// recorded, and the row's next attempt records a Started answer, or fails with the answer it was given.
		Continue:..ProductAnswered(ws, handoff.objectId)
		Continue:'##class(Contrast.Workspace).Lock(ws, .generation)
		Try {
			If ##class(Contrast.BS.HandoffWorker).Live(handoff) {
				Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(ws, handoff.objectId, 0)
				If $IsObject(task) && (task.state = "started") Quit
				Set set = "state = 'failed', lastError = ?", audit = "handoff_failed", why = late
				Set detail = {"kind": (handoff.kind), "attempts": (handoff.attempts)}
			} Else {
				Set set = "state = 'cancelled', lastError = ?", audit = "late_work_refused", why = "start of packing refused: its generation has ended"
				Set detail = {"kind": (handoff.kind), "generation": (handoff.generation)}
			}
			TStart
			Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET "_set_" WHERE %ID = ? AND state = 'queued'", why, rid)
			If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
			Set matched = (up.%ROWCOUNT = 1)
			If matched && (generation '= "") {
				$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, generation, audit, "system", cid, "handoff", handoff.id, detail))
			}
			If matched && (audit = "handoff_failed") {
				$$$ThrowOnError(handoff.%Reload())
				$$$ThrowOnError(..PackingHandoffFailed(handoff))
			}
			TCommit
			If matched Do ##class(Contrast.Log).Write($Select(audit = "handoff_failed": "error", 1: "info"), $Select(audit = "handoff_failed": "handoff_failed", 1: "handoff_cancelled"), handoff.id_" "_handoff.kind_": "_why, cid, ws, handoff.generation)
		} Catch ex {
			While $TLevel > 0 { TRollback 1 }
			Do ##class(Contrast.Log).Write("error", "handoff_record_failed", handoff.id_" "_handoff.kind_" start deadline not recorded ("_$Extract($System.Status.GetOneErrorText(ex.AsStatus()), 1, 200)_")", cid, ws, handoff.generation)
		}
		Do ##class(Contrast.Workspace).Unlock(ws)
	}
	Quit $$$OK
}

/// Whether the product's task of packing task <var>packingTaskId</var> in workspace <var>workspaceId</var>, the one
/// its stored id names or else the newest with its subject, reads <code>Completed</code> in the product's worklist:
/// answered, as a start is once the product has taken it. It reads the task's state with no lock
/// (<method>TaskState</method> of <class>Contrast.Product.Workflow</class>), so a task another process holds is read
/// at once, and writes nothing; a task that cannot be read reads not answered.
ClassMethod ProductAnswered(workspaceId As %String, packingTaskId As %String) As %Boolean
{
	Set answered = 0
	Try {
		Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(workspaceId, packingTaskId, 0)
		Quit:'$IsObject(task)
		Set taskId = task.workflowTaskId
		If taskId = "" Set taskId = ##class(Contrast.Handoff.PackingTaskCreate).TaskOf(task)
		Quit:taskId=""
		Set answered = (##class(Contrast.Product.Workflow).TaskState(taskId) = "Completed")
	} Catch ex {
		Set answered = 0
	}
	Quit answered
}

/// Whether the start of packing of hand-off row <var>handoff</var> is past its deadline:
/// <parameter>STARTSECONDS</parameter> from the first attempt of the row. Before its first attempt it has none. The
/// start's handler asks before it calls the product, so no call is begun past the deadline.
ClassMethod StartLate(handoff As Contrast.Data.Handoff) As %Boolean
{
	If '$IsObject(handoff) || (handoff.kind '= "packing_task_start") || (handoff.firstAttemptAt = "") Quit 0
	Quit (..Shifted($ZDateTime($ZTimeStamp, 3, 1, 0), -..#STARTSECONDS) ] $Extract(handoff.firstAttemptAt, 1, 19))
}

/// The last error a start of packing's hand-off row keeps when its deadline has passed.
ClassMethod StartLateError() As %String
{
	Quit "packing start not confirmed within "_..#STARTSECONDS_" seconds of its first attempt"
}

/// A stored UTC time stamp (<code>YYYY-MM-DD hh:mm:ss</code>) moved by <var>seconds</var>, which may be negative,
/// in the same form.
ClassMethod Shifted(stamp As %String, seconds As %Integer) As %String [ Private ]
{
	Set h = $ZDateTimeH($Extract(stamp, 1, 19), 3), total = (+h * 86400) + ($Piece(h, ",", 2) \ 1) + seconds
	Quit $ZDateTime((total \ 86400)_","_(total # 86400), 3, 1, 0)
}

/// Whether a test asked the approval to fail once at <var>point</var>: only with <code>CONTRAST_TEST_MODE</code> 1,
/// and only when <code>^Contrast.TestFailAt(point)</code> is set. The caller kills the node once it has rolled back.
ClassMethod FailAt(point As %String) As %Boolean [ Private ]
{
	If '..TestMode() Quit 0
	Quit ($Data(^Contrast.TestFailAt(point)) > 0)
}

/// Whether the test hooks are on: <code>CONTRAST_TEST_MODE</code> is 1. A setting that cannot be read is "off".
ClassMethod TestMode() As %Boolean [ Private ]
{
	Set on = 0
	Try {
		Set on = (##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1")
	} Catch {
		Set on = 0
	}
	Quit on
}

/// The names the manifest and the left-out orders show: <code>names("order", " "_orderId)</code> the customer's name,
/// <code>names("part", " "_partId)</code> the part's name, and <code>names("lot", " "_lotId)</code> the lot's expiry as
/// the warehouse wrote it (<code>YYYY-MM-DDThh:mm:ss</code>), for supplied lots and this generation's receipt lots.
ClassMethod Names(workspaceId As %String, generation As %Integer, Output names) [ Private ]
{
	Kill names
	Set rs = ..Rows("SELECT o.uid, c.name FROM SC_Data.SalesOrder o, SC_Data.Customer c WHERE c.uid = o.customerId")
	While rs.%Next() {
		Set names("order", " "_rs.%GetData(1)) = rs.%GetData(2)
	}
	Set rs = ..Rows("SELECT uid, name FROM SC_Data.Product")
	While rs.%Next() {
		Set names("part", " "_rs.%GetData(1)) = rs.%GetData(2)
	}
	Set rs = ..Rows("SELECT uid, expirationDate FROM SC_Data.ProductInventory WHERE "_##class(Contrast.Handoff.ReceiptMirror).NotOurs())
	While rs.%Next() {
		Set expiry = rs.%GetData(2)
		If expiry '= "" Set names("lot", " "_rs.%GetData(1)) = $Translate($Extract(expiry, 1, 19), " ", "T")
	}
	Set rs = ..Rows("SELECT lotId, %ODBCOUT(expiryDate) FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND generation = ?", workspaceId, generation)
	While rs.%Next() {
		Set names("lot", " "_rs.%GetData(1)) = rs.%GetData(2)_"T00:00:00"
	}
}

/// The accepted order ids of a release check, sorted, as a JSON array.
ClassMethod AcceptedIds(accepted As %DynamicArray) As %DynamicArray [ Private ]
{
	Set iter = accepted.%GetIterator()
	While iter.%GetNext(.key, .item) {
		Set ids(" "_item.orderId) = ""
	}
	Set list = [], id = ""
	For {
		Set id = $Order(ids(id))
		Quit:id=""
		Do list.%Push($Extract(id, 2, *))
	}
	Quit list
}

/// The picks of the accepted orders as the preview stores them: <code>{orderId, partId, lotId, quantity}</code>,
/// sorted by order, part, lot and quantity.
ClassMethod Picks(accepted As %DynamicArray) As %DynamicArray [ Private ]
{
	Set iter = accepted.%GetIterator()
	While iter.%GetNext(.key, .item) {
		Set picks = item.picks.%GetIterator()
		While picks.%GetNext(.k, .pick) {
			Set one = {"orderId": (item.orderId), "partId": (pick.partId), "lotId": (pick.lotId)}
			Do one.%Set("quantity", pick.quantity, "number")
			Set by(" "_item.orderId, " "_pick.partId, " "_pick.lotId, pick.quantity) = one
		}
	}
	Set list = [], order = ""
	For {
		Set order = $Order(by(order))
		Quit:order=""
		Kill one
		Merge one = by(order)
		Set sorted = ..Sorted(.one)
		Set each = sorted.%GetIterator()
		While each.%GetNext(.k, .pick) {
			Do list.%Push(pick)
		}
	}
	Quit list
}

/// The left-out orders as the preview stores them: <code>{orderId, state, primaryBlockerPartId}</code>, sorted by
/// order id.
ClassMethod StoredExcluded(entries As %DynamicArray) As %DynamicArray [ Private ]
{
	Set iter = entries.%GetIterator()
	While iter.%GetNext(.key, .item) {
		Set one = {"orderId": (item.orderId), "state": (item.state)}
		If item.%GetTypeOf("primaryBlocker") = "string" {
			Do one.%Set("primaryBlockerPartId", item.primaryBlocker)
		} Else {
			Do one.%Set("primaryBlockerPartId", "", "null")
		}
		Set by(" "_item.orderId) = one
	}
	Set list = [], id = ""
	For {
		Set id = $Order(by(id), 1, one)
		Quit:id=""
		Do list.%Push(one)
	}
	Quit list
}

/// The four totals of a release check as the API answers them.
ClassMethod Totals(totals As %DynamicObject) As %DynamicObject [ Private ]
{
	Set out = {}
	Do out.%Set("orders", totals.orders, "number")
	Do out.%Set("baskets", totals.baskets, "number")
	Do out.%Set("units", totals.units, "number")
	Do out.%Set("lots", totals.lots, "number")
	Quit out
}

/// The next page's cursor: base64url text of the list's kind, the workspace, the generation, the filter and the last
/// release number given, with a check of those, so a cursor that was changed or made elsewhere is not read.
ClassMethod MakeCursor(workspaceId As %String, generation As %Integer, state As %String, last As %Integer) As %String [ Private ]
{
	Set text = ..#CURSORKIND_"|"_workspaceId_"|"_generation_"|"_state_"|"_last
	Set text = text_"|"_..Check(text)
	Quit $Translate($ZStrip(##class(%SYSTEM.Encryption).Base64Encode(text, 1), ">", "="), "+/", "-_")
}

/// The last release number of a cursor made by <method>MakeCursor</method> for this workspace, generation and filter,
/// or "" for any other text.
ClassMethod ReadCursor(cursor As %String, workspaceId As %String, generation As %Integer, state As %String) As %String [ Private ]
{
	If '$Match(cursor, "[A-Za-z0-9_-]{1,400}") Quit ""
	Set coded = $Translate(cursor, "-_", "+/")
	Set coded = coded_$Extract("===", 1, (4 - ($Length(coded) # 4)) # 4)
	Try {
		Set text = ##class(%SYSTEM.Encryption).Base64Decode(coded)
	} Catch {
		Set text = ""
	}
	If $Length(text, "|") '= 6 Quit ""
	Set last = $Piece(text, "|", 5)
	If $Piece(text, "|", 1, 5) '= (..#CURSORKIND_"|"_workspaceId_"|"_generation_"|"_state_"|"_last) Quit ""
	If $Piece(text, "|", 6) '= ..Check($Piece(text, "|", 1, 5)) Quit ""
	If '$Match(last, "[1-9][0-9]{0,17}") Quit ""
	Quit +last
}

/// The first 16 lower-case hex characters of the SHA-256 of <var>text</var>.
ClassMethod Check(text As %String) As %String [ Private ]
{
	Quit $Extract($ZConvert(##class(%xsd.hexBinary).LogicalToXSD(##class(%SYSTEM.Encryption).SHAHash(256, $ZConvert(text, "O", "UTF8"))), "L"), 1, 16)
}

/// A refusal of this class, whose plain sentence <method>Send</method> answers with.
ClassMethod Refuse(code As %String, details As %DynamicObject = "", message As %String = "") As %Status [ Private ]
{
	If message '= "" Set ^||Contrast.ReleaseSay = message
	Quit ##class(Contrast.Engine).Error(code, details, message)
}

/// A refused body field: <code>bad_request</code> with the field and the reason.
ClassMethod BadField(field As %String, reason As %String) As %Status [ Private ]
{
	Quit ##class(Contrast.Engine).Error("bad_request", {"field": (field), "reason": (reason)})
}

/// A new preview token: <code>pv-</code> and 32 random lower-case hex characters.
ClassMethod NewToken() As %String [ Private ]
{
	Quit "pv-"_$ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(16)), "L")
}

/// Now, in UTC, as a time stamp.
ClassMethod Now() As %String [ Private ]
{
	Quit $ZDateTime($ZTimeStamp, 3, 1, 0)
}

/// <var>seconds</var> from now, in UTC, as a time stamp.
ClassMethod Later(seconds As %Integer) As %String [ Private ]
{
	Set now = $ZTimeStamp, day = +now, second = ($Piece(now, ",", 2) \ 1) + seconds
	Quit $ZDateTime((day + (second \ 86400))_","_(second # 86400), 3, 1, 0)
}

/// A UTC time stamp of ours as an instant of the API: <code>YYYY-MM-DDThh:mm:ssZ</code>.
ClassMethod Instant(stamp As %String) As %String [ Private ]
{
	Quit $Translate($Extract(stamp, 1, 19), " ", "T")_"Z"
}

/// The number of subscripts of a one-level array.
ClassMethod Count(ByRef items) As %Integer [ Private ]
{
	Set n = 0, item = ""
	For {
		Set item = $Order(items(item))
		Quit:item=""
		Set n = n + 1
	}
	Quit n
}

/// The whole text of a stream.
ClassMethod Text(stream As %Stream.Object) As %String [ Private ]
{
	Set text = ""
	Do stream.Rewind()
	While 'stream.AtEnd {
		Set text = text_stream.Read(32000)
	}
	Quit text
}

/// A statement executed with <var>args</var>. Throws a <code>server_error</code> status when it fails.
ClassMethod Rows(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
	Set statement = ##class(%SQL.Statement).%New()
	Set sc = statement.%Prepare(sql)
	If $$$ISERR(sc) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a statement of the release did not prepare"))
	Set rs = statement.%Execute(args...)
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a statement of the release failed: SQLCODE "_rs.%SQLCODE))
	Quit rs
}

}
