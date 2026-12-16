/// <code>GET /orders/{orderId}/first</code> of <code>/contrast/api/v1</code>: what if this order went first. The
/// order is put ahead of every other order of the queue, overdue ones included, keeping its ship date for the
/// shelf-life check, and the plan is worked out again and compared with the current one, order by order: the orders
/// that become ready and the orders that pay, with gained, lost and net together.
/// <p>It is a look. Nothing is recorded: no plan is published, no audit row is written and no event is counted, so the
/// published queue keeps its one rule. The engine runs after the workspace lock is released
/// (<method>Contrast.Engine:OrderFirst</method>), and the answer names the plan it was worked out on, so a page that
/// shows it can tell when the plan has changed since.</p>
Class Contrast.API.OrderFirst [ Abstract ]
{

/// The words of a <code>404</code> for an id that names no open order of the current plan, as the evidence's.
Parameter NOORDER = "No open order with this id in the current plan.";

/// The words of a <code>404</code> for an order already released: it no longer waits in the queue, so there is no look.
Parameter RELEASED = "This order is released: it no longer waits in the queue.";

/// The most orders each list of the answer names when <code>listLimit</code> is not given, and the most it may ask.
Parameter MAXLIMIT = 50;

/// <code>GET /orders/{orderId}/first</code> (<code>getOrderFirst</code>): the look for one open order of the current
/// plan. Query: <code>listLimit</code> (0 to 50, default 50: how many of the orders made ready and made short are
/// named; the rest are counted) and <code>scenario</code>.
/// <p>Answers <code>200</code> with the context, the rules the look used, the order as it is and as it would be, the
/// eight figures, the ready orders of both plans and the two lists; <code>400 bad_request</code> naming a parameter
/// that is not valid; <code>404 not_found</code> for an id that names no open order of the current plan, and for an
/// order already released, with words that say so; <code>409 plan_changed</code> with
/// <code>details.currentPlanId</code> when the plan changed while the look was worked out; <code>503 not_ready</code>.
/// The answer depends on the plan alone, so the tag covers the whole body.</p>
ClassMethod getOrderFirst(orderId As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '..OnlyParameters("scenario,listLimit") Quit $$$OK
	Set limit = ..#MAXLIMIT
	If $Data(%request.Data("listLimit", 1)) {
		Set limit = %request.Data("listLimit", 1)
		If '$Match(limit, "[0-9]{1,3}") Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "listLimit", "reason": "malformed"})
		If +limit > ..#MAXLIMIT Quit ##class(Contrast.API.Errors).Send("bad_request", {"field": "listLimit", "reason": "out_of_range"})
	}
	If '##class(Contrast.Workspace).Guard("data,python,plan", ws) Quit $$$OK
	// The plan keeps an order id as a lower-case UUID; any other text names no open order.
	If '$Match(orderId, "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}") Quit ##class(Contrast.API.Errors).Send("not_found", , ..#NOORDER)
	Set sc = $$$OK, answer = ""
	Try {
		Set result = ##class(Contrast.Engine).OrderFirst(ws.workspaceId, ws.generation, orderId, +limit)
		// The answer's context is read after the work, and must name the plan the work read.
		Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
		If '$IsObject(context) || (context.planId '= result.planId) {
			$$$ThrowStatus(##class(Contrast.Engine).Error("plan_changed", {"currentPlanId": ($Select($IsObject(context): context.planId, 1: ""))}, "the plan changed while the look was worked out"))
		}
		Set answer = ..Answer(context, result.look)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) {
		Set code = ##class(Contrast.Engine).ErrorCode(sc)
		If code = "not_found" Quit ##class(Contrast.API.Errors).Send("not_found", , ..#NOORDER)
		If code = "invalid_state" Quit ##class(Contrast.API.Errors).Send("not_found", , ..#RELEASED)
		Quit ##class(Contrast.Engine).SendError(sc)
	}
	Quit ..Respond(answer)
}

/// The answer from the engine's <var>look</var>: <code>context</code> first, then <code>rulesInForce</code> (the queue's
/// rule, the shelf-life days, the planning date and the reading of the shelf life's last day the look used), the order
/// as it is and as it would be (<code>order</code>), the eight figures, the ready orders of both plans and the two
/// lists. <code>recorded</code> is always false: the look writes nothing.
ClassMethod Answer(context As %DynamicObject, look As %DynamicObject) As %DynamicObject [ Private ]
{
	Set answer = {}
	Do answer.%Set("context", context)
	Set rules = {"priorityRule": (look.priorityRule), "planningDate": (look.planningDate)}
	Do rules.%Set("shelfLifeDays", look.shelfLifeDays, "number")
	Do rules.%Set("shelfLifeLastDay", $Select(look.lastDayTooSoon: "too_soon", 1: "counts"))
	Do answer.%Set("rulesInForce", rules)
	Do answer.%Set("order", look.first.%Get(0))
	For key = "ordersGained", "gainedDueNow", "basketsGained", "ordersLost", "lostDueNow", "basketsLost", "netOrders", "netBaskets", "otherChanged" {
		Do answer.%Set(key, look.%Get(key), "number")
	}
	Do answer.%Set("readyBefore", look.readyBefore)
	Do answer.%Set("readyAfter", look.readyAfter)
	Do answer.%Set("gained", look.gained)
	Do answer.%Set("lost", look.lost)
	Do answer.%Set("recorded", 0, "boolean")
	Quit answer
}

/// Writes the answer with <code>private, no-cache</code> and the tag the board's reads use
/// (<method>Contrast.API.Board:Tag</method>), or <code>304</code> with no body when the request's
/// <code>If-None-Match</code> names that tag.
ClassMethod Respond(answer As %DynamicObject) As %Status [ Private ]
{
	Set json = answer.%ToJSON()
	Set tag = ##class(Contrast.API.Board).Tag(answer.context, json)
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-cache")
	Do ##class(Contrast.API.Errors).Put("ETag", tag)
	If ##class(Contrast.API.Health).Matches($Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH")), tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Write json
	Quit $$$OK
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
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (name), "reason": ($Select($ListFind($ListFromString(names), name): "malformed", 1: "unknown"))})
	Quit 0
}

}
