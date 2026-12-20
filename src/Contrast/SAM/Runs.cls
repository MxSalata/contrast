/// <p><b>In short.</b> The runs of a shortage's shown deliveries in Supply Chain Orchestrator's Scenario Analysis:
/// every write of <class>Contrast.Data.ScenarioRun</class>, the start of a run in the product, the reads of its run
/// record and notes, the answer both routes give (<class>Contrast.API.ScoRuns</class>), and the clean-up that hands a
/// finished run's snapshots back to the product.</p>
/// <p>A run asks the product to run template <code>ContrastDeliveries</code> with six short contexts: the shipments, the
/// quantity (<code>all</code>), the part, whether a delivery of several ingredients is tried
/// (<code>CONTRAST_SCO_SINGLE_PART</code>), the workspace and its generation. The product makes a snapshot per delivery
/// and one that receives nothing, receives each delivery in a snapshot of its own, runs Contrast's allocation rule there
/// and stores the figures and the changed orders as the run's notes. Every figure of a run shown here is read back from
/// the product's run record and those notes, never from Contrast's own cache; Contrast's own figures for the same
/// deliveries are put beside them.</p>
/// <p>Nothing here calls the product inside a transaction or while the workspace lock is held. A read of a run waits
/// at most the seconds it is given (2 on a page's read), under a lock of its own row taken with no wait, so two pages
/// that poll at once send the product one read.</p>
Class Contrast.SAM.Runs [ Abstract ]
{

/// The template every run of this class names.
Parameter TEMPLATE = "ContrastDeliveries";

/// The transformation rule that receives one delivery, as the product names it in a run's report.
Parameter RECEIVERULE = "ContrastReceive";

/// The transformation rule that receives nothing.
Parameter HOLDRULE = "ContrastHold";

/// The impact that counts the orders the received lots make ready.
Parameter READYIMPACT = "ContrastOrdersMadeReady";

/// The impact that counts the ready orders the received lots make short.
Parameter SHORTIMPACT = "ContrastReadyOrdersMadeShort";

/// How many seconds a page's read waits for the product, and how old a row's last read must be before it is read again.
Parameter READSECONDS = 2;

/// How many seconds the housekeeping pass waits for the product on each read.
Parameter SWEEPSECONDS = 5;

/// How long a finished run of an own workspace keeps its snapshots in the product before the pass cleans them, in
/// seconds.
Parameter KEEPSECONDS = 86400;

/// How long the pass goes on trying to clean a run, from when it was asked for, in seconds.
Parameter CLEANSECONDS = 604800;

/// The states of a run that is still going.
Parameter ACTIVESTATES = ",requested,queued,running,";

/// The states of a run that has ended.
Parameter FINALSTATES = ",complete,failed,retired,";

/// Whether runs are on: <code>CONTRAST_SCO_RUNS</code> is not <code>0</code> and the install step has verified the
/// template in the product.
ClassMethod Enabled() As %Boolean
{
	Quit (##class(Contrast.Setup).Setting("CONTRAST_SCO_RUNS") '= "0") && ($Get(^Contrast.Config("scoTemplate")) = "verified")
}

/// Writes the row of a new run, state <code>requested</code>, for the shipments <var>shipmentIds</var> (a JSON array or
/// a comma list, in the table's order) of episode <var>episodeId</var> of workspace <var>ws</var>'s generation
/// <var>generation</var>. Called under the workspace lock and inside the caller's transaction (the base run makes its
/// own). <var>kind</var> is <code>own</code> unless given. Returns the row's id in <var>rowId</var>. Throws nothing:
/// a failure is the status.
ClassMethod Create(ws As %DynamicObject, generation As %Integer, episodeId As %String, shipmentIds, cid As %String, Output rowId As %String, kind As %String = "own") As %Status
{
	Set sc = $$$OK, rowId = ""
	Try {
		Set workspaceId = ws.workspaceId
		Set list = ..JoinIds(shipmentIds)
		Set partId = ..EpisodePart(workspaceId, generation, episodeId)
		If partId = "" $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "No shortage by that name in this workspace."))
		Set context = ##class(Contrast.Workspace).Context(workspaceId)
		If '$IsObject(context) $$$ThrowStatus(##class(Contrast.Engine).Error("not_ready", {"failedChecks": ["plan"]}))
		Set part = ##class(Contrast.Engine).WorkspacePart(workspaceId, generation, "full")
		Set digest = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, $ZConvert(part.%ToJSON(), "O", "UTF8"))), "L")
		Set row = ##class(Contrast.Data.ScenarioRun).%New()
		Set row.id = "sr-"_generation_"-"_..Hex(6, "L")
		Set row.workspaceId = workspaceId, row.generation = generation, row.episodeId = episodeId, row.partId = partId
		Set row.kind = kind, row.planId = context.planId, row.inputDigest = digest, row.shipmentIds = list
		Set row.productRunUid = "CONTRAST-R-"_..Hex(12, "U"), row.state = "requested"
		Set row.requestedAt = ..Now(), row.correlationId = $Extract(cid, 1, 40)
		$$$ThrowOnError(row.%Save())
		Set rowId = row.id
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Starts the job that asks the product for run <var>rowId</var>, after the row is committed, waiting 2 seconds at most
/// for the job to start. A job that does not start marks the row <code>failed</code> (<code>start_refused</code>) at
/// once. Returns whether it started.
ClassMethod Spawn(rowId As %String) As %Boolean
{
	Set started = 0
	If ..Hook("refuseJob") {
		Set started = 0
	} Else {
		Job ##class(Contrast.SAM.Runs).StartJob(rowId)::2
		Set started = $Test
	}
	If 'started Do ..Fail(rowId, "start_refused", "the job that starts the run could not be started", ",requested,")
	Quit started
}

/// The job that starts run <var>rowId</var> in the product (<method>Start</method>). Whatever it meets, the row does not
/// stay <code>requested</code>: an error or anything thrown marks it <code>failed</code> (<code>start_refused</code>),
/// with the cause in the log.
ClassMethod StartJob(rowId As %String)
{
	Try {
		Set sc = ..Start(rowId)
		If $$$ISERR(sc) {
			Do ##class(Contrast.Log).Write("warn", "sco_run_not_started", rowId_": "_$Extract($System.Status.GetErrorText(sc), 1, 300))
			Do ..Fail(rowId, "start_refused", "the product was not asked to start the run", ",requested,")
		}
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "sco_run_not_started", rowId_": "_$Extract(ex.DisplayString(), 1, 300))
		Do ..Fail(rowId, "start_refused", "the product was not asked to start the run", ",requested,")
	}
	While $TLevel > 0 { TRollback 1 }
}

/// Starts run <var>rowId</var>, a row in <code>requested</code>: first the workspace's earlier runs of the same shortage
/// are cleaned (<method>Clean</method>), then the product is asked once to run the template, 10 seconds at most. A 2xx
/// answer moves the row to <code>queued</code>; any other answer, or none, to <code>failed</code>
/// (<code>start_refused</code>). The run's uid is the row's; when the product's answer names another uid, that one is
/// kept. Returns an error when the row cannot be read or written, and OK otherwise.
ClassMethod Start(rowId As %String) As %Status
{
	Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 0)
	If '$IsObject(row) Quit ##class(Contrast.Engine).Error("not_found", , "no run "_rowId)
	If row.state '= "requested" Quit $$$OK
	If ..Hook("throw") $$$ThrowStatus($$$ERROR($$$GeneralError, "test hook: the start job throws"))
	Set cid = row.correlationId
	Do ..CleanEarlier(row)

	Set body = ..Body(row)
	Set sc = ##class(Contrast.Product.Scenario).StartRun(body, cid, .httpStatus, .message, .answer, 10)
	Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 4)
	If '$IsObject(row) Quit ##class(Contrast.Engine).Error("server_error", , "the run "_rowId_" could not be opened after its start")
	If row.state '= "requested" Quit $$$OK
	If $$$ISERR(sc) || (+$Get(httpStatus) < 200) || (+$Get(httpStatus) > 299) {
		Set row.state = "failed", row.failureCode = "start_refused", row.endedAt = ..Now()
		Set row.failureText = $Select($$$ISERR(sc): "the product did not answer the request to start the run", 1: "the product refused to start the run (HTTP "_+$Get(httpStatus)_")")
		Do ##class(Contrast.Log).Write("warn", "sco_run_refused", rowId_": HTTP "_+$Get(httpStatus)_" "_$Extract($Get(message), 1, 300), cid, row.workspaceId, row.generation)
	} Else {
		Set row.state = "queued", row.productStatus = "Created"
		If $IsObject($Get(answer)) && answer.%IsA("%DynamicObject") {
			If (answer.%Get("uid") '= "") && (answer.%Get("uid") '= row.productRunUid) Set row.productRunUid = $Extract(answer.%Get("uid"), 1, 40)
			If answer.%Get("contextId") '= "" Set row.contextId = $Extract(answer.%Get("contextId"), 1, 64)
			If answer.%Get("status") '= "" Set row.productStatus = $Extract(answer.%Get("status"), 1, 40)
		}
	}
	Quit row.%Save()
}

