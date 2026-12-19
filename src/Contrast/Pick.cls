/// Scans of a release's packing list: the rule a scan meets, and the one writer of <class>Contrast.Data.Pick</class>.
/// <p>A line of the list is one pick of the release's manifest: one lot for one order, with the units the release
/// reserved of it. A scan names a lot, by the first characters of its id as the sheet prints them, by its whole id, or
/// by the code <code>&lt;releaseId&gt; &lt;partId&gt; &lt;lotId&gt;</code>. It meets these tests, in this order:</p>
/// <ol><li>a code of another release's list: refused, <code>another_release</code>;</li>
/// <li>a code that names no lot, or more than one: refused, <code>unknown_code</code> or
/// <code>ambiguous_code</code>;</li>
/// <li>a lot the release takes with a line not yet picked: the first such line in queue order is picked;</li>
/// <li>a lot the release takes whose every line is picked: refused, <code>already_picked</code>;</li>
/// <li>a lot of an ingredient the release takes, outside the release: refused, <code>may_not_ship</code> when the
/// engine's next-lot rule passes it over as expired or as too short a shelf life for the ship date, else
/// <code>earlier_lot_first</code> when it expires after the earliest lot of that ingredient the release still has a
/// line to pick from, else <code>not_in_release</code>;</li>
/// <li>a lot of an ingredient the release does not take: refused, <code>part_not_in_release</code>.</li></ol>
/// <p>It reads the release's manifest, the lots and the engine's lot rule, and writes only
/// <code>Contrast_Data.Pick</code>, under the release's own lock, so two scanners never take one line. A refusal is an
/// answer, logged, never stored. Stock, reservations and the plan never change.</p>
Class Contrast.Pick [ Abstract ]
{

/// How long a scan waits for the release's own lock, in seconds.
Parameter LOCKWAIT = 10;

/// The engine's reasons for passing a lot over that mean it may not ship on the ship date.
Parameter NOSHIP = ",expired,shelf_life_too_short,";

/// The most ingredients <method>TryRefused</method> asks the engine about for one list.
Parameter TRYPARTS = 4;

/// The product's visual trace of one session of its message trace, under the namespace's web application.
Parameter TRACEPAGE = "EnsPortal.VisualTrace.zen";

/// One scan of <var>code</var> on release <var>releaseId</var> of generation <var>generation</var>. Answers
/// <code>{result, reason, message, pick, order, release, lot, useLot, rule}</code> (<method>Answer</method>). Throws an
/// error of ours: <code>not_found</code>, <code>generation_ended</code>, <code>invalid_state</code> for a cancelled
/// release, <code>workspace_busy</code> when the release's lock is not granted.
ClassMethod Scan(workspaceId As %String, generation As %Integer, releaseId As %String, code As %String, source As %String, cid As %String = "") As %DynamicObject
{
	Set locked = 0
	Try {
		Lock +^Contrast.PickLock(workspaceId, releaseId):..#LOCKWAIT
		If '$Test $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1
		Do ..Release(workspaceId, generation, releaseId, .lines, .names)
		Do ..Picked(workspaceId, generation, releaseId, .lines, .picked)
		Set answer = ..Rule(workspaceId, generation, releaseId, code, source, cid, .lines, .names, .picked)
	} Catch ex {
		If locked Lock -^Contrast.PickLock(workspaceId, releaseId)
		Throw ex
	}
	Lock -^Contrast.PickLock(workspaceId, releaseId)
	Do ##class(Contrast.Log).Write("info", $Select(answer.result = "picked": "pick_recorded", 1: "pick_refused"), "release "_releaseId_": "_answer.message, cid, workspaceId, generation)
	Quit answer
}

/// Undoes pick <var>pickId</var> of release <var>releaseId</var>: the row reads <code>undone</code>, with the time.
/// Answers as <method>Scan</method> does, <code>result</code> <code>undone</code>, or <code>refused</code> with
/// <code>not_picked</code> for a pick already undone. Throws <code>not_found</code> for a pick that is not of this
/// release, and the release's errors as <method>Scan</method> does.
ClassMethod Undo(workspaceId As %String, generation As %Integer, releaseId As %String, pickId As %String, cid As %String = "") As %DynamicObject
{
	Set locked = 0
	Try {
		Lock +^Contrast.PickLock(workspaceId, releaseId):..#LOCKWAIT
		If '$Test $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
		Set locked = 1
		Do ..Release(workspaceId, generation, releaseId, .lines, .names)
		Set row = ..Row(workspaceId, generation, releaseId, pickId)
		If '$IsObject(row) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "There is no pick by that id on this release's list."))
		Set n = ..LineOf(.lines, row.orderId, row.lotId)
		If row.state = "undone" {
			Do ..Picked(workspaceId, generation, releaseId, .lines, .picked)
			Set message = "Not undone: this pick was undone already."
			Set answer = ..Answer("refused", "not_picked", message, row, n, .lines, .names, .picked)
		} Else {
			Set row.state = "undone", row.undoneAt = ..Now(), row.correlationId = $Extract(cid, 1, 64)
			$$$ThrowOnError(row.%Save())
			Do ..Picked(workspaceId, generation, releaseId, .lines, .picked)
			Set line = $Select(n = "": "", 1: $Get(lines(n)))
			Set message = "Pick undone: lot "_$Extract(row.lotId, 1, 8)_$Select(line = "": ".", 1: " for queue "_$List(line, 1)_", "_$List(line, 3)_".")
			Set answer = ..Answer("undone", "", message, row, n, .lines, .names, .picked)
		}
	} Catch ex {
		If locked Lock -^Contrast.PickLock(workspaceId, releaseId)
		Throw ex
	}
	Lock -^Contrast.PickLock(workspaceId, releaseId)
	Do ##class(Contrast.Log).Write("info", "pick_undone", "release "_releaseId_": "_answer.message, cid, workspaceId, generation)
	Quit answer
}

/// The picks of release <var>releaseId</var>: <code>{releaseId, lines, picked, orders, picks, tryRefused}</code>, with
/// <code>orders</code> each order's <code>{orderId, position, lines, picked}</code> in queue order and
/// <code>picks</code> every pick row of the release, undone ones too, in the order they were first made, and
/// <code>tryRefused</code> the lots of <method>TryRefused</method>. It writes nothing and takes no lock. Throws as <method>Scan</method> does, a cancelled release apart: its picks are read.
ClassMethod List(workspaceId As %String, generation As %Integer, releaseId As %String) As %DynamicObject
{
	Do ..Release(workspaceId, generation, releaseId, .lines, .names, 1)
	Do ..Picked(workspaceId, generation, releaseId, .lines, .picked)
	Set answer = {}
	Do answer.%Set("releaseId", releaseId)
	Do answer.%Set("lines", +$Get(lines), "number")
	Do answer.%Set("picked", ..CountPicked(.lines, .picked), "number")
	Set orders = []
	For n = 1:1:$Get(lines) {
		Set line = lines(n), orderId = $List(line, 2)
		If $Data(seen(" "_orderId)) Continue
		Set seen(" "_orderId) = ""
		Set one = {}
		Do one.%Set("orderId", orderId)
		Do one.%Set("position", $List(line, 1), "number")
		Do one.%Set("lines", ..Count(.lines, orderId), "number")
		Do one.%Set("picked", ..CountPicked(.lines, .picked, orderId), "number")
		Do orders.%Push(one)
	}
	Do answer.%Set("orders", orders)
	Set picks = []
	Set rs = ..Rows("SELECT ID FROM Contrast_Data.Pick WHERE workspaceId = ? AND generation = ? AND releaseId = ? ORDER BY ID", workspaceId, generation, releaseId)
	While rs.%Next() {
		Set row = ##class(Contrast.Data.Pick).%OpenId(rs.%GetData(1), 0)
		If '$IsObject(row) Continue
		Do picks.%Push(..PickView(row, ..LineOf(.lines, row.orderId, row.lotId), .lines, .names))
	}
	Do answer.%Set("picks", picks)
	Do answer.%Set("tryRefused", ..TryRefused(workspaceId, generation, releaseId, .lines, .names, .picked))
	Quit answer
}

/// Lots outside release <var>releaseId</var> that a scan of its list refuses, so that a person with no scanner can see
/// a refusal: at most two, each <code>{code, lotId, partId, partName, expiry, reason}</code> with <code>code</code> the
/// printed code a scanner would send. The first, where the release has one, is a free lot that may ship but expires
/// after the release's earliest lot of the same ingredient that still has a line to pick (<code>earlier_lot_first</code>);
/// the second a lot the engine's next-lot rule passes over as expired or too short a shelf life
/// (<code>may_not_ship</code>), which may be absent under one reading of the shelf-life rule and present under the
/// other. Each is chosen as <method>Rule</method> would judge it, from the same next-lot answers. The ingredients are
/// tried with the most lines left to pick on their earliest lot first, so the refusal holds while a person picks; at
/// most <parameter>TRYPARTS</parameter> of them are asked.
ClassMethod TryRefused(workspaceId As %String, generation As %Integer, releaseId As %String, ByRef lines, ByRef names, ByRef picked) As %DynamicArray [ Private ]
{
	Set out = []
	// Each ingredient's earliest lot with a line left to pick, and how many lines are left on it.
	For n = 1:1:$Get(lines) {
		Set line = lines(n), partId = $List(line, 4), lotId = $List(line, 5), expiry = $List(line, 7)
		Set in(" "_lotId) = ""
		Continue:$Data(picked(n))
		If '$Data(first(" "_partId)) || ($List(first(" "_partId), 2) ]] expiry) Set first(" "_partId) = $ListBuild(lotId, expiry)
		Set left(" "_partId, " "_lotId) = $Get(left(" "_partId, " "_lotId)) + 1
	}
	Set p = ""
	For {
		Set p = $Order(first(p), 1, use)
		Quit:p=""
		Set order(-left(p, " "_$List(use, 1)), p) = ""
	}
	Set (later, noship) = "", asked = 0, k = ""
	For {
		Set k = $Order(order(k))
		Quit:(k="")||((later'="")&&(noship'=""))||(asked>=..#TRYPARTS)
		Set p = ""
		For {
			Set p = $Order(order(k, p))
			Quit:(p="")||((later'="")&&(noship'=""))||(asked>=..#TRYPARTS)
			Set partId = $Extract(p, 2, *), useExpiry = $List(first(p), 2), asked = asked + 1
			Set result = ##class(Contrast.Engine).NextLots(workspaceId, generation, partId, 1, "")
			For list = "candidates", "skipped" {
				Set iter = result.%Get(list).%GetIterator()
				While iter.%GetNext(, .lot) {
					Continue:$Data(in(" "_lot.lotId))
					Set expiry = $Extract(lot.expiry, 1, 10)
					If ..#NOSHIP [ (","_lot.status_",") {
						If noship = "" Set noship = ..TryView(releaseId, lot.lotId, partId, $Get(names(p)), expiry, "may_not_ship")
					} ElseIf (later = "") && (list = "candidates") && (lot.freeQuantity > 0) && (expiry ]] useExpiry) {
						Set later = ..TryView(releaseId, lot.lotId, partId, $Get(names(p)), expiry, "earlier_lot_first")
					}
				}
			}
		}
	}
	Do:later'="" out.%Push(later)
	Do:noship'="" out.%Push(noship)
	Quit out
}

