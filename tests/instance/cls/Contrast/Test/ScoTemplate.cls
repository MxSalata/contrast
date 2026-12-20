/// Instance tests of Contrast's Scenario Analysis template <code>ContrastDeliveries</code> on a ready instance with the
/// contest data: the install step and its check, the template's replacement, the clean-up task, and real runs in the
/// product of today's 117 packs and the late 440 packs on the base workspace, read back from the run's record and its
/// notes and compared with Contrast's own effect of the same deliveries.
/// <p>Each of the three shared runs (the two deliveries; the 117 alone; the two with single-part delivery on) is
/// started the first time a method reads it and waited for there (<method>Done</method>), then kept for the other
/// methods, so the methods run in any order, alone or together. Every run the class started is cleaned up at the end
/// by resolving it with its hold snapshot. The methods that change the template or the clean-up task put them back as
/// the install step leaves them.</p>
Class Contrast.Test.ScoTemplate Extends %UnitTest.TestCase
{

/// Today's 117 packs: one line, candy canes.
Parameter TODAY = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// The late 440 packs: three lines, candy canes 440, PART002 370 and PART015 60.
Parameter LATE = "d9882c88-e199-4d8b-a7c6-42243814230c";

/// The part of the shortage both deliveries carry.
Parameter PART = "PART001";

/// The workspace the runs read.
Parameter WORKSPACE = "base";

/// Seconds a run is waited for: the product's queue picks runs up on its own schedule.
Parameter WAIT = 150;

/// The correlation id of the class's product calls.
Parameter CID = "c-scotemplate-test-00000000000001";

/// The runs the class started, by key: the uid the product gave each, and the record once complete.
Property Runs As %String [ MultiDimensional ];

/// The live fingerprint before any run of the class.
Property LiveBefore As %String;

/// The base workspace's generation when the runs started.
Property Generation As %Integer;

/// Notes the live fingerprint and the base workspace's generation before any run of the class.
Method OnBeforeAllTests() As %Status
{
	Set ..LiveBefore = ..Live()
	Set ..Generation = ..WorkspaceGeneration()
	Quit $$$OK
}

/// Cleans up every run the class started, each resolved with its hold snapshot.
Method OnAfterAllTests() As %Status
{
	Set key = ""
	For {
		Set key = $Order(..Runs(key), 1, uid)
		Quit:key=""
		Set record = ..Done(key)
		Continue:'$IsObject(record)
		Set hold = ..Option(record, "ContrastHold")
		Continue:'$IsObject(hold)
		Do ##class(Contrast.Product.Scenario).CleanRun(uid, hold.snapshotId, ..#CID, .httpStatus, .message)
	}
	Quit $$$OK
}

/// After the product loop stage the product holds the template, equal to ours on every member the install sets, and
/// the marker reads verified.
Method TestPostedAfterStep()
{
	Do $$$AssertEquals($Get(^Contrast.Config("scoTemplate")), "verified", "the marker reads verified")
	Set sc = ##class(Contrast.Product.Scenario).ReadTemplate("ContrastDeliveries", ..#CID, .httpStatus, .message, .template)
	Do $$$AssertStatusOK(sc, "the product answered the read")
	Do $$$AssertEquals(httpStatus, 200, "the product holds template ContrastDeliveries (" _ message _ ")")
	Do $$$AssertEquals(##class(Contrast.Stage.Scenario).Differs(##class(Contrast.SAM.Deliveries).Template(), template), "", "equal to ours")
	Do $$$AssertEquals($Get(^Contrast.Config("scoTemplate", "detail")), "", "no failure kept")
}

/// A second run of the step finds the template equal and posts nothing: the product's version is unchanged.
Method TestSecondStepEqual()
{
	Do ##class(Contrast.Product.Scenario).ReadTemplate("ContrastDeliveries", ..#CID, .httpStatus, .message, .before)
	Do $$$AssertStatusOK(##class(Contrast.Stage.Scenario).Run(.detail), "the step returns OK")
	Do $$$AssertTrue(detail [ "template ContrastDeliveries already installed", "it says the template was already installed: " _ detail)
	Do ##class(Contrast.Product.Scenario).ReadTemplate("ContrastDeliveries", ..#CID, .httpStatus, .message, .after)
	If '$$$AssertTrue($IsObject(before) && $IsObject(after), "the template reads before and after") Quit
	Do $$$AssertEquals(after.version, before.version, "the product's version is unchanged (" _ after.version _ ")")
	Do $$$AssertEquals(after.recordCreatedTime, before.recordCreatedTime, "the same template, not posted again")
	Do $$$AssertEquals($Get(^Contrast.Config("scoTemplate")), "verified", "the marker reads verified")
}

/// A template the product holds that differs from ours (here the hold rule takes a parameter) is replaced: the step
/// removes the template and its parts, posts ours, and says what differed; it reads back equal.
Method TestChangedReplacedByDeleteThenPost()
{
	Set changed = ##class(Contrast.SAM.Deliveries).Template()
	Do changed.transformation.rules.%Get(1).%Set("parameters", ["together"])
	If '$$$AssertStatusOK(##class(Contrast.Product.Scenario).DeleteTemplateParts(..#CID, .removed), "the template removed (" _ $Get(removed) _ ")") Quit
	Set sc = ##class(Contrast.Product.Scenario).PostTemplate(changed, ..#CID, .httpStatus, .message)
	If '$$$AssertEquals(httpStatus, 201, "a changed template posted (" _ message _ ")") Quit
	Do ##class(Contrast.Product.Scenario).ReadTemplate("ContrastDeliveries", ..#CID, .httpStatus, .message, .held)
	Do $$$AssertEquals(##class(Contrast.Stage.Scenario).Differs(##class(Contrast.SAM.Deliveries).Template(), held), "rule ContrastHold parameters", "it differs from ours in the hold rule's parameters")
	Do $$$AssertStatusOK(##class(Contrast.Stage.Scenario).Run(.detail), "the step returns OK")
	Do $$$AssertEquals($Piece(detail, ",", 1), "template ContrastDeliveries replaced (rule ContrastHold parameters)", "it says it replaced the template and why: " _ detail)
	Do ##class(Contrast.Product.Scenario).ReadTemplate("ContrastDeliveries", ..#CID, .httpStatus, .message, .now)
	Do $$$AssertEquals(##class(Contrast.Stage.Scenario).Differs(##class(Contrast.SAM.Deliveries).Template(), now), "", "the template reads back equal to ours")
	Do $$$AssertEquals($Get(^Contrast.Config("scoTemplate")), "verified", "the marker reads verified")
}

/// When the product does not answer, the step still returns OK, the marker reads failed with the reason kept, and
/// the feature is off; a later step with the product answering sets it verified again.
Method TestRefusedSwitchesOff()
{
	Set name = "CONTRAST_PRODUCT_API_BASE", had = $Data(^Contrast.Config("setting", name), was) # 2
	Try {
		Set ^Contrast.Config("setting", name) = "http://127.0.0.1:1/api/SC"
		Set sc = ##class(Contrast.Stage.Scenario).Run(.detail)
		Do $$$AssertStatusOK(sc, "the step returns OK though the product does not answer")
		Do $$$AssertEquals($Get(^Contrast.Config("scoTemplate")), "failed", "the marker reads failed")
		Do $$$AssertEquals($Get(^Contrast.Config("scoTemplate", "detail")), detail, "the reason is kept: " _ detail)
		Do $$$AssertTrue(detail [ "did not answer", "it says the product did not answer")
		Set sc = ##class(Contrast.Stage.Scenario).Verify(.detail)
		Do $$$AssertStatusOK(sc, "the check returns OK too")
		Do $$$AssertEquals($Get(^Contrast.Config("scoTemplate")), "failed", "and leaves the marker failed: " _ detail)
	} Catch ex {
		Do $$$AssertTrue(0, "the test ran to its end: " _ ex.DisplayString())
	}
	If had { Set ^Contrast.Config("setting", name) = was } Else { Kill ^Contrast.Config("setting", name) }
	Do ##class(Contrast.Stage.Scenario).Run(.detail)
	Do $$$AssertEquals($Get(^Contrast.Config("scoTemplate")), "verified", "with the product answering the step sets it verified again: " _ detail)
}

/// The product's snapshot clean-up task is scheduled daily at 04:00 in this namespace; removed, the next step
/// schedules it again.
Method TestTaskScheduled()
{
	Set id = ##class(Contrast.Stage.Scenario).TaskId()
	If '$$$AssertTrue(id '= "", "the task Contrast delete old snapshots exists (" _ id _ ")") Quit
	Set task = ##class(%SYS.Task).%OpenId(id)
	Do $$$AssertEquals(task.TaskClass, "SC.Core.Tasks.DeleteOldSnapshots", "it runs the product's own task")
	Do $$$AssertEquals(task.NameSpace, $Namespace, "in this namespace")
	Do $$$AssertEquals(task.TimePeriod _ "/" _ task.DailyFrequency _ "/" _ task.DailyStartTime, "0/0/14400", "daily, once, at 04:00")
	Kill task
	Do $$$AssertStatusOK(##class(%SYS.Task).%DeleteId(id), "the task removed")
	Do ##class(Contrast.Stage.Scenario).Run(.detail)
	Do $$$AssertTrue(detail [ "the snapshot clean-up task scheduled", "the next step schedules it again: " _ detail)
	Do $$$AssertTrue(##class(Contrast.Stage.Scenario).Scheduled(), "the task exists again")
}

/// The two deliveries tried in one run: the 117 makes 56 orders ready and none short and is recommended; the 440 makes
/// 104 ready and 9 short, the same 9 orders as Contrast's own effect; the hold changes nothing. The same counts as
/// Contrast's effect for both.
Method TestRunFigures()
{
	Set record = ..Done("both")
	If '$$$AssertTrue($IsObject(record), "the run completed") Quit
	Do $$$AssertEquals(record.report.%Size(), 3, "three options: the 117, the 440 and the hold")
	Set today = ..Option(record, "ContrastReceive ( shipmentId : " _ ..#TODAY _ " )")
	Set late = ..Option(record, "ContrastReceive ( shipmentId : " _ ..#LATE _ " )")
	Set hold = ..Option(record, "ContrastHold")
	If '$$$AssertTrue($IsObject(today) && $IsObject(late) && $IsObject(hold), "each option is in the report") Quit
	Do $$$AssertEquals(..Impacts(today), "56/0", "the 117: 56 made ready, none made short")
	Do $$$AssertEquals(..Impacts(late), "104/9", "the 440: 104 made ready, 9 made short")
	Do $$$AssertEquals(..Impacts(hold), "0/0", "the hold: no change")
	Do $$$AssertEquals(record.recommendation, today.snapshotId, "the 117 recommended")
	For shipment = ..#TODAY, ..#LATE {
		Set effect = ##class(Contrast.Engine).Effect(..#WORKSPACE, ..Generation, shipment)
		Set option = $Select(shipment = ..#TODAY: today, 1: late)
		Do $$$AssertEquals(..Impacts(option), effect.ordersGained _ "/" _ effect.ordersLost, "the run's figures equal Contrast's effect of " _ shipment)
	}
	Set ids = ..Ids(##class(Contrast.Engine).Effect(..#WORKSPACE, ..Generation, ..#LATE).lost)
	Do $$$AssertEquals($ListLength(ids), 9, "Contrast's effect of the 440 makes 9 ready orders short")
}

/// The 117 alone: one receipt option and the hold, never a second empty option.
Method TestOneShipmentTwoOptions()
{
	Set record = ..Done("one")
	If '$$$AssertTrue($IsObject(record), "the run completed") Quit
	Do $$$AssertEquals(record.report.%Size(), 2, "two options")
	Do $$$AssertTrue($IsObject(..Option(record, "ContrastReceive ( shipmentId : " _ ..#TODAY _ " )")), "the 117's")
	Do $$$AssertTrue($IsObject(..Option(record, "ContrastHold")), "and the hold")
	Do $$$AssertEquals(..Impacts(..Option(record, "ContrastHold")), "0/0", "the hold changes nothing")
}

/// The run's notes on the 440's snapshot hold the 9 ready orders made short, one per note, equal to Contrast's
/// effect's in the same order, and the 104 orders made ready, equal as a set to Contrast's.
Method TestNotesHoldIds()
{
	Set record = ..Done("both")
	If '$$$AssertTrue($IsObject(record), "the run completed") Quit
	Set late = ..Option(record, "ContrastReceive ( shipmentId : " _ ..#LATE _ " )")
	If '$$$AssertTrue($IsObject(late), "the 440's option is in the report") Quit
	Do $$$AssertStatusOK(##class(Contrast.Product.Scenario).RunNotes(record.contextId, late.snapshotId, .notes), "its notes read")
	Set effect = ##class(Contrast.Engine).Effect(..#WORKSPACE, ..Generation, ..#LATE)
	Set lost = ..Ids(effect.lost), gained = ..Ids(effect.gained)
	Do $$$AssertEquals(notes.madeShort, 9, "madeShort is 9")
	Set noted = ""
	For i = 1:1:+notes.madeShort { Set noted = noted _ $ListBuild(notes.%Get("madeShort" _ i)) }
	Do $$$AssertEquals($ListToString(noted), $ListToString(lost), "madeShort1..9 are Contrast's 9, in its order")
	Do $$$AssertEquals(notes.madeReady, 104, "madeReady is 104")
	Set noted = ""
	For i = 1:1:+notes.madeReady { Set noted = noted _ $ListBuild(notes.%Get("madeReady" _ i)) }
	Do $$$AssertEquals(..Sorted(noted), ..Sorted(gained), "madeReady1..104 are Contrast's 104")
	Set today = ..Option(record, "ContrastReceive ( shipmentId : " _ ..#TODAY _ " )")
	Do ##class(Contrast.Product.Scenario).RunNotes(record.contextId, today.snapshotId, .notes)
	Do $$$AssertEquals(notes.madeReady _ "/" _ notes.madeShort, "56/0", "the 117's notes count 56 made ready and none short")
}

/// The 440's receipt noted its three lots: candy canes 440, PART002 370 and PART015 60, each a lot of Contrast's
/// receipt prefix for runs, with an expiry; the 117's noted one lot of 117.
Method TestReceivedNotes()
{
	Set record = ..Done("both")
	If '$$$AssertTrue($IsObject(record), "the run completed") Quit
	Set late = ..Option(record, "ContrastReceive ( shipmentId : " _ ..#LATE _ " )")
	Do ##class(Contrast.Product.Scenario).RunNotes(record.contextId, late.snapshotId, .notes)
	Do $$$AssertEquals(notes.received, 3, "three lots received")
	Do $$$AssertEquals(notes.receivedShipment, ..#LATE, "of the 440")
	Set parts = ""
	For i = 1:1:3 {
		Set lot = notes.%Get("received" _ i)
		Do $$$AssertTrue($Extract($Piece(lot, "|"), 1, 4) = "sam-", "lot " _ i _ " has the prefix sam-: " _ lot)
		Do $$$AssertTrue($Piece(lot, "|", 4) ? 4N1"-"2N1"-"2N1" "2N1":"2N1":"2N, "with an expiry: " _ $Piece(lot, "|", 4))
		Do $$$AssertTrue($Length(lot) <= 128, "within 128 characters")
		Set parts = parts _ $ListBuild($Piece(lot, "|", 2) _ " " _ $Piece(lot, "|", 3))
	}
	Do $$$AssertEquals(..Sorted(parts), "PART001 440,PART002 370,PART015 60", "candy canes 440, PART002 370, PART015 60")
	Set today = ..Option(record, "ContrastReceive ( shipmentId : " _ ..#TODAY _ " )")
	Do ##class(Contrast.Product.Scenario).RunNotes(record.contextId, today.snapshotId, .notes)
	Do $$$AssertEquals(notes.received _ " " _ $Piece(notes.received1, "|", 2, 3), "1 PART001|117", "the 117: one lot of 117 candy canes")
	Set hold = ..Option(record, "ContrastHold")
	Do ##class(Contrast.Product.Scenario).RunNotes(record.contextId, hold.snapshotId, .notes)
	Do $$$AssertEquals(notes.received, "", "the hold noted nothing received")
}

/// With single-part delivery on, the 440 (three parts) is refused before anything is written and left out of the
/// report; the 117 and the hold are there with their figures.
Method TestSinglePartRefuses()
{
	Set record = ..Done("single")
	If '$$$AssertTrue($IsObject(record), "the run completed") Quit
	Do $$$AssertNotTrue($IsObject(..Option(record, "ContrastReceive ( shipmentId : " _ ..#LATE _ " )")), "the 440's option is missing")
	Set today = ..Option(record, "ContrastReceive ( shipmentId : " _ ..#TODAY _ " )")
	Do $$$AssertTrue($IsObject(today), "the 117's is present")
	Do $$$AssertEquals(..Impacts(today), "56/0", "with its figures")
	Do $$$AssertTrue($IsObject(..Option(record, "ContrastHold")), "and the hold")
	Do $$$AssertEquals(record.report.%Size(), 2, "two options")
}

/// Live data is untouched by the runs: the ten tables' counts, the lots' quantities and the shipments' statuses are
/// as before.
Method TestLiveUntouched()
{
	For key = "both", "one", "single" {
		Do $$$AssertTrue($IsObject(..Done(key)), "run " _ key _ " completed")
	}
	Do $$$AssertEquals(..Live(), ..LiveBefore, "the live fingerprint is unchanged")
}

/// The two impacts share one comparison per run and snapshot, kept in <code>^||Contrast.SAM</code>: present after
/// the first impact, gone after the second. Run here on the 440's real snapshot, whose notes are already written.
Method TestCacheKilled()
{
	Set record = ..Done("both")
	If '$$$AssertTrue($IsObject(record), "the run completed") Quit
	Set late = ..Option(record, "ContrastReceive ( shipmentId : " _ ..#LATE _ " )")
	Set snapshot = ..Snapshot(late.snapshotId)
	If '$$$AssertTrue($IsObject(snapshot), "the 440's snapshot opens") Quit
	Set context = {"contextId": (record.contextId)}
	Kill ^||Contrast.SAM
	Set ready = ##class(Contrast.SAM.Deliveries).OrdersMadeReady(..#WORKSPACE, ..Generation, context, snapshot)
	Do $$$AssertEquals(ready, 104, "the first impact gives 104")
	Do $$$AssertTrue($Data(^||Contrast.SAM(record.contextId, snapshot.uid)), "the comparison is kept for the second")
	Set short = ##class(Contrast.SAM.Deliveries).ReadyOrdersMadeShort(..#WORKSPACE, ..Generation, context, snapshot)
	Do $$$AssertEquals(short, 9, "the second gives 9")
	Do $$$AssertEquals($Data(^||Contrast.SAM), 0, "and then the cache is empty")
	Do ##class(Contrast.Product.Scenario).RunNotes(record.contextId, late.snapshotId, .notes)
	Do $$$AssertEquals(notes.madeShort, 9, "the notes were not written twice")
	Set ready = ##class(Contrast.SAM.Deliveries).OrdersMadeReady(..#WORKSPACE, ..Generation + 1, context, snapshot)
	Do $$$AssertEquals(ready, -1, "a generation the workspace is no longer at gives -1")
	Kill ^||Contrast.SAM
}

/// The snapshot refuses a statement with a <code>%</code> function or <code>TOP</code> by throwing, and the reader's
/// wrapper lets that through; a plain statement runs.
Method TestQueryRefusalThrows()
{
	Set record = ..Done("one")
	If '$$$AssertTrue($IsObject(record), "the run completed") Quit
	Set snapshot = ..Snapshot(..Option(record, "ContrastHold").snapshotId)
	If '$$$AssertTrue($IsObject(snapshot), "the hold's snapshot opens") Quit
	Set rs = ##class(Contrast.SAM.Deliveries).Q(snapshot, "SELECT uid FROM SC_Data.ProductInventory WHERE productId = ?", ..#PART)
	Do $$$AssertTrue(rs.%Next(), "a plain statement runs")
	For sql = "SELECT TOP 1 uid FROM SC_Data.ProductInventory", "SELECT uid FROM SC_Data.ProductInventory WHERE %EXACT(uid) %STARTSWITH 'sam-'", "SELECT %ODBCOUT(expirationDate) FROM SC_Data.ProductInventory" {
		Set thrown = 0
		Try {
			Set rs = ##class(Contrast.SAM.Deliveries).Q(snapshot, sql)
		} Catch {
			Set thrown = 1
		}
		Do $$$AssertTrue(thrown, "refused by throwing: " _ sql)
	}
}

/// Cleaning a run up resolves it with its hold snapshot: the product answers 200, the run reads Resolved, its receipt
/// snapshots are no longer active, and live data is untouched. It needs the call action as an item of the production.
Method TestCleanLeavesLive()
{
	If '$$$AssertTrue(..ItemExists("Contrast.SAM.NoAction"), "the call action Contrast.SAM.NoAction is an item of the production") Quit
	Set before = ..Live()
	Set ..Runs("clean") = ..Start(..#TODAY _ "," _ ..#LATE, 0)
	Set record = ..Done("clean")
	If '$$$AssertTrue($IsObject(record), "the run completed") Quit
	Set hold = ..Option(record, "ContrastHold")
	Set sc = ##class(Contrast.Product.Scenario).CleanRun(..Runs("clean"), hold.snapshotId, ..#CID, .httpStatus, .message)
	Do $$$AssertStatusOK(sc, "the product answered the clean-up")
	Do $$$AssertEquals(httpStatus, 200, "with 200 (" _ message _ ")")
	// The product marks the run resolved once its call action has answered, which runs in the production.
	Set status = "", until = $ZHorolog + 20
	While $ZHorolog < until {
		Do ##class(Contrast.Product.Scenario).ReadRun(..Runs("clean"), ..#CID, .httpStatus, .message, .after, 5)
		Set status = $Select($IsObject(after): after.status, 1: "")
		Quit:status="Resolved"
		Hang 1
	}
	Do $$$AssertEquals(status, "Resolved", "the run reads Resolved")
	Do $$$AssertEquals($Select($IsObject(after): after.resolution, 1: ""), hold.snapshotId, "with the hold snapshot as its resolution")
	Set iter = record.report.%GetIterator()
	While iter.%GetNext(, .option) {
		Continue:option.transformationRuleName="ContrastHold"
		Do $$$AssertEquals(..Active(option.snapshotId), 0, "the receipt snapshot " _ option.snapshotId _ " is no longer active")
	}
	Do $$$AssertEquals(..Active(hold.snapshotId), 1, "the hold snapshot is kept")
	Do $$$AssertEquals(..Live(), before, "the live fingerprint is unchanged")
	Kill ..Runs("clean")
}

/// The uninstall's step removes the template and every part of it and the clean-up task, and clears the marker;
/// the install step then puts them back.
Method TestRemoveLeavesNoParts()
{
	Kill left
	Set sc = ##class(Contrast.Stage.Scenario).Remove(..#CID, .result, .detail, .left)
	Do $$$AssertStatusOK(sc, "the step returns OK")
	Do $$$AssertEquals(result, "done", "it says done: " _ detail)
	Do $$$AssertEquals($Get(left), "", "and leaves nothing")
	Set parts = ##class(Contrast.Product.Scenario).Parts(), p = 0
	While $ListNext(parts, p, part) {
		Do ##class(Contrast.Product.Scenario).ReadPart(part, .code)
		Do $$$AssertEquals(code, 404, $List(part, 1) _ " is gone")
	}
	Do $$$AssertNotTrue(##class(Contrast.Stage.Scenario).Scheduled(), "the clean-up task is gone")
	Do $$$AssertEquals($Data(^Contrast.Config("scoTemplate")), 0, "the marker is cleared")
	Set sc = ##class(Contrast.Stage.Scenario).Remove(..#CID, .result, .detail, .left)
	Do $$$AssertEquals(result _ ": " _ detail, "skipped: no Scenario Analysis template of Contrast's", "a second removal finds nothing")
	Do ##class(Contrast.Stage.Scenario).Run(.detail)
	Do $$$AssertEquals($Get(^Contrast.Config("scoTemplate")), "verified", "the install step puts it back: " _ detail)
}

/// The recommendation: fewer ready orders made short wins, then more orders made ready; equal figures are equal.
Method TestBetterFewestShortThenMostReady()
{
	Set d = "Contrast.SAM.Deliveries"
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", ..Pair(56, 0), ..Pair(104, 9)), "A", "56/0 beats 104/9: fewer made short")
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", ..Pair(104, 9), ..Pair(56, 0)), "B", "and the same the other way round")
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", ..Pair(56, 0), ..Pair(0, 0)), "A", "56/0 beats the hold: more made ready")
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", ..Pair(0, 0), ..Pair(58, 0)), "B", "58/0 beats the hold")
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", ..Pair(59, 1), ..Pair(0, 0)), "B", "the hold beats 59/1: none made short")
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", ..Pair(56, 0), ..Pair(56, 0)), "equal", "equal figures are equal")
}

/// An option whose figure is -1 (not worked out) never wins over one whose figures are known, even the hold's.
Method TestBetterMinusOneNeverWins()
{
	Set d = "Contrast.SAM.Deliveries"
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", ..Pair(-1, -1), ..Pair(0, 0)), "B", "-1/-1 loses to the hold")
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", ..Pair(104, 9), ..Pair(-1, -1)), "A", "and to 104/9")
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", ..Pair(56, -1), ..Pair(0, 3)), "B", "one figure -1 is enough to lose")
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", ..Pair(-1, -1), ..Pair(-1, -1)), "equal", "two unknown are equal")
	Do $$$AssertEquals($ClassMethod(d, "DeliveriesBetter", {}, ..Pair(0, 0)), "B", "an option with no figures loses")
}

// ---------------------------------------------------------------- helpers

/// An option as the product's comparator gives it: its impacts by name, as numbers.
ClassMethod Pair(ready As %Integer, short As %Integer) As %DynamicObject
{
	Quit {"ContrastOrdersMadeReady": (ready), "ContrastReadyOrdersMadeShort": (short)}
}

/// Starts a run of the template on the base workspace at its generation, for the comma list <var>ids</var>; returns
/// the uid the product gave the run, or "" when it was refused.
Method Start(ids As %String, singlePart As %Integer) As %String
{
	Set body = {"templateName": "ContrastDeliveries", "contexts": [
		{"parameterName": "shipmentIds", "value": (ids)},
		{"parameterName": "quantity", "value": "all"},
		{"parameterName": "partId", "value": (..#PART)},
		{"parameterName": "singlePart", "value": (singlePart _ "")},
		{"parameterName": "workspaceId", "value": (..#WORKSPACE)},
		{"parameterName": "generation", "value": (..Generation _ "")}]}
	Set sc = ##class(Contrast.Product.Scenario).StartRun(body, ..#CID, .httpStatus, .message, .answer)
	Do $$$LogMessage("run of " _ ids _ " (single part " _ singlePart _ "): " _ httpStatus _ " " _ message)
	Quit $Select($IsObject(answer): answer.uid, 1: "")
}

/// The record of run <var>key</var> once the product reads it Complete, waited for up to <parameter>WAIT</parameter>
/// seconds; "" when it never completed. A shared run (<code>both</code>, <code>one</code>, <code>single</code>) is
/// started here the first time it is asked for.
Method Done(key As %String) As %DynamicObject
{
	Quit:$Data(..Runs(key, "record"), record) record
	If '$Data(..Runs(key)) && ((key = "both") || (key = "one") || (key = "single")) {
		Set ..Runs(key) = ..Start($Select(key = "one": ..#TODAY, 1: ..#TODAY _ "," _ ..#LATE), (key = "single"))
	}
	Set uid = $Get(..Runs(key))
	Quit:uid="" ""
	Set record = "", until = $ZHorolog + ..#WAIT
	While $ZHorolog < until {
		Set sc = ##class(Contrast.Product.Scenario).ReadRun(uid, ..#CID, .httpStatus, .message, .record, 5)
		Quit:$IsObject(record)&&(record.status="Complete")
		Set record = ""
		Hang 1
	}
	Set:$IsObject(record) ..Runs(key, "record") = record
	Quit record
}

/// The option of <var>record</var> whose transformation is named <var>name</var>, or "".
ClassMethod Option(record As %DynamicObject, name As %String) As %DynamicObject
{
	Set found = "", iter = record.report.%GetIterator()
	While iter.%GetNext(, .option) {
		If option.transformationRuleName = name Set found = option Quit
	}
	Quit found
}

/// The option's two stored impacts as "ready/short".
ClassMethod Impacts(option As %DynamicObject) As %String
{
	Quit:'$IsObject(option) ""
	Set ready = "", short = "", iter = option.impactResultItems.%GetIterator()
	While iter.%GetNext(, .item) {
		Set:item.impactName="ContrastOrdersMadeReady" ready = item.impactResult
		Set:item.impactName="ContrastReadyOrdersMadeShort" short = item.impactResult
	}
	Quit ready _ "/" _ short
}

/// The order ids of an effect's list, in its order.
ClassMethod Ids(list As %DynamicArray) As %List
{
	Set ids = "", iter = list.%GetIterator()
	While iter.%GetNext(, .row) { Set ids = ids _ $ListBuild(row.orderId) }
	Quit ids
}

/// The elements of <var>list</var>, sorted, joined by commas.
ClassMethod Sorted(list As %List) As %String
{
	Kill seen
	Set p = 0
	While $ListNext(list, p, v) { Set seen(v) = "" }
	Set text = "", v = ""
	For { Set v = $Order(seen(v)) Quit:v=""  Set text = text _ $Select(text = "": "", 1: ",") _ v }
	Quit text
}

/// The product's snapshot <var>id</var>, or "".
ClassMethod Snapshot(id As %String) As SC.Core.Analytics.SAM.Data.Internal.Snapshot
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM SC_Core_Analytics_SAM_Data_Internal.Snapshot WHERE uid = ?", id)
	Quit:'rs.%Next() ""
	Quit ##class(SC.Core.Analytics.SAM.Data.Internal.Snapshot).%OpenId(rs.%GetData(1))
}

/// Whether snapshot <var>id</var> is active.
ClassMethod Active(id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT active FROM SC_Core_Analytics_SAM_Data_Internal.Snapshot WHERE uid = ?", id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Whether the product's production holds an item named <var>name</var>.
ClassMethod ItemExists(name As %String) As %Boolean
{
	Set production = ##class(Ens.Config.Production).%OpenId("SC.Core.BP.SCDefaultProduction"), found = 0
	Quit:'$IsObject(production) 0
	For i = 1:1:production.Items.Count() {
		If production.Items.GetAt(i).Name = name Set found = 1 Quit
	}
	Quit found
}

/// The base workspace's generation now.
ClassMethod WorkspaceGeneration() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ..#WORKSPACE)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: "")
}

/// The live fingerprint: the row counts of the ten tables the engine reads, then a checksum of every lot's uid,
/// quantity and reserved quantity and one of every shipment's uid and status, in uid order.
ClassMethod Live() As %String
{
	Set out = ""
	For t = "SalesOrder", "SalesOrderLine", "SalesShipmentLine", "BOM", "ProductInventory", "SupplyShipmentLine", "SupplyShipment", "Customer", "Product", "Supplier" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM SC_Data." _ t)
		Do rs.%Next()
		Set out = out _ t _ "=" _ rs.%GetData(1) _ " "
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, quantity, quantityReserved FROM SC_Data.ProductInventory ORDER BY uid")
	Set s = "", sum = 0
	While rs.%Next() { Set s = s _ rs.%GetData(1) _ ":" _ rs.%GetData(2) _ ":" _ rs.%GetData(3) _ ";", sum = sum + rs.%GetData(2) }
	Set out = out _ "invSum=" _ sum _ " invSha=" _ $Extract(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHA1Hash(s)), 1, 16)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, status FROM SC_Data.SupplyShipment ORDER BY uid")
	Set s = ""
	While rs.%Next() { Set s = s _ rs.%GetData(1) _ ":" _ rs.%GetData(2) _ ";" }
	Quit out _ " shipSha=" _ $Extract(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHA1Hash(s)), 1, 16)
}

}
