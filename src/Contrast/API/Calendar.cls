/// The calendar route of <code>/contrast/api/v1</code>: <code>GET /calendar</code>, the open orders of the current plan
/// by committed ship date, with the undelivered shipments by the day they are expected, in one read.
/// <p>It answers from the same plan as <code>GET /board</code>, the workspace's current plan, and from the same rows:
/// the plan's <code>PlanLine</code> rows (their state, due group, committed ship date, store, baskets and first
/// blocker), so every count it gives adds up to the board's figure of the same name. The shipments are the product's
/// supply shipments marked <code>Shipped</code> that have no receipt in the workspace's generation, as the engine
/// counts them inbound. It computes no plan figure of its own, takes no lock, calls no engine and writes nothing.</p>
/// <p>The answer is workspace data: <code>private, no-cache</code>, the tag of the plan, the revision and the whole
/// body, and <code>304</code> on a matching <code>If-None-Match</code>.</p>
Class Contrast.API.Calendar [ Abstract ]
{

/// The order states in their order on screen.
Parameter STATES = "ready,short,no_lasting_stock,released";

/// The order states from the worst to the best, the order a store's day takes its colour by: a short order first,
/// then one that waits for stock that lasts, then a ready one, then a released one.
Parameter WORST = "short,no_lasting_stock,ready,released";

/// The board's tabs that hold open orders not released, in their order, each with the due groups it shows.
Parameter TABS = "due_now:overdue today,next_7_days:next_7_days,later:later";

/// The days drawn when the request names no <code>horizon</code>: the first day and the 29 after it.
Parameter DEFAULTHORIZON = 30;

/// The fewest days a <code>horizon</code> may name.
Parameter LEASTHORIZON = 8;

/// The most days a <code>horizon</code> may name.
Parameter LARGESTHORIZON = 120;

/// The status the data gives a supply shipment that is on its way.
Parameter SHIPPED = "Shipped";

/// The sentence of a <code>404</code> for a part id that names no ingredient of the workspace's data.
Parameter NOPART = "No ingredient with this id in this workspace's data.";

/// <code>GET /calendar</code>. Query: <code>scenario</code>, <code>horizon</code> (8 to 120 days, default 30),
/// <code>part</code> (a part id, the ingredient the answer counts its orders and shipments for) and
/// <code>planId</code> (the plan the page drew from: answered only while it is still the current one).
/// <p>Answers <code>200</code> with the calendar (<method>Answer</method>); <code>400 bad_request</code> naming the first
/// parameter that is not valid; <code>404 not_found</code> for a part id the data does not hold; <code>409
/// plan_changed</code> with <code>details.currentPlanId</code> when <code>planId</code> is not the current plan (also
/// when the plan moved away from it while the answer was built), or when the plan changed twice while the answer was
/// built; <code>503 not_ready</code> while the data, the engine or
/// the plan is not ready; and the refusals of <class>Contrast.Workspace</class>'s <method>Resolve</method>.</p>
ClassMethod getCalendar() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '##class(Contrast.Workspace).Guard("data,python,plan", ws) Quit $$$OK
	If '..Query(.query) Quit $$$OK
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) || (context.planId = "") Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	If (query("planId") '= "") && (query("planId") '= context.planId) Quit ##class(Contrast.API.Errors).Send("plan_changed", {"currentPlanId": (context.planId)})

	Set sc = $$$OK, answer = "", missing = 0
	Try {
		If (query("part") '= "") && (..Value("SELECT COUNT(*) FROM SC_Data.Product WHERE uid = ?", query("part")) = 0) Set missing = 1 Quit
		// The answer is given only on a context that still holds once it is built, so its days and its shipments
		// belong to the plan its context names: built once more when the context moved meanwhile, plan_changed when
		// it moved again, or when it moved away from the plan the request names.
		For attempt = 1, 2 {
			If attempt = 2 {
				Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
				Quit:'$IsObject(context)
				If (query("planId") '= "") && (query("planId") '= context.planId) Quit
			}
			Set built = ..Answer(context, .query)
			If ##class(Contrast.Evidence).Unchanged(ws.workspaceId, context) Set answer = built Quit
		}
		If '$IsObject(answer) {
			Set now = ##class(Contrast.Workspace).Context(ws.workspaceId)
			$$$ThrowStatus(##class(Contrast.Engine).Error("plan_changed", {"currentPlanId": ($Select($IsObject(now): now.planId, 1: ""))}, "the plan changed while the calendar was built"))
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Quit ##class(Contrast.Engine).SendError(sc)
	If missing Quit ##class(Contrast.API.Errors).Send("not_found", , ..#NOPART)
	Quit ..Respond(answer)
}

/// Reads and checks the query into <var>query</var> (<code>horizon</code>, <code>part</code>, <code>planId</code>).
/// Returns 0 when it has answered <code>400 bad_request</code>, naming the first parameter that is not valid in that
/// order.
ClassMethod Query(Output query) As %Boolean
{
	Kill query
	Set query("horizon") = ..#DEFAULTHORIZON, query("part") = "", query("planId") = ""
	If ..Given("horizon", .value) {
		If '$Match(value, "[0-9]{1,4}") || (+value < ..#LEASTHORIZON) || (+value > ..#LARGESTHORIZON) Quit ..Refuse("horizon", "out_of_range", "The parameter horizon must be a whole number of days from "_..#LEASTHORIZON_" to "_..#LARGESTHORIZON_".")
		Set query("horizon") = +value
	}
	If ..Given("part", .value) {
		If '$Match(value, "PART[0-9]{3}") Quit ..Refuse("part", "malformed", "The parameter part must be a part id such as PART001.")
		Set query("part") = value
	}
	If ..Given("planId", .value) {
		If '$Match(value, "pl-[0-9]+-[0-9]+") Quit ..Refuse("planId", "malformed", "The parameter planId must be a plan id such as pl-1-1, as the board's context gives it.")
		Set query("planId") = value
	}
	Quit 1
}

/// The calendar of the plan that <var>context</var> names, for the query <var>query</var> (<code>horizon</code> and
/// <code>part</code>; both optional), built whole before anything is written. Throws a status on a failed read.
/// <p>The window runs from the earlier of the first committed ship date among the plan's orders and the planning
/// date, for <code>horizon</code> days, and always at least to the
/// planning date plus 7 days, so the days of the board's first two tabs are always inside it. Every day of the window
/// is a day of <code>days</code>, an empty one too; the orders committed after the window's last day are counted in
/// <code>beyond</code>, with the dates they span.</p>
ClassMethod Answer(context As %DynamicObject, ByRef query) As %DynamicObject
{
	Set workspaceId = context.workspaceId, planId = context.planId, generation = context.generation
	Set horizon = $Get(query("horizon"), ..#DEFAULTHORIZON), part = $Get(query("part"))
	Set planning = $ZDateH(context.planningDate, 3)
	Do ..Names("SC_Data.Customer", .customer)
	Do ..Names("SC_Data.Product", .product)
	Do ..Names("SC_Data.Supplier", .supplier)
	Do ..OpenShortages(workspaceId, generation, .shortage)

	// One pass over the plan's rows. Each count is kept per day (by the internal date) and state as
	// $ListBuild(orders, baskets).
	Set first = "", last = ""
	Set rs = ..Rows("SELECT state, dueGroup, committedShipDate, customerId, remainingBaskets, primaryBlockerPartId, blockers FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ?", workspaceId, planId)
	While rs.%Next() {
		Set state = rs.state, group = rs.dueGroup, day = rs.committedShipDate, store = rs.customerId, baskets = +rs.remainingBaskets
		Set count(day, state) = ..Add($Get(count(day, state), $ListBuild(0, 0)), baskets)
		Set dayGroup(day) = group
		Set byGroup(group, state) = ..Add($Get(byGroup(group, state), $ListBuild(0, 0)), baskets)
		Set all(state) = ..Add($Get(all(state), $ListBuild(0, 0)), baskets)
		Set blocker = rs.primaryBlockerPartId
		If blocker '= "" {
			Set stops(day, blocker) = ..Add($Get(stops(day, blocker), $ListBuild(0, 0)), baskets)
			If $Data(shortage(blocker)) Set stopsAll(blocker) = $Get(stopsAll(blocker)) + 1
		}
		If (part '= "") && ..Blocks(rs.blockers, part) {
			Set withPart(day) = ..Add($Get(withPart(day), $ListBuild(0, 0)), baskets)
			Set partOrders = ..Add($Get(partOrders, $ListBuild(0, 0)), baskets)
		}
		Set storeDay(store, day, state) = $Get(storeDay(store, day, state)) + 1
		Set storeOrders(store) = $Get(storeOrders(store)) + 1
		If (first = "") || (day < first) Set first = day
		If (last = "") || (day > last) Set last = day
	}
	Do ..Ended(rs)

	// The window: from the first order or the planning date, whichever is earlier. A shipment expected before it does
	// not move it: it is marked as earlier, for the window's first day.
	Set latestOrder = last, firstOrder = first
	Set from = planning
	If (first '= "") && (first < from) Set from = first
	Set shipments = ..Shipments(workspaceId, generation, planning, from, part, .shortage, .supplier, .product, .carrying)
	Set to = from + horizon - 1
	If to < (planning + 7) Set to = planning + 7

	Set answer = {}
	Do answer.%Set("context", context)
	Do answer.%Set("planningDate", context.planningDate)
	Set window = {"from": ($ZDate(from, 3)), "to": ($ZDate(to, 3))}
	Do window.%Set("days", to - from + 1, "number")
	Do window.%Set("horizon", horizon, "number")
	If firstOrder = "" {
		Do window.%Set("firstOrderDate", "", "null"), window.%Set("lastOrderDate", "", "null")
	} Else {
		Do window.%Set("firstOrderDate", $ZDate(firstOrder, 3)), window.%Set("lastOrderDate", $ZDate(latestOrder, 3))
	}
	Do answer.%Set("window", window)

	// The open orders of the whole plan, and the three tabs of the board that hold the orders not released.
	Set totals = ..StateCounts(.all)
	Do answer.%Set("totals", totals)
	Set ranges = []
	For t = 1:1:$Length(..#TABS, ",") {
		Set tab = $Piece($Piece(..#TABS, ",", t), ":", 1), groups = $Piece($Piece(..#TABS, ",", t), ":", 2)
		Kill sum
		For g = 1:1:$Length(groups, " ") {
			Set group = $Piece(groups, " ", g), state = ""
			For {
				Set state = $Order(byGroup(group, state), 1, pair) Quit:state=""
				Set sum(state) = ..Plus($Get(sum(state), $ListBuild(0, 0)), pair)
			}
		}
		Set range = {"tab": (tab)}
		Do range.%Set("from", $Case(tab, "due_now": $ZDate(from, 3), "next_7_days": $ZDate(planning + 1, 3), : $ZDate(planning + 8, 3)))
		If tab = "due_now" {
			Do range.%Set("to", context.planningDate)
		} ElseIf tab = "next_7_days" {
			Do range.%Set("to", $ZDate(planning + 7, 3))
		} ElseIf (latestOrder '= "") && (latestOrder > (planning + 7)) {
			Do range.%Set("to", $ZDate(latestOrder, 3))
		} Else {
			Do range.%Set("to", "", "null")
		}
		// orders and baskets count every open order, released ones too, as a day's do; unreleased leaves the
		// released ones out and is the tab's own count on the board.
		Set counts = ..StateCounts(.sum)
		Do range.%Set("orders", counts.orders, "number")
		Do range.%Set("baskets", counts.baskets, "number")
		Do range.%Set("unreleased", ..Counts($ListBuild(counts.orders - counts.released.orders, counts.baskets - counts.released.baskets)))
		Do range.%Set("counts", counts)
		Do ranges.%Push(range)
	}
	Do answer.%Set("ranges", ranges)

	// Every day of the window.
	Set days = []
	For day = from:1:to {
		Do days.%Push(..Day(day, planning, .count, .dayGroup, .stops, .withPart, part, .product))
	}
	Do answer.%Set("days", days)

	// The orders committed after the window.
	If (latestOrder '= "") && (latestOrder > to) {
		Kill sum, stopsBeyond, partBeyond
		Set day = to, beyondFirst = ""
		For {
			Set day = $Order(count(day)) Quit:day=""
			If beyondFirst = "" Set beyondFirst = day
			Set state = ""
			For {
				Set state = $Order(count(day, state), 1, pair) Quit:state=""
				Set sum(state) = ..Plus($Get(sum(state), $ListBuild(0, 0)), pair)
			}
			Set blocker = ""
			For {
				Set blocker = $Order(stops(day, blocker), 1, pair) Quit:blocker=""
				Set stopsBeyond(blocker) = ..Plus($Get(stopsBeyond(blocker), $ListBuild(0, 0)), pair)
			}
			If $Data(withPart(day), pair) Set partBeyond = ..Plus($Get(partBeyond, $ListBuild(0, 0)), pair)
		}
		Set counts = ..StateCounts(.sum)
		Set beyond = {"from": ($ZDate(to + 1, 3)), "to": ($ZDate(latestOrder, 3)), "firstOrderDate": ($ZDate(beyondFirst, 3))}
		Do beyond.%Set("orders", counts.orders, "number"), beyond.%Set("baskets", counts.baskets, "number")
		Do beyond.%Set("counts", counts)
		Do beyond.%Set("blockers", ..Blockers(.stopsBeyond, .product))
		Do ..WithPart(beyond, part, $Get(partBeyond))
		Do answer.%Set("beyond", beyond)
	} Else {
		Do answer.%Set("beyond", "", "null")
	}

	Do answer.%Set("stores", ..Stores(from, to, .storeDay, .storeOrders, .customer))
	Do answer.%Set("shipments", shipments)

	// The ingredient the request names, and the parts with an open shortage.
	If part = "" {
		Do answer.%Set("part", "", "null")
	} Else {
		Set one = {"partId": (part), "partName": ($Get(product(" "_part), part))}
		Do one.%Set("shortageOpen", ''$Data(shortage(part)), "boolean")
		Set pair = $Get(partOrders, $ListBuild(0, 0))
		Do one.%Set("orders", $List(pair, 1), "number"), one.%Set("baskets", $List(pair, 2), "number")
		Do one.%Set("shipments", +$Get(carrying("shipments")), "number"), one.%Set("packs", +$Get(carrying("packs")), "number")
		Do answer.%Set("part", one)
	}
	Set shortParts = [], blocker = ""
	For {
		Set blocker = $Order(shortage(blocker)) Quit:blocker=""
		Set order(-$Get(stopsAll(blocker)), blocker) = ""
	}
	Set n = ""
	For {
		Set n = $Order(order(n)) Quit:n=""
		Set blocker = ""
		For {
			Set blocker = $Order(order(n, blocker)) Quit:blocker=""
			Set one = {"partId": (blocker), "partName": ($Get(product(" "_blocker), blocker))}
			Do one.%Set("ordersStoppedFirst", -n, "number")
			Do shortParts.%Push(one)
		}
	}
	Do answer.%Set("shortParts", shortParts)
	Quit answer
}

/// One item of <code>days</code>: the day's date and due group, whether it is overdue or today, its open orders and
/// baskets by state, the parts that stop its orders first, and its orders with a blocker of <var>part</var>.
ClassMethod Day(day As %Integer, planning As %Integer, ByRef count, ByRef dayGroup, ByRef stops, ByRef withPart, part As %String, ByRef product) As %DynamicObject [ Private ]
{
	Kill sum, blockers
	Set state = ""
	For {
		Set state = $Order(count(day, state), 1, pair) Quit:state=""
		Set sum(state) = pair
	}
	Set blocker = ""
	For {
		Set blocker = $Order(stops(day, blocker), 1, pair) Quit:blocker=""
		Set blockers(blocker) = pair
	}
	// A day with orders carries the due group the plan gave them; an empty day the one its date has against the
	// planning date, by the same rule.
	Set group = $Get(dayGroup(day))
	If group = "" Set group = $Select(day < planning: "overdue", day = planning: "today", day <= (planning + 7): "next_7_days", 1: "later")
	Set counts = ..StateCounts(.sum)
	Set one = {"date": ($ZDate(day, 3)), "dueGroup": (group)}
	Do one.%Set("overdue", day < planning, "boolean"), one.%Set("today", day = planning, "boolean")
	Do one.%Set("orders", counts.orders, "number"), one.%Set("baskets", counts.baskets, "number")
	Do one.%Set("counts", counts)
	Do one.%Set("blockers", ..Blockers(.blockers, .product))
	Do ..WithPart(one, part, $Get(withPart(day)))
	Quit one
}

/// Sets <code>withPart</code> of <var>object</var>: <code>{"orders", "baskets"}</code> of <var>pair</var> (none when it
/// is "") when the request names <var>part</var>, else null.
ClassMethod WithPart(object As %DynamicObject, part As %String, pair As %List) [ Private ]
{
	If part = "" Do object.%Set("withPart", "", "null") Quit
	Do object.%Set("withPart", ..Counts($Select(pair = "": $ListBuild(0, 0), 1: pair)))
}

/// The parts of <var>blockers</var> (<var>blockers(partId)</var> = $ListBuild(orders, baskets)), each with its name,
/// the most orders first, then by part id.
ClassMethod Blockers(ByRef blockers, ByRef product) As %DynamicArray [ Private ]
{
	Kill order
	Set blocker = ""
	For {
		Set blocker = $Order(blockers(blocker), 1, pair) Quit:blocker=""
		Set order(-$List(pair, 1), blocker) = pair
	}
	Set out = [], n = ""
	For {
		Set n = $Order(order(n)) Quit:n=""
		Set blocker = ""
		For {
			Set blocker = $Order(order(n, blocker), 1, pair) Quit:blocker=""
			Set one = {"partId": (blocker), "partName": ($Get(product(" "_blocker), blocker))}
			Do one.%Set("orders", $List(pair, 1), "number"), one.%Set("baskets", $List(pair, 2), "number")
			Do out.%Push(one)
		}
	}
	Quit out
}

/// The grid by store: one item per store with an open order in the plan, the most open orders first and then by
/// name; each with its days inside the window from <var>from</var> to <var>to</var> that hold an order of the store
/// (only those), and the orders it has after the window. Each day gives the store's orders that day, their count by
/// state and the worst of their states (<parameter>WORST</parameter>).
ClassMethod Stores(from As %Integer, to As %Integer, ByRef storeDay, ByRef storeOrders, ByRef customer) As %DynamicArray [ Private ]
{
	Kill order
	Set store = ""
	For {
		Set store = $Order(storeOrders(store), 1, orders) Quit:store=""
		Set order(-orders, $Get(customer(" "_store), store), store) = ""
	}
	Set stores = [], n = ""
	For {
		Set n = $Order(order(n)) Quit:n=""
		Set name = ""
		For {
			Set name = $Order(order(n, name)) Quit:name=""
			Set store = ""
			For {
				Set store = $Order(order(n, name, store)) Quit:store=""
				Set one = {"customerId": (store), "customerName": (name)}
				Do one.%Set("orders", -n, "number")
				Set days = [], day = "", beyond = ""
				Kill later
				For {
					Set day = $Order(storeDay(store, day)) Quit:day=""
					If day > to {
						Set state = ""
						For {
							Set state = $Order(storeDay(store, day, state), 1, k) Quit:state=""
							Set later(state) = $Get(later(state)) + k
						}
						Continue
					}
					Kill on
					Merge on = storeDay(store, day)
					Do days.%Push(..Cell(.on, "date", $ZDate(day, 3)))
				}
				Do one.%Set("days", days)
				If $Data(later) {
					Do one.%Set("beyond", ..Cell(.later, "from", $ZDate(to + 1, 3)))
				} Else {
					Do one.%Set("beyond", "", "null")
				}
				Do stores.%Push(one)
			}
		}
	}
	Quit stores
}

/// One cell of the grid by store from <var>on(state)</var> = orders: <var>key</var> set to the text <var>value</var>,
/// then <code>orders</code>, <code>worstState</code> and <code>counts</code>, the orders in each of the four states.
ClassMethod Cell(ByRef on, key As %String, value As %String) As %DynamicObject [ Private ]
{
	Set cell = {}, total = 0, worst = "", counts = {}
	Do cell.%Set(key, value)
	For s = 1:1:$Length(..#STATES, ",") {
		Set state = $Piece(..#STATES, ",", s)
		Do counts.%Set(state, +$Get(on(state)), "number")
		Set total = total + $Get(on(state))
	}
	For s = 1:1:$Length(..#WORST, ",") {
		Set state = $Piece(..#WORST, ",", s)
		If $Get(on(state)) > 0 Set worst = state Quit
	}
	Do cell.%Set("orders", total, "number")
	Do cell.%Set("worstState", worst)
	Do cell.%Set("counts", counts)
	Quit cell
}

/// The undelivered shipments: every supply shipment the data marks <code>Shipped</code> that has no receipt in
/// generation <var>generation</var> of the workspace, as the engine counts them inbound, by the day they are
/// expected (the expected date, else the promised one) and then by id. Each gives its supplier, its dates, whether
/// each date has passed the planning date <var>planning</var> without a receipt (<code>overdue</code> follows the
/// workspace's overdue basis, as the shortage view's shipments do), its lines one per part with the packs shipped, and
/// whether it carries a part with an open shortage, and <var>part</var> when the request names one.
/// <code>beforeWindow</code> marks a shipment whose day is before <var>from</var>, the window's first day, so it is
/// drawn there as an earlier one and never moves the window. Sets <var>carrying</var> to the shipments and packs of
/// <var>part</var>.
ClassMethod Shipments(workspaceId As %String, generation As %Integer, planning As %Integer, from As %Integer, part As %String, ByRef shortage, ByRef supplier, ByRef product, Output carrying) As %DynamicArray [ Private ]
{
	Kill carrying, received, lines, sorted
	Set basis = ..Value("SELECT overdueBasis FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	Set rs = ..Rows("SELECT DISTINCT %EXACT(shipmentId) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ?", workspaceId, generation)
	While rs.%Next() { Set received(" "_rs.%GetData(1)) = "" }
	Do ..Ended(rs)
	Set rs = ..Rows("SELECT l.supplyShipmentId, l.productId, l.quantityShipped FROM SC_Data.SupplyShipmentLine l JOIN SC_Data.SupplyShipment s ON s.uid = l.supplyShipmentId WHERE s.status = ?", ..#SHIPPED)
	While rs.%Next() {
		Set shipment = rs.%GetData(1), id = rs.%GetData(2)
		If (shipment = "") || (id = "") Continue
		Set lines(" "_shipment, id) = $Get(lines(" "_shipment, id)) + rs.%GetData(3)
	}
	Do ..Ended(rs)
	Set rs = ..Rows("SELECT uid, supplierId, estimatedTimeOfArrival, committedTimeOfArrival, requestedTimeOfArrival FROM SC_Data.SupplyShipment WHERE status = ?", ..#SHIPPED)
	While rs.%Next() {
		Set shipment = rs.%GetData(1)
		If (shipment = "") || $Data(received(" "_shipment)) Continue
		Set eta = rs.%GetData(3), committed = rs.%GetData(4)
		Set day = $Extract($Select(eta '= "": eta, 1: committed), 1, 10)
		Set sorted($Select(day = "": "~", 1: day), shipment) = $ListBuild(rs.%GetData(2), eta, committed, rs.%GetData(5))
	}
	Do ..Ended(rs)
	Set out = [], day = ""
	For {
		Set day = $Order(sorted(day)) Quit:day=""
		Set shipment = ""
		For {
			Set shipment = $Order(sorted(day, shipment), 1, row) Quit:shipment=""
			Set supplierId = $List(row, 1), eta = $List(row, 2), committed = $List(row, 3)
			Set one = {"shipmentId": (shipment), "supplierId": (supplierId), "supplierName": ($Get(supplier(" "_supplierId), supplierId))}
			Do one.%Set("day", $Select(day = "~": "", 1: day), $Select(day = "~": "null", 1: "string"))
			Set internal = $Select(day = "~": "", 1: $ZDateH(day, 3, , , , , , , ""))
			Do one.%Set("beforeWindow", (internal '= "") && (internal < from), "boolean")
			Do ..Put(one, "eta", ##class(Contrast.Evidence).Supplied(eta))
			Do ..Put(one, "committed", ##class(Contrast.Evidence).Supplied(committed))
			Do ..Put(one, "requested", ##class(Contrast.Evidence).Supplied($List(row, 4)))
			// A date has passed when its day is before the planning date, as the engine reads it.
			Set etaDay = $ZDateH($Extract(eta, 1, 10), 3, , , , , , , ""), committedDay = $ZDateH($Extract(committed, 1, 10), 3, , , , , , , "")
			Set pastEta = (etaDay '= "") && (etaDay < planning)
			Set pastCommitted = (committedDay '= "") && (committedDay < planning)
			Do one.%Set("pastEta", pastEta, "boolean"), one.%Set("pastCommitted", pastCommitted, "boolean")
			Do one.%Set("overdue", $Select(basis = "past_eta": pastEta, 1: pastCommitted), "boolean")
			Set items = [], packs = 0, short = 0, has = 0, id = ""
			For {
				Set id = $Order(lines(" "_shipment, id), 1, quantity) Quit:id=""
				Set line = {"partId": (id), "partName": ($Get(product(" "_id), id))}
				Do line.%Set("quantity", +quantity, "number")
				Do line.%Set("shortPart", ''$Data(shortage(id)), "boolean")
				Do items.%Push(line)
				Set packs = packs + quantity
				If $Data(shortage(id)) Set short = 1
				If id = part Set has = 1, carrying("packs") = $Get(carrying("packs")) + quantity
			}
			Do one.%Set("lines", items)
			Do one.%Set("packs", packs, "number")
			Do one.%Set("carriesShortPart", short, "boolean")
			If part = "" {
				Do one.%Set("carriesPart", "", "null")
			} Else {
				Do one.%Set("carriesPart", has, "boolean")
				If has Set carrying("shipments") = $Get(carrying("shipments")) + 1
			}
			Do out.%Push(one)
		}
	}
	Quit out
}

/// The parts with a shortage episode that is not resolved in the workspace's generation, as
/// <var>shortage(partId)</var>.
ClassMethod OpenShortages(workspaceId As %String, generation As %Integer, Output shortage) [ Private ]
{
	Kill shortage
	Set rs = ..Rows("SELECT partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state <> 'resolved'", workspaceId, generation)
	While rs.%Next() { Set shortage(rs.partId) = "" }
	Do ..Ended(rs)
}

/// Whether the plan row's blockers <var>text</var> (a JSON array) hold a blocker of part <var>partId</var>.
ClassMethod Blocks(text As %String, partId As %String) As %Boolean [ Private ]
{
	If text '[ partId Quit 0
	Set found = 0, iter = ##class(%DynamicArray).%FromJSON(text).%GetIterator()
	While iter.%GetNext(.key, .blocker) {
		If blocker.partId = partId Set found = 1 Quit
	}
	Quit found
}

/// <code>{"orders", "baskets", "ready", "short", "no_lasting_stock", "released"}</code> from
/// <var>sum(state)</var> = $ListBuild(orders, baskets): the totals, then each state's counts.
ClassMethod StateCounts(ByRef sum) As %DynamicObject [ Private ]
{
	Set counts = {}, total = $ListBuild(0, 0)
	For s = 1:1:$Length(..#STATES, ",") Set total = ..Plus(total, $Get(sum($Piece(..#STATES, ",", s)), $ListBuild(0, 0)))
	Do counts.%Set("orders", $List(total, 1), "number"), counts.%Set("baskets", $List(total, 2), "number")
	For s = 1:1:$Length(..#STATES, ",") {
		Set state = $Piece(..#STATES, ",", s)
		Do counts.%Set(state, ..Counts($Get(sum(state), $ListBuild(0, 0))))
	}
	Quit counts
}

/// One order of <var>baskets</var> baskets added to the pair <var>pair</var> = $ListBuild(orders, baskets).
ClassMethod Add(pair As %List, baskets As %Integer) As %List [ Private ]
{
	Quit $ListBuild($List(pair, 1) + 1, $List(pair, 2) + baskets)
}

/// The sum of two pairs $ListBuild(orders, baskets).
ClassMethod Plus(a As %List, b As %List) As %List [ Private ]
{
	Quit $ListBuild($List(a, 1) + $List(b, 1), $List(a, 2) + $List(b, 2))
}

/// A pair $ListBuild(orders, baskets) as <code>{"orders", "baskets"}</code>.
ClassMethod Counts(pair As %List) As %DynamicObject [ Private ]
{
	Set counts = {}
	Do counts.%Set("orders", $List(pair, 1), "number"), counts.%Set("baskets", $List(pair, 2), "number")
	Quit counts
}

/// Sets <var>key</var> of <var>object</var> to the text <var>value</var>, or to null when it is "".
ClassMethod Put(object As %DynamicObject, key As %String, value As %String) [ Private ]
{
	If value = "" {
		Do object.%Set(key, "", "null")
	} Else {
		Do object.%Set(key, value)
	}
}

/// The names of the product's records in <var>table</var>, as <var>name(" "_uid)</var>.
ClassMethod Names(table As %String, Output name) [ Private ]
{
	Kill name
	Set rs = ..Rows("SELECT uid, name FROM "_table)
	While rs.%Next() {
		If rs.uid '= "" Set name(" "_rs.uid) = rs.name
	}
	Do ..Ended(rs)
}

/// Writes the answer with <code>private, no-cache</code> and the board's tag of the whole body, or <code>304</code>
/// with no body when the request's <code>If-None-Match</code> names that tag.
ClassMethod Respond(answer As %DynamicObject) As %Status [ Private ]
{
	Set sc = $$$OK, json = "", tag = ""
	Try {
		Set json = answer.%ToJSON()
		Set tag = ##class(Contrast.API.Board).Tag(answer.context, json)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "calendar_read_failed", "an answer could not be written: "_ex.Name)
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

/// Whether the query names parameter <var>name</var>, and its first value in <var>value</var>.
ClassMethod Given(name As %String, Output value As %String) As %Boolean [ Private ]
{
	Set value = ""
	If '$Data(%request.Data(name, 1)) Quit 0
	Set value = %request.Data(name, 1)
	Quit 1
}

/// Answers <code>400 bad_request</code> naming parameter <var>field</var>, with <var>message</var>, and returns 0.
ClassMethod Refuse(field As %String, reason As %String, message As %String) As %Boolean [ Private ]
{
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (field), "reason": (reason)}, message)
	Quit 0
}

/// The first column of the first row of <var>sql</var> with <var>args</var>, or "".
ClassMethod Value(sql As %String, args...) As %String [ Private ]
{
	Set rs = ..Rows(sql, args...)
	Set value = $Select(rs.%Next(): rs.%GetData(1), 1: "")
	Do ..Ended(rs)
	Quit value
}

/// A prepared statement executed with <var>args</var>. Throws a <code>server_error</code> status when it fails; the
/// log gets the SQLCODE and the statement's text, which holds no value (they are passed as arguments).
ClassMethod Rows(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
	Set statement = ##class(%SQL.Statement).%New()
	Set sc = statement.%Prepare(sql)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "calendar_read_failed", "a statement did not prepare: "_$Extract($SYSTEM.Status.GetErrorText(sc), 1, 300))
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a calendar statement did not prepare"))
	}
	Set rs = statement.%Execute(args...)
	If rs.%SQLCODE < 0 {
		Do ##class(Contrast.Log).Write("error", "calendar_read_failed", "a statement failed: SQLCODE "_rs.%SQLCODE_" in "_$Extract(sql, 1, 200))
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a calendar statement failed"))
	}
	Quit rs
}

/// Throws a <code>server_error</code> status when the fetch loop over <var>rs</var> ended on an error.
ClassMethod Ended(rs As %SQL.StatementResult) [ Private ]
{
	If rs.%SQLCODE < 0 {
		Do ##class(Contrast.Log).Write("error", "calendar_read_failed", "a fetch failed: SQLCODE "_rs.%SQLCODE)
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a calendar fetch failed"))
	}
}

}