/// One lot of <method>TryRefused</method>.
ClassMethod TryView(releaseId As %String, lotId As %String, partId As %String, partName As %String, expiry As %String, reason As %String) As %DynamicObject [ Private ]
{
	Set view = {}
	Do view.%Set("code", releaseId_" "_partId_" "_lotId)
	Do view.%Set("lotId", lotId), view.%Set("partId", partId), view.%Set("partName", $Select(partName '= "": partName, 1: partId))
	If expiry = "" { Do view.%Set("expiry", "", "null") } Else { Do view.%Set("expiry", expiry) }
	Do view.%Set("reason", reason)
	Quit view
}

/// The reference of the production's message that carried one scan or undo: <code>{sessionId, href}</code>, with
/// <code>href</code> the product's visual trace of that session in this namespace's web application (its Management
/// Portal sign-in comes first), or null on the demo, where a visitor has no sign-in, and where the namespace has no web
/// application.
ClassMethod Trace(sessionId As %String) As %DynamicObject
{
	Set trace = {}
	Do trace.%Set("sessionId", +sessionId, "number")
	Set app = $Select(##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1": "", 1: $System.CSP.GetDefaultApp($Namespace))
	If (app = "") || (+sessionId = 0) {
		Do trace.%Set("href", "", "null")
	} Else {
		Do trace.%Set("href", app_"/"_..#TRACEPAGE_"?SESSIONID="_(+sessionId)_"&$NAMESPACE="_$Namespace)
	}
	Quit trace
}

/// The rule of one scan, under the release's lock: the tests in the order the class comment gives, then the pick
/// written or the refusal answered.
ClassMethod Rule(workspaceId As %String, generation As %Integer, releaseId As %String, code As %String, source As %String, cid As %String, ByRef lines, ByRef names, ByRef picked) As %DynamicObject [ Private ]
{
	Set typed = $ZStrip($Translate(code, $Char(9, 10, 13), "   "), "<>W")
	// The printed code holds the release, the ingredient and the lot, separated by spaces.
	Set words = $ListFromString($ZStrip(typed, "=W"), " ")
	If $ListLength(words) = 3 {
		Set fromRelease = $List(words, 1), typed = $List(words, 3)
		If fromRelease '= releaseId {
			Quit ..Answer("refused", "another_release", "Not picked. This code is from release "_fromRelease_"'s list.", "", "", .lines, .names, .picked)
		}
	}
	Set typed = $ZConvert(typed, "L")
	Set found = ..Find(workspaceId, generation, typed, .lines, .lots)
	If found = 0 {
		Quit ..Answer("refused", "unknown_code", "Not picked. No lot "_typed_" is known. Type the lot as the Lot column shows it.", "", "", .lines, .names, .picked)
	}
	If found > 1 {
		Quit ..Answer("refused", "ambiguous_code", "Not picked. More than one lot starts with "_typed_". Type the whole lot.", "", "", .lines, .names, .picked)
	}
	Set lotId = $Order(lots("")), lotId = $Extract(lotId, 2, *), partId = lots(" "_lotId)
	Set partName = $Get(names(" "_partId))
	// A lot of the release: the first line in queue order not yet picked.
	Set first = "", any = 0
	For n = 1:1:$Get(lines) {
		Continue:$List(lines(n), 5)'=lotId
		Set any = 1
		If '$Data(picked(n)) Set first = n Quit
	}
	If first '= "" Quit ..Write(workspaceId, generation, releaseId, first, source, cid, .lines, .names, .picked)
	If any {
		Set answer = ..Answer("refused", "already_picked", "Not picked. Every line that takes from lot "_$Extract(lotId, 1, 8)_" is picked.", "", "", .lines, .names, .picked)
		Do answer.%Set("lot", ..LotView(lotId, partId, partName, ..ExpiryInRelease(.lines, lotId)))
		Quit answer
	}
	If partName = "" {
		Set partName = ..PartName(partId)
		Set answer = ..Answer("refused", "part_not_in_release", "Not picked. No line of this release takes "_partName_".", "", "", .lines, .names, .picked)
		Do answer.%Set("lot", ..LotView(lotId, partId, partName, ""))
		Quit answer
	}
	// A lot of an ingredient the release takes, outside it: the engine's lot rule says whether it may ship at all.
	Set result = ##class(Contrast.Engine).NextLots(workspaceId, generation, partId, 1, "")
	Set status = "", expiry = ""
	For list = "candidates", "skipped" {
		Set iter = result.%Get(list).%GetIterator()
		While iter.%GetNext(.key, .lot) {
			If lot.lotId = lotId Set status = lot.status, expiry = $Extract(lot.expiry, 1, 10)
		}
	}
	Set rule = {}
	Do rule.%Set("shipDate", $Extract(result.shipDate, 1, 10))
	Do rule.%Set("boundary", $Extract(result.boundary, 1, 10))
	Do rule.%Set("shelfLifeDays", result.shelfLifeDays, "number")
	Do rule.%Set("shelfLifeLastDay", result.shelfLifeLastDay)
	If (status '= "") && (..#NOSHIP [ (","_status_",")) {
		Set why = $Select(status = "expired": "it expired on "_..Day(expiry)_".", 1: "it expires on "_..Day(expiry)_", too soon for the "_result.shelfLifeDays_"-day shelf-life rule.")
		Set answer = ..Answer("refused", "may_not_ship", "Not picked. Lot "_$Extract(lotId, 1, 8)_" may not ship on "_..Day(rule.shipDate)_": "_why, "", "", .lines, .names, .picked)
		Do answer.%Set("lot", ..LotView(lotId, partId, partName, expiry, status))
		Do answer.%Set("rule", rule)
		Quit answer
	}
	// The earliest lot of the ingredient the release still has a line to pick from.
	Set useLot = "", useExpiry = ""
	For n = 1:1:$Get(lines) {
		Set line = lines(n)
		Continue:($List(line, 4)'=partId)||$Data(picked(n))
		If (useLot = "") || (useExpiry ]] $List(line, 7)) Set useLot = $List(line, 5), useExpiry = $List(line, 7)
	}
	If (useLot '= "") && (expiry '= "") && (expiry ]] useExpiry) {
		Set message = "Not picked. Use lot "_$Extract(useLot, 1, 8)_" first: it expires on "_..Day(useExpiry)_", before lot "_$Extract(lotId, 1, 8)_" ("_..Day(expiry)_")."
		Set answer = ..Answer("refused", "earlier_lot_first", message, "", "", .lines, .names, .picked)
		Do answer.%Set("lot", ..LotView(lotId, partId, partName, expiry, status))
		Do answer.%Set("useLot", ..LotView(useLot, partId, partName, useExpiry))
		Do answer.%Set("rule", rule)
		Quit answer
	}
	Set answer = ..Answer("refused", "not_in_release", "Not picked. Lot "_$Extract(lotId, 1, 8)_" is not in this release.", "", "", .lines, .names, .picked)
	Do answer.%Set("lot", ..LotView(lotId, partId, partName, expiry, status))
	Quit answer
}