/// The body of the product's run request for <var>row</var>: its uid, the template and the six contexts, each a text
/// of at most 128 characters.
ClassMethod Body(row As Contrast.Data.ScenarioRun) As %DynamicObject
{
	Set single = $Select(##class(Contrast.Setup).Setting("CONTRAST_SCO_SINGLE_PART") = "1": "1", 1: "0")
	Set contexts = []
	Do contexts.%Push({"parameterName": "shipmentIds", "value": (row.shipmentIds)})
	Do contexts.%Push({"parameterName": "quantity", "value": "all"})
	Do contexts.%Push({"parameterName": "partId", "value": (row.partId)})
	Do contexts.%Push({"parameterName": "singlePart", "value": (single)})
	Do contexts.%Push({"parameterName": "workspaceId", "value": (row.workspaceId)})
	Do contexts.%Push({"parameterName": "generation", "value": (""_row.generation)})
	Quit {"uid": (row.productRunUid), "templateName": (..#TEMPLATE), "contexts": (contexts)}
}

/// Reads run <var>rowId</var> in the product once, waiting <var>wait</var> seconds at most, and moves its row: the
/// product's <code>Created</code> to <code>queued</code>, <code>In Progress</code> to <code>running</code>,
/// <code>Complete</code> (or <code>Resolved</code>) to <code>complete</code> with the record's figures and the run's
/// notes stored (<method>Finish</method>), any other status to <code>failed</code> (<code>product_failed</code>). The
/// product is read first, so a run it completed is taken as complete however late the read; a row still going after
/// that read, or one the product did not answer for, becomes <code>failed</code> (<code>timeout</code>) once
/// <code>CONTRAST_SCO_RUN_TIMEOUT_SECONDS</code> have passed since it was asked for. A row still
/// <code>requested</code> (the product not asked yet) is not read, and times out the same way. <var>answered</var> is 0
/// when the product did not answer the read; the row then stays as it is, unless it has timed out. A final row is not
/// read. Never inside a transaction.
ClassMethod Advance(rowId As %String, wait As %Integer = 2, Output answered As %Boolean) As %Status
{
	Set answered = 1, sc = $$$OK
	Try {
		Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 4)
		If '$IsObject(row) Quit
		If '..IsActive(row.state) Quit
		If row.state = "requested" {
			Kill row
			Do ..FailLate(rowId)
			Quit
		}
		If $TLevel > 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a run is never read inside a transaction"))
		Set uid = row.productRunUid, cid = row.correlationId
		Kill row
		Set call = ##class(Contrast.Product.Scenario).ReadRun(uid, cid, .httpStatus, .message, .record, wait)
		If $$$ISERR(call) || (+$Get(httpStatus) = 0) {
			Set answered = 0
		} ElseIf (httpStatus = 200) && $IsObject($Get(record)) {
			$$$ThrowOnError(..Take(rowId, record))
		} Else {
			Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 4)
			If $IsObject(row) && ..IsActive(row.state) {
				Set row.lastReadAt = ..Now()
				$$$ThrowOnError(row.%Save())
			}
			Kill row
		}
		Do ..FailLate(rowId)
	} Catch ex {
		Set sc = ex.AsStatus()
		Do ##class(Contrast.Log).Write("error", "sco_run_not_read", rowId_": "_$Extract(ex.DisplayString(), 1, 300))
	}
	Quit sc
}

/// Marks run <var>rowId</var> <code>failed</code> (<code>timeout</code>) when it is still going and more than
/// <code>CONTRAST_SCO_RUN_TIMEOUT_SECONDS</code> have passed since it was asked for; else changes nothing.
ClassMethod FailLate(rowId As %String) [ Private ]
{
	Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 4)
	If '$IsObject(row) || '..IsActive(row.state) Quit
	If ..Elapsed(row.requestedAt) '> ..Timeout() Quit
	Set row.state = "failed", row.failureCode = "timeout", row.endedAt = ..Now()
	Set row.failureText = "the run did not complete within "_..Timeout()_" seconds"
	$$$ThrowOnError(row.%Save())
}

