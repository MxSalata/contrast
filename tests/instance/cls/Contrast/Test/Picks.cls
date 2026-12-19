/// Instance tests of the scans of a packing list: <code>POST /releases/{releaseId}/picks</code>,
/// <code>GET /releases/{releaseId}/picks</code> and <code>POST /releases/{releaseId}/picks/{pickId}/undo</code>, sent
/// through the gateway on a start with the release of the orders due now (F2), and the trace of each scan in the
/// production, from <code>Contrast.BS.PickScanner</code> to <code>Contrast.BO.PickRecorder</code>.
/// <p>They may run in any order on one instance: each reads the newest release of the base workspace, chooses its lots
/// from the release's own answer and the next-lot answers, never from figures typed here, and undoes every pick it made
/// before it ends. The reset's test releases the orders due now again after it.</p>
Class Contrast.Test.Picks Extends %UnitTest.TestCase
{

/// The workspace the tests work on: the base workspace.
Parameter WS = "base";

/// The engine's reasons for passing a lot over that mean it may not ship.
Parameter NOSHIP = ",expired,shelf_life_too_short,";

/// The first line of the list, typed as the sheet prints its lot (its first 8 characters), is picked for the first
/// order in queue order with the quantity the release reserved; one pick row is written.
Method TestPicksTheFirstLine()
{
	If '..Lines(.releaseId, .lines) Quit
	Set line = lines(1), lotId = $List(line, 3)
	Set before = ..Count(releaseId, "picked"), rows = ..Count(releaseId)
	Set status = ..Scan(releaseId, $Extract(lotId, 1, 8), .answer)
	If '$$$AssertEquals(status, 200, "the scan answers 200: "_..Text(answer)) Quit
	Do $$$AssertEquals(answer.result, "picked", "the first line's lot is picked")
	Do $$$AssertEquals(answer.pick.position, $List(line, 1), "for the first order in queue order")
	Do $$$AssertEquals(answer.pick.orderId, $List(line, 2), "the first line's order")
	Do $$$AssertEquals(answer.pick.lotId, lotId, "the whole lot id")
	Do $$$AssertEquals(answer.pick.quantity, $List(line, 4), "the quantity the release reserved")
	Do $$$AssertEquals(answer.pick.source, "page", "the scan's source")
	Set nulls = ""
	For name = "reason", "lot", "useLot", "rule" { Set nulls = nulls_$ListBuild(answer.%GetTypeOf(name)) }
	Do $$$AssertEquals($ListToString(nulls), "null,null,null,null", "reason, lot, useLot and rule are null in the answer of a pick")
	Do $$$AssertEquals(answer.release.lines, lines, "the release's lines: "_lines)
	Do $$$AssertEquals(..Count(releaseId, "picked"), before + 1, "one line more is picked")
	Do $$$AssertTrue(..Count(releaseId) - rows <= 1, "at most one pick row is added (a line picked before and undone keeps its row)")
	Do $$$AssertTrue(answer.message [ ("Picked "_$List(line, 4)_" from lot "_$Extract(lotId, 1, 8)), "the sentence names the quantity and the lot: "_answer.message)
	Do ..UndoAll(releaseId)
}

/// Ten picks change no stock, reservation or plan: every reservation row, the reserved quantity of the product's lots,
/// the workspace's plan and revision are as they were.
Method TestChangesNoStock()
{
	If '..Lines(.releaseId, .lines) Quit
	Set before = ..Stock()
	Set made = 0
	For n = 1:1:lines {
		Quit:made=10
		Set status = ..Scan(releaseId, $List(lines(n), 3), .answer)
		If (status = 200) && (answer.result = "picked") Set made = made + 1
	}
	Do $$$AssertEquals(made, $Select(lines < 10: lines, 1: 10), "ten lines are picked (or every line of a shorter list)")
	Do $$$AssertEquals(..Stock(), before, "reservations, reserved quantities, the plan and the revision are unchanged")
	Do ..UndoAll(releaseId)
	Do $$$AssertEquals(..Stock(), before, "and unchanged after the undo")
}

/// A free lot that may ship, of an ingredient the release takes, outside it, expiring after the release's earliest lot
/// of that ingredient: refused, <code>earlier_lot_first</code>, naming the release's lot.
Method TestEarlierLotFirst()
{
	If '..Lines(.releaseId, .lines) Quit
	If '..Outside(.lines, "later", .partId, .lotId, .useLot) {
		Do $$$AssertSkipped("no free lot that may ship outside the release expires after a lot the release takes")
		Quit
	}
	Set status = ..Scan(releaseId, $Extract(lotId, 1, 8), .answer)
	If '$$$AssertEquals(status, 200, "the scan answers 200: "_..Text(answer)) Quit
	Do $$$AssertEquals(answer.result_" "_answer.reason, "refused earlier_lot_first", "a later lot of "_partId_" is refused")
	Do $$$AssertEquals(answer.useLot.lotId, useLot, "the answer names the release's lot to use first")
	Do $$$AssertEquals(answer.lot.lotId, lotId, "and the lot typed")
	Do $$$AssertTrue(answer.message [ ("Use lot "_$Extract(useLot, 1, 8)_" first"), "the sentence: "_answer.message)
	Do $$$AssertEquals(..Count(releaseId, "picked"), 0, "nothing is picked")
}

/// A lot of an ingredient the release takes that the lot rule passes over as expired or as too short a shelf life:
/// refused, <code>may_not_ship</code>, tested before the earlier-lot rule. Under the default reading of the shelf
/// life's last day, the lot that expires on the 21st day is one.
Method TestMayNotShip()
{
	If '..Lines(.releaseId, .lines) Quit
	If '..Outside(.lines, "noship", .partId, .lotId, , .why) {
		Do $$$AssertSkipped("no lot of an ingredient the release takes is passed over as expired or too short a shelf life")
		Quit
	}
	Set status = ..Scan(releaseId, lotId, .answer)
	If '$$$AssertEquals(status, 200, "the scan answers 200: "_..Text(answer)) Quit
	Do $$$AssertEquals(answer.result_" "_answer.reason, "refused may_not_ship", "lot "_lotId_" ("_why_") is refused")
	Do $$$AssertEquals(answer.lot.status, why, "with the rule's reason")
	Do $$$AssertTrue($IsObject(answer.rule) && (answer.rule.shelfLifeDays > 0), "and the rule it fails: "_..Text(answer.rule))
	Do $$$AssertEquals(..Count(releaseId, "picked"), 0, "nothing is picked")
}

/// A lot whose every line is picked: refused, <code>already_picked</code>.
Method TestAlreadyPicked()
{
	If '..Lines(.releaseId, .lines) Quit
	Set lotId = $List(lines(1), 3), times = 0
	For n = 1:1:lines { Set:$List(lines(n), 3)=lotId times = times + 1 }
	For i = 1:1:times {
		Set status = ..Scan(releaseId, lotId, .answer)
		Do $$$AssertEquals(status_" "_answer.result, "200 picked", "line "_i_" of "_times_" of lot "_lotId_" is picked")
	}
	Set status = ..Scan(releaseId, lotId, .answer)
	Do $$$AssertEquals(status_" "_answer.result_" "_answer.reason, "200 refused already_picked", "then the lot is refused as picked: "_..Text(answer))
	Do ..UndoAll(releaseId)
}

/// A code that names no lot, and one that names more than one: refused by name.
Method TestAmbiguousAndUnknown()
{
	If '..Lines(.releaseId, .lines) Quit
	Set status = ..Scan(releaseId, "zz-no-lot", .answer)
	Do $$$AssertEquals(status_" "_answer.result_" "_answer.reason, "200 refused unknown_code", "an unknown code: "_..Text(answer))
	// A first character two lots share, read from the product's lots.
	Set prefix = ##class(Contrast.Test.Release).Value("SELECT TOP 1 SUBSTRING(%EXACT(uid), 1, 1) FROM SC_Data.ProductInventory GROUP BY SUBSTRING(%EXACT(uid), 1, 1) HAVING COUNT(*) > 1")
	If '$$$AssertNotEquals(prefix, "", "two lots share a first character") Quit
	Set status = ..Scan(releaseId, prefix, .answer)
	Do $$$AssertEquals(status_" "_answer.result_" "_answer.reason, "200 refused ambiguous_code", "a code two lots start with: "_..Text(answer))
	Set status = ..Scan(releaseId, "", .answer)
	Do $$$AssertEquals(status_" "_##class(Contrast.Test.Release).Code(answer), "400 bad_request", "an empty code is a bad request")
	Do $$$AssertEquals(..Count(releaseId, "picked"), 0, "nothing is picked")
}

/// The printed code of another release's list: refused, <code>another_release</code>; the same code of this release
/// picks.
Method TestAnotherReleaseCode()
{
	If '..Lines(.releaseId, .lines) Quit
	Set line = lines(1), code = "rel-0-1 "_$List(line, 5)_" "_$List(line, 3)
	Set status = ..Scan(releaseId, code, .answer)
	Do $$$AssertEquals(status_" "_answer.result_" "_answer.reason, "200 refused another_release", "a code of release rel-0-1: "_..Text(answer))
	Set status = ..Scan(releaseId, releaseId_" "_$List(line, 5)_" "_$List(line, 3), .answer)
	Do $$$AssertEquals(status_" "_answer.result, "200 picked", "the code of this release picks: "_..Text(answer))
	Do ..UndoAll(releaseId)
}

/// A pick undone keeps its row as undone; scanned again, the same row is picked again; undone twice, refused.
Method TestUndoThenPickAgain()
{
	If '..Lines(.releaseId, .lines) Quit
	Set status = ..Scan(releaseId, $List(lines(1), 3), .answer)
	If '$$$AssertEquals(status_" "_answer.result, "200 picked", "the first line is picked") Quit
	Set pickId = answer.pick.pickId, picked = answer.release.picked
	Set status = ..Undo(releaseId, pickId, .answer)
	Do $$$AssertEquals(status_" "_answer.result_" "_answer.pick.state, "200 undone undone", "the undo answers undone: "_..Text(answer))
	Do $$$AssertEquals(answer.release.picked, picked - 1, "one line fewer is picked")
	Set status = ##class(Contrast.Test.Release).Http("GET", "/releases/"_releaseId_"/picks", , , , .list)
	Do $$$AssertEquals(status, 200, "GET picks answers 200")
	Do $$$AssertEquals(list.%GetTypeOf("context")_" "_list.%GetTypeOf("picks"), "object array", "GET picks answers its context and its picks")
	Set state = ""
	Set iter = list.picks.%GetIterator()
	While iter.%GetNext(, .one) { Set:one.pickId=pickId state = one.state }
	Do $$$AssertEquals(state, "undone", "the list keeps the pick, undone")
	Set status = ..Scan(releaseId, $List(lines(1), 3), .answer)
	Do $$$AssertEquals(status_" "_answer.result_" "_answer.pick.pickId, "200 picked "_pickId, "scanned again, the same pick is picked again")
	Do $$$AssertEquals(..Undo(releaseId, pickId, .answer)_" "_answer.result, "200 undone", "undone again")
	Do $$$AssertEquals(..Undo(releaseId, pickId, .answer)_" "_answer.result_" "_answer.reason, "200 refused not_picked", "an undo of a pick undone is refused")
	Do $$$AssertEquals(..Undo(releaseId, "pi-999999999", .answer)_" "_##class(Contrast.Test.Release).Code(answer), "404 not_found", "an undo of no pick: not_found")
}

/// The same request key twice: the first answer again, and one pick row.
Method TestReplayKey()
{
	If '..Lines(.releaseId, .lines) Quit
	Set key = ##class(Contrast.Test.Release).NewKey(), before = ..Count(releaseId, "picked")
	Set body = {"code": ($List(lines(1), 3)), "source": "api"}
	Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/"_releaseId_"/picks", body, key, , .answer, , .text)
	Do $$$AssertEquals(status_" "_answer.result, "200 picked", "the scan picks: "_..Text(answer))
	Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/"_releaseId_"/picks", body, key, , .again, .headers, .againText)
	Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "200 true", "the same key answers again, replayed")
	Do $$$AssertEquals(againText, text, "with the first answer, byte for byte")
	Do $$$AssertEquals(..Count(releaseId, "picked"), before + 1, "one line is picked, once")
	Do ..UndoAll(releaseId)
}

/// Two jobs scan the same lot at once: two different lines are picked.
Method TestTwoAtOnce()
{
	If '..Lines(.releaseId, .lines) Quit
	Set lotId = ""
	For n = 1:1:lines {
		Set times = 0
		For m = 1:1:lines { Set:$List(lines(m), 3)=$List(lines(n), 3) times = times + 1 }
		If times > 1 Set lotId = $List(lines(n), 3) Quit
	}
	If lotId = "" Do $$$AssertSkipped("no lot of the release has two lines") Quit
	Kill ^IRIS.Temp.ContrastPickTest
	Job ##class(Contrast.Test.Picks).ScanJob(releaseId, lotId, "a")
	Job ##class(Contrast.Test.Picks).ScanJob(releaseId, lotId, "b")
	For i = 1:1:600 { Quit:$Data(^IRIS.Temp.ContrastPickTest("a"))&&$Data(^IRIS.Temp.ContrastPickTest("b"))  Hang 0.1 }
	Set a = ##class(Contrast.Test.Release).Json($Get(^IRIS.Temp.ContrastPickTest("a"))), b = ##class(Contrast.Test.Release).Json($Get(^IRIS.Temp.ContrastPickTest("b")))
	Kill ^IRIS.Temp.ContrastPickTest
	If '$$$AssertTrue($IsObject(a) && $IsObject(b), "both scans answered") Quit
	Do $$$AssertEquals(a.result_" "_b.result, "picked picked", "both are picked")
	Do $$$AssertNotEquals(a.pick.orderId, b.pick.orderId, "for two different lines")
	Do ..UndoAll(releaseId)
}

/// One scan of <method>TestTwoAtOnce</method>; its answer goes in a temporary global under <var>slot</var>.
ClassMethod ScanJob(releaseId As %String, lotId As %String, slot As %String)
{
	Do ##class(Contrast.Test.Release).Http("POST", "/releases/"_releaseId_"/picks", {"code": (lotId)}, ##class(Contrast.Test.Release).NewKey(), , , , .text)
	Set ^IRIS.Temp.ContrastPickTest(slot) = text
}

/// A cancelled release: a scan is refused with <code>invalid_state</code>, and its picks are still read. An unknown
/// release: <code>not_found</code>.
Method TestCancelledRelease()
{
	Set ids = ##class(Contrast.Test.Release).ReadyOrders(1)
	If '$$$AssertEquals(ids.%Size(), 1, "a ready order to release") Quit
	Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .preview)
	If '$$$AssertEquals(status, 200, "the preview answers 200: "_..Text(preview)) Quit
	Set status = ##class(Contrast.Test.Release).Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ##class(Contrast.Test.Release).NewKey(), , .made)
	If '$$$AssertEquals(status, 201, "the release answers 201: "_..Text(made)) Quit
	Set releaseId = made.release.releaseId, lotId = made.release.orders.%Get(0).picks.%Get(0).lotId
	Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/"_releaseId_"/cancel", {}, ##class(Contrast.Test.Release).NewKey(), , .answer)
	If '$$$AssertEquals(status, 200, "the cancel answers 200: "_..Text(answer)) Quit
	Set status = ..Scan(releaseId, lotId, .answer)
	Do $$$AssertEquals(status_" "_##class(Contrast.Test.Release).Code(answer), "409 invalid_state", "a scan of a cancelled release: "_..Text(answer))
	Set status = ##class(Contrast.Test.Release).Http("GET", "/releases/"_releaseId_"/picks", , , , .list)
	Do $$$AssertEquals(status_" "_list.picked, "200 0", "its picks are read")
	Set status = ..Scan("rel-1-999", lotId, .answer)
	Do $$$AssertEquals(status_" "_##class(Contrast.Test.Release).Code(answer), "404 not_found", "a scan of no release: not_found")
}

/// After a reset the release of the orders due now made again holds no pick, and the release before it is of an
/// ended generation.
Method TestResetClears()
{
	If '..Lines(.releaseId, .lines) Quit
	Set status = ..Scan(releaseId, $List(lines(1), 3), .answer)
	If '$$$AssertEquals(status_" "_answer.result, "200 picked", "a pick before the reset") Quit
	Set status = ##class(Contrast.Test.Release).Http("POST", "/workspace/reset", "", ##class(Contrast.Test.Release).NewKey(), , .reset)
	If '$$$AssertEquals(status, 200, "the reset answers 200: "_..Text(reset)) Quit
	Set status = ##class(Contrast.Test.Release).Http("GET", "/releases/"_releaseId_"/picks", , , , .old)
	Do $$$AssertEquals(status_" "_##class(Contrast.Test.Release).Code(old), "409 generation_ended", "the release before the reset is of an ended generation")
	Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .preview)
	If '$$$AssertEquals(status, 200, "the preview of the orders due now answers 200: "_..Text(preview)) Quit
	Set status = ##class(Contrast.Test.Release).Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ##class(Contrast.Test.Release).NewKey(), , .made)
	If '$$$AssertEquals(status, 201, "they are released again: "_..Text(made)) Quit
	Set status = ##class(Contrast.Test.Release).Http("GET", "/releases/"_made.release.releaseId_"/picks", , , , .list)
	Do $$$AssertEquals(status_" "_list.picked_" "_list.picks.%Size(), "200 0 0", "the new release holds no pick")
	Do $$$AssertEquals(list.lines, lines, "and as many lines as before")
}

/// One scan is one session of the production's message trace: the request from Contrast.BS.PickScanner to
/// Contrast.BO.PickRecorder and its response.
Method TestTrace()
{
	If '..Lines(.releaseId, .lines) Quit
	Set last = +##class(Contrast.Test.Release).Value("SELECT MAX(ID) FROM Ens.MessageHeader")
	Set status = ..Scan(releaseId, $List(lines(1), 3), .answer)
	If '$$$AssertEquals(status_" "_answer.result, "200 picked", "the scan picks") Quit
	Set rs = ##class(Contrast.Test.Release).Rows("SELECT SessionId, SourceConfigName, TargetConfigName, MessageBodyClassName, Type FROM Ens.MessageHeader WHERE ID > ? AND (SourceConfigName = 'Contrast.BS.PickScanner' OR SourceConfigName = 'Contrast.BO.PickRecorder') ORDER BY ID", last)
	Set seen = "", session = ""
	While rs.%Next() {
		Set:session="" session = rs.SessionId
		Continue:rs.SessionId'=session
		Set seen = seen_$ListBuild(rs.SourceConfigName_">"_rs.TargetConfigName_" "_rs.MessageBodyClassName)
	}
	Do $$$AssertEquals($ListToString(seen, ", "), "Contrast.BS.PickScanner>Contrast.BO.PickRecorder Contrast.BO.PickRequest, Contrast.BO.PickRecorder>Contrast.BS.PickScanner Contrast.BO.PickResponse", "the request and its response in one session")
	Set body = ##class(Contrast.Test.Release).Value("SELECT MessageBodyId FROM Ens.MessageHeader WHERE SessionId = ? AND MessageBodyClassName = 'Contrast.BO.PickResponse'", session)
	Set response = ##class(Contrast.BO.PickResponse).%OpenId(body)
	If $$$AssertTrue($IsObject(response), "the response is kept") {
		Do $$$AssertEquals(response.result_" "_response.lotId_" "_response.quantity, "picked "_$List(lines(1), 3)_" "_$List(lines(1), 4), "it carries the pick in plain properties")
	}
	Do ..UndoAll(releaseId)
}

/// The list names lots a scan of it refuses, for a person with no scanner: the first a later lot of an ingredient the
/// release takes, refused as <code>earlier_lot_first</code> when its printed code is scanned; a second, where the
/// reading in force passes a lot over, refused as <code>may_not_ship</code>. None of them is a lot of the release, and
/// scanning them writes no pick.
Method TestTryRefused()
{
	If '..Lines(.releaseId, .lines) Quit
	For n = 1:1:lines { Set in(" "_$List(lines(n), 3)) = "" }
	Set status = ##class(Contrast.Test.Release).Http("GET", "/releases/"_releaseId_"/picks", , , , .list)
	If '$$$AssertEquals(status, 200, "the picks are read") Quit
	If '$$$AssertEquals(list.%GetTypeOf("tryRefused"), "array", "the list names lots to try") Quit
	Set tries = list.tryRefused
	If '$$$AssertTrue((tries.%Size() >= 1) && (tries.%Size() <= 2), "one or two lots: "_tries.%Size()) Quit
	Do $$$AssertEquals(tries.%Get(0).reason, "earlier_lot_first", "the first is a later lot")
	Set rows = ..Count(releaseId)
	For i = 0:1:tries.%Size() - 1 {
		Set try = tries.%Get(i)
		Do $$$AssertNotTrue($Data(in(" "_try.lotId)), "lot "_try.lotId_" is not one of the release's")
		Do $$$AssertEquals(try.code, releaseId_" "_try.partId_" "_try.lotId, "the code is the printed code of the lot")
		Set status = ..Scan(releaseId, try.code, .answer)
		Do $$$AssertEquals(status_" "_answer.result_" "_answer.reason, "200 refused "_try.reason, "its scan is refused as the list says: "_..Text(answer))
		Do $$$AssertEquals(answer.lot.lotId, try.lotId, "the refusal names the lot")
	}
	Do $$$AssertEquals(..Count(releaseId), rows, "no pick row is written")
	// Picking the lot the refusal names first still leaves the later lot refused while that lot has a line to pick.
	Set status = ..Scan(releaseId, tries.%Get(0).code, .first)
	Set useLot = first.useLot.lotId
	Set status = ..Scan(releaseId, useLot, .picked)
	If $$$AssertEquals(picked.result, "picked", "the earlier lot picks its first line") {
		Set status = ##class(Contrast.Test.Release).Http("GET", "/releases/"_releaseId_"/picks", , , , .after)
		Do $$$AssertEquals(after.tryRefused.%Get(0).reason, "earlier_lot_first", "after a pick the list still names a later lot")
	}
	Do ..UndoAll(releaseId)
}

/// The answer of a scan names the session of the product's message trace that carried it, with the product's visual
/// trace of it on a local install.
Method TestTraceReference()
{
	If '..Lines(.releaseId, .lines) Quit
	Set last = +##class(Contrast.Test.Release).Value("SELECT MAX(ID) FROM Ens.MessageHeader")
	Set status = ..Scan(releaseId, $List(lines(1), 3), .answer)
	If '$$$AssertEquals(status_" "_answer.result, "200 picked", "the scan picks") Quit
	Set session = ##class(Contrast.Test.Release).Value("SELECT MIN(SessionId) FROM Ens.MessageHeader WHERE ID > ? AND SourceConfigName = 'Contrast.BS.PickScanner'", last)
	If $$$AssertEquals(answer.%GetTypeOf("trace"), "object", "the answer names its message") {
		Do $$$AssertEquals(answer.trace.sessionId, +session, "the session of the scan's request and response")
		Set app = $System.CSP.GetDefaultApp($Namespace)
		Do $$$AssertEquals(answer.trace.href, app_"/EnsPortal.VisualTrace.zen?SESSIONID="_session_"&$NAMESPACE="_$Namespace, "the visual trace of that session")
	}
	Set status = ..Scan(releaseId, "zzzzzzzz", .refused)
	Do $$$AssertTrue($IsObject(refused.trace) && (refused.trace.sessionId > answer.trace.sessionId), "a refusal names its own session too")
	Do ..UndoAll(releaseId)
}

/// The newest release of the base workspace, released, and its lines from its own answer in queue order:
/// <var>lines</var> the count, <var>lines(n)</var> <code>$ListBuild(position, orderId, lotId, quantity, partId,
/// expiry)</code>.
Method Lines(Output releaseId As %String, Output lines) As %Boolean
{
	Kill lines
	Set releaseId = ##class(Contrast.Test.Release).Value("SELECT TOP 1 id FROM Contrast_Data.Release WHERE workspaceId = ? AND state = 'released' ORDER BY approvedAt DESC, ID DESC", ..#WS)
	If '$$$AssertNotEquals(releaseId, "", "the base workspace holds a release") Quit 0
	Set status = ##class(Contrast.Test.Release).Http("GET", "/releases/"_releaseId, , , , .answer)
	If '$$$AssertEquals(status, 200, "GET the release answers 200") Quit 0
	Set iter = answer.release.orders.%GetIterator()
	While iter.%GetNext(, .order) { Set by(order.position) = order }
	Set position = "", lines = 0
	For {
		Set position = $Order(by(position), 1, order)
		Quit:position=""
		Set picks = order.picks.%GetIterator()
		While picks.%GetNext(, .pick) {
			Set lines($Increment(lines)) = $ListBuild(+position, order.orderId, pick.lotId, +pick.quantity, pick.partId, $Extract(pick.expiry, 1, 10))
		}
	}
	Quit $$$AssertTrue(lines > 0, "the release has "_lines_" lines")
}

/// A lot outside the release of an ingredient it takes: with <var>kind</var> <code>later</code>, a free lot that may
/// ship and expires after the release's earliest lot of that ingredient (<var>useLot</var>); with <code>noship</code>,
/// one the next-lot answer passes over as expired or too short a shelf life (<var>why</var>). Read from
/// <code>GET /parts/{partId}/next-lot</code>.
Method Outside(ByRef lines, kind As %String, Output partId As %String, Output lotId As %String, Output useLot As %String, Output why As %String) As %Boolean
{
	Set (partId, lotId, useLot, why) = ""
	For n = 1:1:lines {
		Set in(" "_$List(lines(n), 3)) = ""
		Set p = $List(lines(n), 5), expiry = $List(lines(n), 6)
		If '$Data(first(" "_p)) || ($List(first(" "_p), 2) ]] expiry) Set first(" "_p) = $ListBuild($List(lines(n), 3), expiry)
	}
	Set p = ""
	For {
		Set p = $Order(first(p))
		Quit:(p="")||(lotId'="")
		Set status = ##class(Contrast.Test.Release).Http("GET", "/parts/"_$Extract(p, 2, *)_"/next-lot", , , , .answer)
		Continue:status'=200
		For list = "candidates", "skipped" {
			Set iter = answer.%Get(list).%GetIterator()
			While (lotId = "") && iter.%GetNext(, .lot) {
				Continue:$Data(in(" "_lot.lotId))
				If kind = "noship" {
					If ..#NOSHIP [ (","_lot.status_",") Set lotId = lot.lotId, why = lot.status
				} ElseIf (list = "candidates") && (lot.freeQuantity > 0) && ($Extract(lot.expiry, 1, 10) ]] $List(first(p), 2)) {
					Set lotId = lot.lotId, useLot = $List(first(p), 1)
				}
			}
		}
		Set:lotId'="" partId = $Extract(p, 2, *)
	}
	Quit lotId '= ""
}

/// Sends one scan from the page.
ClassMethod Scan(releaseId As %String, code As %String, Output answer As %DynamicObject) As %Integer
{
	Quit ##class(Contrast.Test.Release).Http("POST", "/releases/"_releaseId_"/picks", {"code": (code), "source": "page"}, ##class(Contrast.Test.Release).NewKey(), , .answer)
}

/// Undoes one pick.
ClassMethod Undo(releaseId As %String, pickId As %String, Output answer As %DynamicObject) As %Integer
{
	Quit ##class(Contrast.Test.Release).Http("POST", "/releases/"_releaseId_"/picks/"_pickId_"/undo", "", ##class(Contrast.Test.Release).NewKey(), , .answer)
}

/// Undoes every pick of the release still picked, so the next test starts with none.
Method UndoAll(releaseId As %String)
{
	Set rs = ##class(Contrast.Test.Release).Rows("SELECT ID FROM Contrast_Data.Pick WHERE workspaceId = ? AND releaseId = ? AND state = 'picked'", ..#WS, releaseId)
	While rs.%Next() {
		Do $$$AssertEquals(..Undo(releaseId, "pi-"_rs.ID, .answer), 200, "pick pi-"_rs.ID_" is undone")
	}
}

/// The pick rows of the release, in <var>state</var> when it is given.
ClassMethod Count(releaseId As %String, state As %String = "") As %Integer
{
	If state = "" Quit +##class(Contrast.Test.Release).Value("SELECT COUNT(*) FROM Contrast_Data.Pick WHERE workspaceId = ? AND releaseId = ?", ..#WS, releaseId)
	Quit +##class(Contrast.Test.Release).Value("SELECT COUNT(*) FROM Contrast_Data.Pick WHERE workspaceId = ? AND releaseId = ? AND state = ?", ..#WS, releaseId, state)
}

/// What a pick must never change, as one text: every reservation row of the workspace, the product's reserved
/// quantities, and the workspace's plan and revision.
ClassMethod Stock() As %String
{
	Set out = "", rs = ##class(Contrast.Test.Release).Rows("SELECT ID, %EXACT(lotId), quantity, state FROM Contrast_Data.Reservation WHERE workspaceId = ? ORDER BY ID", ..#WS)
	While rs.%Next() { Set out = out_rs.%GetData(1)_":"_rs.%GetData(2)_":"_rs.%GetData(3)_":"_rs.%GetData(4)_";" }
	Set out = $System.Encryption.Base64Encode($System.Encryption.SHAHash(256, out))
	Quit out_" reserved "_##class(Contrast.Test.Release).Value("SELECT SUM(quantityReserved) FROM SC_Data.ProductInventory")_" plan "_##class(Contrast.Test.Release).Ws("currentPlanId")_" revision "_##class(Contrast.Test.Release).Ws("revision")
}

/// An answer as text for a message, cut short.
ClassMethod Text(answer) As %String
{
	Quit ##class(Contrast.Test.Release).Text(answer)
}

}