/// Writes the pick of line <var>n</var>: its row, made or read <code>picked</code> again after an undo.
ClassMethod Write(workspaceId As %String, generation As %Integer, releaseId As %String, n As %Integer, source As %String, cid As %String, ByRef lines, ByRef names, ByRef picked) As %DynamicObject [ Private ]
{
	Set line = lines(n), orderId = $List(line, 2), lotId = $List(line, 5)
	Set row = ##class(Contrast.Data.Pick).KeyIdxOpen(workspaceId, generation, releaseId, orderId, lotId)
	If '$IsObject(row) {
		Set row = ##class(Contrast.Data.Pick).%New()
		Set row.workspaceId = workspaceId, row.generation = generation, row.releaseId = releaseId
		Set row.orderId = orderId, row.lotId = lotId, row.partId = $List(line, 4), row.quantity = $List(line, 6)
	}
	Set row.state = "picked", row.source = $Select(source = "page": "page", 1: "api"), row.pickedAt = ..Now(), row.undoneAt = ""
	Set row.correlationId = $Extract(cid, 1, 64)
	$$$ThrowOnError(row.%Save())
	Set picked(n) = row.%Id()
	Set position = $List(line, 1), store = $List(line, 3)
	Set k = ..CountPicked(.lines, .picked, orderId), m = ..Count(.lines, orderId)
	Set message = "Picked "_$List(line, 6)_" from lot "_$Extract(lotId, 1, 8)_": "_$Get(names(" "_$List(line, 4)))_" for queue "_position_", "_store_" ("_k_" of "_m_" lines)."
	Quit ..Answer("picked", "", message, row, n, .lines, .names, .picked)
}

