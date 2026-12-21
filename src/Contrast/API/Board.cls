/// <p><b>In short.</b> Answers the board's reads from the rows the current plan stored. The routes of
/// <class>Contrast.API.Dispatch</class> enter by <method>getBoard</method>, <method>getOrderEvidence</method>,
/// <method>getPart</method>, <method>getNextLot</method>, <method>getLastDayReadings</method> and
/// <method>getSupplierDeliveries</method>. It never computes a
/// plan figure of its own.</p>
/// The board routes of <code>/contrast/api/v1</code>. <code>GET /board</code> is the first screen: the summary of the
/// current plan by due group, the four tab counts, the orders in queue order and the four board figures. Beside it,
/// <code>GET /orders/{orderId}/evidence</code> answers "Why not?" for one order, <code>GET /parts/{partId}</code> shows
/// one ingredient, <code>GET /lots/next</code> names the next lot to use for an ingredient, and
/// <code>GET /suppliers/{supplierId}/deliveries</code> lists the supply shipments behind one supplier's row of the list of
/// late deliveries, read from the product's records by the rules the list counts by.
/// <p>Everything it answers, except <method>getSupplierDeliveries</method>, which reads the product's supply shipment
/// records, is read from what the current plan stored: its <code>PlanLine</code> rows, its four
/// <code>BoardFigure</code> rows and the run-out positions and next lots on its <code>PlanRun</code> row, the workspace's shortage episodes and packing tasks, and the customer and product
/// names of the product's own records, so a store and an ingredient show by name. It computes no plan figure of its
/// own. The answer is workspace data (<code>private, no-cache</code>, a tag of the plan, the revision and the body, <code>304</code> on a
/// matching <code>If-None-Match</code>).</p>
Class Contrast.API.Board [ Abstract ]
{

/// The rows of one page when the request names no <code>limit</code>.
Parameter DEFAULTLIMIT = 100;

/// The largest <code>limit</code>: every open order of the snapshot on one page.
Parameter LARGESTLIMIT = 504;

/// The due groups in their order on screen.
Parameter DUEGROUPS = "overdue,today,next_7_days,later";

/// The order states in their order on screen.
Parameter STATES = "ready,short,no_lasting_stock,released";

/// The board's tabs.
Parameter TABS = "due_now,next_7_days,later,released";

/// The four board figures, in their order on screen.
Parameter FIGURES = "supplier_on_time,stock_inside_window,orders_past_committed,humidity";

/// The sentence of a <code>404</code> for an order id that is not an open order of the current plan.
Parameter NOORDER = "No open order with this id in the current plan.";

/// The sentence of a <code>404</code> for a part id that names no ingredient of the workspace's data.
Parameter NOPART = "No ingredient with this id in this workspace's data.";

/// The largest <code>quantity</code> of <code>GET /lots/next</code>.
Parameter LARGESTQUANTITY = 1000000;

/// The latest <code>shipDate</code> of <code>GET /lots/next</code>, in days after the planning date: about ten years,
/// far past any order of the data and well inside the dates the engine can count a shelf life on from.
Parameter LATESTSHIPDAYS = 3650;

/// The day number of 0001-01-01, the first calendar date a <code>shipDate</code> may name (earlier ones are raised to
/// the planning date like any past date).
Parameter FIRSTDAY = -672045;

/// The sentence of a <code>404</code> for a supplier id that names no row of the current plan's list of late
/// deliveries by supplier.
Parameter NOSUPPLIER = "No supplier with this id in the current plan's list of late deliveries.";

/// The most delivered shipments one supplier's record lists, newest first; the busiest supplier of the snapshot
/// delivered 304.
Parameter LARGESTDELIVERIES = 400;

/// <code>GET /board</code>. Query: <code>scenario</code>, <code>tab</code> (default <code>due_now</code>),
/// <code>state</code>, <code>blockedBy</code> (a part id), <code>around</code> (an order id: the page that holds it,
/// starting two rows before it), <code>limit</code> (1 to 504, default 100) and <code>cursor</code>.
/// <p>Answers <code>200 {"context", "summary", "tabs", "items", "page", "figures", "runOut", "nextLot"}</code>
/// (<code>nextLot</code>: the next lot of the workspace's example ingredient as the plan stored it, see
/// <method>BoardNextLot</method>); <code>400
/// bad_request</code> for a parameter that is not valid, a cursor this workspace did not mint, or <code>around</code>
/// with <code>cursor</code>; <code>409 plan_changed</code> for a cursor of a plan that is no longer current, with
/// <code>details.currentPlanId</code>; <code>503 not_ready</code> while the data, the engine or the plan is not ready;
/// <code>500 server_error</code> when the plan stored fewer than its four figures. The tag is the whole body's (see
/// <method>Tag</method>), and <code>304</code> answers only while the body is the same.</p>
ClassMethod getBoard() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Guard("data,python,plan", ws) Quit $$$OK
	If '..Query(.query) Quit $$$OK
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	If '..Pinned(.query, context) Quit $$$OK

	// The body holds more than the plan (the episodes' and packing tasks' states, the figures, the names), so it is
	// built before the tag, and the tag covers all of it.
	Set sc = $$$OK, answer = ""
	Try {
		Set answer = ..Answer(ws, context, .query)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Quit ##class(Contrast.Engine).SendError(sc)
	If '$IsObject(answer) Quit $$$OK
	Quit ..Respond(answer)
}

/// <code>GET /orders/{orderId}/evidence</code>: why one open order of the current plan is ready or not, every fact with
/// its fact id, as <class>Contrast.Evidence</class> builds it from the engine's bundle of the order. Query:
/// <code>scenario</code>.
/// <p>Answers <code>200</code> with the evidence; <code>404 not_found</code> for an id that is not an open order of the
/// current plan (unknown, not open, of another workspace, or not an order id at all); <code>409
/// generation_ended</code>, <code>422 data_error</code>, <code>503 workspace_busy</code> or <code>not_ready</code> as
/// the engine and the readiness check say. The tag covers the whole body, since it holds more than the plan: the
/// shortage episodes, the shipments' effects and the order's value.</p>
ClassMethod getOrderEvidence(orderId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Guard("data,python,plan", ws) Quit $$$OK
	// The plan keeps an order id as a lower-case UUID; any other text names no open order.
	If '$Match(orderId, "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}") Quit ##class(Contrast.API.Errors).Send("not_found", , ..#NOORDER)
	Set sc = ##class(Contrast.Evidence).OrderEvidence(ws.workspaceId, ws.generation, orderId, .answer)
	If $$$ISERR(sc) Quit ..Refused(sc, ..#NOORDER)
	Quit ..Respond(answer)
}

/// <code>GET /parts/{partId}</code>: one ingredient's stock against the planning date, every lot with its status, its
/// open demand, the orders it blocks by due group, its undelivered shipments with what each would free and cost, and its
/// shortage episode, as <class>Contrast.Evidence</class> builds it from the engine's bundle of the part. Query:
/// <code>scenario</code>.
/// <p>Answers <code>200</code>; <code>404 not_found</code> for an id that names no ingredient of the workspace's data (a
/// basket id among them); otherwise as <method>getOrderEvidence</method>.</p>
ClassMethod getPart(partId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Guard("data,python,plan", ws) Quit $$$OK
	If '..IsPartId(partId) Quit ##class(Contrast.API.Errors).Send("not_found", , ..#NOPART)
	Set sc = ##class(Contrast.Evidence).PartEvidence(ws.workspaceId, ws.generation, partId, .answer)
	If $$$ISERR(sc) Quit ..Refused(sc, ..#NOPART)
	Quit ..Respond(answer)
}

/// <code>GET /lots/next</code>: the in-stock lot of an ingredient that expires next and still lasts to the order's
/// boundary, from the engine's own lot function. Query: <code>part</code> (required), <code>quantity</code> (1 to
/// 1,000,000, default 1), <code>shipDate</code> (<code>YYYY-MM-DD</code>, default the planning date; an earlier date is
/// raised to it; at most 3,650 days after it) and <code>scenario</code>.
/// <p>Answers <code>200</code> with the lot, the lots it would pick, every candidate and every lot passed over with
/// why, <code>none_free</code> included; <code>400 bad_request</code> naming the first parameter that is not valid,
/// checked before the engine is asked; <code>404 not_found</code> for a part the workspace's data does not hold;
/// <code>422 data_error</code> when the data breaks a rule; <code>409 plan_changed</code> with
/// <code>details.currentPlanId</code> when the plan changed twice while the answer was built, and <code>409
/// generation_ended</code> with <code>details.currentGeneration</code> when the workspace was reset meanwhile; <code>503
/// not_ready</code>. It reserves nothing. Free quantities move with reservations and the product's stock, so the tag
/// covers the whole body.</p>
ClassMethod getNextLot() As %Status
{
	Quit ..NextLotAnswer(0)
}

/// <code>GET /parts/:partId/next-lot</code>: the answer of <method>getNextLot</method> for ingredient <var>partId</var>,
/// named in the path instead of the query, with the same query otherwise (<code>quantity</code>, <code>shipDate</code>,
/// <code>scenario</code>; a <code>part</code> in the query is not read). The part is in the path, so a route map read by
/// the instance itself describes all the call needs.
ClassMethod getPartNextLot(partId As %String) As %Status
{
	Quit ..NextLotAnswer(1, partId)
}

/// Answers <method>getNextLot</method>, with the part from the query, or, when <var>inPath</var> is 1, the part
/// <var>pathPart</var> of the path.
ClassMethod NextLotAnswer(inPath As %Boolean, pathPart As %String = "") As %Status [ Private ]
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Guard("data,python,plan", ws) Quit $$$OK
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	If '..LotQuery(.partId, .quantity, .shipDate, context.planningDate, inPath, pathPart) Quit $$$OK
	If '..IsPartId(partId) Quit ##class(Contrast.API.Errors).Send("not_found", , ..#NOPART)
	Set sc = $$$OK, answer = ""
	Try {
		// The answer is given only on a context that still holds once it is built, as the evidence answers are, so
		// its lots and its context belong to one plan: built once more when the context moved meanwhile,
		// plan_changed when it moved again. After a reset the engine refuses the request's generation:
		// generation_ended, as the evidence answers give it.
		For attempt = 1, 2 {
			If attempt = 2 Set context = ##class(Contrast.Workspace).Context(ws.workspaceId) Quit:'$IsObject(context)
			Set result = ##class(Contrast.Engine).NextLots(ws.workspaceId, ws.generation, partId, quantity, shipDate)
			Set built = ..NextLot(context, result)
			Do ##class(Contrast.Evidence).TestMove(ws.workspaceId, "next_lot")
			If ##class(Contrast.Evidence).Unchanged(ws.workspaceId, context) Set answer = built Quit
		}
		If '$IsObject(answer) {
			Set now = ##class(Contrast.Workspace).Context(ws.workspaceId)
			$$$ThrowStatus(##class(Contrast.Engine).Error("plan_changed", {"currentPlanId": ($Select($IsObject(now): now.planId, 1: ""))}, "the plan changed twice while the answer was built"))
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Quit ..Refused(sc, ..#NOPART)
	Quit ..Respond(answer)
}

/// Reads and checks the query of <code>GET /lots/next</code>: <var>partId</var>, <var>quantity</var> (1 when not
/// given) and <var>shipDate</var> ("" when not given, which the engine reads as the planning date). Returns 0 when it
/// has answered <code>400 bad_request</code>, naming the first parameter that is not valid in the order
/// <code>part</code>, <code>quantity</code>, <code>shipDate</code>. A ship date later than <parameter>LATESTSHIPDAYS</parameter>
/// days after <var>planningDate</var> (<code>YYYY-MM-DD</code>) is <code>out_of_range</code>, so no date reaches the
/// engine whose shelf-life boundary lies past the last date it can count. When <var>inPath</var> is 1 the part is
/// <var>pathPart</var>, from the path, and the query's <code>part</code> is not read.
ClassMethod LotQuery(Output partId As %String, Output quantity As %Integer, Output shipDate As %String, planningDate As %String, inPath As %Boolean = 0, pathPart As %String = "") As %Boolean
{
	Set partId = "", quantity = 1, shipDate = ""
	If inPath {
		Set partId = pathPart
	} ElseIf '..Given("part", .partId) || (partId = "") {
		Quit ..Refuse("part", "missing", "The parameter part must name an ingredient, such as PART004.")
	}
	If ..Given("quantity", .value) {
		// Leading zeros are a whole number's too: 00000001 is 1.
		If '$Match(value, "0*[0-9]{1,7}") Quit ..Refuse("quantity", "malformed", "The parameter quantity must be a whole number from 1 to 1000000.")
		If (+value < 1) || (+value > ..#LARGESTQUANTITY) Quit ..Refuse("quantity", "out_of_range", "The parameter quantity must be a whole number from 1 to 1000000.")
		Set quantity = +value
	}
	If ..Given("shipDate", .value) {
		If '..IsDate(value) Quit ..Refuse("shipDate", "malformed", "The parameter shipDate must be a calendar date written YYYY-MM-DD, such as 2026-12-11.")
		Set latest = $ZDateH(planningDate, 3) + ..#LATESTSHIPDAYS
		If $ZDateH(value, 3, , , , , ..#FIRSTDAY) > latest Quit ..Refuse("shipDate", "out_of_range", "The parameter shipDate must be no later than "_$ZDate(latest, 3)_", ten years after the planning date.")
		Set shipDate = value
	}
	Quit 1
}

/// Whether <var>value</var> is a real calendar date written <code>YYYY-MM-DD</code>, from 0001-01-01 on (2026-02-30
/// is not).
ClassMethod IsDate(value As %String) As %Boolean [ Private ]
{
	If '$Match(value, "[0-9]{4}-[0-9]{2}-[0-9]{2}") Quit 0
	Set day = $ZDateH(value, 3, , , , , ..#FIRSTDAY, , "")
	If day = "" Quit 0
	Quit $ZDate(day, 3, , , , , ..#FIRSTDAY) = value
}

/// Whether <var>id</var> has the form of a product id. Any other text names no ingredient, so it is refused before
/// the engine builds an input for it.
ClassMethod IsPartId(id As %String) As %Boolean [ Private ]
{
	Quit $Match(id, "[A-Za-z0-9_-]{1,64}")
}

/// The answer of <code>GET /lots/next</code> from the engine's result <var>result</var>: <var>context</var> first,
/// then each field in the description's order, the supplied date-times written <code>YYYY-MM-DDThh:mm:ss</code> and
/// the part's name from the engine's input, else from the product's record, else its id.
ClassMethod NextLot(context As %DynamicObject, result As %DynamicObject) As %DynamicObject
{
	Set answer = {}
	Do answer.%Set("context", context)
	Do answer.%Set("partId", result.partId, "string")
	Set name = $Select(result.%GetTypeOf("partName") = "string": result.partName, 1: "")
	If name = "" {
		Set rs = ..Rows("SELECT name FROM SC_Data.Product WHERE uid = ?", result.partId)
		If rs.%Next() Set name = rs.%GetData(1)
		Do ..Ended(rs)
	}
	Do answer.%Set("partName", $Select(name '= "": name, 1: result.partId), "string")
	Do answer.%Set("quantity", result.quantity, "number")
	Do answer.%Set("shipDate", $Extract(result.shipDate, 1, 10), "string")
	Do answer.%Set("shipDateForPlanning", $Extract(result.shipDateForPlanning, 1, 10), "string")
	Do answer.%Set("shipDateRaised", ''result.shipDateRaised, "boolean")
	Do answer.%Set("boundary", $Extract(result.boundary, 1, 10), "string")
	Do answer.%Set("shelfLifeDays", result.shelfLifeDays, "number")
	Do answer.%Set("shelfLifeLastDay", result.shelfLifeLastDay, "string")
	Do answer.%Set("result", result.result, "string")
	If $IsObject(result.lot) { Do answer.%Set("lot", ..LotView(result.lot)) } Else { Do answer.%Set("lot", "", "null") }
	Do answer.%Set("picks", ..Picks(result.picks))
	Do answer.%Set("freeEligibleUnits", result.freeEligibleUnits, "number")
	Do answer.%Set("shortfall", result.shortfall, "number")
	For list = "candidates", "skipped" {
		Set lots = []
		Set iter = result.%Get(list).%GetIterator()
		While iter.%GetNext(.key, .lot) { Do lots.%Push(..LotView(lot)) }
		Do answer.%Set(list, lots)
	}
	// Where the other reading of the shelf life's last day takes other lots, its lots, with the reading each follows.
	Set other = result.otherReading
	If $IsObject(other) {
		Set view = {}
		Do view.%Set("shelfLifeLastDay", other.shelfLifeLastDay, "string")
		Do view.%Set("result", other.result, "string")
		If $IsObject(other.lot) { Do view.%Set("lot", ..LotView(other.lot)) } Else { Do view.%Set("lot", "", "null") }
		Do view.%Set("picks", ..Picks(other.picks))
		Do view.%Set("freeEligibleUnits", other.freeEligibleUnits, "number")
		Do view.%Set("shortfall", other.shortfall, "number")
		Do answer.%Set("otherReading", view)
	} Else {
		Do answer.%Set("otherReading", "", "null")
	}
	Quit answer
}

/// The picks of a next-lot answer from the engine's: the same fields, with the expiry written
/// <code>YYYY-MM-DDThh:mm:ss</code>.
ClassMethod Picks(list As %DynamicArray) As %DynamicArray [ Private ]
{
	Set picks = []
	If '$IsObject(list) Quit picks
	Set iter = list.%GetIterator()
	While iter.%GetNext(.key, .pick) {
		Set one = {}
		Do one.%Set("partId", pick.partId, "string"), one.%Set("lotId", pick.lotId, "string")
		Do one.%Set("quantity", pick.quantity, "number")
		Do one.%Set("expiry", ##class(Contrast.Evidence).Supplied(pick.expiry), "string")
		Do one.%Set("lotKind", pick.lotKind, "string")
		Do picks.%Push(one)
	}
	Quit picks
}

/// <code>GET /rules/last-day</code>: the shelf life's last day read both ways on the workspace's current data, for
/// the header's shelf-life rule. Some read the brief's rule so that a lot expiring exactly on the last day of the shelf
/// life ships, some so that it is too close to expiry; the start chooses one with <code>CONTRAST_SHELF_LIFE_LAST_DAY</code>.
/// This answers both side by side: for each reading the open orders ready, short and with no stock that lasts (orders
/// and baskets), and the lots that expire on that day with the next lot of each one's ingredient under each reading,
/// from <method>Contrast.Engine:LastDayReadings</method>. It is worked out when asked and never kept: the plan in
/// force, the board and the workspace are left as they are. Errors as <method>getNextLot</method>'s, with no query
/// parameter to refuse. The tag covers the whole body.
ClassMethod getLastDayReadings() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Guard("data,python,plan", ws) Quit $$$OK
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = $$$OK, answer = ""
	Try {
		// As the next lot's answer: given only on a context that still holds once it is built.
		For attempt = 1, 2 {
			If attempt = 2 Set context = ##class(Contrast.Workspace).Context(ws.workspaceId) Quit:'$IsObject(context)
			Set result = ##class(Contrast.Engine).LastDayReadings(ws.workspaceId, ws.generation)
			Set built = {}
			Do built.%Set("context", context)
			Set iter = result.%GetIterator()
			While iter.%GetNext(.key, .value, .type) {
				If (type = "object") || (type = "array") { Do built.%Set(key, value) } Else { Do built.%Set(key, value, type) }
			}
			If ##class(Contrast.Evidence).Unchanged(ws.workspaceId, context) Set answer = built Quit
		}
		If '$IsObject(answer) {
			Set now = ##class(Contrast.Workspace).Context(ws.workspaceId)
			$$$ThrowStatus(##class(Contrast.Engine).Error("plan_changed", {"currentPlanId": ($Select($IsObject(now): now.planId, 1: ""))}, "the plan changed twice while the answer was built"))
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Quit ##class(Contrast.Engine).SendError(sc)
	Quit ..Respond(answer)
}

/// <code>GET /suppliers/{supplierId}/deliveries</code>: one supplier's record behind its row of the list "Late
/// deliveries by supplier". Query: <code>scenario</code>.
/// <p>Answers <code>200 {"context", "supplier", "overdue", "deliveries", "deliveriesTotal", "rule"}</code> (see
/// <method>SupplierDeliveries</method>); <code>404 not_found</code> for an id that names no row of the current plan's
/// list; <code>409 plan_changed</code> when the plan changed twice while the answer was built; <code>503
/// not_ready</code> while the data, the engine or the plan is not ready. It reads only. The tag covers the whole
/// body.</p>
ClassMethod getSupplierDeliveries(supplierId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Guard("data,python,plan", ws) Quit $$$OK
	If '$Match(supplierId, "[A-Za-z0-9_.-]{1,64}") Quit ##class(Contrast.API.Errors).Send("not_found", , ..#NOSUPPLIER)
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = $$$OK, answer = "", none = 0
	Try {
		// Given only on a context that still holds once it is built, so the row and the shipments are of one plan.
		For attempt = 1, 2 {
			If attempt = 2 Set context = ##class(Contrast.Workspace).Context(ws.workspaceId) Quit:'$IsObject(context)
			Set built = ..SupplierDeliveries(ws.workspaceId, ws.generation, context, supplierId)
			If ##class(Contrast.Evidence).Unchanged(ws.workspaceId, context) Set answer = built, none = '$IsObject(built) Quit
		}
		If '$IsObject(answer) && 'none {
			Set now = ##class(Contrast.Workspace).Context(ws.workspaceId)
			$$$ThrowStatus(##class(Contrast.Engine).Error("plan_changed", {"currentPlanId": ($Select($IsObject(now): now.planId, 1: ""))}, "the plan changed twice while the answer was built"))
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Quit ##class(Contrast.Engine).SendError(sc)
	If none Quit ##class(Contrast.API.Errors).Send("not_found", , ..#NOSUPPLIER)
	Quit ..Respond(answer)
}

/// The answer of <method>getSupplierDeliveries</method> for supplier <var>supplierId</var> of workspace
/// <var>workspaceId</var> in <var>generation</var>, on <var>context</var>; "" when the current plan's list of late
/// deliveries by supplier has no row for it. Everything is read from the product's supply shipment records by the
/// rules the list's own counts follow:
/// <ul><li><code>supplier</code>: the supplier's row of the list, exactly as the board's answer sends it.</li>
/// <li><code>deliveries</code>: its delivered shipments that the list counts (status Delivered, the dates asked for,
/// promised and delivered all given, delivered on or before the planning date), newest delivery first, then by
/// shipment id; at most 400 of them (<code>LARGESTDELIVERIES</code>), and <code>deliveriesTotal</code> counts
/// them all.</li>
/// <li><code>overdue</code>: its shipments still on the way (status Shipped, no receipt in this workspace) whose
/// promised date is before the planning date, the longest overdue first, then by shipment id.</li></ul>
/// Each shipment gives its lines (ingredient, name and quantity, by ingredient id), the date asked for, the date
/// promised and the date delivered, as dates, and the days late against each of the two dates (0 when on time: a
/// delivery on the day itself is on time), or, still on the way, the days overdue on the planning date.
ClassMethod SupplierDeliveries(workspaceId As %String, generation As %Integer, context As %DynamicObject, supplierId As %String) As %DynamicObject
{
	Set row = ""
	Set figures = ..Figures(workspaceId), iter = figures.%GetIterator()
	While iter.%GetNext(, .figure) {
		Continue:(figure.id '= "supplier_on_time")||(figure.%GetTypeOf("bySupplier") '= "object")
		Set rows = figure.bySupplier.rows.%GetIterator()
		While rows.%GetNext(, .one) {
			If one.supplierId = supplierId Set row = one Quit
		}
	}
	If '$IsObject(row) Quit ""
	Set planning = $ZDateH(context.planningDate, 3)
	Do ..Names("SC_Data.Product", .product)
	Kill lines, received, done, late
	Set rs = ..Rows("SELECT l.supplyShipmentId, l.productId, l.quantityShipped FROM SC_Data.SupplyShipmentLine l JOIN SC_Data.SupplyShipment s ON s.uid = l.supplyShipmentId WHERE s.supplierId = ?", supplierId)
	While rs.%Next() {
		Set shipment = rs.%GetData(1), id = rs.%GetData(2)
		If (shipment = "") || (id = "") Continue
		Set lines(" "_shipment, " "_id) = $Get(lines(" "_shipment, " "_id)) + rs.%GetData(3)
	}
	Do ..Ended(rs)
	Set rs = ..Rows("SELECT DISTINCT %EXACT(shipmentId) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ?", workspaceId, generation)
	While rs.%Next() { Set received(" "_rs.%GetData(1)) = "" }
	Do ..Ended(rs)
	Set rs = ..Rows("SELECT uid, status, requestedTimeOfArrival, committedTimeOfArrival, actualTimeOfArrival FROM SC_Data.SupplyShipment WHERE supplierId = ?", supplierId)
	While rs.%Next() {
		Set shipment = rs.%GetData(1), status = rs.%GetData(2)
		If shipment = "" Continue
		Set requested = ..Day(rs.%GetData(3)), committed = ..Day(rs.%GetData(4)), delivered = ..Day(rs.%GetData(5))
		If status = "Delivered" {
			// Counted as the list counts a delivery: all three dates given, delivered on or before the planning date.
			If (requested = "") || (committed = "") || (delivered = "") || (delivered > planning) Continue
			Set done(-delivered, " "_shipment) = $ListBuild(requested, committed, delivered)
		} ElseIf (status = "Shipped") && '$Data(received(" "_shipment)) && (committed '= "") && (committed < planning) {
			Set late(committed, " "_shipment) = $ListBuild(requested, committed, "")
		}
	}
	Do ..Ended(rs)
	Set overdue = [], day = ""
	For {
		Set day = $Order(late(day)) Quit:day=""
		Set shipment = ""
		For {
			Set shipment = $Order(late(day, shipment), 1, dates) Quit:shipment=""
			Do overdue.%Push(..SupplierShipment($Extract(shipment, 2, *), dates, planning, .lines, .product))
		}
	}
	Set deliveries = [], total = 0, day = ""
	For {
		Set day = $Order(done(day)) Quit:day=""
		Set shipment = ""
		For {
			Set shipment = $Order(done(day, shipment), 1, dates) Quit:shipment=""
			Set total = total + 1
			If total '> ..#LARGESTDELIVERIES Do deliveries.%Push(..SupplierShipment($Extract(shipment, 2, *), dates, planning, .lines, .product))
		}
	}
	Set answer = {}
	Do answer.%Set("context", context), answer.%Set("supplier", row)
	Do answer.%Set("overdue", overdue), answer.%Set("deliveries", deliveries)
	Do answer.%Set("deliveriesTotal", total, "number")
	Do answer.%Set("rule", "same_day_on_time")
	Quit answer
}

/// One shipment of <method>SupplierDeliveries</method>: <var>dates</var> holds the day numbers asked for, promised
/// and delivered ("" while still on the way).
ClassMethod SupplierShipment(shipmentId As %String, dates As %List, planning As %Integer, ByRef lines, ByRef product) As %DynamicObject [ Private ]
{
	Set requested = $List(dates, 1), committed = $List(dates, 2), delivered = $List(dates, 3)
	Set view = {"shipmentId": (shipmentId)}
	Set out = [], id = ""
	For {
		Set id = $Order(lines(" "_shipmentId, id), 1, quantity) Quit:id=""
		Set line = {"partId": ($Extract(id, 2, *))}
		Set name = $Get(product(id))
		If name = "" { Do line.%Set("partName", "", "null") } Else { Do line.%Set("partName", name) }
		Do line.%Set("quantity", quantity, "number")
		Do out.%Push(line)
	}
	Do view.%Set("lines", out)
	Do view.%Set("requested", $ZDate(requested, 3)), view.%Set("committed", $ZDate(committed, 3))
	If delivered = "" {
		Do view.%Set("delivered", "", "null")
		Do view.%Set("daysLateRequested", "", "null"), view.%Set("daysLateCommitted", "", "null")
		Do view.%Set("daysOverdue", planning - committed, "number")
	} Else {
		Do view.%Set("delivered", $ZDate(delivered, 3))
		Do view.%Set("daysLateRequested", $Select(delivered > requested: delivered - requested, 1: 0), "number")
		Do view.%Set("daysLateCommitted", $Select(delivered > committed: delivered - committed, 1: 0), "number")
		Do view.%Set("daysOverdue", "", "null")
	}
	Quit view
}

/// The day number of the date part of a time the product's data gives (<code>YYYY-MM-DD</code> first), or "" when
/// there is none or it is no date.
ClassMethod Day(value As %String) As %String [ Private ]
{
	If $Length(value) < 10 Quit ""
	Quit $ZDateH($Extract(value, 1, 10), 3, , , , , , , "")
}

/// One <code>LotView</code> of the API from one of the engine's: the same fields, with the expiry written
/// <code>YYYY-MM-DDThh:mm:ss</code> (null for a lot with no expiry).
ClassMethod LotView(lot As %DynamicObject) As %DynamicObject [ Private ]
{
	Set view = {}
	Do view.%Set("lotId", lot.lotId, "string"), view.%Set("partId", lot.partId, "string")
	If lot.%GetTypeOf("expiry") = "string" {
		Do view.%Set("expiry", ##class(Contrast.Evidence).Supplied(lot.expiry), "string")
	} Else {
		Do view.%Set("expiry", "", "null")
	}
	Do view.%Set("quantity", lot.quantity, "number"), view.%Set("freeQuantity", lot.freeQuantity, "number")
	Do view.%Set("lotKind", lot.lotKind, "string")
	Do view.%Set("simulated", ''lot.simulated, "boolean")
	Do view.%Set("status", lot.status, "string")
	If lot.%GetTypeOf("pickedQuantity") = "number" {
		Do view.%Set("pickedQuantity", lot.pickedQuantity, "number")
	} Else {
		Do view.%Set("pickedQuantity", "", "null")
	}
	Quit view
}

/// Answers the error of ours in <var>sc</var>: a <code>not_found</code> with <var>notFound</var> as its sentence, so
/// the page can say which kind of id named nothing, and every other code as <code>SendError</code> sends it.
ClassMethod Refused(sc As %Status, notFound As %String) As %Status [ Private ]
{
	If ##class(Contrast.Engine).ErrorCode(sc) = "not_found" Quit ##class(Contrast.API.Errors).Send("not_found", , notFound)
	Quit ##class(Contrast.Engine).SendError(sc)
}

/// Writes a read's answer whose body holds more than the plan, with <code>private, no-cache</code> and the tag of
/// <method>Tag</method>, or <code>304</code> with no body when the request's <code>If-None-Match</code> names that
/// tag.
ClassMethod Respond(answer As %DynamicObject) As %Status [ Private ]
{
	Set sc = $$$OK, json = "", tag = ""
	Try {
		Set json = answer.%ToJSON()
		Set tag = ..Tag(answer.context, json)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "board_read_failed", "an answer could not be written: "_ex.Name)
		Set sc = ##class(Contrast.Engine).Error("server_error", , "an answer could not be written")
	}
	If $$$ISERR(sc) Quit ##class(Contrast.Engine).SendError(sc)
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-cache")
	Do ##class(Contrast.API.Errors).Put("ETag", tag)
	If ##class(Contrast.API.Health).Matches($Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH")), tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Write json
	Quit $$$OK
}

/// The entity tag of a read whose body holds more than the plan:
/// <code>"&lt;planId&gt;.&lt;revision&gt;.&lt;digest&gt;"</code>, the plan and the workspace revision of
/// <var>context</var>, and the first 16 hexadecimal characters of the SHA-256 of the whole body <var>json</var>. An
/// episode's state, a shipment's effect, a product name or a lot's free quantity can change while the plan and the
/// revision stay; each changes the digest, so an answer that changed gets another tag and its earlier tag no longer
/// answers <code>304</code>.
ClassMethod Tag(context As %DynamicObject, json As %String) As %String
{
	Set digest = $System.Encryption.SHAHash(256, $ZConvert(json, "O", "UTF8"))
	Set hex = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD(digest), "L")
	Quit """"_context.planId_"."_context.revision_"."_$Extract(hex, 1, 16)_""""
}

/// Reads and checks the query into <var>query</var> (<code>tab</code>, <code>state</code>, <code>blockedBy</code>,
/// <code>around</code>, <code>limit</code>, <code>cursor</code>). Returns 0 when it has answered
/// <code>400 bad_request</code>, naming the first parameter that is not valid.
ClassMethod Query(Output query) As %Boolean
{
	Kill query
	Set query("tab") = "due_now", query("state") = "", query("blockedBy") = "", query("around") = ""
	Set query("limit") = ..#DEFAULTLIMIT, query("cursor") = ""
	If ..Given("tab", .value) {
		If '..OneOf(value, ..#TABS) Quit ..Refuse("tab", "out_of_range", "The parameter tab must be one of due_now, next_7_days, later or released.")
		Set query("tab") = value
	}
	If ..Given("state", .value) {
		If '..OneOf(value, ..#STATES) Quit ..Refuse("state", "out_of_range", "The parameter state must be one of ready, short, no_lasting_stock or released.")
		Set query("state") = value
	}
	If ..Given("blockedBy", .value) {
		If '$Match(value, "PART[0-9]{3}") Quit ..Refuse("blockedBy", "malformed", "The parameter blockedBy must be a part id such as PART001.")
		Set query("blockedBy") = value
	}
	If ..Given("around", .value) {
		If '$Match(value, "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}") Quit ..Refuse("around", "malformed", "The parameter around must be an order id, written in lower case.")
		Set query("around") = value
	}
	If ..Given("limit", .value) {
		If '$Match(value, "[0-9]{1,6}") || (+value < 1) || (+value > ..#LARGESTLIMIT) Quit ..Refuse("limit", "out_of_range", "The parameter limit must be a whole number from 1 to "_..#LARGESTLIMIT_".")
		Set query("limit") = +value
	}
	If ..Given("cursor", .value) {
		If '$Match(value, "[A-Za-z0-9_-]{1,512}") Quit ..Refuse("cursor", "malformed", "The parameter cursor is not one this board gave. Load the board again from its first page.")
		Set query("cursor") = value
	}
	If (query("around") '= "") && (query("cursor") '= "") Quit ..Refuse("around", "malformed", "Use around or cursor, not both: around opens the page that holds an order, cursor the next page of the board.")
	Quit 1
}

/// Checks the cursor of <var>query</var> against the workspace of <var>context</var>, and sets
/// <code>query("from")</code> to the queue position its page starts at (0 when there is no cursor). Returns 0 when it
/// has answered: <code>400 bad_request</code> for a cursor this workspace's current generation did not mint,
/// <code>409 plan_changed</code> for one minted on an earlier plan.
ClassMethod Pinned(ByRef query, context As %DynamicObject) As %Boolean
{
	Set query("from") = 0
	If query("cursor") = "" Quit 1
	Set pin = ..Unmint(query("cursor"))
	If '$IsObject(pin) Quit ..Refuse("cursor", "malformed", "The parameter cursor is not one this board gave. Load the board again from its first page.")
	If (pin.w '= context.workspaceId) || (pin.g '= context.generation) Quit ..Refuse("cursor", "unknown", "This cursor belongs to another workspace or another generation. Load the board again from its first page.")
	If pin.p '= context.planId {
		Do ##class(Contrast.API.Errors).Send("plan_changed", {"currentPlanId": (context.planId)})
		Quit 0
	}
	Set query("from") = pin.o
	Quit 1
}

/// The answer of <code>GET /board</code> for <var>query</var>, built whole before anything is written. Returns ""
/// when it has answered itself (an <code>around</code> order that is not among the rows). Throws a status on a
/// failed read.
ClassMethod Answer(ws As %DynamicObject, context As %DynamicObject, ByRef query) As %DynamicObject
{
	Set workspaceId = context.workspaceId, planId = context.planId, generation = context.generation
	Do ..Episodes(workspaceId, generation, .episode)
	Do ..Tasks(workspaceId, generation, .task)
	Do ..Names("SC_Data.Customer", .customer)
	Do ..Names("SC_Data.Product", .product)

	// The rows that match the filters, in queue order.
	Set sql = "SELECT orderId, position, state, dueGroup, customerId, remainingBaskets, %ODBCOUT(placedDate) AS placed, %ODBCOUT(committedShipDate) AS committed, %ODBCOUT(boundaryDate) AS boundary, primaryBlockerPartId, blockers, releaseId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ?"
	Set tab = query("tab")
	If tab = "due_now" {
		Set sql = sql_" AND dueGroup IN ('overdue', 'today') AND state <> 'released'"
	} ElseIf tab = "released" {
		Set sql = sql_" AND state = 'released'"
	} Else {
		Set sql = sql_" AND dueGroup = '"_tab_"' AND state <> 'released'"
	}
	If query("state") '= "" Set sql = sql_" AND state = '"_query("state")_"'"
	Set rs = ..Rows(sql_" ORDER BY position", workspaceId, planId)
	Set total = 0, at = 0
	While rs.%Next() {
		Set blockers = ##class(%DynamicArray).%FromJSON(rs.blockers)
		If (query("blockedBy") '= "") && '..Blocks(blockers, query("blockedBy")) Continue
		Set total = total + 1
		Set row(total) = $ListBuild(rs.orderId, rs.position, rs.state, rs.dueGroup, rs.customerId, rs.remainingBaskets, rs.placed, rs.committed, rs.boundary, rs.primaryBlockerPartId, rs.blockers, rs.releaseId)
		If (query("around") '= "") && (rs.orderId = query("around")) Set at = total
	}
	Do ..Ended(rs)

	// The page: from the cursor's position, or two rows before the order named by around, or from the first row.
	Set first = 1
	If query("around") '= "" {
		If at = 0 {
			Do ..Refuse("around", "unknown", "The order named by around is not among the board's open orders for this tab and these filters.")
			Quit ""
		}
		Set first = $Select(at > 2: at - 2, 1: 1)
	} ElseIf query("from") > 0 {
		Set first = total + 1
		For i = 1:1:total { If $List(row(i), 2) >= query("from") Set first = i Quit }
	}
	Set last = first + query("limit") - 1
	If last > total Set last = total
	Set items = []
	For i = first:1:last {
		Do items.%Push(..Row(row(i), .episode, .task, .customer, .product))
	}
	Set page = {}
	Do page.%Set("limit", query("limit"), "number")
	If last < total {
		Do page.%Set("nextCursor", ..Mint(workspaceId, generation, planId, $List(row(last + 1), 2)))
	} Else {
		Do page.%Set("nextCursor", "", "null")
	}
	Do page.%Set("total", total, "number")

	Set answer = {}
	Do answer.%Set("context", context)
	Do answer.%Set("summary", ..Summary(workspaceId, planId, .episode, .tabs))
	Do answer.%Set("tabs", tabs)
	Do answer.%Set("items", items)
	Do answer.%Set("page", page)
	Do answer.%Set("figures", ..Figures(workspaceId))
	// Where each short part's stock runs out in the queue: the plan's own result, read as the plan stores it and
	// never worked out here.
	Set runOut = ..RunOut(workspaceId, planId, .product)
	If $IsObject(runOut) { Do answer.%Set("runOut", runOut) } Else { Do answer.%Set("runOut", "", "null") }
	// The next lot of the workspace's example ingredient: the lot the plan stored for it, never worked out here.
	Set nextLot = ..BoardNextLot(workspaceId, planId, .product)
	If $IsObject(nextLot) { Do answer.%Set("nextLot", nextLot) } Else { Do answer.%Set("nextLot", "", "null") }
	Quit answer
}

/// The board's <code>runOut</code>: the plan run's stored run-out positions, one item per short part in part id
/// order, each as <code>{partId, partName, position, usableUnits}</code> with the part's name joined. "" when the plan
/// stored none, which the answer gives as null.
ClassMethod RunOut(workspaceId As %String, planId As %String, ByRef product) As %DynamicArray
{
	Set rs = ..Rows("SELECT runOut FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", workspaceId, planId)
	Set stored = $Select(rs.%Next(): rs.%GetData(1), 1: "")
	Do ..Ended(rs)
	If stored = "" Quit ""
	Set out = []
	Set iter = ##class(%DynamicArray).%FromJSON(stored).%GetIterator()
	While iter.%GetNext(.key, .part) {
		Set item = {}
		Do item.%Set("partId", part.partId, "string")
		Do item.%Set("partName", $Get(product(" "_part.partId), part.partId), "string")
		If part.%GetTypeOf("runOutPosition") = "number" {
			Do item.%Set("position", part.runOutPosition, "number")
		} Else {
			Do item.%Set("position", "", "null")
		}
		If part.%GetTypeOf("usableUnits") = "number" {
			Do item.%Set("usableUnits", part.usableUnits, "number")
		} Else {
			Do item.%Set("usableUnits", "", "null")
		}
		Do out.%Push(item)
	}
	Quit out
}

/// The board's <code>nextLot</code>: the lot <code>GET /lots/next</code> names first for one unit of the workspace's
/// example ingredient (the part of <code>links.lotApiExample</code>, <parameter>Contrast.API.Workspace:LOTAPIEXAMPLE</parameter>)
/// on the planning date, as plan <var>planId</var> stored it when it was published, under the reading of the shelf
/// life's last day in force then: <code>{partId, partName, lotId, expiry}</code>, the name joined from the product's
/// record, the expiry written <code>YYYY-MM-DDThh:mm:ss</code>, and <code>lotId</code> and <code>expiry</code> null
/// where no lot of the ingredient may ship. "" when the plan stored no next lots or none for that ingredient, which
/// the answer gives as null. It computes nothing.
ClassMethod BoardNextLot(workspaceId As %String, planId As %String, ByRef product) As %DynamicObject
{
	Set part = $Piece($Piece(##class(Contrast.API.Workspace).#LOTAPIEXAMPLE, "part=", 2), "&", 1)
	If part = "" Quit ""
	Set rs = ..Rows("SELECT nextLots FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", workspaceId, planId)
	Set stored = $Select(rs.%Next(): rs.%GetData(1), 1: "")
	Do ..Ended(rs)
	If stored = "" Quit ""
	Set lots = ##class(%DynamicObject).%FromJSON(stored)
	Set type = lots.%GetTypeOf(part)
	If (type '= "object") && (type '= "null") Quit ""
	Set answer = {}
	Do answer.%Set("partId", part, "string")
	Do answer.%Set("partName", $Get(product(" "_part), part), "string")
	Set lot = $Select(type = "object": lots.%Get(part), 1: "")
	If $IsObject(lot) && (lot.%GetTypeOf("lotId") = "string") && (lot.%GetTypeOf("expiry") = "string") {
		Do answer.%Set("lotId", lot.lotId, "string")
		Do answer.%Set("expiry", ##class(Contrast.Evidence).Supplied(lot.expiry), "string")
	} Else {
		Do answer.%Set("lotId", "", "null"), answer.%Set("expiry", "", "null")
	}
	Quit answer
}

/// The summary of the plan by state and due group, and the four tab counts in <var>tabs</var>, from the plan's rows.
/// <code>partsShort</code> lists the parts that have an episode not resolved.
ClassMethod Summary(workspaceId As %String, planId As %String, ByRef episode, Output tabs As %DynamicObject) As %DynamicObject
{
	For g = 1:1:$Length(..#DUEGROUPS, ",") {
		For s = 1:1:$Length(..#STATES, ",") Set count($Piece(..#DUEGROUPS, ",", g), $Piece(..#STATES, ",", s)) = $ListBuild(0, 0)
	}
	Set rs = ..Rows("SELECT dueGroup, state, COUNT(*) AS orders, SUM(remainingBaskets) AS baskets FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? GROUP BY dueGroup, state", workspaceId, planId)
	While rs.%Next() {
		Set count(rs.dueGroup, rs.state) = $ListBuild(+rs.orders, +rs.baskets)
	}
	Do ..Ended(rs)

	Set open = $ListBuild(0, 0), byState = {}, dueNow = $ListBuild(0, 0), groups = []
	For s = 1:1:$Length(..#STATES, ",") {
		Set state = $Piece(..#STATES, ",", s), all(state) = $ListBuild(0, 0), now(state) = $ListBuild(0, 0)
	}
	For g = 1:1:$Length(..#DUEGROUPS, ",") {
		Set group = $Piece(..#DUEGROUPS, ",", g), inGroup = $ListBuild(0, 0), item = {"group": (group)}
		For s = 1:1:$Length(..#STATES, ",") {
			Set state = $Piece(..#STATES, ",", s), c = count(group, state)
			Set inGroup = ..Add(inGroup, c), all(state) = ..Add(all(state), c)
			If (group = "overdue") || (group = "today") Set now(state) = ..Add(now(state), c)
		}
		Do item.%Set("orders", $List(inGroup, 1), "number"), item.%Set("baskets", $List(inGroup, 2), "number")
		For s = 1:1:$Length(..#STATES, ",") {
			Set state = $Piece(..#STATES, ",", s)
			Do item.%Set(state, ..Counts(count(group, state)))
		}
		Do groups.%Push(item)
		Set open = ..Add(open, inGroup)
		If (group = "overdue") || (group = "today") Set dueNow = ..Add(dueNow, inGroup)
	}
	Set dueNowCounts = ..Counts(dueNow)
	For s = 1:1:$Length(..#STATES, ",") {
		Set state = $Piece(..#STATES, ",", s)
		Do byState.%Set(state, ..Counts(all(state)))
		Do dueNowCounts.%Set(state, ..Counts(now(state)))
	}
	// The order value of the short orders due now, from the same plan's rows: null when none is short.
	Set shortNow = []
	If $List(now("short"), 1) > 0 {
		Set rs = ..Rows("SELECT orderId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'short' AND dueGroup IN ('overdue', 'today')", workspaceId, planId)
		While rs.%Next() { Do shortNow.%Push(rs.orderId, "string") }
		Do ..Ended(rs)
	}
	Set shortValue = ##class(Contrast.Evidence).OrdersValue(shortNow)
	If $IsObject(shortValue) { Do dueNowCounts.%Set("shortOrderValue", shortValue) } Else { Do dueNowCounts.%Set("shortOrderValue", "", "null") }
	Set short = [], part = ""
	For {
		Set part = $Order(episode(part))
		Quit:part=""
		Do short.%Push(part)
	}

	Set summary = {}
	Do summary.%Set("openOrders", $List(open, 1), "number")
	Do summary.%Set("openBaskets", $List(open, 2), "number")
	Do summary.%Set("byState", byState)
	Do summary.%Set("dueGroups", groups)
	Do summary.%Set("dueNow", dueNowCounts)
	Do summary.%Set("todaysRelease", ..Counts(now("ready")))
	Do summary.%Set("partsShort", short)

	Set tabs = {}
	Do tabs.%Set("due_now", $List(dueNow, 1) - $List(now("released"), 1), "number")
	Do tabs.%Set("next_7_days", $List(..Group(.count, "next_7_days"), 1), "number")
	Do tabs.%Set("later", $List(..Group(.count, "later"), 1), "number")
	Do tabs.%Set("released", $List(all("released"), 1), "number")
	Quit summary
}

/// The orders and baskets of due group <var>group</var> that are not released.
ClassMethod Group(ByRef count, group As %String) As %List [ Private ]
{
	Set sum = $ListBuild(0, 0)
	For state = "ready", "short", "no_lasting_stock" Set sum = ..Add(sum, count(group, state))
	Quit sum
}

/// The sum of two <code>$ListBuild(orders, baskets)</code> pairs.
ClassMethod Add(a As %List, b As %List) As %List [ Private ]
{
	Quit $ListBuild($List(a, 1) + $List(b, 1), $List(a, 2) + $List(b, 2))
}

/// A pair <code>$ListBuild(orders, baskets)</code> as <code>{"orders", "baskets"}</code>.
ClassMethod Counts(pair As %List) As %DynamicObject [ Private ]
{
	Set counts = {}
	Do counts.%Set("orders", $List(pair, 1), "number"), counts.%Set("baskets", $List(pair, 2), "number")
	Quit counts
}

/// One <code>BoardRow</code> from a plan row read by <method>Answer</method>, with the customer's and the
/// ingredient's names joined, its next action, and its packing task's state when it is released.
ClassMethod Row(line As %List, ByRef episode, ByRef task, ByRef customer, ByRef product) As %DynamicObject
{
	Set state = $List(line, 3), dueGroup = $List(line, 4), customerId = $List(line, 5), releaseId = $List(line, 12)
	Set blockers = ##class(%DynamicArray).%FromJSON($List(line, 11)), primaryId = $List(line, 10)
	Set row = {}
	Do row.%Set("position", $List(line, 2), "number")
	Do row.%Set("orderId", $List(line, 1))
	Do row.%Set("customerId", customerId)
	Do row.%Set("customerName", $Get(customer(" "_customerId), customerId))
	Do row.%Set("remainingBaskets", $List(line, 6), "number")
	Do row.%Set("placedDate", $List(line, 7))
	Do row.%Set("committedShipDate", $List(line, 8))
	Do row.%Set("dueGroup", dueGroup)
	Do row.%Set("state", state)
	Set primary = ""
	If primaryId '= "" {
		Set iter = blockers.%GetIterator()
		While iter.%GetNext(.key, .blocker) {
			If blocker.partId '= primaryId Continue
			Set primary = {"partId": (blocker.partId), "partName": ($Get(product(" "_blocker.partId), blocker.partId))}
			Do primary.%Set("needed", blocker.needed, "number"), primary.%Set("availableAtTurn", blocker.availableAtTurn, "number")
			Do primary.%Set("shortfall", blocker.shortfall, "number"), primary.%Set("cause", blocker.cause)
			Quit
		}
	}
	If $IsObject(primary) { Do row.%Set("primaryBlocker", primary) } Else { Do row.%Set("primaryBlocker", "", "null") }
	Do row.%Set("blockerCount", blockers.%Size(), "number")
	Set packing = $Select(releaseId = "": "", 1: $Get(task(" "_releaseId)))
	Do row.%Set("nextAction", ..NextAction(state, dueGroup, blockers, packing, .episode))
	If releaseId = "" { Do row.%Set("releaseId", "", "null") } Else { Do row.%Set("releaseId", releaseId) }
	If packing = "" { Do row.%Set("packingState", "", "null") } Else { Do row.%Set("packingState", packing) }
	Do row.%Set("expiryBoundary", $List(line, 9))
	Quit row
}

/// The next action of a board row: a ready order due now is released today, a ready order not due waits for its
/// ship date; a short order's shortage is decided while one of its ingredients has an episode that needs a
/// decision, or has none open, and has its action outstanding once every such episode has a decision; an order with
/// no stock that lasts waits for lasting stock; a released order follows its packing task.
ClassMethod NextAction(state As %String, dueGroup As %String, blockers As %DynamicArray, packing As %String, ByRef episode) As %String
{
	If state = "ready" Quit $Select((dueGroup = "overdue") || (dueGroup = "today"): "release_today", 1: "ready_not_due")
	If state = "no_lasting_stock" Quit "wait_for_lasting_stock"
	If state = "released" Quit $Case(packing, "open": "packing_open", "started": "packing_started", : "packing_pending")
	Set open = 0, deciding = 0
	Set iter = blockers.%GetIterator()
	While iter.%GetNext(.key, .blocker) {
		Set one = $Get(episode(blocker.partId))
		If one = "" Continue
		Set open = open + 1
		If one = "decision_required" Set deciding = 1
	}
	If deciding || (open = 0) Quit "decide_shortage"
	Quit "action_outstanding"
}

/// Whether <var>blockers</var> holds a blocker of part <var>partId</var>.
ClassMethod Blocks(blockers As %DynamicArray, partId As %String) As %Boolean [ Private ]
{
	Set found = 0, iter = blockers.%GetIterator()
	While iter.%GetNext(.key, .blocker) {
		If blocker.partId = partId Set found = 1 Quit
	}
	Quit found
}

/// The four board figures of the workspace as its plan stored them, in their order on screen, each with its tile
/// title, its formula in words, its percentage in tenths where it is a share, and on the stock figure its lots and
/// the day they expire by. Throws a <code>server_error</code> status when one of the four is not stored.
ClassMethod Figures(workspaceId As %String) As %DynamicArray
{
	Set ws = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
	Set shelfLife = $Select($IsObject(ws): ws.shelfLifeDays, 1: "")
	Set tooSoon = $IsObject(ws) && (ws.shelfLifeLastDay = "too_soon")
	Set rs = ..Rows("SELECT figureId, formulaId, planId, numerator, denominator, secondNumerator, bySupplier, value, calculatedAt, lotCount, lotsExpireBy FROM Contrast_Data.BoardFigure WHERE workspaceId = ?", workspaceId)
	While rs.%Next() {
		Set stored(rs.figureId) = $ListBuild(rs.formulaId, rs.planId, rs.numerator, rs.denominator, rs.secondNumerator, rs.bySupplier, rs.value, rs.calculatedAt, rs.lotCount, rs.lotsExpireBy)
	}
	Do ..Ended(rs)
	Set figures = []
	For f = 1:1:$Length(..#FIGURES, ",") {
		Set id = $Piece(..#FIGURES, ",", f)
		// The board always shows four tiles: a plan that stored fewer is not one to draw, so the answer is an error
		// rather than a strip with a tile missing and no word why.
		If '$Data(stored(id), one) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the plan stored no board figure "_id))
		Set numerator = $List(one, 3), denominator = $List(one, 4), value = $List(one, 7)
		Set figure = {"id": (id)}
		Do figure.%Set("label", $Case(id, "supplier_on_time": "Suppliers on time", "stock_inside_window": "Stock too close to expiry to ship", "orders_past_committed": "Orders past their ship date", : "Humidity"))
		Do ..Number(figure, "numerator", numerator)
		Do ..Number(figure, "denominator", denominator)
		Do ..Number(figure, "tenths", ..Tenths(numerator, denominator))
		Do ..Number(figure, "value", value)
		Do figure.%Set("unit", $Case(id, "supplier_on_time": "percent", "stock_inside_window": "units", "orders_past_committed": "orders", : "hours"))
		Do figure.%Set("formulaId", $List(one, 1))
		If id = "supplier_on_time" {
			Set formula = "Delivered shipments delivered on or before the requested date over delivered shipments"
		} ElseIf id = "stock_inside_window" {
			Set formula = "Units expiring from the planning date to "_$Select(tooSoon: "", 1: "the day before ")_"the planning date plus "_shelfLife_" days"
		} ElseIf id = "orders_past_committed" {
			Set formula = "Open orders committed before the planning date"
		} Else {
			Set formula = $Select(value = "": "no readings", 1: "Hours of the newest exposure episode")
		}
		Do figure.%Set("formula", formula)
		Do figure.%Set("calculatedAt", $Translate($Piece($List(one, 8), "."), " ", "T")_"Z")
		If (id = "stock_inside_window") || (id = "orders_past_committed") {
			Do figure.%Set("planId", $List(one, 2))
		} Else {
			Do figure.%Set("planId", "", "null")
		}
		Do figure.%Set("source", "ours")
		Set second = $List(one, 5)
		If (id = "supplier_on_time") && (second '= "") {
			Set secondary = {"label": "Supplier on time (promised date)"}
			Do secondary.%Set("numerator", second, "number"), secondary.%Set("denominator", denominator, "number")
			Do ..Number(secondary, "tenths", ..Tenths(second, denominator))
			Do figure.%Set("secondary", secondary)
		} Else {
			Do figure.%Set("secondary", "", "null")
		}
		Set list = $List(one, 6)
		If (id = "supplier_on_time") && (list '= "") {
			Do figure.%Set("bySupplier", ##class(%DynamicObject).%FromJSON(list))
		} Else {
			Do figure.%Set("bySupplier", "", "null")
		}
		// The stock figure's lots and the day they expire by, as the plan stored them; null on the other three
		// figures and on a plan stored before they were kept, so the tile then shows its units alone.
		Set lots = $Select(id = "stock_inside_window": $List(one, 9), 1: ""), expireBy = $Select(id = "stock_inside_window": $List(one, 10), 1: "")
		Do ..Number(figure, "lots", lots)
		If expireBy = "" {
			Do figure.%Set("lotsExpireBy", "", "null")
		} Else {
			Do figure.%Set("lotsExpireBy", $ZDate(expireBy, 3))
		}
		Do figures.%Push(figure)
	}
	Quit figures
}

/// A share in tenths of a per cent, rounded half up: (2000 x numerator + denominator) / (2 x denominator), whole;
/// "" when either is missing or the denominator is 0.
ClassMethod Tenths(numerator As %Integer, denominator As %Integer) As %Integer
{
	If (numerator = "") || (denominator = "") || (+denominator = 0) Quit ""
	Quit (2000 * numerator + denominator) \ (2 * denominator)
}

/// Sets <var>key</var> of <var>object</var> to the number <var>value</var>, or to null when it is "".
ClassMethod Number(object As %DynamicObject, key As %String, value As %String) [ Private ]
{
	If value = "" {
		Do object.%Set(key, "", "null")
	} Else {
		Do object.%Set(key, +value, "number")
	}
}

/// The state of each part's episode that is not resolved in the workspace's generation, as
/// <var>episode(partId)</var>.
ClassMethod Episodes(workspaceId As %String, generation As %Integer, Output episode) [ Private ]
{
	Kill episode
	Set rs = ..Rows("SELECT partId, state FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state <> 'resolved'", workspaceId, generation)
	While rs.%Next() {
		If $Get(episode(rs.partId)) '= "decision_required" Set episode(rs.partId) = rs.state
	}
	Do ..Ended(rs)
}

/// The state of each release's packing task in the workspace's generation, as <var>task(" "_releaseId)</var>.
ClassMethod Tasks(workspaceId As %String, generation As %Integer, Output task) [ Private ]
{
	Kill task
	Set rs = ..Rows("SELECT releaseId, state FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND generation = ?", workspaceId, generation)
	While rs.%Next() {
		Set task(" "_rs.releaseId) = rs.state
	}
	Do ..Ended(rs)
}

/// The names of the product's records in <var>table</var> (its customers or its products), as
/// <var>name(" "_uid)</var>.
ClassMethod Names(table As %String, Output name) [ Private ]
{
	Kill name
	Set rs = ..Rows("SELECT uid, name FROM "_table)
	While rs.%Next() {
		If rs.uid '= "" Set name(" "_rs.uid) = rs.name
	}
	Do ..Ended(rs)
}

/// A cursor for the page that starts at queue position <var>from</var> of plan <var>planId</var>: the base64url text,
/// with no padding, of <code>{"w": workspace, "g": generation, "p": plan, "o": position}</code>.
ClassMethod Mint(workspaceId As %String, generation As %Integer, planId As %String, from As %Integer) As %String
{
	Set pin = {"w": (workspaceId)}
	Do pin.%Set("g", generation, "number"), pin.%Set("p", planId), pin.%Set("o", from, "number")
	Set text = $System.Encryption.Base64Encode($ZConvert(pin.%ToJSON(), "O", "UTF8"), 1)
	Quit $Translate($ZStrip(text, ">", "="), "+/", "-_")
}

/// The pin of a cursor <method>Mint</method> made, or "" when <var>cursor</var> is not one: it must decode to an
/// object with exactly a workspace id, a generation, a plan id of that generation and a position, each of its type.
ClassMethod Unmint(cursor As %String) As %DynamicObject
{
	Set pin = ""
	Try {
		Set text = $Translate(cursor, "-_", "+/")
		Set text = text_$Extract("===", 1, (4 - ($Length(text) # 4)) # 4)
		Set object = ##class(%DynamicObject).%FromJSON($ZConvert($System.Encryption.Base64Decode(text), "I", "UTF8"))
		If '$IsObject(object) || 'object.%IsA("%DynamicObject") Quit
		Set keys = "", iter = object.%GetIterator()
		While iter.%GetNext(.key) { Set keys = keys_$ListBuild(key) }
		If $ListToString(keys) '= "w,g,p,o" Quit
		If (object.%GetTypeOf("w") '= "string") || (object.%GetTypeOf("g") '= "number") || (object.%GetTypeOf("p") '= "string") || (object.%GetTypeOf("o") '= "number") Quit
		If '$Match(object.g_"", "[1-9][0-9]{0,8}") || '$Match(object.o_"", "[1-9][0-9]{0,8}") Quit
		If '$Match(object.p, "pl-"_object.g_"-[1-9][0-9]{0,8}") Quit
		Set pin = object
	} Catch {
		Set pin = ""
	}
	Quit pin
}

/// Whether the query names parameter <var>name</var>, and its first value in <var>value</var>.
ClassMethod Given(name As %String, Output value As %String) As %Boolean [ Private ]
{
	Set value = ""
	If '$Data(%request.Data(name, 1)) Quit 0
	Set value = %request.Data(name, 1)
	Quit 1
}

/// Whether <var>value</var> is one of the comma-separated <var>values</var>.
ClassMethod OneOf(value As %String, values As %String) As %Boolean [ Private ]
{
	Quit (value '= "") && (value '[ ",") && ((","_values_",") [ (","_value_","))
}

/// Answers <code>400 bad_request</code> naming parameter <var>field</var>, with <var>message</var>, and returns 0.
ClassMethod Refuse(field As %String, reason As %String, message As %String) As %Boolean [ Private ]
{
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (field), "reason": (reason)}, message)
	Quit 0
}

/// A prepared statement executed with <var>args</var>. Throws a <code>server_error</code> status when it fails; the
/// log gets the SQLCODE and the statement's text, which holds no value (they are passed as arguments).
ClassMethod Rows(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
	Set statement = ##class(%SQL.Statement).%New()
	Set sc = statement.%Prepare(sql)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "board_read_failed", "a statement did not prepare: "_$Extract($SYSTEM.Status.GetErrorText(sc), 1, 300))
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a board statement did not prepare"))
	}
	Set rs = statement.%Execute(args...)
	If rs.%SQLCODE < 0 {
		Do ##class(Contrast.Log).Write("error", "board_read_failed", "a statement failed: SQLCODE "_rs.%SQLCODE_" in "_$Extract(sql, 1, 200))
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a board statement failed"))
	}
	Quit rs
}

/// Throws a <code>server_error</code> status when the fetch loop over <var>rs</var> ended on an error.
ClassMethod Ended(rs As %SQL.StatementResult) [ Private ]
{
	If rs.%SQLCODE < 0 {
		Do ##class(Contrast.Log).Write("error", "board_read_failed", "a fetch failed: SQLCODE "_rs.%SQLCODE)
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a board fetch failed"))
	}
}

}
