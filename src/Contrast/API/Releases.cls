/// The release routes of <code>/contrast/api/v1</code>: <code>POST /releases/preview</code>,
/// <code>POST /releases</code>, <code>GET /releases</code>, <code>GET /releases/{releaseId}</code>,
/// <code>POST /releases/{releaseId}/cancel</code>, <code>POST /releases/{releaseId}/packing/start</code>,
/// <code>POST /releases/{releaseId}/packing/send</code>, <code>POST /releases/{releaseId}/picks</code>,
/// <code>GET /releases/{releaseId}/picks</code> and <code>POST /releases/{releaseId}/picks/{pickId}/undo</code>.
/// <p>Each handler resolves the workspace first. The approval, the start of packing and the packing task sent again then
/// give back the stored answer of a request key sent again, before anything else is asked, so a success whose answer was
/// lost is never turned into a refusal by a check that fails since. Then the preview and the approval check readiness,
/// the two packing routes and the two pick changes check that the production runs, and <class>Contrast.Release</class> does the work under the
/// workspace lock. Every order of a manifest the preview and the read of one release answer carries its basket lines
/// (<method>Lines</method>), read from the orders' own lines when the answer is given and never stored with the manifest. The two reads take no
/// lock and write nothing; they are workspace data, so they answer
/// <code>private, no-cache</code> with the entity tag of their answer, and <code>304</code> with no body when
/// <code>If-None-Match</code> holds it. Every error goes through <class>Contrast.API.Errors</class>.</p>
Class Contrast.API.Releases [ Abstract ]
{

/// The readiness checks a change of releases needs.
Parameter CHECKS = "data,python,plan";

/// <code>POST /releases/preview</code>: <code>200</code> with the preview, or the refusal. While a plan refresh or
/// another preview of the same workspace is being worked out it waits for it at most
/// <parameter>Contrast.Workspace.PREVIEWWAIT</parameter> seconds, then is refused with <code>503 workspace_busy</code> and a sentence that says so (<method>Contrast.Workspace.Computing</method>), so a second
/// request never runs the engine again behind the first.
ClassMethod previewRelease() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Guard(..#CHECKS, ws) Quit $$$OK
	If '##class(Contrast.Workspace).Computing(ws.workspaceId, ##class(Contrast.Workspace).#PREVIEWWAIT) Quit ##class(Contrast.Workspace).SendComputing()
	Try {
		Set sc = ##class(Contrast.Release).Preview(ws, body, .answer)
		If $$$ISOK(sc) Set sc = ..Lines(answer.orders)
	} Catch ex {
		Do ##class(Contrast.Workspace).Computed(ws.workspaceId)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Computed(ws.workspaceId)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	Set %response.Status = "200 OK"
	Write answer.%ToJSON()
	Quit $$$OK
}

/// <code>POST /releases</code>: <code>201</code> with the release and <code>Location</code>, a stored answer again for
/// a repeated key, or the refusal.
ClassMethod approveRelease() As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	If '##class(Contrast.Workspace).Guard(..#CHECKS, ws) Quit $$$OK
	Set sc = ##class(Contrast.Release).Approve(ws, body, .answer, .answered)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	If answered Quit $$$OK
	Do ##class(Contrast.API.Errors).Put("Location", "/contrast/api/v1/releases/"_answer.release.releaseId)
	Set %response.Status = "201 Created"
	Write answer.%ToJSON()
	Quit $$$OK
}

/// <code>GET /releases</code>: the releases of the current generation, newest first, without their orders.
/// <code>limit</code> is 1 to 200 (50 when absent), <code>state</code> <code>released</code> or
/// <code>cancelled</code> when given, <code>cursor</code> the <code>nextCursor</code> of the page before.
ClassMethod listReleases() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	Set limit = ##class(Contrast.Release).#PAGELIMIT
	If $Data(%request.Data("limit", 1)) {
		Set limit = %request.Data("limit", 1)
		If '$Match(limit, "[1-9][0-9]{0,2}") || (limit > ##class(Contrast.Release).#PAGEMAX) {
			Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "limit", "reason": "out_of_range"})
		}
		Set limit = +limit
	}
	Set state = $Get(%request.Data("state", 1))
	If $Data(%request.Data("state", 1)) && (state '= "released") && (state '= "cancelled") {
		Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "state", "reason": "out_of_range"})
	}
	Set cursor = $Get(%request.Data("cursor", 1))
	If $Data(%request.Data("cursor", 1)) && (cursor = "") {
		Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "cursor", "reason": "malformed"})
	}
	Set sc = ##class(Contrast.Release).List(ws, state, limit, cursor, .answer)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	Quit ..Data(answer)
}