/// The answer of a scan or an undo: <code>{result, reason, message, pick, order, release, lot, useLot, rule}</code>,
/// with <var>row</var> the pick and <var>n</var> its line ("" for none); <code>lot</code>, <code>useLot</code> and
/// <code>rule</code> are null here and set by the caller where they apply.
ClassMethod Answer(result As %String, reason As %String, message As %String, row As Contrast.Data.Pick, n As %String, ByRef lines, ByRef names, ByRef picked) As %DynamicObject [ Private ]
{
	Set answer = {}
	Do answer.%Set("result", result)
	If reason = "" { Do answer.%Set("reason", "", "null") } Else { Do answer.%Set("reason", reason) }
	Do answer.%Set("message", message)
	If $IsObject(row) {
		Do answer.%Set("pick", ..PickView(row, n, .lines, .names))
		Set order = {}, orderId = row.orderId
		Do order.%Set("orderId", orderId)
		Do order.%Set("position", $List(lines(n), 1), "number")
		Do order.%Set("lines", ..Count(.lines, orderId), "number")
		Do order.%Set("picked", ..CountPicked(.lines, .picked, orderId), "number")
		Do answer.%Set("order", order)
	} Else {
		Do answer.%Set("pick", "", "null")
		Do answer.%Set("order", "", "null")
	}
	Set release = {}
	Do release.%Set("lines", +$Get(lines), "number")
	Do release.%Set("picked", ..CountPicked(.lines, .picked), "number")
	Do answer.%Set("release", release)
	For name = "lot", "useLot", "rule" {
		Do answer.%Set(name, "", "null")
	}
	Quit answer
}

