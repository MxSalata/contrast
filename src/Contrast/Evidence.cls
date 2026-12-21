/// <p><b>In short.</b> Builds what a decision is made on: the shortage decision's bundle, its options and its view, and
/// the answers about one order and one ingredient. Callers enter by <method>ShortageBundle</method>,
/// <method>Options</method>, <method>View</method>, <method>OrderEvidence</method>, <method>PartEvidence</method> and
/// <method>Receipts</method>. It never answers from an earlier plan: every read is built again from the current
/// one.</p>
/// Evidence: what a decision is made on, read from the engine's bundle, the current plan and our rows.
/// <p>It holds the shortage decision's evidence (the bundle for one episode, its options, and the evidence of the
/// shortage view), and the answers about one order and one part. Every read is built again from the current plan, so it
/// never goes stale after the evidence moves on.</p>
Class Contrast.Evidence [ Abstract ]
{

/// The option ids of a shortage decision, in table order; the letter of each is its place in the list.
Parameter OPTIONS = "ask_dock,chase_supplier,hold_review";

/// Blocker causes that make a part short; a blocker of any other cause does not count as a shortage.
Parameter SHORTAGECAUSES = ",no_free_stock,taken_by_earlier_orders,";

/// The due groups in the order the page shows them.
Parameter DUEGROUPS = "overdue,today,next_7_days,later";

/// How many blocked orders of each due group the shortage view lists.
Parameter ROWSPERGROUP = 20;

/// The most orders an <code>OrderList</code> lists; <code>more</code> counts the rest.
Parameter LISTED = 50;

/// The shortage decision bundle of one episode: the context <code>{episodeId, episodeState}</code> from the episode's
/// row, then the engine's bundle for its part. A refusal or a fault of the engine comes back as the status, and
/// <var>bundle</var> is then "". Called under the publication's lock from the shortage step, and with no lock held
/// from the analysis callbacks and the shortage view (the engine wrapper takes the lock for its reads). With
/// <var>computeEffects</var> 0 it computes no effect when the cache lacks one, and <var>pending</var> is then 1 (see
/// <method>Bundle</method> of <class>Contrast.Engine</class>).
ClassMethod ShortageBundle(workspaceId As %String, generation As %Integer, episodeId As %String, Output bundle As %DynamicObject, computeEffects As %Boolean = 1, Output pending As %Boolean) As %Status
{
	Set bundle = "", sc = $$$OK, pending = 0
	Try {
		Set episode = ##class(Contrast.Data.ShortageEpisode).KeyIdxOpen(workspaceId, episodeId)
		If '$IsObject(episode) || (episode.generation '= generation) {
			$$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no shortage "_episodeId_" in this workspace generation"))
		}
		Set context = {"episodeId": (episode.id), "episodeState": (episode.state)}
		Set bundle = ##class(Contrast.Engine).Bundle(workspaceId, generation, "shortage_decision", episode.partId, context, computeEffects, .pending)
	} Catch ex {
		Set sc = ex.AsStatus(), bundle = ""
	}
	Quit sc
}