/// <code>GET /releases/{releaseId}</code>: one release with its manifest and its packing task.
ClassMethod getRelease(releaseId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	Set sc = ##class(Contrast.Release).Get(ws, releaseId, .answer)
	If $$$ISOK(sc) Set sc = ..Lines(answer.release.orders)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	Quit ..Data(answer)
}

/// <code>POST /releases/{releaseId}/cancel</code>: <code>200</code> with the cancelled release, a stored answer again
/// for a repeated key, or the refusal. A cancel needs no readiness guard: it must stay possible while a check fails.
ClassMethod cancelRelease(releaseId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body) Quit $$$OK
	Set sc = ##class(Contrast.Release).Cancel(ws, releaseId, body, .answer, .answered)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	If answered Quit $$$OK
	Set %response.Status = "200 OK"
	Write answer.%ToJSON()
	Quit $$$OK
}

/// <code>POST /releases/{releaseId}/packing/start</code>: <code>202</code> with the operation of the start and its
/// <code>Location</code>, or <code>200</code> with the release when Contrast keeps the packing list itself, a stored
/// answer again for a repeated key, or the refusal. A stopped production answers before a reset is reported.
ClassMethod startPacking(releaseId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	If '##class(Contrast.Workspace).Guard("production", ws) Quit $$$OK
	Set sc = ##class(Contrast.Release).StartPacking(ws, releaseId, body, .answer, .httpStatus, .answered)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	If answered Quit $$$OK
	If httpStatus = 202 {
		Do ##class(Contrast.API.Errors).Put("Location", "/contrast/api/v1/operations/"_answer.operation.operationId)
		Set %response.Status = "202 Accepted"
	} Else {
		Set %response.Status = "200 OK"
	}
	Write answer.%ToJSON()
	Quit $$$OK
}

/// <code>POST /releases/{releaseId}/packing/send</code>: <code>202</code> with the operation that follows the packing
/// task sent again and its <code>Location</code>, a stored answer again for a repeated key, or the refusal. It needs the
/// production running, as the start of packing does: a stopped production answers before a reset is reported.
ClassMethod sendPacking(releaseId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	If '##class(Contrast.Workspace).Guard("production", ws) Quit $$$OK
	Set sc = ##class(Contrast.Release).SendPacking(ws, releaseId, body, .answer, .answered)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	If answered Quit $$$OK
	Do ##class(Contrast.API.Errors).Put("Location", "/contrast/api/v1/operations/"_answer.operation.operationId)
	Set %response.Status = "202 Accepted"
	Write answer.%ToJSON()
	Quit $$$OK
}