/// One pick as the answers give it.
ClassMethod PickView(row As Contrast.Data.Pick, n As %String, ByRef lines, ByRef names) As %DynamicObject [ Private ]
{
	Set view = {}
	Do view.%Set("pickId", "pi-"_row.%Id())
	Do view.%Set("orderId", row.orderId)
	Set line = $Select(n = "": "", 1: $Get(lines(n)))
	If line = "" {
		Do view.%Set("position", "", "null"), view.%Set("customerName", "", "null")
	} Else {
		Do view.%Set("position", $List(line, 1), "number"), view.%Set("customerName", $List(line, 3))
	}
	Do view.%Set("lotId", row.lotId)
	Do view.%Set("partId", row.partId)
	Do view.%Set("partName", $Get(names(" "_row.partId), row.partId))
	Do view.%Set("quantity", row.quantity, "number")
	Do view.%Set("state", row.state)
	Do view.%Set("source", row.source)
	Do view.%Set("pickedAt", ..Instant(row.pickedAt))
	If row.undoneAt = "" { Do view.%Set("undoneAt", "", "null") } Else { Do view.%Set("undoneAt", ..Instant(row.undoneAt)) }
	Quit view
}

/// A lot as a refusal names it: <code>{lotId, partId, partName, expiry, status}</code>, the expiry a date or null and
/// the status the engine's lot rule gave it, null where it was not asked.
ClassMethod LotView(lotId As %String, partId As %String, partName As %String, expiry As %String, status As %String = "") As %DynamicObject [ Private ]
{
	Set view = {}
	Do view.%Set("lotId", lotId), view.%Set("partId", partId), view.%Set("partName", $Select(partName '= "": partName, 1: partId))
	If expiry = "" { Do view.%Set("expiry", "", "null") } Else { Do view.%Set("expiry", expiry) }
	If status = "" { Do view.%Set("status", "", "null") } Else { Do view.%Set("status", status) }
	Quit view
}

/// The release's lines, read from its stored manifest, in queue order and each order's picks in their order:
/// <var>lines</var> is their count and <var>lines(n)</var> <code>$ListBuild(position, orderId, customerName, partId,
/// lotId, quantity, expiry)</code>; <var>names</var> each ingredient's name by <code>" "_partId</code>. Throws
/// <code>not_found</code> for no release of that id, <code>generation_ended</code> for one of another generation, and
/// <code>invalid_state</code> for a cancelled one unless <var>cancelledToo</var> is 1.
ClassMethod Release(workspaceId As %String, generation As %Integer, releaseId As %String, Output lines, Output names, cancelledToo As %Boolean = 0) [ Private ]
{
	Kill lines, names
	Set release = ##class(Contrast.Data.Release).KeyIdxOpen(workspaceId, releaseId, 0)
	If '$IsObject(release) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "There is no release by that name in this workspace."))
	If release.generation '= generation {
		$$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+generation)}, "This release belongs to the workspace before its last reset."))
	}
	If (release.state = "cancelled") && 'cancelledToo {
		$$$ThrowStatus(##class(Contrast.Engine).Error("invalid_state", {"state": "cancelled", "allowed": ["released"]}, "This release was cancelled, so nothing on its list can be picked."))
	}
	Set task = ##class(Contrast.Data.PackingTask).WsReleaseIdIdxOpen(workspaceId, releaseId, 0)
	If '$IsObject(task) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the release "_releaseId_" has no packing list"))
	Set manifest = ##class(%DynamicObject).%FromJSON(task.manifest)
	Set iter = manifest.perPart.%GetIterator()
	While iter.%GetNext(.key, .part) {
		Set names(" "_part.partId) = part.partName
	}
	Set iter = manifest.orders.%GetIterator()
	While iter.%GetNext(.key, .order) {
		Set byPosition(order.position) = order
	}
	Set position = "", lines = 0
	For {
		Set position = $Order(byPosition(position), 1, order)
		Quit:position=""
		Set picks = order.picks.%GetIterator()
		While picks.%GetNext(.k, .pick) {
			Set lines($Increment(lines)) = $ListBuild(+order.position, order.orderId, order.customerName, pick.partId, pick.lotId, +pick.quantity, $Extract(pick.expiry, 1, 10))
		}
	}
}