/// The options of a shortage bundle, from its <code>option</code> facts: <var>legalOptions</var> the letters of the
/// legal options in table order, comma separated; <var>rulesPick</var> the rules' pick (the first legal option) and
/// <var>rulesPickShipmentId</var> the shipment it names ("" for none); <var>options</var> the API's
/// <code>Option</code> objects in letter order.
ClassMethod Options(bundle As %DynamicObject, Output legalOptions As %String, Output rulesPick As %String, Output rulesPickShipmentId As %String, Output options As %DynamicArray) As %Status
{
	Set legalOptions = "", rulesPick = "", rulesPickShipmentId = "", options = []
	If '$IsObject(bundle) Quit ##class(Contrast.Engine).Error("server_error", , "no bundle to read the options from")
	Set facts = ..Facts(bundle), records = []
	For i = 1:1:$Length(..#OPTIONS, ",") {
		Set fact = facts.%Get("option:"_$Piece(..#OPTIONS, ",", i))
		If $IsObject(fact) Do records.%Push(fact)
	}
	Quit ..OptionsOf(records, .legalOptions, .rulesPick, .rulesPickShipmentId, .options)
}

/// The options of a shortage from the engine's option records (<code>{optionId, letter, legal, shipmentId}</code>, as
/// a bundle's option facts carry them, or as <method>ShortageOptions</method> of <class>Contrast.Engine</class> gives
/// them), with the outputs of <method>Options</method>.
ClassMethod OptionsOf(records As %DynamicArray, Output legalOptions As %String, Output rulesPick As %String, Output rulesPickShipmentId As %String, Output options As %DynamicArray) As %Status
{
	Set legalOptions = "", rulesPick = "", rulesPickShipmentId = "", options = []
	If '$IsObject(records) Quit ##class(Contrast.Engine).Error("server_error", , "no option records to read")
	Set iter = records.%GetIterator()
	While iter.%GetNext(, .record) {
		If $IsObject(record) && (record.optionId '= "") Set byId(record.optionId) = record
	}
	For i = 1:1:$Length(..#OPTIONS, ",") {
		Set optionId = $Piece(..#OPTIONS, ",", i)
		Set fact = $Get(byId(optionId))
		If '$IsObject(fact) Quit
		Set legal = ''fact.legal, shipmentId = fact.shipmentId
		If legal Set legalOptions = legalOptions_$Select(legalOptions = "": "", 1: ",")_fact.letter
		If legal && (rulesPick = "") Set rulesPick = optionId, rulesPickShipmentId = shipmentId
		Do options.%Push(..Option(optionId, fact.letter, legal, shipmentId))
	}
	If options.%Size() '= $Length(..#OPTIONS, ",") Quit ##class(Contrast.Engine).Error("server_error", , "an option of the shortage is missing")
	If rulesPick = "" Quit ##class(Contrast.Engine).Error("server_error", , "the shortage has no legal option")
	Quit $$$OK
}

/// The API's <code>Option</code> object: the description of the option is its sentence, the same in every workspace.
/// Its <code>effect</code> is null here; the shortage's own answer gives it for an option that names a shipment
/// (<method>OptionEffects</method>).
ClassMethod Option(optionId As %String, letter As %String, legal As %Boolean, shipmentId As %String) As %DynamicObject
{
	Set option = {"optionId": (optionId), "letter": (letter)}
	Do option.%Set("legal", legal, "boolean")
	Do option.%Set("sentence", ..Description(optionId))
	If shipmentId = "" {
		Do option.%Set("shipmentId", "", "null")
	} Else {
		Do option.%Set("shipmentId", shipmentId)
	}
	Set factIds = []
	If shipmentId '= "" Do factIds.%Push("shipment:"_shipmentId)
	Do factIds.%Push("option:"_optionId)
	Do option.%Set("factIds", factIds)
	Do option.%Set("effect", "", "null")
	Quit option
}

/// Gives each option of <var>options</var> (the API's <code>Option</code> objects) that names a shipment the effect
/// of receiving that shipment, from <var>inbound</var> (the shortage answer's <code>InboundView</code> items): its
/// <code>whatItFrees</code> without the list of the orders it costs. An option whose shipment is not among them, and
/// one that names none, keeps <code>effect</code> null.
ClassMethod OptionEffects(options As %DynamicArray, inbound As %DynamicArray)
{
	If '$IsObject(options) || '$IsObject(inbound) Quit
	Set iter = inbound.%GetIterator()
	While iter.%GetNext(, .view) {
		If $IsObject(view) && $IsObject(view.whatItFrees) Set byShipment(" "_view.shipmentId) = view.whatItFrees
	}
	Set iter = options.%GetIterator()
	While iter.%GetNext(, .option) {
		Continue:'$IsObject(option)
		Set frees = $Select(option.shipmentId '= "": $Get(byShipment(" "_option.shipmentId)), 1: "")
		If '$IsObject(frees) {
			Do option.%Set("effect", "", "null")
			Continue
		}
		Set effect = {}, keys = frees.%GetIterator()
		While keys.%GetNext(.key, .value) {
			Continue:key="lostOrders"
			Set type = frees.%GetTypeOf(key)
			If $ListFind($ListBuild("null", "boolean", "number", "string"), type) {
				Do effect.%Set(key, value, type)
			} Else {
				Do effect.%Set(key, ##class(%DynamicAbstractObject).%FromJSON(value.%ToJSON()))
			}
		}
		Do option.%Set("effect", effect)
	}
}

/// What each option of a shortage decision means, in plain words.
ClassMethod Description(optionId As %String) As %String
{
	Quit $Case(optionId,
		"ask_dock": "Ask the dock whether a shipment of the part has arrived. Asking commits to nothing; receiving it is a separate step.",
		"chase_supplier": "Ask the supplier for a firm date for a shipment of the part.",
		"hold_review": "Hold the blocked orders until the next day's review.",
		: "")
}

/// The letter of an option id ("" for an id that is no shortage option), and the reverse.
ClassMethod Letter(optionId As %String) As %String
{
	Quit $Case(optionId, "ask_dock": "A", "chase_supplier": "B", "hold_review": "C", : "")
}

ClassMethod OptionOfLetter(letter As %String) As %String
{
	Quit $Case(letter, "A": "ask_dock", "B": "chase_supplier", "C": "hold_review", : "")
}

/// The options of a decision issue row as the API gives them, built from the row's own columns, so a list of
/// shortages runs no engine: the letters of <var>legalOptions</var> are legal, and the rules' pick names
/// <var>rulesPickShipmentId</var>. The option to chase the supplier, when it is not the pick, names
/// <var>chaseShipmentId</var>: with the dock asked about the shipment whose receipt harms no order, the two options
/// name different shipments, and with "" (the row does not hold it yet) the option names none.
ClassMethod RowOptions(legalOptions As %String, rulesPickShipmentId As %String, chaseShipmentId As %String = "") As %DynamicArray
{
	Set options = [], picked = 0
	For i = 1:1:$Length(..#OPTIONS, ",") {
		Set optionId = $Piece(..#OPTIONS, ",", i), letter = ..Letter(optionId)
		Set legal = (","_legalOptions_",") [ (","_letter_",")
		Set shipmentId = $Select(legal && (optionId '= "hold_review"): rulesPickShipmentId, 1: "")
		// The first legal option is the rules' pick; the supplier is chased about a shipment of its own.
		If legal && picked && (optionId = "chase_supplier") Set shipmentId = chaseShipmentId
		If legal Set picked = 1
		Do options.%Push(..Option(optionId, letter, legal, shipmentId))
	}
	Quit options
}

/// The shipment that option <var>optionId</var> of the decision issue <var>row</var> names, for an option the row
/// holds legal; "" for holding the orders and for an id that is no shortage option. It is the row's own column for
/// the rules' pick, and for the other option that asks about a shipment the one its option fact names in the evidence
/// the row's proposal was made on (the bundle kept with its AI record). Before that record is written, and for a
/// record whose bundle holds no such fact, the row does not hold that option's shipment, and the answer is "": the
/// shortage's own answer then names it from its evidence (<method>NameFromEvidence</method>).
ClassMethod RowShipment(row As Contrast.Data.DecisionIssue, optionId As %String) As %String
{
	If '$IsObject(row) || (optionId = "hold_review") || (..Letter(optionId) = "") Quit ""
	If optionId = row.rulesPick Quit row.rulesPickShipmentId
	Set shipmentId = ""
	If row.aiRecordId = "" Quit shipmentId
	Try {
		Set record = ##class(Contrast.Data.AiRecord).KeyIdxOpen(row.workspaceId, row.aiRecordId)
		If $IsObject(record) {
			Set bundle = ##class(%DynamicAbstractObject).%FromJSON(record.bundle)
			Set iter = bundle.facts.%GetIterator()
			While iter.%GetNext(, .fact) {
				If fact.factId = ("option:"_optionId) {
					If ''fact.legal Set shipmentId = fact.shipmentId
					Quit
				}
			}
		}
	} Catch {
		Set shipmentId = ""
	}
	Quit shipmentId
}

/// Gives each legal option of <var>options</var> (a row's options, <method>RowOptions</method>) that asks about a
/// shipment and names none yet the shipment the same option names in <var>evidenceOptions</var>, the options of the
/// shortage's evidence (<method>View</method>): between the raise and the proposal's record a row holds the pick's
/// shipment alone, and the cards still name the shipment each option is about.
ClassMethod NameFromEvidence(options As %DynamicArray, evidenceOptions As %DynamicArray)
{
	If '$IsObject(options) || '$IsObject(evidenceOptions) Quit
	Set iter = evidenceOptions.%GetIterator()
	While iter.%GetNext(, .known) {
		If $IsObject(known) && ''known.legal && (known.shipmentId '= "") Set named(known.optionId) = known.shipmentId
	}
	For i = 0:1:options.%Size() - 1 {
		Set option = options.%Get(i)
		If '$IsObject(option) || (option.optionId = "hold_review") || '$Data(named(option.optionId)) Continue
		If ''option.legal && (option.shipmentId = "") Do options.%Set(i, ..Option(option.optionId, option.letter, 1, named(option.optionId)))
	}
}

/// The shortage view's <code>evidence</code> for one episode, built from the bundle, the current plan's rows, the
/// episode's decision issue row (its legal options, the rules' pick) and the proposal of its AI record (null before the
/// analysis made one). Each undelivered shipment's <code>whatItFrees</code> also lists the orders its effect costs
/// (<method>LostOrders</method>), and <code>receipts</code> holds this generation's receipts with a line of the part
/// (<method>Receipts</method>). It writes nothing but the engine's effect cache.
/// <p>It never waits for the effects a recorded receipt leaves to its job: while that job still has the part to do
/// (<method>EffectsDue</method> of <class>Contrast.Release</class>) and the cache lacks an effect of the part's
/// shipments, the bundle is made with no effect computed, and every <code>whatItFrees</code> says
/// <code>calculating</code> true, its counts, <code>lostByPart</code> and <code>lostOrders</code> null. Once the job
/// has stored them, the same read gives every figure. <code>calculating</code> is false on every other answer. The
/// <code>bundleHash</code> of such a read is that of the bundle with no effect computed, so the read a moment later
/// gives another hash with nothing else changed.</p>
/// <p><var>bundleOptions</var> gives the options of that bundle, each with the shipment it names.</p>
ClassMethod View(workspaceId As %String, generation As %Integer, episodeId As %String, Output evidence As %DynamicObject, Output bundleOptions As %DynamicArray) As %Status
{
	Set evidence = "", bundleOptions = "", sc = $$$OK
	Try {
		Set episode = ##class(Contrast.Data.ShortageEpisode).KeyIdxOpen(workspaceId, episodeId)
		Set due = $IsObject(episode) && ##class(Contrast.Release).EffectsDue(workspaceId, generation, episode.partId)
		$$$ThrowOnError(..ShortageBundle(workspaceId, generation, episodeId, .bundle, 'due, .pending))
		Set facts = ..Facts(bundle)
		$$$ThrowOnError(..Options(bundle, .legalOptions, .rulesPick, , .bundleOptions))
		Set issue = ""
		If episode.lastDecisionIssueId '= "" Set issue = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, episode.lastDecisionIssueId)
		If $IsObject(issue) Set legalOptions = issue.legalOptions, rulesPick = issue.rulesPick

		Set evidence = {}
		Do evidence.%Set("bundleHash", bundle.bundleHash)
		Do evidence.%Set("factCount", bundle.facts.%Size(), "number")
		Do evidence.%Set("blockedOrdersByGroup", ..BlockedRows(workspaceId, generation, episode.partId))
		Do evidence.%Set("lots", ..LotViews(bundle, facts))
		Set inbound = ..InboundViews(bundle, facts)
		Do ..LostOrders(workspaceId, generation, inbound, facts)
		Do ..Calculating(inbound, pending)
		Do evidence.%Set("inbound", inbound)
		Do evidence.%Set("receipts", ..Receipts(workspaceId, generation, episode.partId))
		Set legal = []
		For i = 1:1:$Length(legalOptions, ",") {
			Set optionId = ..OptionOfLetter($Piece(legalOptions, ",", i))
			If optionId '= "" Do legal.%Push(optionId)
		}
		Do evidence.%Set("options", legal)
		Do evidence.%Set("rulesPick", rulesPick)
		Set proposal = ""
		If $IsObject(issue) && (issue.aiRecordId '= "") Set proposal = ##class(Contrast.AI.Proposal).Stored(workspaceId, issue.aiRecordId)
		If $IsObject(proposal) {
			Do evidence.%Set("proposal", proposal)
		} Else {
			Do evidence.%Set("proposal", "", "null")
		}
		Set changed = $IsObject(issue) && (issue.evidenceRevision '= episode.evidenceRevision)
		Do evidence.%Set("evidenceChanged", changed, "boolean")
		Do evidence.%Set("changes", $Select(changed: ..Changes(workspaceId, issue, bundle), 1: []))
	} Catch ex {
		Set sc = ex.AsStatus(), evidence = ""
	}
	Quit sc
}

/// The facts of a bundle, keyed by fact id.
ClassMethod Facts(bundle As %DynamicObject) As %DynamicObject
{
	Set facts = {}
	Set iter = bundle.facts.%GetIterator()
	While iter.%GetNext(, .fact) {
		Do facts.%Set(fact.factId, fact)
	}
	Quit facts
}

/// The current plan's open orders that the part blocks with a shortage cause, by due group, the first
/// <parameter>ROWSPERGROUP</parameter> of each in queue order, each as the API's <code>BoardRow</code>.
ClassMethod BlockedRows(workspaceId As %String, generation As %Integer, partId As %String) As %DynamicObject
{
	Set groups = {}
	For i = 1:1:$Length(..#DUEGROUPS, ",") {
		Do groups.%Set($Piece(..#DUEGROUPS, ",", i), [])
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ? AND generation = ?", workspaceId, generation)
	If 'rs.%Next() Quit groups
	Set planId = rs.%GetData(1)
	Set names = ..Names()
	Set waiting = ..WaitingParts(workspaceId, generation)
	Set sql = "SELECT position, orderId, customerId, remainingBaskets, %ODBCOUT(placedDate), %ODBCOUT(committedShipDate), dueGroup, state, blockers, releaseId, %ODBCOUT(boundaryDate)"
	Set sql = sql_" FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state IN ('short', 'no_lasting_stock') ORDER BY position"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, workspaceId, planId)
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the plan rows were not read: SQLCODE "_rs.%SQLCODE))
	While rs.%Next() {
		Set group = groups.%Get(rs.%GetData(7))
		If '$IsObject(group) || (group.%Size() >= ..#ROWSPERGROUP) Continue
		Set blockers = ##class(%DynamicArray).%FromJSON(rs.%GetData(9))
		Set mine = 0
		Set iter = blockers.%GetIterator()
		While iter.%GetNext(, .blocker) {
			If (blocker.partId = partId) && (..#SHORTAGECAUSES [ (","_blocker.cause_",")) Set mine = 1
		}
		If 'mine Continue
		Do group.%Push(..BoardRow(rs, blockers, names, waiting))
	}
	Quit groups
}

/// One plan row as the API's <code>BoardRow</code>; <var>rs</var> is positioned on the row of <method>BlockedRows</method>.
ClassMethod BoardRow(rs As %SQL.StatementResult, blockers As %DynamicArray, names As %DynamicObject, waiting As %DynamicObject) As %DynamicObject [ Private ]
{
	Set row = {}
	Do row.%Set("position", rs.%GetData(1), "number")
	Do row.%Set("orderId", rs.%GetData(2))
	Do row.%Set("customerId", rs.%GetData(3))
	Set name = names.customers.%Get(rs.%GetData(3))
	Do row.%Set("customerName", $Select(name '= "": name, 1: rs.%GetData(3)))
	Do row.%Set("remainingBaskets", rs.%GetData(4), "number")
	Do row.%Set("placedDate", rs.%GetData(5))
	Do row.%Set("committedShipDate", rs.%GetData(6))
	Do row.%Set("dueGroup", rs.%GetData(7))
	Set state = rs.%GetData(8)
	Do row.%Set("state", state)
	Set primary = blockers.%Get(0)
	If $IsObject(primary) {
		Set blocker = {"partId": (primary.partId)}
		Set partName = names.parts.%Get(primary.partId)
		Do blocker.%Set("partName", $Select(partName '= "": partName, 1: primary.partId))
		Do blocker.%Set("needed", primary.needed, "number"), blocker.%Set("availableAtTurn", primary.availableAtTurn, "number")
		Do blocker.%Set("shortfall", primary.shortfall, "number"), blocker.%Set("cause", primary.cause)
		Do row.%Set("primaryBlocker", blocker)
	} Else {
		Do row.%Set("primaryBlocker", "", "null")
	}
	Do row.%Set("blockerCount", blockers.%Size(), "number")
	If state = "no_lasting_stock" {
		Set next = "wait_for_lasting_stock"
	} Else {
		// A short order waits on a decision while one of its blocker parts has an episode that wants one.
		Set next = "action_outstanding"
		Set iter = blockers.%GetIterator()
		While iter.%GetNext(, .blocker) {
			If waiting.%Get(blocker.partId) Set next = "decide_shortage"
		}
	}
	Do row.%Set("nextAction", next)
	If rs.%GetData(10) = "" {
		Do row.%Set("releaseId", "", "null")
	} Else {
		Do row.%Set("releaseId", rs.%GetData(10))
	}
	Do row.%Set("packingState", "", "null")
	// The day the order's lots must last to, as the board's own row gives it.
	Do row.%Set("expiryBoundary", rs.%GetData(11))
	Quit row
}

/// The parts whose open episode wants a decision, as <code>{partId: true}</code>.
ClassMethod WaitingParts(workspaceId As %String, generation As %Integer) As %DynamicObject [ Private ]
{
	Set parts = {}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state = 'decision_required'", workspaceId, generation)
	While rs.%Next() {
		Do parts.%Set(rs.%GetData(1), 1, "boolean")
	}
	Quit parts
}

/// The display names of customers and parts, as <code>{customers: {id: name}, parts: {id: name}}</code>.
ClassMethod Names() As %DynamicObject
{
	Set customers = {}, parts = {}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, name FROM SC_Data.Customer")
	While rs.%Next() {
		If (rs.%GetData(1) '= "") && (rs.%GetData(2) '= "") Do customers.%Set(rs.%GetData(1), rs.%GetData(2))
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, name FROM SC_Data.Product WHERE type = 'Part'")
	While rs.%Next() {
		If (rs.%GetData(1) '= "") && (rs.%GetData(2) '= "") Do parts.%Set(rs.%GetData(1), rs.%GetData(2))
	}
	Quit {"customers": (customers), "parts": (parts)}
}

/// The lots of the bundle as the API's <code>LotView</code>, in the bundle's order (first to expire). A lot's status
/// comes from its stock band and its free quantity; this view picks nothing, so <code>pickedQuantity</code> is null.
ClassMethod LotViews(bundle As %DynamicObject, facts As %DynamicObject) As %DynamicArray [ Private ]
{
	Set lots = []
	Set iter = bundle.sections.lots.%GetIterator()
	While iter.%GetNext(, .factId) {
		Set fact = facts.%Get(factId)
		If '$IsObject(fact) || (fact.type '= "lot") Continue
		Set lot = {"lotId": (fact.lotId), "partId": (fact.partId)}
		If fact.expiry = "" {
			Do lot.%Set("expiry", "", "null")
		} Else {
			Do lot.%Set("expiry", ..Supplied(fact.expiry))
		}
		Do lot.%Set("quantity", fact.quantity, "number"), lot.%Set("freeQuantity", fact.freeQuantity, "number")
		Do lot.%Set("lotKind", fact.lotKind)
		Do lot.%Set("simulated", ''fact.simulated, "boolean")
		Set status = $Case(fact.band, "expired": "expired", "no_expiry": "no_expiry", "inside_window": "shelf_life_too_short", : "candidate")
		If status = "candidate" {
			If fact.quantity = 0 {
				Set status = "empty"
			} ElseIf fact.freeQuantity = 0 {
				Set status = "fully_reserved"
			}
		}
		Do lot.%Set("status", status)
		Do lot.%Set("pickedQuantity", "", "null")
		Do lots.%Push(lot)
	}
	Quit lots
}

/// The undelivered shipments of the bundle as the API's <code>InboundView</code>, in the order of the order and part
/// answers: past their promised date first, then past their expected date, then by expected date (one with no
/// expected date before those with one), then by shipment id. Each carries what a verified receipt of it would free
/// and cost, what the orders it costs become short of with each ingredient's name from the product's records (null
/// where the effect was not calculated), and its supplier's record. It is <method>Inbound</method> with the product's
/// names alone.
ClassMethod InboundViews(bundle As %DynamicObject, facts As %DynamicObject) As %DynamicArray
{
	Do ..ProductNames(, .product)
	Quit ..Inbound(bundle, facts, .names, .product)
}

ClassMethod InboundView(fact As %DynamicObject, facts As %DynamicObject) As %DynamicObject [ Private ]
{
	Set supplierName = $Select(fact.name '= "": fact.name, 1: fact.supplierId)
	Set view = {"shipmentId": (fact.shipmentId), "supplierId": (fact.supplierId), "supplierName": (supplierName), "status": "Shipped"}
	Do view.%Set("shipDate", ..Supplied(fact.shipDate)), view.%Set("eta", ..Supplied(fact.eta))
	Do view.%Set("requested", ..Supplied(fact.requestedDelivery)), view.%Set("committed", ..Supplied(fact.committedDelivery))
	Set lines = []
	Kill orders
	Set iter = fact.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		Set one = {"partId": (line.partId)}
		Do one.%Set("quantity", line.quantity, "number")
		Set order = ..PurchaseOrder(fact.shipmentId, line.partId, line.quantity, .orders)
		If order = "" { Do one.%Set("purchaseOrderId", "", "null") } Else { Do one.%Set("purchaseOrderId", order) }
		Do lines.%Push(one)
	}
	Do view.%Set("lines", lines)
	Do view.%Set("pastCommitted", ''fact.pastCommitted, "boolean"), view.%Set("pastEta", ''fact.pastEta, "boolean")
	Do view.%Set("overdue", ''fact.overdue, "boolean")
	Do view.%Set("label", "expected_not_stock")
	Set effect = facts.%Get("effect:"_fact.shipmentId)
	Set frees = {}
	Do frees.%Set("computed", $IsObject(effect) && effect.computed, "boolean")
	For key = "ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets" {
		If $IsObject(effect) && effect.computed && (effect.%Get(key) '= "") {
			Do frees.%Set(key, effect.%Get(key), "number")
		} Else {
			Do frees.%Set(key, "", "null")
		}
	}
	// Of the orders gained, those due now: overdue or due today, as the board's due-now count takes them.
	If $IsObject(effect) && effect.computed && $IsObject(effect.gainedByDueGroup) {
		Do frees.%Set("gainedDueNow", effect.gainedByDueGroup.overdue + effect.gainedByDueGroup.today, "number")
	} Else {
		Do frees.%Set("gainedDueNow", "", "null")
	}
	Do frees.%Set("basis", "verified_receipt_with_expiry")
	Do view.%Set("whatItFrees", frees)
	Set requested = facts.%Get("supplier:"_fact.supplierId_"/requested")
	Set committed = facts.%Get("supplier:"_fact.supplierId_"/committed")
	Set record = {"supplierId": (fact.supplierId), "supplierName": (supplierName)}
	Set delivered = $Select($IsObject(committed): +committed.delivered, 1: 0)
	Do record.%Set("delivered", delivered, "number")
	Do record.%Set("onTimeRequested", ..Percent($Select($IsObject(requested): +requested.onTime, 1: 0), delivered))
	Do record.%Set("onTimeCommitted", ..Percent($Select($IsObject(committed): +committed.onTime, 1: 0), delivered))
	Set range = []
	If $IsObject(committed) && (committed.firstDelivery '= "") {
		Do range.%Push($Extract(committed.firstDelivery, 1, 10)), range.%Push($Extract(committed.lastDelivery, 1, 10))
	} Else {
		Do range.%Push("", "null"), range.%Push("", "null")
	}
	Do record.%Set("dateRange", range)
	Do record.%Set("rule", "same_day_on_time")
	Do view.%Set("supplierRecord", record)
	Do view.%Set("factId", fact.factId)
	Quit view
}

/// The API's <code>Percent</code>: tenths of a per cent rounded half up, in whole numbers; null tenths when
/// <var>denominator</var> is 0.
ClassMethod Percent(numerator As %Integer, denominator As %Integer) As %DynamicObject
{
	Set percent = {}
	Do percent.%Set("numerator", numerator, "number"), percent.%Set("denominator", denominator, "number")
	If denominator = 0 {
		Do percent.%Set("tenths", "", "null")
	} Else {
		Do percent.%Set("tenths", (2000 * numerator + denominator) \ (2 * denominator), "number")
	}
	Quit percent
}

/// A supplied date-time (<code>YYYY-MM-DD hh:mm:ss</code> or a date) in the API's form <code>YYYY-MM-DDThh:mm:ss</code>.
ClassMethod Supplied(value As %String) As %String
{
	If value = "" Quit ""
	If $Length(value) = 10 Quit value_"T00:00:00"
	Quit $Translate($Extract(value, 1, 19), " ", "T")
}

/// What moved between the evidence a decision issue was raised on and the current bundle: orders added or gone,
/// the units short, undelivered shipments added or gone and receipts, by fact id. Empty when the issue's own bundle is
/// not kept (no AI record yet).
ClassMethod Changes(workspaceId As %String, issue As Contrast.Data.DecisionIssue, bundle As %DynamicObject) As %DynamicArray [ Private ]
{
	Set changes = []
	If issue.aiRecordId = "" Quit changes
	Set record = ##class(Contrast.Data.AiRecord).KeyIdxOpen(workspaceId, issue.aiRecordId)
	If '$IsObject(record) Quit changes
	Set before = ##class(%DynamicObject).%FromJSON(record.bundle)
	Set old = ..Facts(before), new = ..Facts(bundle)
	For type = "order", "shipment", "receipt" {
		Set added = [], gone = []
		Set iter = new.%GetIterator()
		While iter.%GetNext(.factId, .fact) {
			If (fact.type = type) && '$IsObject(old.%Get(factId)) Do added.%Push(factId)
		}
		Set iter = old.%GetIterator()
		While iter.%GetNext(.factId, .fact) {
			If (fact.type = type) && '$IsObject(new.%Get(factId)) Do gone.%Push(factId)
		}
		If added.%Size() Do changes.%Push({"kind": (type_"s_added"), "factIds": (added)})
		If gone.%Size() Do changes.%Push({"kind": (type_"s_gone"), "factIds": (gone)})
	}
	Set was = old.%Get("shortage:"_issue.episodeId), now = new.%Get("shortage:"_issue.episodeId)
	If $IsObject(was) && $IsObject(now) && (was.unitsShort '= now.unitsShort) {
		Set change = {"kind": "units_short", "factIds": [("shortage:"_issue.episodeId)]}
		Do change.%Set("before", was.unitsShort, "number"), change.%Set("after", now.unitsShort, "number")
		Do changes.%Push(change)
	}
	Quit changes
}

/// A date inside a sentence: <code>Wed 9 Dec</code> when it falls in the same Monday-to-Sunday week as the planning
/// date, else <code>Wed 9 Dec 2026</code>. Both are <code>YYYY-MM-DD</code> (a date-time's date is used).
ClassMethod SentenceDate(date As %String, planningDate As %String) As %String
{
	If date = "" Quit ""
	Set day = $ZDateH($Extract(date, 1, 10), 3), plan = $ZDateH($Extract(planningDate, 1, 10), 3)
	// $HOROLOG day 0 was Thursday 31 Dec 1840 and day 4 a Monday, so (day + 3) # 7 is 0 on a Monday.
	Set sameWeek = (day - ((day + 3) # 7)) = (plan - ((plan + 3) # 7))
	Set text = $Piece($ZDate(day, 11), " ")_" "_(+$Piece($ZDate(day, 3), "-", 3))_" "_$Piece(" Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", " ", +$Piece($ZDate(day, 3), "-", 2) + 1)
	If 'sameWeek Set text = text_" "_$Piece($ZDate(day, 3), "-")
	Quit text
}

/// The short name of a part for a sentence: its name without the pack size in brackets, in lower case
/// (<code>Candy Canes (12 ct)</code> gives <code>candy canes</code>).
ClassMethod ShortName(name As %String) As %String
{
	Set short = $ZStrip($Piece(name, "("), "<>W")
	Quit $ZConvert(short, "L")
}

/// A quantity of a part as a sentence first says it, its unit said once, in one of three forms. A name whose
/// brackets give a count (<code>ct</code> or <code>pk</code>) is counted in packs: 440 of
/// <code>Candy Canes (12 ct)</code> gives "440 packs of candy canes" and 1 gives "1 pack of candy canes". A name with
/// no size counts the thing itself, in the plural for more than one: 30 of <code>Shortbread Tin</code> gives
/// "30 shortbread tins" and 1 gives "1 shortbread tin"; a name already plural stays as it is ("4 dark chocolate
/// santas"). Any other name, such as one whose brackets give a weight (<code>Peppermint Bark (8 oz)</code>), is
/// counted in units: "370 units of peppermint bark", "1 unit of peppermint bark".
ClassMethod Quantity(quantity As %Integer, name As %String) As %String
{
	Set short = ..ShortName(name)
	If $Find(name, "(") {
		Set unit = $ZConvert($Piece($ZStrip($Piece($Piece(name, "(", 2), ")"), "<>W"), " ", *), "L")
		If (unit = "ct") || (unit = "pk") Quit quantity_" "_$Select(quantity = 1: "pack", 1: "packs")_" of "_short
		Quit quantity_" "_$Select(quantity = 1: "unit", 1: "units")_" of "_short
	}
	If (quantity = 1) || ($Extract(short, *) = "s") Quit quantity_" "_short
	Set ending = $Select(($Extract(short, *) = "x") || ($Extract(short, *) = "z") || ($Extract(short, *-1, *) = "ch") || ($Extract(short, *-1, *) = "sh"): "es", 1: "s")
	Quit quantity_" "_short_ending
}

/// The whole answer of <code>GET /orders/{orderId}/evidence</code> for one order of the workspace's current plan:
/// its context, its row as the board shows it with the order's own facts, its basket lines, each ingredient at its
/// turn with the lots behind it, its picks, its blockers, the undelivered shipments of its blocker ingredients with
/// what each would free and cost, its shortage episodes and the rules in force. Everything is read from the engine's
/// bundle of the order, the plan's stored rows and the product's names; nothing is worked out again here.
/// <p>An error comes back as the status, with <var>answer</var> "": <code>not_found</code> for an order that is not a
/// row of the current plan, <code>generation_ended</code>, <code>plan_changed</code> (see <method>Settled</method>),
/// <code>workspace_busy</code>, <code>data_error</code> and <code>server_error</code>. It writes nothing but the
/// engine's effect cache.</p>
ClassMethod OrderEvidence(workspaceId As %String, generation As %Integer, orderId As %String, Output answer As %DynamicObject) As %Status
{
	Quit ..Settled("order", workspaceId, generation, orderId, .answer)
}

/// Builds the answer of <var>kind</var> (<code>order</code> or <code>part</code>) for <var>id</var> on the workspace's
/// context, then reads the context again. An answer is given only when the context it was begun on still holds when it
/// is finished, so the plan's rows it read, the engine's bundle, the body's <code>context</code> and the tag made from
/// it all belong to one plan. When the context moved meanwhile (a plan published, the revision moved) the answer is
/// built once more; when it moved again the error is <code>plan_changed</code> with the current plan's id. An error
/// met while the answer is built is given only when the context still holds: one met on a context that moved (an order
/// a new plan no longer holds, say) is the move's, so the answer is built again.
ClassMethod Settled(kind As %String, workspaceId As %String, generation As %Integer, id As %String, Output answer As %DynamicObject) As %Status [ Private ]
{
	Set answer = "", sc = $$$OK
	Try {
		For attempt = 1, 2 {
			Set context = ..Current(workspaceId, generation)
			Set built = "", failed = $$$OK
			Try {
				Set built = $Select(kind = "order": ..OrderAnswer(workspaceId, generation, id, context), 1: ..PartAnswer(workspaceId, generation, id, context))
				Do ..TestMove(workspaceId, kind)
			} Catch inner {
				Set failed = inner.AsStatus()
			}
			If ..Unchanged(workspaceId, context) {
				If $$$ISERR(failed) $$$ThrowStatus(failed)
				Set answer = built
				Quit
			}
		}
		If '$IsObject(answer) {
			Set now = ##class(Contrast.Workspace).Context(workspaceId)
			$$$ThrowStatus(##class(Contrast.Engine).Error("plan_changed", {"currentPlanId": ($Select($IsObject(now): now.planId, 1: ""))}, "the plan changed twice while the answer was built"))
		}
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	Quit sc
}

/// A test's move of the workspace's context while an answer of <var>point</var> (<code>order</code>, <code>part</code>
/// or <code>next_lot</code>) is being built, so that the re-checks of the answers can be tested. Only with
/// <code>CONTRAST_TEST_MODE</code> 1; without test mode no node is read. While
/// <code>^Contrast.TestFailAt("context_moves", point)</code> holds a count above 0, each call moves workspace
/// <var>workspaceId</var> on by one revision (by one generation when the node's <code>"field"</code> is
/// <code>generation</code>) and counts down; the node is removed at 0. When
/// <code>^Contrast.TestFailAt("build_fails", point)</code> is set, the call then removes it and throws
/// <code>not_found</code>, as a build that met an order the plan no longer holds. The test puts the row back.
ClassMethod TestMove(workspaceId As %String, point As %String)
{
	Set on = 0
	Try {
		Set on = (##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1")
	} Catch {
		Set on = 0
	}
	If 'on Quit
	If $Get(^Contrast.TestFailAt("context_moves", point)) > 0 {
		Set column = $Select($Get(^Contrast.TestFailAt("context_moves", point, "field")) = "generation": "generation", 1: "revision")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET "_column_" = "_column_" + 1 WHERE id = ?", workspaceId)
		If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
		If $Increment(^Contrast.TestFailAt("context_moves", point), -1) < 1 Kill ^Contrast.TestFailAt("context_moves", point)
	}
	If $Data(^Contrast.TestFailAt("build_fails", point)) {
		Kill ^Contrast.TestFailAt("build_fails", point)
		$$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "the test fail point build_fails was reached"))
	}
}

/// Whether the workspace's context, read again now, still equals <var>context</var>, the one an answer was begun on.
ClassMethod Unchanged(workspaceId As %String, context As %DynamicObject) As %Boolean
{
	Set now = ##class(Contrast.Workspace).Context(workspaceId)
	Quit $IsObject(now) && (now.%ToJSON() = context.%ToJSON())
}

/// The order answer of <method>OrderEvidence</method> on <var>context</var>; throws its errors as statuses.
ClassMethod OrderAnswer(workspaceId As %String, generation As %Integer, orderId As %String, context As %DynamicObject) As %DynamicObject [ Private ]
{
	Set planId = context.planId
	Set rs = ..Select("SELECT orderId, position, state, dueGroup, customerId, remainingBaskets, %ODBCOUT(placedDate), %ODBCOUT(committedShipDate), %ODBCOUT(boundaryDate), primaryBlockerPartId, blockers, releaseId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND orderId = ?", workspaceId, planId, orderId)
	If 'rs.%Next() $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no open order "_orderId_" in the current plan"))
	Set line = ""
	For i = 1:1:12 Set line = line_$ListBuild(rs.%GetData(i))
	Set releaseId = rs.%GetData(12)
	Do ..ProductNames(.customer, .product)
	Do ..OpenEpisodes(workspaceId, generation, .episode)
	Set task = ""
	If releaseId '= "" {
		Set rs = ..Select("SELECT state FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND generation = ? AND releaseId = ?", workspaceId, generation, releaseId)
		If rs.%Next() Set task(" "_releaseId) = rs.%GetData(1)
	}

	Set bundle = ##class(Contrast.Engine).Bundle(workspaceId, generation, "order", orderId, ..NoEpisode())
	Set facts = ..Facts(bundle)
	Set fact = facts.%Get("order:"_orderId)
	If '$IsObject(fact) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the order's bundle has no order fact"))

	// The row is the board's own, so the panel and the board never say two things about one order.
	Set order = ##class(Contrast.API.Board).Row(line, .episode, .task, .customer, .product)
	Do order.%Set("status", fact.status)
	Do order.%Set("requestedShipDate", $Extract(fact.requestedShipDate, 1, 10))
	Do order.%Set("shipDateForPlanning", $Extract(fact.shipDateForPlanning, 1, 10))
	Do order.%Set("boundary", $Extract(fact.boundary, 1, 10))
	Set value = ..OrderValue(orderId)
	If value = "" { Do order.%Set("value", "", "null") } Else { Do order.%Set("value", value, "string") }
	Do order.%Set("factId", fact.factId)

	Set runOut = ..StoredRunOut(workspaceId, planId)
	Set parts = ..OrderParts(bundle, facts, .product, runOut, .names)
	Set answer = {}
	Do answer.%Set("context", context)
	Do answer.%Set("order", order)
	Do answer.%Set("lines", ..OrderLines(bundle, facts, .product))
	Do answer.%Set("parts", parts)
	Do answer.%Set("picks", ..OrderPicks(bundle, facts))
	Set blockers = []
	Set iter = parts.%GetIterator()
	While iter.%GetNext(.key, .part) {
		If $IsObject(part.blocker) Do blockers.%Push(part.blocker)
	}
	Do answer.%Set("blockers", blockers)
	Set inbound = ..Inbound(bundle, facts, .names, .product)
	Do ..FreesOrder(workspaceId, generation, planId, orderId, inbound)
	Do answer.%Set("inbound", inbound)
	Set shortages = []
	Set iter = blockers.%GetIterator()
	While iter.%GetNext(.key, .blocker) {
		Set one = ..Episode(workspaceId, generation, blocker.partId)
		If $IsObject(one) Do shortages.%Push({"episodeId": (one.episodeId), "partId": (blocker.partId), "state": (one.state)})
	}
	Do answer.%Set("shortages", shortages)
	Do answer.%Set("rulesInForce", ..RulesInForce(facts))
	Do answer.%Set("allOrNothing", 1, "boolean")
	Quit answer
}

/// The whole answer of <code>GET /parts/{partId}</code>: the part, its stock against the planning date, every lot
/// with its status, its open demand, the orders it blocks by due group, its undelivered shipments with what each would
/// free and cost, and its shortage episode. Read from the engine's bundle of the part and the plan's stored rows.
/// <p>An error comes back as the status, with <var>answer</var> "": <code>not_found</code> for an id the plan holds
/// no part of (a basket id among them), <code>generation_ended</code>, <code>plan_changed</code> (see
/// <method>Settled</method>), <code>workspace_busy</code>, <code>data_error</code> and <code>server_error</code>. It
/// writes nothing but the engine's effect cache.</p>
ClassMethod PartEvidence(workspaceId As %String, generation As %Integer, partId As %String, Output answer As %DynamicObject) As %Status
{
	Quit ..Settled("part", workspaceId, generation, partId, .answer)
}

/// The part answer of <method>PartEvidence</method> on <var>context</var>; throws its errors as statuses.
ClassMethod PartAnswer(workspaceId As %String, generation As %Integer, partId As %String, context As %DynamicObject) As %DynamicObject [ Private ]
{
	Set bundle = ##class(Contrast.Engine).Bundle(workspaceId, generation, "part", partId, ..NoEpisode())
	Set facts = ..Facts(bundle)
	Set fact = facts.%Get("part:"_partId)
	If '$IsObject(fact) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the part's bundle has no part fact"))
	Do ..ProductNames(, .product)
	Set name = ..PartName(fact, .product)
	Set names(partId) = name

	Set answer = {}
	Do answer.%Set("context", context)
	Do answer.%Set("part", {"partId": (partId), "name": (name)})
	Set stock = {}
	For key = "onHand", "expired", "insideWindow", "eligible", "lots" Do stock.%Set(key, +fact.stock.%Get(key), "number")
	Do answer.%Set("stock", stock)
	Do answer.%Set("lots", ..LotViews(bundle, facts))
	Set demand = {}
	Do demand.%Set("allOpen", +fact.demandOpen, "number")
	Do demand.%Set("committedOnOrBeforePlanningDate", +fact.demandDueNow, "number")
	Do answer.%Set("demand", demand)
	Set shortage = {}
	For group = "overdue", "today", "next_7_days", "later" {
		Do shortage.%Set(group, +fact.shortageByDueGroup.%Get($Case(group, "next_7_days": "next7Days", : group)), "number")
	}
	Do shortage.%Set("total", +fact.ordersBlockedShortage, "number")
	Do answer.%Set("blockedOrders", {"shortageCause": (shortage), "shelfLife": (..ShelfLifeByGroup(workspaceId, context.planId, partId))})
	Do answer.%Set("inbound", ..Inbound(bundle, facts, .names, .product))
	Set one = ..Episode(workspaceId, generation, partId)
	If $IsObject(one) { Do answer.%Set("episode", one) } Else { Do answer.%Set("episode", "", "null") }
	Quit answer
}

/// The workspace's context, after the checks every evidence answer starts with: a workspace row
/// (<code>not_found</code>) in generation <var>generation</var> (<code>generation_ended</code>).
ClassMethod Current(workspaceId As %String, generation As %Integer) As %DynamicObject [ Private ]
{
	Set context = ##class(Contrast.Workspace).Context(workspaceId)
	If '$IsObject(context) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no workspace "_workspaceId))
	If context.generation '= generation $$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+context.generation)}, "the workspace is in another generation"))
	Quit context
}

/// The context an order's or a part's bundle is asked with: no episode.
ClassMethod NoEpisode() As %DynamicObject [ Private ]
{
	Set context = {}
	Do context.%Set("episodeId", "", "null"), context.%Set("episodeState", "", "null")
	Quit context
}

/// The ingredients of an order's bundle as the answer's <code>parts</code>, in the bundle's order (the blocking
/// ones first, the primary blocker first), each with the lots behind it and, where the plan stored one, where its
/// usable stock runs out in the queue. <var>names(partId)</var> gets each ingredient's name.
ClassMethod OrderParts(bundle As %DynamicObject, facts As %DynamicObject, ByRef product, runOut As %DynamicObject, Output names) As %DynamicArray [ Private ]
{
	Kill names
	// The lots behind each ingredient, first to expire first as the bundle lists them, and why each was passed over.
	Set iter = bundle.sections.lots.%GetIterator()
	While iter.%GetNext(.key, .factId) {
		Set one = facts.%Get(factId)
		If '$IsObject(one) Continue
		If one.type = "lot" {
			Set n = $Get(lots(one.partId)) + 1, lots(one.partId) = n, lots(one.partId, n) = one
		} ElseIf one.type = "skip" {
			Set skip(one.lotId) = one.reason
		}
	}
	Set parts = []
	Set iter = bundle.sections.parts.%GetIterator()
	While iter.%GetNext(.key, .factId) {
		Set fact = facts.%Get(factId)
		If '$IsObject(fact) || (fact.type '= "part") Continue
		Set partId = fact.partId, name = ..PartName(fact, .product), names(partId) = name
		Kill picked, would
		If fact.%GetTypeOf("picks") = "array" {
			Set each = fact.picks.%GetIterator()
			While each.%GetNext(.k, .pick) { Set picked(pick.lotId) = $Get(picked(pick.lotId)) + pick.quantity }
		}
		If fact.%GetTypeOf("wouldPick") = "array" {
			Set each = fact.wouldPick.%GetIterator()
			While each.%GetNext(.k, .pick) { Set would(pick.lotId) = 1 }
		}
		Set part = {"partId": (partId), "partName": (name)}
		Do part.%Set("needed", fact.needed, "number")
		// A released order has no turn: it holds what it needs, so its units at its turn are those it holds.
		Do part.%Set("availableAtTurn", $Select(fact.%GetTypeOf("availableAtTurn") = "number": fact.availableAtTurn, 1: fact.needed), "number")
		Set cause = $Select(fact.%GetTypeOf("cause") = "string": fact.cause, 1: "")
		Do part.%Set("result", $Select(fact.%GetTypeOf("picks") = "array": "picked", cause '= "": "short", 1: "not_attempted"))
		If cause '= "" {
			Set blocker = {"partId": (partId), "partName": (name)}
			Do blocker.%Set("needed", fact.needed, "number"), blocker.%Set("availableAtTurn", fact.availableAtTurn, "number")
			Do blocker.%Set("shortfall", fact.shortfall, "number"), blocker.%Set("cause", cause)
			Do part.%Set("blocker", blocker)
		} Else {
			Do part.%Set("blocker", "", "null")
		}
		Set views = []
		For n = 1:1:$Get(lots(partId)) {
			Set lot = lots(partId, n)
			Set status = $Select($Data(skip(lot.lotId)): skip(lot.lotId), $Data(picked(lot.lotId)): "picked", $Data(would(lot.lotId)): "candidate", 1: ..BandStatus(lot))
			Do views.%Push(..LotView(lot, status, $Get(picked(lot.lotId))))
		}
		Do part.%Set("lots", views)
		Do part.%Set("factId", fact.factId)
		For field = "eligibleFreeAtStart", "takenByEarlierOrders" {
			If fact.%GetTypeOf(field) = "number" { Do part.%Set(field, fact.%Get(field), "number") } Else { Do part.%Set(field, "", "null") }
		}
		Set stored = $Select($IsObject(runOut): runOut.%Get(partId), 1: "")
		If $IsObject(stored) && (stored.%GetTypeOf("runOutPosition") = "number") {
			Do part.%Set("runOutPosition", stored.runOutPosition, "number")
		} Else {
			Do part.%Set("runOutPosition", "", "null")
		}
		Do parts.%Push(part)
	}
	Quit parts
}

/// One lot fact as the API's <code>LotView</code> with <var>status</var>; <var>pickedQuantity</var> is given only for
/// a picked lot.
ClassMethod LotView(fact As %DynamicObject, status As %String, pickedQuantity As %Integer = "") As %DynamicObject [ Private ]
{
	Set lot = {"lotId": (fact.lotId), "partId": (fact.partId)}
	If fact.expiry = "" { Do lot.%Set("expiry", "", "null") } Else { Do lot.%Set("expiry", ..Supplied(fact.expiry)) }
	Do lot.%Set("quantity", fact.quantity, "number"), lot.%Set("freeQuantity", fact.freeQuantity, "number")
	Do lot.%Set("lotKind", fact.lotKind)
	Do lot.%Set("simulated", ''fact.simulated, "boolean")
	Do lot.%Set("status", status)
	If (status = "picked") && (pickedQuantity '= "") {
		Do lot.%Set("pickedQuantity", pickedQuantity, "number")
	} Else {
		Do lot.%Set("pickedQuantity", "", "null")
	}
	Quit lot
}

/// The status of a lot from its stock band and its free quantity alone, for a lot the order's turn says nothing of.
ClassMethod BandStatus(fact As %DynamicObject) As %String [ Private ]
{
	Set status = $Case(fact.band, "expired": "expired", "no_expiry": "no_expiry", "inside_window": "shelf_life_too_short", : "candidate")
	If status '= "candidate" Quit status
	If fact.quantity = 0 Quit "empty"
	If fact.freeQuantity = 0 Quit "fully_reserved"
	Quit status
}

/// The basket lines of an order's bundle, in the bundle's order.
ClassMethod OrderLines(bundle As %DynamicObject, facts As %DynamicObject, ByRef product) As %DynamicArray [ Private ]
{
	Set lines = []
	Set iter = bundle.sections.lines.%GetIterator()
	While iter.%GetNext(.key, .factId) {
		Set fact = facts.%Get(factId)
		If '$IsObject(fact) || (fact.type '= "line") Continue
		Set line = {"lineId": (fact.lineId)}
		Do line.%Set("lineNumber", fact.lineNumber, "number")
		Do line.%Set("basketId", fact.basketId)
		Set name = $Select(fact.name '= "": fact.name, 1: $Get(product(" "_fact.basketId)))
		Do line.%Set("basketName", $Select(name '= "": name, 1: fact.basketId))
		Do line.%Set("ordered", fact.ordered, "number"), line.%Set("shipped", fact.shipped, "number"), line.%Set("remaining", fact.remaining, "number")
		Do line.%Set("factId", fact.factId)
		Do lines.%Push(line)
	}
	Quit lines
}

/// The picks of a ready or released order, ingredient by ingredient in the bundle's order, each with its lot's expiry;
/// empty for any other order.
ClassMethod OrderPicks(bundle As %DynamicObject, facts As %DynamicObject) As %DynamicArray [ Private ]
{
	Set picks = []
	Set iter = bundle.sections.parts.%GetIterator()
	While iter.%GetNext(.key, .factId) {
		Set fact = facts.%Get(factId)
		If '$IsObject(fact) || (fact.%GetTypeOf("picks") '= "array") Continue
		Set each = fact.picks.%GetIterator()
		While each.%GetNext(.k, .one) {
			Set lot = facts.%Get("lot:"_one.lotId)
			Set pick = {"partId": (one.partId), "lotId": (one.lotId)}
			Do pick.%Set("quantity", one.quantity, "number")
			Do pick.%Set("expiry", $Select($IsObject(lot): ..Supplied(lot.expiry), 1: ""))
			Do pick.%Set("lotKind", one.lotKind)
			Do picks.%Push(pick)
		}
	}
	Quit picks
}

/// The undelivered shipments of a bundle as the API's <code>InboundView</code>, past their promised date first, then
/// past their expected date, then by expected date, then by shipment id. Each one's <code>whatItFrees</code> also says
/// what the orders it costs become short of: the engine's own list, each part with its name (from <var>names</var>,
/// the answer's ingredients, else the product's), or null where the effect was not calculated.
ClassMethod Inbound(bundle As %DynamicObject, facts As %DynamicObject, ByRef names, ByRef product) As %DynamicArray [ Private ]
{
	Set iter = bundle.sections.inbound.%GetIterator()
	While iter.%GetNext(.key, .factId) {
		Set fact = facts.%Get(factId)
		If '$IsObject(fact) || (fact.type '= "shipment") Continue
		Set sorted('fact.pastCommitted, 'fact.pastEta, " "_..Supplied(fact.eta), fact.shipmentId) = fact
	}
	Set inbound = []
	Set a = ""
	For {
		Set a = $Order(sorted(a)) Quit:a=""
		Set b = ""
		For {
			Set b = $Order(sorted(a, b)) Quit:b=""
			Set c = ""
			For {
				Set c = $Order(sorted(a, b, c)) Quit:c=""
				Set d = ""
				For {
					Set d = $Order(sorted(a, b, c, d), 1, fact) Quit:d=""
					Set view = ..InboundView(fact, facts)
					Set lost = ..LostByPart(facts.%Get("effect:"_fact.shipmentId), .names, .product)
					If $IsObject(lost) { Do view.whatItFrees.%Set("lostByPart", lost) } Else { Do view.whatItFrees.%Set("lostByPart", "", "null") }
					Do inbound.%Push(view)
				}
			}
		}
	}
	Quit inbound
}

/// What the orders an effect costs become short of, as the engine gives it (<code>partId</code>, <code>orders</code>,
/// <code>baskets</code>, in its own order), each with the part's name. "" (null in the answer) when the effect was
/// not calculated or the bundle holds none.
ClassMethod LostByPart(effect As %DynamicObject, ByRef names, ByRef product) As %DynamicArray [ Private ]
{
	If '$IsObject(effect) || 'effect.computed || (effect.%GetTypeOf("lostByPart") '= "array") Quit ""
	Set out = []
	Set iter = effect.lostByPart.%GetIterator()
	While iter.%GetNext(.key, .entry) {
		Set one = {"partId": (entry.partId)}
		Set name = $Get(names(entry.partId))
		If name = "" Set name = $Get(product(" "_entry.partId))
		If name = "" { Do one.%Set("partName", "", "null") } Else { Do one.%Set("partName", name) }
		Do one.%Set("orders", entry.orders, "number"), one.%Set("baskets", entry.baskets, "number")
		Do out.%Push(one)
	}
	Quit out
}

/// Gives each shipment of <var>inbound</var> (the shortage answer's <code>InboundView</code> items) its
/// <code>whatItFrees.lostOrders</code>: the orders its effect costs, as the API's <code>OrderList</code>, or null when
/// the effect was not calculated. The bundle's effect facts carry only the counts; the lost orders themselves are in
/// the engine's whole answer, which the effect cache keeps for the current plan. When the cache no longer holds it
/// (the plan moved after the bundle was made), the engine is asked for the effect again, which stores it.
ClassMethod LostOrders(workspaceId As %String, generation As %Integer, inbound As %DynamicArray, facts As %DynamicObject)
{
	Set planId = "", named = 0
	Set iter = inbound.%GetIterator()
	While iter.%GetNext(, .view) {
		Set fact = facts.%Get("effect:"_view.shipmentId), list = "", gainedValue = "", lostValue = ""
		If $IsObject(fact) && fact.computed {
			If planId = "" Set planId = ..PlanId(workspaceId, generation)
			If 'named Do ..ProductNames(.customer, .product) Set named = 1
			Set ids = []
			Do ids.%Push(view.shipmentId, "string")
			Set cached = ##class(Contrast.Engine).CachedEffects(workspaceId, generation, planId, ids)
			Set effect = $Select(cached.%Size() > 0: cached.%Get(0), 1: ##class(Contrast.Engine).Effect(workspaceId, generation, view.shipmentId))
			If effect.computed && (effect.%GetTypeOf("lost") = "array") Set list = ..OrderList(workspaceId, planId, effect.lost, .customer, .product)
			// The order value of the orders it makes ready and of the ready orders it makes short, from the same lists.
			If effect.computed && (effect.%GetTypeOf("gained") = "array") Set gainedValue = ..OrdersValue(effect.gained)
			If effect.computed && (effect.%GetTypeOf("lost") = "array") Set lostValue = ..OrdersValue(effect.lost)
		}
		If $IsObject(list) { Do view.whatItFrees.%Set("lostOrders", list) } Else { Do view.whatItFrees.%Set("lostOrders", "", "null") }
		If $IsObject(gainedValue) { Do view.whatItFrees.%Set("gainedOrderValue", gainedValue) } Else { Do view.whatItFrees.%Set("gainedOrderValue", "", "null") }
		If $IsObject(lostValue) { Do view.whatItFrees.%Set("lostOrderValue", lostValue) } Else { Do view.whatItFrees.%Set("lostOrderValue", "", "null") }
	}
}

/// Gives each shipment of <var>inbound</var> (an order answer's <code>InboundView</code> items)
/// <code>whatItFrees.freesThisOrder</code>: true when a verified receipt of it would make order <var>orderId</var>
/// ready, false when it would not, from the effect the cache holds for it under plan <var>planId</var> (its orders
/// gained); null when the effect is not calculated or the cache does not hold it. It computes nothing.
ClassMethod FreesOrder(workspaceId As %String, generation As %Integer, planId As %String, orderId As %String, inbound As %DynamicArray)
{
	Set iter = inbound.%GetIterator()
	While iter.%GetNext(, .view) {
		Set frees = ""
		If view.whatItFrees.computed {
			Set ids = []
			Do ids.%Push(view.shipmentId, "string")
			Set cached = ##class(Contrast.Engine).CachedEffects(workspaceId, generation, planId, ids)
			Set effect = $Select(cached.%Size() > 0: cached.%Get(0), 1: "")
			If $IsObject(effect) && effect.computed && (effect.%GetTypeOf("gained") = "array") {
				Set frees = 0, gained = effect.gained.%GetIterator()
				While gained.%GetNext(, .record) {
					If $IsObject(record) && (record.orderId = orderId) Set frees = 1 Quit
				}
			}
		}
		Do view.whatItFrees.%Set("freesThisOrder", frees, $Select(frees = "": "null", 1: "boolean"))
	}
}

/// Gives each shipment of <var>inbound</var> (the shortage answer's <code>InboundView</code> items)
/// <code>whatItFrees.calculating</code>: true when its effect is not calculated yet because the bundle was made while
/// a receipt's effects were still being computed (<var>pending</var> 1), so a read a moment later gives it; false
/// when its effect is calculated, or is not calculated for good (past the engine's limit of shipments).
ClassMethod Calculating(inbound As %DynamicArray, pending As %Boolean)
{
	Set iter = inbound.%GetIterator()
	While iter.%GetNext(, .view) {
		Do view.whatItFrees.%Set("calculating", pending && 'view.whatItFrees.computed, "boolean")
	}
}

/// The API's <code>OrderList</code> of the orders <var>orders</var> (the engine's records, each with
/// <code>orderId</code> and <code>blockingParts</code>), as the plan <var>planId</var> places them: at most
/// <parameter>LISTED</parameter> by queue position, <code>total</code> all of them and <code>more</code> those not
/// listed. Each <code>OrderRef</code> takes its position, committed ship date, due group, remaining baskets and
/// customer from the plan's line, the customer's name from <var>customer</var> (else its id), and
/// <code>shortOf</code> the parts that block it, each named from <var>product</var> (else its id). An order that is
/// not a line of the plan is a fault of ours: the engine's answer and the plan's lines were read for the same plan.
ClassMethod OrderList(workspaceId As %String, planId As %String, orders As %DynamicArray, ByRef customer, ByRef product) As %DynamicObject
{
	Set total = 0
	Set iter = orders.%GetIterator()
	While iter.%GetNext(.key, .order) {
		Set total = total + 1
		Set rs = ..Select("SELECT position, %ODBCOUT(committedShipDate), dueGroup, customerId, remainingBaskets FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND orderId = ?", workspaceId, planId, order.orderId)
		If 'rs.%Next() $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "order "_order.orderId_" is not a line of plan "_planId))
		Set byPosition(+rs.%GetData(1)) = $ListBuild(key, rs.%GetData(2), rs.%GetData(3), rs.%GetData(4), rs.%GetData(5))
	}
	Set list = [], position = ""
	For {
		Set position = $Order(byPosition(position), 1, line)
		Quit:((position = "") || (list.%Size() >= ..#LISTED))
		Set order = orders.%Get($List(line, 1)), customerId = $List(line, 4)
		Set ref = {"orderId": (order.orderId)}
		Do ref.%Set("position", position, "number")
		Set name = $Select(customerId = "": "", 1: $Get(customer(" "_customerId)))
		Do ref.%Set("customerName", $Select(name '= "": name, 1: customerId))
		Do ref.%Set("committedShipDate", $List(line, 2)), ref.%Set("dueGroup", $List(line, 3))
		Do ref.%Set("remainingBaskets", $List(line, 5), "number")
		Set shortOf = []
		If order.%GetTypeOf("blockingParts") = "array" {
			Set each = order.blockingParts.%GetIterator()
			While each.%GetNext(, .partId) {
				Set name = $Get(product(" "_partId))
				Do shortOf.%Push({"partId": (partId), "partName": ($Select(name '= "": name, 1: partId))})
			}
		}
		Do ref.%Set("shortOf", shortOf)
		Do list.%Push(ref)
	}
	Set answer = {}
	Do answer.%Set("total", total, "number"), answer.%Set("orders", list), answer.%Set("more", total - list.%Size(), "number")
	Quit answer
}

/// The receipts of <var>generation</var> that hold a line of <var>partId</var>, in the order they were recorded, each
/// as the API's <code>ReceiptView</code> with all its lines: the supplier named from the product's record (else its
/// id), <code>label</code> "Simulated event" for a receipt of kind <code>simulated</code> and null for one from the
/// dock. A receipt's number is the order it was recorded in: <code>rc-&lt;generation&gt;-&lt;n&gt;</code>.
ClassMethod Receipts(workspaceId As %String, generation As %Integer, partId As %String) As %DynamicArray
{
	Set rs = ..Select("SELECT r.id, r.kind, r.shipmentId, %ODBCOUT(r.receivedDate), r.recordedAt, s.supplierId, p.name FROM Contrast_Data.Receipt r LEFT JOIN SC_Data.SupplyShipment s ON s.uid = r.shipmentId LEFT JOIN SC_Data.Supplier p ON p.uid = s.supplierId WHERE r.workspaceId = ? AND r.generation = ? AND r.id IN (SELECT l.receiptId FROM Contrast_Data.ReceiptLine l WHERE l.workspaceId = ? AND l.generation = ? AND l.partId = ?)", workspaceId, generation, workspaceId, generation, partId)
	While rs.%Next() {
		Set row = $ListBuild(rs.%GetData(1), rs.%GetData(2), rs.%GetData(3), rs.%GetData(4), rs.%GetData(5), $Select(rs.%GetData(7) '= "": rs.%GetData(7), 1: rs.%GetData(6)))
		Set byNumber(+$Piece(rs.%GetData(1), "-", 3)) = row
	}
	Set receipts = [], n = ""
	For {
		Set n = $Order(byNumber(n), 1, row) Quit:n=""
		Set receiptId = $List(row, 1), kind = $List(row, 2)
		Set view = {"receiptId": (receiptId), "kind": (kind), "shipmentId": ($List(row, 3)), "supplierName": ($List(row, 6))}
		Do view.%Set("receivedDate", $List(row, 4))
		Do view.%Set("recordedAt", $Translate($Extract($List(row, 5), 1, 19), " ", "T")_"Z")
		If kind = "simulated" { Do view.%Set("label", "Simulated event") } Else { Do view.%Set("label", "", "null") }
		Set lines = []
		Set each = ..Select("SELECT l.lotId, l.partId, p.name, l.quantity, %ODBCOUT(l.expiryDate) FROM Contrast_Data.ReceiptLine l LEFT JOIN SC_Data.Product p ON p.uid = l.partId WHERE l.workspaceId = ? AND l.receiptId = ? ORDER BY l.partId", workspaceId, receiptId)
		While each.%Next() {
			Set line = {"lotId": (each.%GetData(1)), "partId": (each.%GetData(2))}
			Do line.%Set("partName", $Select(each.%GetData(3) '= "": each.%GetData(3), 1: each.%GetData(2)))
			Do line.%Set("quantity", each.%GetData(4), "number"), line.%Set("expiryDate", each.%GetData(5))
			Do lines.%Push(line)
		}
		Do view.%Set("lines", lines)
		Do receipts.%Push(view)
	}
	Quit receipts
}

/// The current plan id of the workspace in <var>generation</var>; <code>generation_ended</code> is thrown when the
/// workspace is in another one, and <code>not_found</code> when there is no such workspace.
ClassMethod PlanId(workspaceId As %String, generation As %Integer) As %String [ Private ]
{
	Set rs = ..Select("SELECT generation, currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If 'rs.%Next() $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no workspace "_workspaceId))
	If rs.%GetData(1) '= generation $$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+rs.%GetData(1))}, "the workspace is in another generation"))
	Quit rs.%GetData(2)
}

/// The rules in force, from the bundle's <code>rule</code> facts, with the fact id of each. The reading of the shelf
/// life's last day is a fact only when it is <code>too_soon</code>; without that fact it is <code>counts</code>.
ClassMethod RulesInForce(facts As %DynamicObject) As %DynamicObject [ Private ]
{
	Set rules = {}, ids = []
	For name = "priorityRule", "shelfLifeDays", "overdueBasis", "planningDate" {
		Set fact = facts.%Get("rule:"_name)
		If '$IsObject(fact) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the bundle has no rule fact "_name))
		If name = "shelfLifeDays" {
			Do rules.%Set(name, +fact.value, "number")
		} Else {
			Do rules.%Set(name, fact.value)
		}
		Do ids.%Push(fact.factId)
	}
	Set fact = facts.%Get("rule:shelfLifeLastDay")
	Do rules.%Set("shelfLifeLastDay", $Select($IsObject(fact): fact.value, 1: "counts"))
	If $IsObject(fact) Do ids.%Push(fact.factId)
	Do rules.%Set("factIds", ids)
	Quit rules
}

/// The shortage episode of a part in the workspace's generation, as <code>{episodeId, state}</code>: the one not
/// resolved, else the one opened last. "" when the part has none.
ClassMethod Episode(workspaceId As %String, generation As %Integer, partId As %String) As %DynamicObject [ Private ]
{
	Set found = "", foundOpen = 0, foundAt = ""
	Set rs = ..Select("SELECT id, state, openedAt FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND partId = ?", workspaceId, generation, partId)
	While rs.%Next() {
		Set open = (rs.%GetData(2) '= "resolved"), at = rs.%GetData(3)_" "_rs.%GetData(1)
		If (found = "") || (open > foundOpen) || ((open = foundOpen) && (at ]] foundAt)) {
			Set found = {"episodeId": (rs.%GetData(1)), "state": (rs.%GetData(2))}, foundOpen = open, foundAt = at
		}
	}
	Quit found
}

/// The state of each part's episode that is not resolved, as <var>episode(partId)</var>, the board's form: a part
/// with one that needs a decision gives <code>decision_required</code>.
ClassMethod OpenEpisodes(workspaceId As %String, generation As %Integer, Output episode) [ Private ]
{
	Kill episode
	Set rs = ..Select("SELECT partId, state FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state <> 'resolved'", workspaceId, generation)
	While rs.%Next() {
		If $Get(episode(rs.%GetData(1))) '= "decision_required" Set episode(rs.%GetData(1)) = rs.%GetData(2)
	}
}

/// The orders of the plan <var>planId</var> that part <var>partId</var> blocks because no lot lasts to their
/// boundary, by due group, with their total.
ClassMethod ShelfLifeByGroup(workspaceId As %String, planId As %String, partId As %String) As %DynamicObject [ Private ]
{
	For group = "overdue", "today", "next_7_days", "later" Set count(group) = 0
	Set total = 0
	Set rs = ..Select("SELECT dueGroup, blockers FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state IN ('short', 'no_lasting_stock')", workspaceId, planId)
	While rs.%Next() {
		Set iter = ##class(%DynamicArray).%FromJSON(rs.%GetData(2)).%GetIterator()
		While iter.%GetNext(.key, .blocker) {
			If (blocker.partId '= partId) || (blocker.cause '= "shelf_life") Continue
			Set count(rs.%GetData(1)) = $Get(count(rs.%GetData(1))) + 1, total = total + 1
			Quit
		}
	}
	Set groups = {}
	For group = "overdue", "today", "next_7_days", "later" Do groups.%Set(group, count(group), "number")
	Do groups.%Set("total", total, "number")
	Quit groups
}

/// The plan run's stored run-out positions, as <code>{partId: {runOutPosition, ...}}</code>; "" when the plan
/// stored none.
ClassMethod StoredRunOut(workspaceId As %String, planId As %String) As %DynamicObject [ Private ]
{
	Set rs = ..Select("SELECT runOut FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", workspaceId, planId)
	Set stored = $Select(rs.%Next(): rs.%GetData(1), 1: "")
	If stored = "" Quit ""
	Set byPart = {}
	Set iter = ##class(%DynamicArray).%FromJSON(stored).%GetIterator()
	While iter.%GetNext(.key, .entry) {
		If $IsObject(entry) Do byPart.%Set(entry.partId, entry)
	}
	Quit byPart
}

/// The product's value of a sales order as a decimal with two places, rounded half up; "" when it holds none.
ClassMethod OrderValue(orderId As %String) As %String [ Private ]
{
	Set rs = ..Select("SELECT orderValue FROM SC_Data.SalesOrder WHERE uid = ?", orderId)
	If 'rs.%Next() Quit ""
	Set value = rs.%GetData(1)
	If value = "" Quit ""
	Quit $Justify(+value, 0, 2)
}

/// The order value of the orders <var>orders</var> (records that each carry an <code>orderId</code>, or the ids
/// themselves) as the API's <code>OrderValueSum</code>: the sum of each order's whole value as the product's sales order
/// holds it (<code>orderValue</code> and <code>orderCurrency</code>, as the product's loader maps the data's
/// <code>OrderValue</code> and <code>ValueCurrency</code>), worked out when asked and never stored. Null for no order:
/// an empty set carries no money. See <method>ValueSum</method> for when the sum is incomplete.
ClassMethod OrdersValue(orders As %DynamicArray) As %DynamicObject
{
	If '$IsObject(orders) || (orders.%Size() = 0) Quit ""
	Set pairs = ""
	Set iter = orders.%GetIterator()
	While iter.%GetNext(, .order) {
		Set orderId = $Select($IsObject(order): order.orderId, 1: order)
		Set rs = ..Select("SELECT orderValue, orderCurrency FROM SC_Data.SalesOrder WHERE uid = ?", orderId)
		If rs.%Next() {
			Set pairs = pairs_$ListBuild($ListBuild(rs.%GetData(1), rs.%GetData(2)))
		} Else {
			Set pairs = pairs_$ListBuild($ListBuild("", ""))
		}
	}
	Quit ..ValueSum(pairs)
}

/// The API's <code>OrderValueSum</code> of the orders whose values and currencies <var>pairs</var> gives, one
/// <code>$ListBuild(value, currency)</code> per order: each value rounded to two places, half up, and added. The sum is
/// <code>complete</code> false, with its amount and currency null, when an order has no value or no currency, or when
/// the orders' currencies differ, so that no figure is shown that is not the whole sum; a value of 0 is a value. Null
/// when <var>pairs</var> holds no order.
ClassMethod ValueSum(pairs As %List) As %DynamicObject
{
	If $ListLength(pairs) = 0 Quit ""
	Set sum = 0, currency = "", complete = 1
	For i = 1:1:$ListLength(pairs) {
		Set pair = $ListGet(pairs, i), value = $ListGet(pair, 1), each = $ListGet(pair, 2)
		If (value = "") || (each = "") || ((currency '= "") && (each '= currency)) {
			Set complete = 0
			Quit
		}
		Set currency = each, sum = sum + $Justify(+value, 0, 2)
	}
	Set out = {}
	Do out.%Set("orders", $ListLength(pairs), "number")
	If complete {
		Do out.%Set("amount", $Justify(sum, 0, 2), "string")
		Do out.%Set("currency", currency, "string")
	} Else {
		Do out.%Set("amount", "", "null")
		Do out.%Set("currency", "", "null")
	}
	Do out.%Set("complete", complete, "boolean")
	Quit out
}

/// A part's name: the bundle's, else the product's, else its id.
ClassMethod PartName(fact As %DynamicObject, ByRef product) As %String [ Private ]
{
	If fact.name '= "" Quit fact.name
	Set name = $Get(product(" "_fact.partId))
	Quit $Select(name '= "": name, 1: fact.partId)
}

/// The names of the product's customers and of its products (ingredients and baskets), as
/// <var>customer(" "_uid)</var> and <var>product(" "_uid)</var>, the board's form.
ClassMethod ProductNames(Output customer, Output product) [ Private ]
{
	Kill customer, product
	Set rs = ..Select("SELECT uid, name FROM SC_Data.Customer")
	While rs.%Next() { If rs.%GetData(1) '= "" Set customer(" "_rs.%GetData(1)) = rs.%GetData(2) }
	Set rs = ..Select("SELECT uid, name FROM SC_Data.Product")
	While rs.%Next() { If rs.%GetData(1) '= "" Set product(" "_rs.%GetData(1)) = rs.%GetData(2) }
}

/// A statement executed with <var>args</var>; a <code>server_error</code> status is thrown when it fails.
ClassMethod Select(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "an evidence statement failed: SQLCODE "_rs.%SQLCODE))
	Quit rs
}

/// The purchase order a line of a supply shipment belongs to, as the product's own shipment lines hold it
/// (<code>SC_Data.SupplyShipmentLine</code>, <code>purchaseOrderId</code>); "" where the data names none. The first
/// call for a shipment reads its lines into <var>orders</var>, by part in the table's order. A line is matched by its
/// part and quantity, else by its part alone, and each of the product's lines once, so a shipment that carries one
/// part on two purchase orders names both.
ClassMethod PurchaseOrder(shipmentId As %String, partId As %String, quantity As %Numeric, ByRef orders) As %String [ Private ]
{
	If '$Data(orders) {
		Set orders = 0
		Set rs = ..Select("SELECT productId, quantityShipped, purchaseOrderId FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? ORDER BY ID", shipmentId)
		While rs.%Next() {
			If rs.%GetData(1) = "" Continue
			Set order = rs.%GetData(3)
			// SQL hands an empty string back as $Char(0): the data names no order there either.
			If order = $Char(0) Set order = ""
			Set n = $Increment(orders(" "_rs.%GetData(1)))
			Set orders(" "_rs.%GetData(1), n) = $ListBuild(+rs.%GetData(2), order)
		}
	}
	Set key = " "_partId, found = ""
	For pass = 1, 2 {
		Set n = ""
		For {
			Set n = $Order(orders(key, n), 1, row) Quit:n=""
			If (pass = 1) && ($ListGet(row, 1) '= +quantity) Continue
			Set found = n
			Quit
		}
		Quit:found'=""
	}
	If found = "" Quit ""
	Set order = $ListGet(orders(key, found), 2)
	Kill orders(key, found)
	Quit order
}

}