/// Gives each order of <var>orders</var>, the orders of a manifest, that has no <code>lines</code> yet its basket lines,
/// so a packer reads which baskets to pack (<method>Put</method>). One statement reads the lines of every such order at
/// once from the product's tables: for each order line its basket, the product's name for it and what the line still
/// holds, its quantity less what its shipment lines carried. On a preview the quantities of an order add up to its
/// <code>baskets</code>, which the plan counts from the same lines; a release read later reads them as they are then, so
/// a shipment posted for the order since the approval lowers them. It writes nothing, so the stored manifest stays as the
/// approval wrote it.
ClassMethod Lines(orders As %DynamicArray) As %Status
{
	Set sc = $$$OK
	Try {
		If '$IsObject(orders) Quit
		Set ids = "", iter = orders.%GetIterator()
		While iter.%GetNext(.key, .order) {
			If $IsObject(order) && 'order.%IsDefined("lines") Set ids = ids_$ListBuild(order.orderId)
		}
		If ids = "" Quit
		Set sql = "SELECT l.salesOrderId, l.productId, p.name, l.quantity - COALESCE((SELECT SUM(s.quantityShipped) FROM SC_Data.SalesShipmentLine s WHERE s.salesOrderLineId = l.uid), 0) FROM SC_Data.SalesOrderLine l LEFT JOIN SC_Data.Product p ON p.uid = l.productId WHERE l.salesOrderId %INLIST ? ORDER BY l.salesOrderId, l.lineNumber, l.uid"
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, ids)
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the order lines of a manifest could not be read: SQLCODE "_rs.%SQLCODE))
		Set rows = ""
		While rs.%Next() {
			Set rows = rows_$ListBuild($ListBuild(rs.%GetData(1), rs.%GetData(2), rs.%GetData(3), +rs.%GetData(4)))
		}
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the order lines of a manifest could not be read: SQLCODE "_rs.%SQLCODE))
		Do ..Put(orders, rows)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Sets the basket lines of each order of <var>orders</var> that has no <code>lines</code> yet from <var>rows</var>, the
/// order lines in their order, each <code>$ListBuild(orderId, basketId, name, left)</code> with <var>left</var> what the
/// line still holds: one <code>{basketId, basketName, quantity}</code> per basket kind of the order, in the order of its
/// first line of that kind, the quantity what its lines of that kind hold together. A line with nothing left counts for
/// nothing, so a kind with nothing left is left out, and a basket the product does not name keeps its id. An order with
/// no line gets an empty list; an order that already carries <code>lines</code> is left as it is.
ClassMethod Put(orders As %DynamicArray, rows As %List)
{
	For i = 1:1:$ListLength(rows) {
		Set row = $List(rows, i), orderId = " "_$List(row, 1), basketId = $List(row, 2), left = $List(row, 4)
		If left <= 0 Continue
		If '$Data(kinds(orderId, " "_basketId)) {
			Set n = $Get(kinds(orderId)) + 1, kinds(orderId) = n, kinds(orderId, " "_basketId) = n
			Set name = $List(row, 3)
			Set kinds(orderId, n) = $ListBuild(basketId, $Select(name '= "": name, 1: basketId), 0)
		}
		Set n = kinds(orderId, " "_basketId), $List(kinds(orderId, n), 3) = $List(kinds(orderId, n), 3) + left
	}
	Set iter = orders.%GetIterator()
	While iter.%GetNext(.key, .order) {
		If '$IsObject(order) || order.%IsDefined("lines") Continue
		Set lines = [], orderId = " "_order.orderId
		For n = 1:1:$Get(kinds(orderId)) {
			Set kind = kinds(orderId, n), line = {}
			Do line.%Set("basketId", $List(kind, 1))
			Do line.%Set("basketName", $List(kind, 2))
			Do line.%Set("quantity", $List(kind, 3), "number")
			Do lines.%Push(line)
		}
		Do order.%Set("lines", lines)
	}
}

/// Writes a read of workspace data: <code>private, no-cache</code> and the entity tag of the answer
/// (<method>Tag</method>), then <code>304</code> with no body when the request's <code>If-None-Match</code> holds that
/// tag, else <code>200</code> and the answer.
ClassMethod Data(answer As %DynamicObject) As %Status [ Private ]
{
	Set tag = ..Tag(answer)
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-cache")
	Do ##class(Contrast.API.Errors).Put("ETag", tag)
	If ##class(Contrast.API.Health).Matches($Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH")), tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Set %response.Status = "200 OK"
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The entity tag of a read of releases: <code>"&lt;planId&gt;.&lt;revision&gt;.&lt;digest&gt;"</code>, the plan and
/// revision of the answer's context and the first 16 hexadecimal characters of the SHA-256 of the rest of the answer.
/// A packing task's state changes through the packing process and its hand-offs without a new plan or revision; it
/// changes the digest, so a page that reads again is never told that a release whose packing moved has not changed.
ClassMethod Tag(answer As %DynamicObject) As %String
{
	Set rest = {}
	Set iter = answer.%GetIterator()
	While iter.%GetNext(.name, .value) {
		If name '= "context" Do rest.%Set(name, value)
	}
	Set digest = $System.Encryption.SHAHash(256, $ZConvert(rest.%ToJSON(), "O", "UTF8"))
	Set hex = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD(digest), "L")
	Quit """"_answer.context.planId_"."_answer.context.revision_"."_$Extract(hex, 1, 16)_""""
}

/// <code>POST /releases/{releaseId}/picks</code>: one scan of the release's packing list, with the body
/// <code>{"code": "...", "source": "page"}</code> (<code>source</code> <code>page</code> or <code>api</code>, and
/// <code>api</code> when it is left out). <code>200</code> with the pick, or with the reason the scan is refused: a
/// refusal is an answer, not an error. The stored answer of a request key sent again comes first, then the production
/// guard, then the scan goes through the production (<method>Ask</method>).
ClassMethod recordPick(releaseId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	If '##class(Contrast.Workspace).Guard("production", ws) Quit $$$OK
	Set code = "", source = "api", iter = body.%GetIterator()
	While iter.%GetNext(.key, .value) {
		If key = "code" {
			If (body.%GetTypeOf("code") '= "string") || ($ZStrip(value, "<>W") = "") || ($Length(value) > 200) {
				Quit:$Data(bad)
				Set bad = $ListBuild("code", "malformed")
			}
			Set code = value
		} ElseIf key = "source" {
			If (value '= "page") && (value '= "api") {
				Quit:$Data(bad)
				Set bad = $ListBuild("source", "out_of_range")
			}
			Set source = value
		} ElseIf '$Data(bad) {
			Set bad = $ListBuild(key, "unknown")
		}
	}
	If '$Data(bad) && (code = "") Set bad = $ListBuild("code", "missing")
	If $Data(bad) Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": ($List(bad, 1)), "reason": ($List(bad, 2))})
	Quit ..Ask("scan", ws, releaseId, code, source, "")
}

/// <code>GET /releases/{releaseId}/picks</code>: the picks of one release, undone ones too, with how many of its lines
/// and of each order's lines are picked (<method>Contrast.Pick:List</method>). A read of workspace data, as the read
/// of the release.
ClassMethod listPicks(releaseId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	Set sc = $$$OK
	Try {
		Set list = ##class(Contrast.Pick).List(ws.workspaceId, ws.generation, releaseId)
		Set answer = {}
		Do answer.%Set("context", ##class(Contrast.Workspace).Context(ws.workspaceId))
		Do ..Copy(list, answer)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Quit ..Refusal(sc)
	Quit ..Data(answer)
}

/// <code>POST /releases/{releaseId}/picks/{pickId}/undo</code>: undoes one pick, through the production as a scan
/// goes. The body is none or <code>{}</code>. <code>200</code> with the pick undone, or refused when it was undone
/// already.
ClassMethod undoPick(releaseId As %String, pickId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	If '##class(Contrast.Workspace).Guard("production", ws) Quit $$$OK
	Set iter = body.%GetIterator()
	If iter.%GetNext(.key) Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": (key), "reason": "unknown"})
	Quit ..Ask("undo", ws, releaseId, "", "", pickId)
}

/// Sends a scan or an undo through the production and answers it. Under the workspace lock, with the stored answer of
/// the request's key looked at again and the generation checked, the business service
/// <class>Contrast.BS.PickScanner</class> sends the request to the business operation
/// <class>Contrast.BO.PickRecorder</class> and waits for its answer, which is stored for the key and written. An error
/// of ours the operation met is answered as itself; anything else as a server error, logged.
ClassMethod Ask(action As %String, ws As %DynamicObject, releaseId As %String, code As %String, source As %String, pickId As %String) As %Status [ Private ]
{
	Set workspaceId = ws.workspaceId, locked = 0, answered = 0, sc = $$$OK, answer = ""
	Try {
		If '##class(Contrast.Workspace).Lock(workspaceId, .generation) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1
		If '##class(Contrast.Workspace).Replay() {
			Set answered = 1
			Quit
		}
		If generation = "" $$$ThrowStatus(##class(Contrast.Engine).Error("not_ready", {"failedChecks": ["plan"]}))
		If generation '= ws.generation $$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+generation)}))
		Set request = ##class(Contrast.BO.PickRequest).%New()
		Set request.action = action, request.releaseId = releaseId, request.code = code, request.pickId = pickId
		Set request.source = source, request.workspaceId = workspaceId, request.generation = generation
		Set request.correlationId = $Get(^||Contrast.Request("cid"))
		$$$ThrowOnError(##class(Contrast.BS.PickScanner).Ask(request, .response))
		If response.error '= "" {
			Set details = $Select(response.details '= "": ##class(%DynamicObject).%FromJSON(response.details), 1: "")
			$$$ThrowStatus(##class(Contrast.Engine).Error(response.error, details, response.message))
		}
		Set answer = {}
		Do answer.%Set("context", ##class(Contrast.Workspace).Context(workspaceId))
		Do ..Copy(##class(%DynamicObject).%FromJSON(response.answer), answer)
		$$$ThrowOnError(##class(Contrast.Workspace).Remember(200, answer))
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If locked Do ##class(Contrast.Workspace).Unlock(workspaceId)
	If answered Quit $$$OK
	If $$$ISERR(sc) Quit ..Refusal(sc)
	Set %response.Status = "200 OK"
	Write answer.%ToJSON()
	Quit $$$OK
}

/// Copies every member of <var>from</var> into <var>to</var> after what it holds, a null as a null.
ClassMethod Copy(from As %DynamicObject, to As %DynamicObject) [ Private ]
{
	Set iter = from.%GetIterator()
	While iter.%GetNext(.key, .value, .type) {
		If type = "null" {
			Do to.%Set(key, "", "null")
		} Else {
			Do to.%Set(key, value)
		}
	}
}

/// Answers the error of a pick route: an error of ours as itself, with its sentence; anything else as
/// <code>server_error</code>, logged as <code>pick_failed</code>.
ClassMethod Refusal(sc As %Status) As %Status [ Private ]
{
	Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
	If code = "server_error" {
		Do ##class(Contrast.Setup).LogFault("pick_failed", sc)
		Quit ##class(Contrast.API.Errors).Send("server_error")
	}
	Quit ##class(Contrast.API.Errors).Send(code, details, message)
}

}