/// The release's lines picked now: <code>picked(n)</code> is the pick row's id for each line <var>n</var> whose row
/// reads <code>picked</code>.
ClassMethod Picked(workspaceId As %String, generation As %Integer, releaseId As %String, ByRef lines, Output picked) [ Private ]
{
	Kill picked
	Set rs = ..Rows("SELECT ID, %EXACT(orderId), %EXACT(lotId) FROM Contrast_Data.Pick WHERE workspaceId = ? AND generation = ? AND releaseId = ? AND state = 'picked'", workspaceId, generation, releaseId)
	While rs.%Next() {
		Set at(" "_rs.%GetData(2), " "_rs.%GetData(3)) = rs.%GetData(1)
	}
	For n = 1:1:$Get(lines) {
		Set line = lines(n), id = $Get(at(" "_$List(line, 2), " "_$List(line, 5)))
		If id '= "" Set picked(n) = id
	}
}

/// The line of order <var>orderId</var> that takes lot <var>lotId</var>, or "".
ClassMethod LineOf(ByRef lines, orderId As %String, lotId As %String) As %String [ Private ]
{
	Set found = ""
	For n = 1:1:$Get(lines) {
		If ($List(lines(n), 2) = orderId) && ($List(lines(n), 5) = lotId) Set found = n Quit
	}
	Quit found
}