/// Moves run <var>rowId</var>, while it is still going, by the run record <var>record</var> the product gave for it
/// (<code>GET scsam/v1/scenarioanalysis/{uid}</code>): its status as read, its context id and times, and its state:
/// <code>Created</code> to <code>queued</code>, <code>In Progress</code> to <code>running</code>, <code>Complete</code>
/// (or <code>Resolved</code>) to <code>complete</code> or <code>failed</code> by <method>Finish</method>, any other
/// status to <code>failed</code> (<code>product_failed</code>). This is the one place a read record moves a row, so its
/// rules are proven with a record given by a test as well as with one the product sends. Never inside a transaction.
ClassMethod Take(rowId As %String, record As %DynamicObject) As %Status
{
	Set sc = $$$OK
	Try {
		Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 4)
		If '$IsObject(row) || '..IsActive(row.state) Quit
		Set row.lastReadAt = ..Now()
		Set status = record.%Get("status")
		Set row.productStatus = $Extract(status, 1, 40)
		If record.%Get("contextId") '= "" Set row.contextId = $Extract(record.%Get("contextId"), 1, 64)
		Set row.startedAt = ..Stamp(record.%Get("startTime"))
		If (status = "Complete") || (status = "Resolved") {
			Set row.endedAt = ..Stamp(record.%Get("endTime"))
			If row.endedAt = "" Set row.endedAt = row.lastReadAt
			Do ..Finish(row, record)
		} ElseIf status = "In Progress" {
			Set row.state = "running"
		} ElseIf status = "Created" {
			Set row.state = "queued"
		} Else {
			Set row.state = "failed", row.failureCode = "product_failed", row.endedAt = row.lastReadAt
			Set row.failureText = "the product reported the run as "_$Extract(status, 1, 40)
		}
		$$$ThrowOnError(row.%Save())
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Fills <var>row</var> from a run record that is complete: the run's notes of each option are read once
/// (<method>Contrast.Product.Scenario.RunNotes</method>), the record and the notes made into the stored result
/// (<method>FromProduct</method>), and the snapshot that receives nothing kept for the clean-up. A report with no
/// option makes the row <code>failed</code> (<code>no_option</code>); notes or a result that cannot be read,
/// <code>failed</code> (<code>result_unreadable</code>). It does not save the row.
ClassMethod Finish(row As Contrast.Data.ScenarioRun, record As %DynamicObject) [ Private ]
{
	Set report = record.%Get("report")
	If '$IsObject(report) || (report.%Size() = 0) {
		Set row.state = "failed", row.failureCode = "no_option"
		Set row.failureText = "the product's run record holds no option"
		Quit
	}
	Try {
		Set notes = {}
		Set iter = report.%GetIterator()
		While iter.%GetNext(.key, .item) {
			Set snapshotId = item.%Get("snapshotId")
			If snapshotId = "" Continue
			$$$ThrowOnError(##class(Contrast.Product.Scenario).RunNotes(row.contextId, snapshotId, .found))
			Do notes.%Set(snapshotId, found)
		}
		Set result = ..FromProduct(record, notes)
		Do row.result.Clear()
		Do row.result.Write(result.%ToJSON())
		Set hold = ""
		Set iter = result.%GetIterator()
		While iter.%GetNext(.key, .option) {
			If option.rule = ..#HOLDRULE Set hold = option.snapshotId
		}
		Set row.holdSnapshotId = $Extract(hold, 1, 64)
		Set row.state = "complete", row.failureCode = "", row.failureText = ""
	} Catch ex {
		Set row.state = "failed", row.failureCode = "result_unreadable"
		Set row.failureText = "the run's stored figures or notes could not be read"
		Do ##class(Contrast.Log).Write("warn", "sco_run_unreadable", row.id_": "_$Extract(ex.DisplayString(), 1, 300), row.correlationId, row.workspaceId, row.generation)
	}
}

/// The stored result of a complete run: one element per option of the run record <var>record</var>'s
/// <code>report</code>, in the report's order, each <code>{snapshotId, rule, shipmentId, ordersMadeReady,
/// readyOrdersMadeShort, recommended, received[], madeReadyOrderIds, madeShortOrderIds}</code>. <var>notesByShipment</var>
/// holds, by each option's snapshot id, that option's notes as a JSON object of name and value
/// (<method>Contrast.Product.Scenario.RunNotes</method>). This is the one place that knows the shape of the product's
/// record and of the notes the template's rules write:
/// <ul><li><code>rule</code> is the transformation's name without the value the preprocessor adds
/// (<code>ContrastReceive ( shipmentId : &lt;id&gt; )</code> gives <code>ContrastReceive</code> and the shipment).</li>
/// <li>An impact's value is a whole number as text; <code>-1</code>, or none, is null.</li>
/// <li><code>received</code> holds each lot the transformation noted (<code>received1..n</code>, each
/// <code>uid|part|units|expiry</code>).</li>
/// <li><code>madeReadyOrderIds</code> and <code>madeShortOrderIds</code> hold the order ids the impact noted
/// (<code>madeReady1..N</code>, <code>madeShort1..M</code>) in that order, or are null when the count note is absent.</li>
/// <li><code>recommended</code> is whether the option's snapshot is the record's <code>recommendation</code>.</li></ul>
ClassMethod FromProduct(record As %DynamicObject, notesByShipment As %DynamicObject) As %DynamicArray
{
	Set out = [], recommendation = record.%Get("recommendation")
	Set report = record.%Get("report")
	If '$IsObject(report) Quit out
	Set iter = report.%GetIterator()
	While iter.%GetNext(.key, .item) {
		Set snapshotId = item.%Get("snapshotId"), name = item.%Get("transformationRuleName")
		Set rule = $ZStrip($Piece(name, "(", 1), "<>W"), shipmentId = ""
		If name [ "shipmentId :" Set shipmentId = $ZStrip($Piece($Piece(name, "shipmentId :", 2), ")", 1), "<>W")
		Set option = {"snapshotId": (snapshotId), "rule": (rule)}
		Do option.%Set("shipmentId", shipmentId, $Select(shipmentId = "": "null", 1: "string"))
		Kill impact
		Set items = item.%Get("impactResultItems")
		If $IsObject(items) {
			Set each = items.%GetIterator()
			While each.%GetNext(.k, .result) { Set impact(result.%Get("impactName")) = result.%Get("impactResult") }
		}
		Do ..PutCount(option, "ordersMadeReady", $Get(impact(..#READYIMPACT)))
		Do ..PutCount(option, "readyOrdersMadeShort", $Get(impact(..#SHORTIMPACT)))
		Do option.%Set("recommended", (snapshotId '= "") && (snapshotId = recommendation), "boolean")
		Set notes = $Select($IsObject(notesByShipment) && (snapshotId '= ""): notesByShipment.%Get(snapshotId), 1: "")
		If '$IsObject(notes) Set notes = {}
		Set received = []
		For i = 1:1:+notes.%Get("received") {
			Set lot = notes.%Get("received"_i)
			If lot = "" Continue
			Set entry = {"lotUid": ($Piece(lot, "|", 1)), "partId": ($Piece(lot, "|", 2))}
			Do entry.%Set("quantity", +$Piece(lot, "|", 3), "number")
			Do entry.%Set("expiry", $Piece(lot, "|", 4))
			Do received.%Push(entry)
		}
		Do option.%Set("received", received)
		For name = "madeReady", "madeShort" {
			Set ids = ..NotedIds(notes, name)
			If $IsObject(ids) {
				Do option.%Set(name_"OrderIds", ids)
			} Else {
				Do option.%Set(name_"OrderIds", "", "null")
			}
		}
		Do out.%Push(option)
	}
	Quit out
}

/// The answer both routes give for episode <var>episodeId</var> of workspace <var>ws</var>, the API's
/// <code>ScoRunAnswer</code>: the newest run of the workspace and episode in the current generation, else the newest
/// of an earlier one (then stale), read again in the product first when it is still going and was last read more than
/// <parameter>READSECONDS</parameter> seconds ago (<method>Advance</method>, under its row's lock taken with no wait).
/// With runs off, <code>state</code> is <code>off</code> and nothing is read. A workspace that has changed nothing
/// (revision 0) and has no run of its own in this generation is also given the base run of the shortage's part
/// (<method>BaseOf</method>). It never holds the workspace lock while the product is asked.
ClassMethod Answer(ws As %DynamicObject, episodeId As %String, Output answer As %DynamicObject) As %Status
{
	Set sc = $$$OK, answer = ""
	Try {
		Set workspaceId = ws.workspaceId
		Set context = ##class(Contrast.Workspace).Context(workspaceId)
		If '$IsObject(context) $$$ThrowStatus(##class(Contrast.Engine).Error("not_ready", {"failedChecks": ["plan"]}))
		Set answer = {}
		Do answer.%Set("context", context)
		Set enabled = ..Enabled(), answered = 1, row = ""
		If enabled {
			Set rowId = ..Latest(workspaceId, episodeId, context.generation)
			If rowId '= "" {
				Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 0)
				If $IsObject(row) && ..IsActive(row.state) && (..Elapsed($Select(row.lastReadAt '= "": row.lastReadAt, 1: row.requestedAt)) >= ..#READSECONDS) {
					Lock +^Contrast.ScoRun(rowId):0
					If $Test {
						Do ..Advance(rowId, ..#READSECONDS, .answered)
						Lock -^Contrast.ScoRun(rowId)
					}
					Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 0)
				}
			}
		}
		Set state = $Select('enabled: "off", $IsObject(row): row.state, 1: "idle")
		Do answer.%Set("state", state)
		Set staleReason = ""
		If $IsObject(row) {
			Set staleReason = $Select(row.generation '= context.generation: "reset", row.planId '= context.planId: "plan_changed", 1: "")
		}
		Do answer.%Set("stale", staleReason '= "", "boolean")
		Do answer.%Set("staleReason", staleReason, $Select(staleReason = "": "null", 1: "string"))
		Do answer.%Set("untouched", +context.revision = 0, "boolean")
		Set cannot = ..CannotStart(ws, context, enabled)
		Do answer.%Set("canStart", cannot = "", "boolean")
		Do answer.%Set("cannotStart", cannot, $Select(cannot = "": "null", 1: "string"))
		Do answer.%Set("productAnswered", ''answered, "boolean")
		If $IsObject(row) {
			Do answer.%Set("run", ..View(row, ws))
		} Else {
			Do answer.%Set("run", "", "null")
		}
		// The product's run for the untouched snapshot, for a workspace that has changed nothing and has no run of its
		// own in this generation.
		Set base = ""
		If enabled && (+context.revision = 0) && ('$IsObject(row) || (row.generation '= context.generation)) Set base = ..BaseOf($Piece(episodeId, "-", 3))
		If base '= "" {
			Do answer.%Set("baseRun", ..View(##class(Contrast.Data.ScenarioRun).KeyIdxOpen(base, 0), ws))
		} Else {
			Do answer.%Set("baseRun", "", "null")
		}
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	Quit sc
}

/// The API's <code>ScoRun</code> of run <var>row</var>, as workspace <var>ws</var> sees it: the run's fields, one
/// <code>receive</code> row per shipment sent and one <code>neither</code> row, each with the run's figures (from the
/// stored result, never Contrast's cache) beside Contrast's own for the same shipment, and whether they agree.
ClassMethod View(row As Contrast.Data.ScenarioRun, ws As %DynamicObject) As %DynamicObject
{
	Set view = {"runId": (row.id), "productRunUid": (row.productRunUid), "templateName": (..#TEMPLATE), "kind": (row.kind), "state": (row.state)}
	Do ..PutText(view, "productStatus", row.productStatus)
	Do ..PutText(view, "requestedAt", ..Iso(row.requestedAt))
	Do ..PutText(view, "startedAt", ..Iso(row.startedAt))
	Do ..PutText(view, "endedAt", ..Iso(row.endedAt))
	Do ..PutText(view, "readAt", ..Iso(row.lastReadAt))
	Set until = $Select(..IsActive(row.state): ..Now(), row.endedAt '= "": row.endedAt, row.lastReadAt '= "": row.lastReadAt, 1: ..Now())
	Set elapsed = ..Seconds(until) - ..Seconds(row.requestedAt)
	Do view.%Set("elapsedSeconds", $Select(elapsed < 0: 0, 1: elapsed), "number")
	Do view.%Set("generation", row.generation, "number")
	Do view.%Set("planId", row.planId)
	If (row.state = "failed") || (row.state = "retired") {
		Do view.%Set("failure", {"code": (row.failureCode), "text": (row.failureText)})
	} Else {
		Do view.%Set("failure", "", "null")
	}

	Set result = []
	If (row.state = "complete") && (row.result.Size > 0) {
		Do row.result.Rewind()
		Set text = ""
		While 'row.result.AtEnd { Set text = text_row.result.Read(32000) }
		Set result = ##class(%DynamicArray).%FromJSON(text)
	}
	Kill byShipment
	Set iter = result.%GetIterator(), holdOption = ""
	While iter.%GetNext(.key, .option) {
		If option.rule = ..#HOLDRULE {
			Set holdOption = option
		} ElseIf option.shipmentId '= "" {
			Set byShipment(option.shipmentId) = option
		}
	}
	Set ids = [], list = row.shipmentIds
	For i = 1:1:$Length(list, ",") { If $Piece(list, ",", i) '= "" Do ids.%Push($Piece(list, ",", i)) }
	// The base run is shown to a workspace that has changed nothing: its figures stand beside that workspace's own plan.
	Set generation = row.generation, planId = row.planId
	Set viewer = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If (row.workspaceId '= ws.workspaceId) && $IsObject(viewer) Set generation = viewer.generation, planId = viewer.planId
	// A run made under an earlier plan or generation is shown beside that plan's figures, or none: never the current
	// plan's under the old run.
	Set current = $IsObject(viewer) && (generation = viewer.generation) && (planId = viewer.planId)
	Do ..ContrastEffects(ws.workspaceId, generation, planId, ids, current, .contrast)

	Set rows = [], complete = (row.state = "complete"), recommended = "", compared = 1, verdicts = "", receives = 0
	Set iter = ids.%GetIterator()
	While iter.%GetNext(.key, .shipmentId) {
		Set receives = receives + 1
		Set option = $Get(byShipment(shipmentId))
		Set line = ..Line("receive", shipmentId, option, complete, $Get(contrast(shipmentId)))
		If complete && $IsObject(option) {
			If option.recommended Set recommended = shipmentId
			If (option.%GetTypeOf("madeReadyOrderIds") '= "array") || (option.%GetTypeOf("madeShortOrderIds") '= "array") Set compared = 0
		} Else {
			Set compared = 0
		}
		If line.agreement '= "" Set verdicts = verdicts_","_line.agreement
		Do rows.%Push(line)
	}
	Do rows.%Push(..Line("neither", "", holdOption, complete, ..NoChange()))
	Do view.%Set("rows", rows)

	// The run's agreement is its deliveries' rows': it differs when one differs, holds when every delivery's row was
	// compared, and is null when one was not. The neither row, which changes nothing on either side, does not count.
	Set agreement = ""
	If complete && (verdicts [ ",differs") {
		Set agreement = "differs"
	} ElseIf complete && (receives > 0) && (($Length(verdicts, ",") - 1) = receives) {
		Set agreement = $Select(verdicts '[ ",same_counts": "same_orders", 1: "same_counts")
	}
	Do ..PutText(view, "agreement", agreement)
	Do ..PutText(view, "recommendedShipmentId", recommended)
	Do view.%Set("orderIdsCompared", complete && compared, "boolean")
	Quit view
}

/// One row of a run's view: <var>role</var> <code>receive</code> for shipment <var>shipmentId</var>, or
/// <code>neither</code>; <var>option</var> the stored option of the run for it ("" when the report has none), and
/// <var>contrast</var> Contrast's own figures for it ("" when they cannot be read). Before the run is complete the
/// run's side is null and nothing is compared.
ClassMethod Line(role As %String, shipmentId As %String, option, complete As %Boolean, contrast) As %DynamicObject [ Private ]
{
	Set line = {"role": (role)}
	Do ..PutText(line, "shipmentId", shipmentId)
	Set hasOption = $IsObject(option)
	Do ..PutText(line, "snapshotId", $Select(hasOption: option.snapshotId, 1: ""))
	If complete && 'hasOption {
		Set code = "no_option"
		If (role = "receive") && (##class(Contrast.Setup).Setting("CONTRAST_SCO_SINGLE_PART") = "1") && (..PartsOf(shipmentId) > 1) Set code = "multi_part"
		Set text = $Select(code = "multi_part": "the delivery carries more than one ingredient, while runs try deliveries of one ingredient", 1: "the product left this delivery out of its run's report")
		Do line.%Set("failure", {"code": (code), "text": (text)})
	} Else {
		Do line.%Set("failure", "", "null")
	}
	Do line.%Set("received", $Select(hasOption && $IsObject(option.received): option.received, 1: []))
	Set run = ""
	If complete && hasOption {
		Set run = {}
		Do ..CopyNumber(option, run, "ordersMadeReady")
		Do ..CopyNumber(option, run, "readyOrdersMadeShort")
		For name = "madeReadyOrderIds", "madeShortOrderIds" {
			If option.%GetTypeOf(name) = "array" {
				Do run.%Set(name, option.%Get(name))
			} Else {
				Do run.%Set(name, "", "null")
			}
		}
		Do run.%Set("recommended", ''option.recommended, "boolean")
		Do line.%Set("run", run)
	} Else {
		Do line.%Set("run", "", "null")
	}
	If $IsObject(contrast) {
		Do line.%Set("contrast", contrast)
	} Else {
		Do line.%Set("contrast", "", "null")
	}
	Set agreement = "", difference = ""
	If $IsObject(run) && $IsObject(contrast) Set agreement = ..Agreement(run, contrast, .difference)
	Do ..PutText(line, "agreement", agreement)
	If $IsObject(difference) {
		Do line.%Set("difference", difference)
	} Else {
		Do line.%Set("difference", "", "null")
	}
	Quit line
}

/// Whether the run's figures <var>run</var> agree with Contrast's <var>plan</var> for one row:
/// <code>same_orders</code> (counts equal and both lists of order ids equal as sets), <code>same_counts</code> (counts
/// equal and the run noted no ids), or <code>differs</code>, with <var>difference</var>
/// <code>{code, firstOrderId}</code>: <code>run_value_missing</code> when the run stored no figure,
/// <code>counts</code> when a count differs, <code>orders</code> when the counts agree and the ids differ. The first order id is the
/// first, in Contrast's queue order and then the run's, that is in one list and not in the other (null when the run
/// noted no ids).
ClassMethod Agreement(run As %DynamicObject, plan As %DynamicObject, Output difference As %DynamicObject) As %String
{
	Set difference = ""
	If (run.%GetTypeOf("ordersMadeReady") '= "number") || (run.%GetTypeOf("readyOrdersMadeShort") '= "number") {
		Set difference = {"code": "run_value_missing"}
		Do difference.%Set("firstOrderId", "", "null")
		Quit "differs"
	}
	Set counted = (run.ordersMadeReady = plan.ordersMadeReady) && (run.readyOrdersMadeShort = plan.readyOrdersMadeShort)
	Set noted = (run.%GetTypeOf("madeReadyOrderIds") = "array") && (run.%GetTypeOf("madeShortOrderIds") = "array")
	Set first = ""
	If noted {
		Set first = ..FirstDiffering(plan.madeReadyOrderIds, run.madeReadyOrderIds)
		If first = "" Set first = ..FirstDiffering(plan.madeShortOrderIds, run.madeShortOrderIds)
	}
	If counted && 'noted Quit "same_counts"
	If counted && (first = "") Quit "same_orders"
	Set difference = {"code": ($Select(counted: "orders", 1: "counts"))}
	Do difference.%Set("firstOrderId", first, $Select(first = "": "null", 1: "string"))
	Quit "differs"
}

/// The first id of <var>planIds</var>, then of <var>runIds</var>, that is not in the other list; "" when the two hold
/// the same ids.
ClassMethod FirstDiffering(planIds As %DynamicArray, runIds As %DynamicArray) As %String [ Private ]
{
	Kill inPlan, inRun
	Set iter = planIds.%GetIterator()
	While iter.%GetNext(.key, .id) { Set inPlan(id) = "" }
	Set iter = runIds.%GetIterator()
	While iter.%GetNext(.key, .id) { Set inRun(id) = "" }
	Set first = ""
	Set iter = planIds.%GetIterator()
	While (first = "") && iter.%GetNext(.key, .id) { If '$Data(inRun(id)) Set first = id }
	Set iter = runIds.%GetIterator()
	While (first = "") && iter.%GetNext(.key, .id) { If '$Data(inPlan(id)) Set first = id }
	Quit first
}

/// Contrast's own figures for each shipment of <var>ids</var>, by shipment id in <var>byShipment</var>: the effects
/// cached under plan <var>planId</var>, and for a shipment with none, when that plan is the workspace's current one
/// (<var>current</var>), the effect on it (<method>Contrast.Engine.Effect</method>). A shipment whose effect cannot be
/// read is left out.
ClassMethod ContrastEffects(workspaceId As %String, generation As %Integer, planId As %String, ids As %DynamicArray, current As %Boolean, Output byShipment) [ Private ]
{
	Kill byShipment
	Set cached = ##class(Contrast.Engine).CachedEffects(workspaceId, generation, planId, ids)
	Set iter = cached.%GetIterator()
	While iter.%GetNext(.key, .effect) { Set byShipment(effect.shipmentId) = ..Figures(effect) }
	If 'current Quit
	Set iter = ids.%GetIterator()
	While iter.%GetNext(.key, .shipmentId) {
		If $Data(byShipment(shipmentId)) Continue
		Try {
			Set byShipment(shipmentId) = ..Figures(##class(Contrast.Engine).Effect(workspaceId, generation, shipmentId))
		} Catch ex {
			Do ##class(Contrast.Log).Write("info", "sco_effect_not_read", shipmentId_": "_$Extract(ex.DisplayString(), 1, 200), , workspaceId, generation)
		}
	}
	Quit
}

/// Contrast's figures for one shipment, from its effect <var>effect</var>.
ClassMethod Figures(effect As %DynamicObject) As %DynamicObject [ Private ]
{
	Set out = {}
	Do out.%Set("ordersMadeReady", +effect.ordersGained, "number")
	Do out.%Set("readyOrdersMadeShort", +effect.ordersLost, "number")
	For list = "gained", "lost" {
		Set ids = []
		Set orders = effect.%Get(list)
		If $IsObject(orders) {
			Set iter = orders.%GetIterator()
			While iter.%GetNext(.key, .order) { Do ids.%Push(order.orderId) }
		}
		Do out.%Set($Select(list = "gained": "madeReadyOrderIds", 1: "madeShortOrderIds"), ids)
	}
	Quit out
}

/// Contrast's figures for receiving nothing.
ClassMethod NoChange() As %DynamicObject [ Private ]
{
	Quit {"ordersMadeReady": 0, "readyOrdersMadeShort": 0, "madeReadyOrderIds": [], "madeShortOrderIds": []}
}

/// Why workspace <var>ws</var> (with its <var>context</var>) cannot start a run now, or "" when it can:
/// <code>off</code>, <code>read_only</code>, <code>active</code> (a run of the workspace is still going),
/// <code>quota</code> (its runs of this generation are used up, on the demo) or <code>busy</code> (the demo holds
/// <code>CONTRAST_MAX_ACTIVE_SCO_RUNS</code> runs).
ClassMethod CannotStart(ws As %DynamicObject, context As %DynamicObject, enabled As %Boolean) As %String
{
	If 'enabled Quit "off"
	If context.readOnly Quit "read_only"
	If ..ActiveOf(ws.workspaceId) '= "" Quit "active"
	If ..QuotaReached(ws, context) Quit "quota"
	If ..ActiveCount() >= ..Cap() Quit "busy"
	Quit ""
}

/// Whether workspace <var>ws</var> has started all the runs it may in its current generation: the limit applies where
/// <method>Contrast.Workspace.Quota</method> applies it, to a visitor's workspace on the demo.
ClassMethod QuotaReached(ws As %DynamicObject, context As %DynamicObject) As %Boolean [ Private ]
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" Quit 0
	If context.kind '= "visitor" Quit 0
	Quit ..CountOf(ws.workspaceId, context.generation) >= +##class(Contrast.Setup).Setting("CONTRAST_MAX_SCO_RUNS_PER_GENERATION")
}

/// How many runs workspace <var>workspaceId</var> has asked for in generation <var>generation</var>: the count of the
/// limit <code>runs</code>.
ClassMethod CountOf(workspaceId As %String, generation As %Integer) As %Integer
{
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.ScenarioRun WHERE workspaceId = ? AND generation = ? AND kind = 'own'", workspaceId, generation)
}

/// The id of workspace <var>workspaceId</var>'s own run that is still going (asked for within the timeout and not
/// ended), or "". A base run, which the start makes in the base workspace for every visitor, is not the workspace's
/// own run, so it never keeps a person from starting one; it counts towards the instance's cap like any other.
ClassMethod ActiveOf(workspaceId As %String) As %String
{
	Set since = ..Ago(..Timeout())
	Quit ..Value("SELECT id FROM Contrast_Data.ScenarioRun WHERE workspaceId = ? AND kind = 'own' AND requestedAt >= ? AND (state IN ('requested', 'queued', 'running') OR (state = 'retired' AND endedAt IS NULL)) ORDER BY requestedAt DESC", workspaceId, since)
}

/// How many runs of every workspace are still going: asked for within the timeout and not ended, those retired while
/// still running in the product included.
ClassMethod ActiveCount() As %Integer
{
	Set since = ..Ago(..Timeout())
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.ScenarioRun WHERE requestedAt >= ? AND (state IN ('requested', 'queued', 'running') OR (state = 'retired' AND endedAt IS NULL))", since)
}

/// The most runs the instance holds at once, <code>CONTRAST_MAX_ACTIVE_SCO_RUNS</code>.
ClassMethod Cap() As %Integer
{
	Quit +##class(Contrast.Setup).Setting("CONTRAST_MAX_ACTIVE_SCO_RUNS")
}

/// Takes the lock of the instance's count of runs, waiting at most <code>CONTRAST_LOCK_WAIT_SECONDS</code>, counts the
/// runs still going and lets the lock go, which inside the caller's transaction holds it to the transaction's end.
/// Returns 1 when a run may be added, with <var>active</var> the count; 0 when the count is at the cap, or with
/// <var>sc</var> <code>workspace_busy</code> when the lock was not granted.
ClassMethod TakeCap(Output active As %Integer, Output sc As %Status) As %Boolean
{
	Set sc = $$$OK, active = 0
	Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	Lock +^Contrast.Count("scoRuns"):wait
	If '$Test {
		Set sc = ##class(Contrast.Engine).Error("workspace_busy")
		Quit 0
	}
	Set active = ..ActiveCount()
	Lock -^Contrast.Count("scoRuns")
	Quit active < ..Cap()
}

/// The id of the base run of part <var>partId</var> to offer: the newest complete run of kind <code>base</code> in the
/// base workspace's current generation, or "".
ClassMethod BaseOf(partId As %String) As %String
{
	If partId = "" Quit ""
	Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ##class(Contrast.Stage.Workspace).#WORKSPACE)
	If generation = "" Quit ""
	Quit ..Value("SELECT id FROM Contrast_Data.ScenarioRun WHERE workspaceId = ? AND kind = 'base' AND partId = ? AND generation = ? AND state = 'complete' ORDER BY requestedAt DESC, %ID DESC", ##class(Contrast.Stage.Workspace).#WORKSPACE, partId, generation)
}

/// The shipments of episode <var>episodeId</var>'s two-delivery table, in its order, as the shortage view shows them
/// on a fresh look: the delivery the rules pick (or the one decided), when its effect is calculated and it is not the
/// shown one, then the shown one, the first delivery past its promised date or else the first of the list. Returns ""
/// when the episode has no delivery on its way.
ClassMethod PairOf(workspaceId As %String, generation As %Integer, episodeId As %String) As %List
{
	Set sc = ##class(Contrast.Shortage).Read(workspaceId, generation, episodeId, 1, .shortage, .evidence)
	If $$$ISERR(sc) || '$IsObject($Get(evidence)) Quit ""
	Set inbound = evidence.%Get("inbound")
	If '$IsObject(inbound) || (inbound.%Size() = 0) Quit ""
	Set shown = "", first = inbound.%Get(0)
	Set iter = inbound.%GetIterator()
	While (shown = "") && iter.%GetNext(.key, .ship) { If ship.%Get("pastCommitted") Set shown = ship }
	If shown = "" Set shown = first
	Set pick = evidence.%Get("rulesPick"), lead = ""
	If $IsObject(shortage.%Get("actionOutstanding")) && (shortage.actionOutstanding.%Get("optionId") '= "") Set pick = shortage.actionOutstanding.optionId
	Set issue = shortage.%Get("decisionIssue"), leadShipment = ""
	If $IsObject(issue) && $IsObject(issue.%Get("options")) {
		Set iter = issue.options.%GetIterator()
		While iter.%GetNext(.key, .option) { If option.%Get("optionId") = pick Set leadShipment = option.%Get("shipmentId") }
	}
	If leadShipment '= "" {
		Set iter = inbound.%GetIterator()
		While iter.%GetNext(.key, .ship) {
			If (ship.shipmentId = leadShipment) && $IsObject(ship.%Get("whatItFrees")) && ship.whatItFrees.%Get("computed") Set lead = ship.shipmentId
		}
	}
	If (lead '= "") && (lead '= shown.shipmentId) Quit $ListBuild(lead, shown.shipmentId)
	Quit $ListBuild(shown.shipmentId)
}

/// At the end of every start (<method>Contrast.Setup.AtStart</method>): when runs are on and
/// <code>CONTRAST_SCO_BASE_RUN</code> is 1, starts the job that makes the base runs (<method>MakeBaseRun</method>). It
/// never fails the start: anything it meets is logged.
ClassMethod BaseRunAtStart()
{
	Try {
		If '..Enabled() Quit
		If ##class(Contrast.Setup).Setting("CONTRAST_SCO_BASE_RUN") '= "1" Quit
		Job ##class(Contrast.SAM.Runs).MakeBaseRun()::2
		If '$Test Do ##class(Contrast.Log).Write("warn", "sco_base_run_not_started", "the job that makes the base runs could not be started")
	} Catch ex {
		Do ##class(Contrast.Log).Write("warn", "sco_base_run_not_started", $Extract(ex.DisplayString(), 1, 300))
	}
}

/// Makes the base runs: for each open shortage episode of the base workspace's current generation with a delivery on
/// its way, one run of kind <code>base</code> of its two-delivery table (<method>PairOf</method>), written under the
/// workspace's lock and started in the product at once (<method>Start</method>), then read every 2 seconds until it
/// ends (<method>Advance</method>), so its figures are stored though nobody has opened the page yet. A run the product
/// does not start is asked once more after 60 seconds. <var>cid</var> is the correlation id the rows carry.
ClassMethod MakeBaseRun(cid As %String = "") As %Status
{
	Set sc = $$$OK
	Try {
		If '..Enabled() Quit
		If cid = "" Set cid = ##class(Contrast.API.Errors).NewCid()
		Set workspaceId = ##class(Contrast.Stage.Workspace).#WORKSPACE
		Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
		If generation = "" Quit
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state <> 'resolved' ORDER BY partId, id", workspaceId, generation)
		Set episodes = ""
		While rs.%Next() { Set episodes = episodes_$ListBuild($ListBuild(rs.%GetData(1), rs.%GetData(2))) }
		Do ..Listed(rs)
		Set p = 0
		While $ListNext(episodes, p, entry) {
			Set episodeId = $List(entry, 1), partId = $List(entry, 2)
			Set pair = ..PairOf(workspaceId, generation, episodeId), ids = []
			For i = 1:1:$ListLength(pair) {
				If ..OnItsWay(workspaceId, generation, partId, $List(pair, i)) Do ids.%Push($List(pair, i))
			}
			If ids.%Size() = 0 Continue
			For try = 1, 2 {
				Set rowId = ..BaseRow(workspaceId, generation, episodeId, ids, cid)
				If rowId = "" Quit
				Do ..StartJob(rowId)
				Set until = $ZHorolog + ..Timeout() + 10
				While ..IsActive(..Value("SELECT state FROM Contrast_Data.ScenarioRun WHERE id = ?", rowId)) && ($ZHorolog < until) {
					Hang 2
					Do ..Advance(rowId, 2)
				}
				If ..Value("SELECT state FROM Contrast_Data.ScenarioRun WHERE id = ?", rowId) '= "failed" Quit
				If try = 1 Hang 60
			}
		}
	} Catch ex {
		Set sc = ex.AsStatus()
		Do ##class(Contrast.Log).Write("warn", "sco_base_run_not_made", $Extract(ex.DisplayString(), 1, 300))
	}
	While $TLevel > 0 { TRollback 1 }
	Quit sc
}

/// Writes the row of one base run under the base workspace's lock, in a transaction of its own; returns its id, or ""
/// when the lock was not granted or the row was not written (logged).
ClassMethod BaseRow(workspaceId As %String, generation As %Integer, episodeId As %String, ids As %DynamicArray, cid As %String) As %String [ Private ]
{
	Set rowId = ""
	If '##class(Contrast.Workspace).Lock(workspaceId) Quit ""
	Try {
		TStart
		Set sc = ..Create({"workspaceId": (workspaceId)}, generation, episodeId, ids, cid, .rowId, "base")
		If $$$ISOK(sc) {
			TCommit
		} Else {
			TRollback 1
			Set rowId = ""
			Do ##class(Contrast.Log).Write("warn", "sco_base_run_not_made", episodeId_": "_$Extract($System.Status.GetErrorText(sc), 1, 300), cid, workspaceId, generation)
		}
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Set rowId = ""
		Do ##class(Contrast.Log).Write("warn", "sco_base_run_not_made", episodeId_": "_$Extract(ex.DisplayString(), 1, 300), cid, workspaceId, generation)
	}
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit rowId
}

/// Retires every run of workspace <var>workspaceId</var>'s generation <var>generation</var> that is still going, with
/// <var>why</var> (<code>reset</code> or <code>expired</code>) as its failure. For <code>expired</code>, the workspace's
/// purge deletes its rows next, so every run of the workspace not cleaned yet that the product took is first noted for
/// the pass to clean in the product (<code>^Contrast.ScoClean</code>). It runs inside the caller's transaction when there is one, calls
/// nothing of the product, and never throws.
ClassMethod Retire(workspaceId As %String, generation As %Integer, why As %String)
{
	Try {
		Set text = $Select(why = "expired": "the workspace expired while the run was going", 1: "the workspace was reset while the run was going")
		Set code = $Select(why = "expired": "expired", 1: "reset")
		&sql(UPDATE Contrast_Data.ScenarioRun SET state = 'retired', failureCode = :code, failureText = :text
			WHERE workspaceId = :workspaceId AND generation = :generation AND state IN ('requested', 'queued', 'running'))
		If SQLCODE < 0 Do ##class(Contrast.Log).Write("error", "sco_runs_not_retired", "SQLCODE "_SQLCODE, , workspaceId, generation)
		If why '= "expired" Quit
		// A run the product refused or was never asked for has nothing to clean.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT productRunUid, holdSnapshotId, requestedAt FROM Contrast_Data.ScenarioRun WHERE workspaceId = ? AND cleanedAt IS NULL AND NOT (state = 'failed' AND failureCode IN ('start_refused', 'no_option'))", workspaceId)
		While rs.%Next() {
			Set ^Contrast.ScoClean(rs.%GetData(1)) = $ListBuild(rs.%GetData(2), rs.%GetData(3))
		}
		Do ..Listed(rs)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "sco_runs_not_retired", $Extract(ex.DisplayString(), 1, 300), , workspaceId, generation)
	}
}

/// The housekeeping pass's work on runs, outside any transaction: every run still going is read in the product
/// (<parameter>SWEEPSECONDS</parameter> at most each) and moved, its timeout applied; then the runs due a clean-up are
/// cleaned (<method>Clean</method>): a run of an ended generation, a run retired or failed once the product had it, and
/// a complete run of a workspace's own kept more than <parameter>KEEPSECONDS</parameter>; a run that ended before its
/// snapshot that receives nothing was known has its record read for it first. Last the runs of purged workspaces noted
/// by <method>Retire</method>. A failure is logged and the pass goes on; it never throws.
ClassMethod Sweep()
{
	If $TLevel > 0 Quit
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.ScenarioRun WHERE state IN ('requested', 'queued', 'running')")
		Set ids = ""
		While rs.%Next() { Set ids = ids_$ListBuild(rs.%GetData(1)) }
		Do ..Listed(rs)
		Set p = 0
		While $ListNext(ids, p, rowId) {
			Lock +^Contrast.ScoRun(rowId):0
			If '$Test Continue
			Do ..Advance(rowId, ..#SWEEPSECONDS)
			Lock -^Contrast.ScoRun(rowId)
		}

		Set since = ..Ago(..#CLEANSECONDS), kept = ..Ago(..#KEEPSECONDS)
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT r.id, r.state, r.kind, r.requestedAt, r.failureCode, r.generation, w.generation FROM Contrast_Data.ScenarioRun r LEFT JOIN Contrast_Data.Workspace w ON w.id = r.workspaceId WHERE r.cleanedAt IS NULL AND r.requestedAt >= ? AND r.state IN ('complete', 'failed', 'retired')", since)
		Set due = ""
		While rs.%Next() {
			// A run that failed before the product took it, or with no option, has nothing to clean.
			If (rs.%GetData(2) = "failed") && ((rs.%GetData(5) = "start_refused") || (rs.%GetData(5) = "no_option")) Continue
			Set ended = (rs.%GetData(7) = "") || (rs.%GetData(6) < rs.%GetData(7))
			Set old = (rs.%GetData(2) = "complete") && (rs.%GetData(4) < kept) && (rs.%GetData(3) '= "base")
			If ended || old || (rs.%GetData(2) '= "complete") Set due = due_$ListBuild(rs.%GetData(1))
		}
		Do ..Listed(rs)
		Set p = 0
		While $ListNext(due, p, rowId) {
			If ..Value("SELECT holdSnapshotId FROM Contrast_Data.ScenarioRun WHERE id = ?", rowId) = "" Do ..LearnHold(rowId)
			Do ..Clean(rowId)
		}

		Set uid = ""
		For {
			Set uid = $Order(^Contrast.ScoClean(uid), 1, entry)
			If uid = "" Quit
			Do ..CleanNoted(uid, entry)
		}
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "sco_sweep_failed", $Extract(ex.DisplayString(), 1, 300))
	}
}

/// Hands the snapshots of finished run <var>rowId</var> back to the product: the run is resolved with its snapshot that
/// receives nothing (<method>Contrast.Product.Scenario.CleanRun</method>), which writes nothing to the live data, and
/// the row gets <code>cleanedAt</code> on a 2xx answer. A row that is not final, whose snapshot is not known or that
/// has <code>cleanedAt</code> is left as it is; the answer is logged, never shown. Never inside a transaction. Returns whether it cleaned.
ClassMethod Clean(rowId As %String) As %Boolean
{
	Set cleaned = 0
	Try {
		If $TLevel > 0 Quit
		Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 0)
		If '$IsObject(row) || '..IsFinal(row.state) || (row.holdSnapshotId = "") || (row.cleanedAt '= "") Quit
		Set uid = row.productRunUid, hold = row.holdSnapshotId, cid = row.correlationId, ws = row.workspaceId, gen = row.generation
		Kill row
		Set sc = ##class(Contrast.Product.Scenario).CleanRun(uid, hold, cid, .httpStatus, .message)
		Do ##class(Contrast.Log).Write("info", "sco_run_cleaned", rowId_" "_uid_": HTTP "_+$Get(httpStatus)_$Select($$$ISERR(sc): " no answer", 1: ""), cid, ws, gen)
		If $$$ISERR(sc) || (+$Get(httpStatus) < 200) || (+$Get(httpStatus) > 299) Quit
		Set now = ..Now()
		&sql(UPDATE Contrast_Data.ScenarioRun SET cleanedAt = :now WHERE id = :rowId)
		Set cleaned = (SQLCODE = 0)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "sco_run_not_cleaned", rowId_": "_$Extract(ex.DisplayString(), 1, 300))
	}
	Quit cleaned
}

/// Cleans every finished run of the table not cleaned yet whose snapshot that receives nothing is known, and every run
/// noted by <method>Retire</method>, for the uninstall. <var>cleaned</var> counts the runs cleaned, <var>left</var> those
/// that could not be. Never inside a transaction.
ClassMethod CleanAll(Output cleaned As %Integer, Output left As %Integer) As %Status
{
	Set cleaned = 0, left = 0, sc = $$$OK
	Try {
		If $TLevel > 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "runs are never cleaned inside a transaction"))
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, holdSnapshotId FROM Contrast_Data.ScenarioRun WHERE cleanedAt IS NULL")
		Set ids = ""
		While rs.%Next() { Set ids = ids_$ListBuild($ListBuild(rs.%GetData(1), rs.%GetData(2))) }
		Do ..Listed(rs)
		Set p = 0
		While $ListNext(ids, p, entry) {
			Set rowId = $List(entry, 1)
			If $List(entry, 2) = "" Do ..LearnHold(rowId)
			If ..Clean(rowId) {
				Set cleaned = cleaned + 1
			} Else {
				Set left = left + 1
			}
		}
		Set uid = ""
		For {
			Set uid = $Order(^Contrast.ScoClean(uid), 1, entry)
			If uid = "" Quit
			If ..CleanNoted(uid, entry) {
				Set cleaned = cleaned + 1
			} Else {
				Set left = left + 1
			}
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Reads the record of a run that ended before its snapshot that receives nothing was known (retired, timed out) and,
/// once the product has completed it, keeps that snapshot on the row, so the run can be cleaned.
ClassMethod LearnHold(rowId As %String) [ Private ]
{
	Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 0)
	If '$IsObject(row) || (row.holdSnapshotId '= "") Quit
	Set uid = row.productRunUid, cid = row.correlationId
	Kill row
	Set sc = ##class(Contrast.Product.Scenario).ReadRun(uid, cid, .httpStatus, .message, .record, ..#SWEEPSECONDS)
	If $$$ISERR(sc) || (+$Get(httpStatus) '= 200) || '$IsObject($Get(record)) Quit
	Set hold = ..HoldOf(record)
	If hold = "" Quit
	Set ended = ..Stamp(record.%Get("endTime"))
	&sql(UPDATE Contrast_Data.ScenarioRun SET holdSnapshotId = :hold, endedAt = COALESCE(endedAt, :ended) WHERE id = :rowId)
}

/// Cleans run <var>uid</var> noted by <method>Retire</method> before its workspace's purge (<var>entry</var>: the
/// snapshot that receives nothing, or "" when it was not known, and when the run was asked for). The note goes once the
/// run is cleaned, or once <parameter>CLEANSECONDS</parameter> have passed. Returns whether it cleaned.
ClassMethod CleanNoted(uid As %String, entry As %List) As %Boolean [ Private ]
{
	Set hold = $ListGet(entry, 1), requestedAt = $ListGet(entry, 2), cleaned = 0
	If hold = "" {
		Set sc = ##class(Contrast.Product.Scenario).ReadRun(uid, "", .httpStatus, .message, .record, ..#SWEEPSECONDS)
		If $$$ISOK(sc) && (+$Get(httpStatus) = 200) && $IsObject($Get(record)) Set hold = ..HoldOf(record)
	}
	If hold '= "" {
		Set sc = ##class(Contrast.Product.Scenario).CleanRun(uid, hold, "", .httpStatus, .message)
		Do ##class(Contrast.Log).Write("info", "sco_run_cleaned", uid_": HTTP "_+$Get(httpStatus)_$Select($$$ISERR(sc): " no answer", 1: ""))
		Set cleaned = $$$ISOK(sc) && (+$Get(httpStatus) >= 200) && (+$Get(httpStatus) <= 299)
	}
	If cleaned || (requestedAt = "") || (..Elapsed(requestedAt) > ..#CLEANSECONDS) Kill ^Contrast.ScoClean(uid)
	Quit cleaned
}

/// The snapshot of the option that receives nothing in run record <var>record</var>, once the run is complete; "".
ClassMethod HoldOf(record As %DynamicObject) As %String [ Private ]
{
	Set hold = "", status = record.%Get("status")
	If (status '= "Complete") && (status '= "Resolved") Quit ""
	Set report = record.%Get("report")
	If '$IsObject(report) Quit ""
	Set iter = report.%GetIterator()
	While iter.%GetNext(.key, .item) {
		If $ZStrip($Piece(item.%Get("transformationRuleName"), "(", 1), "<>W") = ..#HOLDRULE Set hold = item.%Get("snapshotId")
	}
	Quit hold
}

/// Cleans the workspace's earlier runs of the same shortage as <var>row</var>, before the product is asked for it. A run
/// that ended before its snapshot that receives nothing was known (timed out, retired) has its record read for it
/// first; a run the product never took has nothing to clean.
ClassMethod CleanEarlier(row As Contrast.Data.ScenarioRun) [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, holdSnapshotId FROM Contrast_Data.ScenarioRun WHERE workspaceId = ? AND episodeId = ? AND id <> ? AND cleanedAt IS NULL AND state IN ('complete', 'failed', 'retired') AND NOT (state = 'failed' AND failureCode IN ('start_refused', 'no_option'))", row.workspaceId, row.episodeId, row.id)
	Set ids = ""
	While rs.%Next() { Set ids = ids_$ListBuild($ListBuild(rs.%GetData(1), rs.%GetData(2))) }
	If rs.%SQLCODE < 0 {
		Do ##class(Contrast.Log).Write("error", "sco_runs_not_listed", "the earlier runs: SQLCODE "_rs.%SQLCODE, row.correlationId, row.workspaceId, row.generation)
		Quit
	}
	Set p = 0
	While $ListNext(ids, p, entry) {
		If $List(entry, 2) = "" Do ..LearnHold($List(entry, 1))
		Do ..Clean($List(entry, 1))
	}
}

/// Throws when the statement whose rows <var>rs</var> were just listed failed, so a list that could not be read is
/// logged by the caller and never taken for an empty one.
ClassMethod Listed(rs As %SQL.StatementResult) [ Private ]
{
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
}

/// Marks run <var>rowId</var> <code>failed</code> with <var>code</var> and <var>text</var>, while its state is one of
/// <var>from</var> (a comma list with a comma at each end); in any other state it changes nothing. It never throws.
ClassMethod Fail(rowId As %String, code As %String, text As %String, from As %String = ",requested,queued,running,")
{
	Try {
		Set row = ##class(Contrast.Data.ScenarioRun).KeyIdxOpen(rowId, 4)
		If '$IsObject(row) Quit
		If from '[ (","_row.state_",") Quit
		Set row.state = "failed", row.failureCode = code, row.failureText = text, row.endedAt = ..Now()
		Set sc = row.%Save()
		If $$$ISERR(sc) Do ##class(Contrast.Log).Write("error", "sco_run_not_marked", rowId_": "_$Extract($System.Status.GetErrorText(sc), 1, 300))
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "sco_run_not_marked", rowId_": "_$Extract(ex.DisplayString(), 1, 300))
	}
}

/// The id of the newest own run of workspace <var>workspaceId</var> and episode <var>episodeId</var> in generation
/// <var>generation</var>; else of the newest run of the same part in an earlier generation (an episode's id names its
/// generation, so a run made before a reset is of another episode id); else "". The base run is never one of them.
ClassMethod Latest(workspaceId As %String, episodeId As %String, generation As %Integer) As %String
{
	Set rowId = ..Value("SELECT id FROM Contrast_Data.ScenarioRun WHERE workspaceId = ? AND kind = 'own' AND episodeId = ? AND generation = ? ORDER BY requestedAt DESC, %ID DESC", workspaceId, episodeId, generation)
	If rowId '= "" Quit rowId
	Set partId = ..EpisodePart(workspaceId, generation, episodeId)
	If partId = "" Quit ""
	Quit ..Value("SELECT id FROM Contrast_Data.ScenarioRun WHERE workspaceId = ? AND kind = 'own' AND partId = ? AND generation < ? ORDER BY requestedAt DESC, %ID DESC", workspaceId, partId, generation)
}

/// The part of episode <var>episodeId</var> of the workspace's generation, or "" when it has no such episode.
ClassMethod EpisodePart(workspaceId As %String, generation As %Integer, episodeId As %String) As %String
{
	Quit ..Value("SELECT partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND id = ?", workspaceId, generation, episodeId)
}

/// Whether <var>shipmentId</var> is a delivery of part <var>partId</var> still on its way for the workspace's
/// generation: a supply shipment with a line of the part (<method>Contrast.Engine.PartShipments</method>), not
/// <code>Delivered</code> in the product, and not received in the workspace.
ClassMethod OnItsWay(workspaceId As %String, generation As %Integer, partId As %String, shipmentId As %String) As %Boolean
{
	Set found = 0
	Set iter = ##class(Contrast.Engine).PartShipments(partId).%GetIterator()
	While iter.%GetNext(.key, .id) { If id = shipmentId Set found = 1 }
	If 'found Quit 0
	If ..Value("SELECT status FROM SC_Data.SupplyShipment WHERE uid = ?", shipmentId) = "Delivered" Quit 0
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ? AND shipmentId = ?", workspaceId, generation, shipmentId) = 0
}

/// How many ingredients shipment <var>shipmentId</var> carries, read from its lines.
ClassMethod PartsOf(shipmentId As %String) As %Integer [ Private ]
{
	Quit +..Value("SELECT COUNT(DISTINCT productId) FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ?", shipmentId)
}

/// The run's timeout, <code>CONTRAST_SCO_RUN_TIMEOUT_SECONDS</code>.
ClassMethod Timeout() As %Integer [ Private ]
{
	Quit +##class(Contrast.Setup).Setting("CONTRAST_SCO_RUN_TIMEOUT_SECONDS")
}

/// Whether <var>state</var> is a state of a run still going.
ClassMethod IsActive(state As %String) As %Boolean
{
	Quit (state '= "") && (..#ACTIVESTATES [ (","_state_","))
}

/// Whether <var>state</var> is a state of a run that has ended.
ClassMethod IsFinal(state As %String) As %Boolean
{
	Quit (state '= "") && (..#FINALSTATES [ (","_state_","))
}

/// Whether test hook <var>name</var> is set: <code>^Contrast.Test("scoRuns", name)</code> while
/// <code>CONTRAST_TEST_MODE</code> is 1. <code>refuseJob</code> makes <method>Spawn</method> meet a job that does not
/// start; <code>throw</code> makes <method>Start</method> throw.
ClassMethod Hook(name As %String) As %Boolean [ Private ]
{
	If '$Data(^Contrast.Test("scoRuns", name)) Quit 0
	Quit ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1"
}

/// The shipments <var>shipmentIds</var> (a JSON array or a comma list) as one comma list.
ClassMethod JoinIds(shipmentIds) As %String [ Private ]
{
	If '$IsObject(shipmentIds) Quit shipmentIds
	Set out = "", iter = shipmentIds.%GetIterator()
	While iter.%GetNext(.key, .id) { Set out = out_$Select(out = "": "", 1: ",")_id }
	Quit out
}

/// The order ids an impact noted under <var>name</var> (<code>name1..N</code>, the count in <code>name</code>), or ""
/// for null when the count note is absent.
ClassMethod NotedIds(notes As %DynamicObject, name As %String) As %DynamicArray [ Private ]
{
	If notes.%Get(name) = "" Quit ""
	Set ids = []
	For i = 1:1:+notes.%Get(name) {
		Set id = notes.%Get(name_i)
		If id '= "" Do ids.%Push(id)
	}
	Quit ids
}

/// Sets <var>name</var> on <var>object</var> to the whole number <var>text</var>, or null for "" or a negative value.
ClassMethod PutCount(object As %DynamicObject, name As %String, text As %String) [ Private ]
{
	If (text = "") || '$IsValidNum(text) || (+text < 0) {
		Do object.%Set(name, "", "null")
	} Else {
		Do object.%Set(name, +text, "number")
	}
}

/// Copies number <var>name</var> of <var>from</var> to <var>to</var>, null when it is not a number.
ClassMethod CopyNumber(from As %DynamicObject, to As %DynamicObject, name As %String) [ Private ]
{
	If from.%GetTypeOf(name) = "number" {
		Do to.%Set(name, from.%Get(name), "number")
	} Else {
		Do to.%Set(name, "", "null")
	}
}

/// Sets <var>name</var> on <var>object</var> to the text <var>value</var>, or null for "".
ClassMethod PutText(object As %DynamicObject, name As %String, value As %String) [ Private ]
{
	Do object.%Set(name, value, $Select(value = "": "null", 1: "string"))
}

/// <var>bytes</var> random bytes as hexadecimal, in lower (<code>L</code>) or upper (<code>U</code>) case.
ClassMethod Hex(bytes As %Integer, case As %String) As %String [ Private ]
{
	Quit $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(bytes)), case)
}

/// Now in UTC, <code>YYYY-MM-DD hh:mm:ss</code>.
ClassMethod Now() As %String [ Private ]
{
	Quit $ZDateTime($ZTimeStamp, 3, 1, 0)
}

/// The UTC time <var>seconds</var> seconds ago, as <method>Now</method> writes it.
ClassMethod Ago(seconds As %Integer) As %String [ Private ]
{
	Set t = ..Seconds(..Now()) - seconds
	Quit $ZDateTime((t \ 86400)_","_(t # 86400), 3, 1, 0)
}

/// The seconds since day 0 of a time written <code>YYYY-MM-DD hh:mm:ss</code>; 0 for "".
ClassMethod Seconds(stamp As %String) As %Integer [ Private ]
{
	If stamp = "" Quit 0
	Set h = $ZDateTimeH($Extract(stamp, 1, 19), 3, , , , , , , , "")
	If h = "" Quit 0
	Quit (+h * 86400) + ($Piece(h, ",", 2) \ 1)
}

/// The whole seconds from <var>stamp</var> to now.
ClassMethod Elapsed(stamp As %String) As %Integer [ Private ]
{
	Quit ..Seconds(..Now()) - ..Seconds(stamp)
}

/// A time the product's record gives (<code>YYYY-MM-DD hh:mm:ss</code>, with a <code>T</code> or a fraction or not)
/// as a stored time stamp, or "" when it is not one.
ClassMethod Stamp(text As %String) As %String [ Private ]
{
	Set text = $Translate($Extract(text, 1, 19), "T", " ")
	If '$Match(text, "\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}") Quit ""
	Quit text
}

/// A stored time stamp as the API writes an instant, <code>YYYY-MM-DDThh:mm:ssZ</code>, or "".
ClassMethod Iso(stamp As %String) As %String [ Private ]
{
	If stamp = "" Quit ""
	Quit $Translate($Extract(stamp, 1, 19), " ", "T")_"Z"
}

/// The first column of the first row of <var>sql</var>, or "".
ClassMethod Value(sql As %String, args...) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

}