/// How many lines there are, of order <var>orderId</var> when it is given.
ClassMethod Count(ByRef lines, orderId As %String = "") As %Integer [ Private ]
{
	Set count = 0
	For n = 1:1:$Get(lines) {
		If (orderId = "") || ($List(lines(n), 2) = orderId) Set count = count + 1
	}
	Quit count
}

/// How many of the lines, of order <var>orderId</var> when it is given, are picked.
ClassMethod CountPicked(ByRef lines, ByRef picked, orderId As %String = "") As %Integer [ Private ]
{
	Set count = 0
	For n = 1:1:$Get(lines) {
		If $Data(picked(n)) && ((orderId = "") || ($List(lines(n), 2) = orderId)) Set count = count + 1
	}
	Quit count
}

/// The lots whose id starts with <var>typed</var>: the release's own lots, the supplied lots and the lots of the
/// workspace's receipts. <var>lots</var> holds each one's ingredient by <code>" "_lotId</code>; returns how many there are.
ClassMethod Find(workspaceId As %String, generation As %Integer, typed As %String, ByRef lines, Output lots) As %Integer [ Private ]
{
	Kill lots
	Quit:typed="" 0
	For n = 1:1:$Get(lines) {
		Set lotId = $List(lines(n), 5)
		If $ZConvert($Extract(lotId, 1, $Length(typed)), "L") = typed Set lots(" "_lotId) = $List(lines(n), 4)
	}
	Set rs = ..Rows("SELECT %EXACT(uid), %EXACT(productId) FROM SC_Data.ProductInventory WHERE uid %STARTSWITH ?", typed)
	While rs.%Next() {
		Set lots(" "_rs.%GetData(1)) = rs.%GetData(2)
	}
	Set rs = ..Rows("SELECT %EXACT(lotId), %EXACT(partId) FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND generation = ? AND lotId %STARTSWITH ?", workspaceId, generation, typed)
	While rs.%Next() {
		Set lots(" "_rs.%GetData(1)) = rs.%GetData(2)
	}
	Set count = 0, key = ""
	For {
		Set key = $Order(lots(key))
		Quit:key=""
		Set count = count + 1
	}
	Quit count
}

/// The expiry the release's manifest gives lot <var>lotId</var>, or "".
ClassMethod ExpiryInRelease(ByRef lines, lotId As %String) As %String [ Private ]
{
	Set expiry = ""
	For n = 1:1:$Get(lines) {
		If $List(lines(n), 5) = lotId Set expiry = $List(lines(n), 7) Quit
	}
	Quit expiry
}

/// The product's name of ingredient <var>partId</var>, or its id when it names none.
ClassMethod PartName(partId As %String) As %String [ Private ]
{
	Set rs = ..Rows("SELECT name FROM SC_Data.Product WHERE uid = ?", partId)
	Quit $Select(rs.%Next() && (rs.%GetData(1) '= ""): rs.%GetData(1), 1: partId)
}

/// Pick <var>pickId</var> (<code>pi-</code> and the row's id) when it is a pick of this release, else "".
ClassMethod Row(workspaceId As %String, generation As %Integer, releaseId As %String, pickId As %String) As Contrast.Data.Pick [ Private ]
{
	Quit:'$Match(pickId, "pi-[1-9][0-9]{0,17}") ""
	Set row = ##class(Contrast.Data.Pick).%OpenId($Extract(pickId, 4, *))
	Quit:'$IsObject(row) ""
	Quit:(row.workspaceId'=workspaceId)||(row.generation'=generation)||(row.releaseId'=releaseId) ""
	Quit row
}

/// A date <code>YYYY-MM-DD</code> as a person reads it: <code>4 Jan 2027</code>.
ClassMethod Day(date As %String) As %String [ Private ]
{
	Set h = $ZDateH($Extract(date, 1, 10), 3, , , , , , , "")
	Quit:h="" date
	Quit +$ZDate(h, 2)_" "_$Piece($ZDate(h, 2), " ", 2, 3)
}

/// Now, in UTC, as a time stamp.
ClassMethod Now() As %String [ Private ]
{
	Quit $ZDateTime($ZTimeStamp, 3, 1, 0)
}

/// A UTC time stamp as an instant of the API: <code>YYYY-MM-DDThh:mm:ssZ</code>.
ClassMethod Instant(stamp As %String) As %String [ Private ]
{
	Quit $Translate($Extract(stamp, 1, 19), " ", "T")_"Z"
}

/// Runs a statement and throws a server error of ours when it fails.
ClassMethod Rows(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the picks could not be read: SQLCODE "_rs.%SQLCODE))
	Quit rs
}

}
