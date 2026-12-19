/// <code>GET /product-held/{group}</code> of <code>/contrast/api/v1</code>: what Supply Chain Orchestrator holds now of
/// Contrast's work, read live and only when asked, one group at a time, so a reader who cannot open the product's own
/// pages (the hosted demo) sees the product's records themselves:
/// <ul><li><code>kpis</code>: the KPI definitions whose name starts <code>Contrast</code>, from the product's
/// <code>GET scbi/v1/kpi/definitions</code>, each with the value the product works out for it now,
/// <code>GET scbi/v1/kpi/values/&lt;name&gt;</code>, and its two counts (<code>rawValue</code> and
/// <code>baseValue</code>) where it gives them;</li>
/// <li><code>issues</code>: the workspace's decision issues of its current generation, each read from the product's
/// issue API by <method>Contrast.API.ProductRecord.Record</method>, the read the shortage view's record makes: the
/// issue's uid, status and what raised it, its latest analysis's status and its decision task;</li>
/// <li><code>tasks</code>: the workspace's tasks in the product's worklist, <code>EnsLib_Workflow.TaskResponse</code>,
/// as <method>Contrast.API.Tasks.Collect</method> reads them: the open ones and those completed in the last day, each
/// under the product's own subject;</li>
/// <li><code>lots</code>: the lots the workspace's releases reserved in the product's inventory,
/// <code>SC_Data.ProductInventory</code>, with their count and units, beside Contrast's own reservations on the
/// product's lots;</li>
/// <li><code>receipts</code>: the lots Contrast added to the product's inventory for the receipts recorded in the
/// workspace, <code>SC_Data.ProductInventory</code>, each with where its write stands.</li></ul>
/// <p>Each group is one request, so a group whose read fails says so in its own answer while the others still read.
/// A group's answer is a 200 whatever the product did: <code>failure</code> is null when the group was read, and
/// otherwise says why it was not (<code>no_answer</code>: the product did not answer within
/// <parameter>READSECONDS</parameter> seconds; <code>refused</code>: it answered with an error; <code>not_read</code>:
/// the read failed here). Nothing is written: the product is only read, no lock is taken and no transaction opened.
/// The issue read keeps its last good read in Contrast's own <code>^Contrast.ProductRecord</code>, as the shortage
/// view's record does.</p>
Class Contrast.API.ProductHeld [ Abstract ]
{

/// The groups, in the order the page shows them.
Parameter GROUPS = "kpis,issues,tasks,lots,receipts";

/// The longest each product call of a group waits for its answer, in seconds.
Parameter READSECONDS = 5;

/// The most decision issues the issues group reads, the newest first; the rest are counted in <code>more</code>.
Parameter MAXISSUES = 10;

/// The most lots the lots group lists; the rest are counted in <code>more</code>.
Parameter MAXLOTS = 100;

/// <code>GET /product-held/{group}</code> (<code>getProductHeld</code>): one group, read now (<method>Group</method>),
/// with the workspace's <code>context</code>. A group that is not one of <parameter>GROUPS</parameter> answers
/// <code>404 not_found</code>; a query parameter other than <code>scenario</code>, <code>400 bad_request</code>.
ClassMethod getProductHeld(group As %String) As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body) Quit $$$OK
	If '..OnlyParameters("scenario") Quit $$$OK
	If '$ListFind($ListFromString(..#GROUPS), group) {
		Quit ##class(Contrast.API.Errors).Send("not_found", , "There is no group by that name: the groups are kpis, issues, tasks, lots and receipts.")
	}
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set answer = ..Group(group, context, $Get(^||Contrast.Request("cid")))
	Do answer.%Set("context", context)
	// Each answer is read now: none may be kept by a browser or a cache on the way.
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "no-store")
	Write answer.%ToJSON()
	Quit $$$OK
}

/// Group <var>group</var> of the workspace of <var>context</var>, read now: <code>group</code>, <code>readFrom</code>
/// (the product's own calls or tables it was read from, in the product's spelling), <code>readAt</code> (when the read
/// ended), <code>failure</code> (null, or <code>{reason, httpStatus}</code>) and the group itself under its own name,
/// null when it could not be read.
ClassMethod Group(group As %String, context As %DynamicObject, correlationId As %String = "") As %DynamicObject
{
	Set answer = {"group": (group), "readFrom": (..Sources(group))}
	Do answer.%Set("readAt", "", "null"), answer.%Set("failure", "", "null"), answer.%Set(group, "", "null")
	Try {
		If group = "kpis" {
			Do ..Kpis(answer, correlationId)
		} ElseIf group = "issues" {
			Do ..Issues(answer, context, correlationId)
		} ElseIf group = "tasks" {
			Do ..Tasks(answer, context)
		} ElseIf group = "lots" {
			Do ..Lots(answer, context)
		} Else {
			Do ..Receipts(answer, context)
		}
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "server_error", "what the product holds could not be read ("_group_"): "_ex.DisplayString(), correlationId, context.workspaceId, context.generation)
		Do answer.%Set(group, "", "null")
		Do ..Failed(answer, "not_read", "")
	}
	Do answer.%Set("readAt", ..Instant(..Now()))
	Quit answer
}

/// The product's own calls or tables group <var>group</var> is read from, in the product's spelling.
ClassMethod Sources(group As %String) As %DynamicArray
{
	If group = "kpis" Quit ["GET scbi/v1/kpi/definitions", "GET scbi/v1/kpi/values/{name}"]
	If group = "issues" Quit ["GET scdata/v1/issues/{uid}"]
	If group = "tasks" Quit ["EnsLib_Workflow.TaskResponse"]
	If group = "receipts" Quit ["SC_Data.ProductInventory"]
	Quit ["SC_Data.ProductInventory"]
}

/// The KPIs Contrast defined in the product, in the product's order: <code>{items}</code>, each
/// <code>{name, issueKpi, valueType, read, value, rawValue, baseValue}</code>. <code>valueType</code> is the
/// definition's own (<code>percentage</code> or <code>raw</code>); <code>value</code> is the product's value and, for a
/// percentage, <code>rawValue</code> of <code>baseValue</code> are the two counts it is worked out from. When one value
/// read gets no answer, the later ones are not asked, and read false.
ClassMethod Kpis(answer As %DynamicObject, correlationId As %String) [ Private ]
{
	Set sc = ##class(Contrast.Product.Kpi).Definitions(correlationId, .httpStatus, .message, .definitions, ..#READSECONDS)
	If '..Answered(answer, httpStatus, $IsObject(definitions)) Quit
	Set items = [], silent = 0
	Set iter = definitions.%GetIterator()
	While iter.%GetNext(, .definition) {
		Continue:'$IsObject(definition)
		Continue:'definition.%IsA("%DynamicObject")
		Set name = definition.%Get("name")
		Continue:$Extract(name, 1, 8)'="Contrast"
		Set kpi = {"name": (name)}
		Set flag = definition.%Get("issueKpi"), type = definition.%GetTypeOf("issueKpi")
		If (type = "boolean") || (type = "number") {
			Do kpi.%Set("issueKpi", ''flag, "boolean")
		} Else {
			Do kpi.%Set("issueKpi", "", "null")
		}
		Set spec = definition.%Get("deepseeKpiSpec"), valueType = ""
		Set:$IsObject(spec) valueType = spec.%Get("valueType")
		Do kpi.%Set("valueType", valueType, $Select(valueType = "": "null", 1: "string"))
		Do kpi.%Set("read", 0, "boolean")
		Do kpi.%Set("value", "", "null"), kpi.%Set("rawValue", "", "null"), kpi.%Set("baseValue", "", "null")
		If 'silent {
			Set sc = ##class(Contrast.Product.Kpi).Values(name, 0, correlationId, .status, .text, .values, ..#READSECONDS)
			If status = 0 {
				// No answer in time: the next reads would wait as long, so they are not asked.
				Set silent = 1
			} ElseIf (status = 200) && $IsObject(values) && (values.%Size() > 0) && $IsObject(values.%Get(0)) {
				Set first = values.%Get(0), details = first.%Get("details")
				Do kpi.%Set("read", 1, "boolean")
				Do ..Number(kpi, "value", first, "value")
				If $IsObject(details) && details.%IsA("%DynamicObject") {
					Do ..Number(kpi, "rawValue", details, "rawValue"), ..Number(kpi, "baseValue", details, "baseValue")
				}
			}
		}
		Do items.%Push(kpi)
	}
	Do answer.%Set("kpis", {"items": (items)})
	If silent Do ..Failed(answer, "no_answer", "")
}

/// The workspace's decision issues of its current generation, the newest first, at most
/// <parameter>MAXISSUES</parameter>: <code>{items, more, simulated}</code>. Each item is our id, what it is about
/// (<code>shortage</code> or <code>humidity</code>) and our state, then the product's record as
/// <method>Contrast.API.ProductRecord.Record</method> reads it: the uid, the issue's status, its resolution, what
/// raised it (<code>triggerType</code>, <code>triggerObjectId</code>), the record it is about, its analysis process
/// and its latest analysis's status, the decision task's id, and whether this read gave the record shown
/// (<code>answered</code>). A record kept from an earlier read, shown because the product did not answer now or
/// answered with an error, is not answered: its <code>readAt</code> is older than the product's last answer. An issue
/// the product does not hold yet is listed with a null uid and not read; simulated issues are only counted. The
/// bound of <parameter>READSECONDS</parameter> holds for the group, not for each issue: once a read gets no answer,
/// whether or not a record was kept, and once the reads have taken <parameter>READSECONDS</parameter> seconds in all,
/// no later read is made, and each later issue shows the record kept from an earlier read, if any, as not read now
/// (<method>Kept</method>). When no issue's read gave its record, <code>failure</code> says why:
/// <code>no_answer</code> when a read got no answer or the reads ran out of time, otherwise <code>refused</code> with
/// the HTTP status of the first read answered with an error. Two answers of a newly raised issue are not errors
/// (<method>NotYet</method>): the product's 500 while it analyses the issue, and its 404 for an issue it does not hold
/// yet (after a reset, until the hand-off creates it); that issue has no record yet, and a read a minute later gives it.
ClassMethod Issues(answer As %DynamicObject, context As %DynamicObject, correlationId As %String) [ Private ]
{
	Set items = [], more = 0, simulated = 0, asked = 0, recorded = 0, unanswered = 0, silent = 0, refusal = "", began = ""
	Set workspaceId = context.workspaceId
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND generation = ? ORDER BY raisedAt DESC, id DESC", workspaceId, context.generation)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() {
		Kill row
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, rs.id, 0)
		Continue:'$IsObject(row)
		If row.simulated {
			Set simulated = simulated + 1
			Continue
		}
		If items.%Size() >= ..#MAXISSUES {
			Set more = more + 1
			Continue
		}
		Set item = {"decisionIssueId": (row.id), "about": (row.subjectKind), "state": (row.state)}
		For key = "uid", "status", "resolutionType", "triggerType", "triggerObjectId", "impactedObjectType", "impactedObjectId", "processName", "analysisStatus", "workflowTaskId", "readAt" {
			Do item.%Set(key, "", "null")
		}
		Do item.%Set("answered", 0, "boolean")
		If row.productIssueUid '= "" {
			Do item.%Set("uid", row.productIssueUid)
			// The group's bound: the reads together take READSECONDS at most before the last one is begun.
			If 'silent && (began '= "") && (..Seconds(began) >= ..#READSECONDS) Set silent = 1, unanswered = 1
			If silent {
				Do ..Kept(item, row)
			} Else {
				Set:began="" began = $ZHorolog
				Set asked = asked + 1
				Set record = ##class(Contrast.API.ProductRecord).Record(row, correlationId, .status, .text)
				If (refusal = "") && (status '= "") && (status '= 0) && (status '= 200) {
					Set:'..NotYet(status, text, row.productIssueUid) refusal = status
				}
				If 'record.answered {
					// No answer in time: the next reads would wait as long, so they are not made.
					Set unanswered = 1, silent = 1
				} ElseIf (record.%GetTypeOf("readAt") '= "null") && (record.readAt = record.lastAnsweredAt) {
					// What is shown is the product's last answer: this read's, or a good read of the last seconds.
					Do item.%Set("answered", 1, "boolean")
					Set:$IsObject(record.%Get("issue")) recorded = recorded + 1
				}
				Do ..Copy(item, "readAt", record, "readAt")
				Set issue = record.%Get("issue")
				If $IsObject(issue) {
					For key = "status", "resolutionType", "triggerType", "triggerObjectId", "impactedObjectType", "impactedObjectId", "processName" {
						Do ..Copy(item, key, issue, key)
					}
				}
				Set analysis = record.%Get("analysis")
				Do:$IsObject(analysis) ..Copy(item, "analysisStatus", analysis, "status")
				Set task = record.%Get("task")
				Do:$IsObject(task) ..Copy(item, "workflowTaskId", task, "workflowTaskId")
			}
		}
		Do items.%Push(item)
	}
	Do answer.%Set("issues", {"items": (items), "more": (more), "simulated": (simulated)})
	If asked && 'recorded {
		If unanswered {
			Do ..Failed(answer, "no_answer", "")
		} ElseIf refusal '= "" {
			Do ..Failed(answer, "refused", refusal)
		}
	}
}

/// Whether the answer <var>httpStatus</var> with <var>message</var> to the read of issue <var>uid</var> says only that the
/// issue has no record yet: the product's 500 while it analyses the issue
/// (<method>Contrast.Handoff.DecisionIssueRaise.AnalysisRunning</method>), or its 404 that names the issue as one it
/// does not hold. Any other 404, such as one for an address that is not the product's, is a refusal.
ClassMethod NotYet(httpStatus As %Integer, message As %String, uid As %String) As %Boolean [ Private ]
{
	If ##class(Contrast.Handoff.DecisionIssueRaise).AnalysisRunning(httpStatus, message) Quit 1
	Quit (httpStatus = 404) && (uid '= "") && (message [ ("No Issue with uid ["_uid_"] was found"))
}

/// Fills <var>item</var> of decision issue <var>row</var> from the record kept from an earlier read, with no call to
/// the product: its <code>readAt</code>, the issue's fields and its analysis's status, and the decision task as the
/// instance's own worklist holds it, as <method>Contrast.API.ProductRecord.Record</method> shows a kept record when
/// the product does not answer; <code>answered</code> stays false. With no kept record only the task is filled.
ClassMethod Kept(item As %DynamicObject, row As Contrast.Data.DecisionIssue) [ Private ]
{
	Set last = ##class(Contrast.API.ProductRecord).LastRead(row.workspaceId, row.generation, row.id), analysis = ""
	If $IsObject(last) {
		Do ..Copy(item, "readAt", last, "readAt")
		Set issue = last.%Get("issue")
		If $IsObject(issue) {
			For key = "status", "resolutionType", "triggerType", "triggerObjectId", "impactedObjectType", "impactedObjectId", "processName" {
				Do ..Copy(item, key, issue, key)
			}
		}
		Set analysis = last.%Get("analysis")
		Do:$IsObject(analysis) ..Copy(item, "analysisStatus", analysis, "status")
	}
	Set taskId = row.workflowTaskId
	If (taskId = "") && $IsObject(analysis) Set taskId = analysis.%Get("workflowTaskId")
	Set task = ##class(Contrast.API.ProductRecord).TaskView(taskId, row.workspaceId_"/"_row.id)
	Do:$IsObject(task) ..Copy(item, "workflowTaskId", task, "workflowTaskId")
}

/// The seconds since <var>began</var>, a <code>$ZHorolog</code>, across midnight too.
ClassMethod Seconds(began As %Numeric) As %Numeric [ Private ]
{
	Set seconds = $ZHorolog - began
	If seconds < 0 Set seconds = seconds + 86400
	Quit seconds
}

/// The workspace's tasks in the product's worklist, as <method>Contrast.API.Tasks.Collect</method> reads them with no
/// lock: <code>{items}</code>, the open ones first, decisions before packing, then those the product completed in the
/// last day, the newest first; each <code>{taskId, kind, title, state, open, role, answer, userName, createdAt,
/// completedAt}</code>, the product's own <code>%Subject</code> as <code>title</code> (<method>Subject</method>), its
/// <code>%Status</code> as <code>state</code> and its <code>%Action</code> as <code>answer</code>. The title is the
/// product's record as it was written, not Contrast's words for the task now.
ClassMethod Tasks(answer As %DynamicObject, context As %DynamicObject) [ Private ]
{
	$$$ThrowOnError(##class(Contrast.API.Tasks).Collect(context, .open, .recent))
	Set items = []
	For list = open, recent {
		Set iter = list.%GetIterator()
		While iter.%GetNext(, .task) {
			Set item = {}
			For key = "taskId", "kind", "title", "state", "open", "role", "answer", "userName", "createdAt", "completedAt" {
				Do ..Copy(item, key, task, key)
			}
			Do item.%Set("title", ..Subject(task.subject))
			Do items.%Push(item)
		}
	}
	Do answer.%Set("tasks", {"items": (items)})
}

/// The product's subject <var>subject</var> of a task without the key in brackets that Contrast writes at its end to
/// find the task again (<code>[base/di-1-PART001-1-r1]</code>), which says nothing to a reader.
ClassMethod Subject(subject As %String) As %String [ Private ]
{
	Set pieces = $Length(subject, " [")
	If ($Extract(subject, *) '= "]") || (pieces < 2) Quit subject
	Quit $Piece(subject, " [", 1, pieces - 1)
}

/// The lots the workspace's releases reserved in the product's inventory, <code>SC_Data.ProductInventory</code>:
/// <code>{mirrored, why, lots, units, items, more, contrast}</code>. Only the base workspace writes the product's
/// reserved quantities (<class>Contrast.Handoff.ReservationMirror</class>), so for another workspace, and when this
/// installation writes none, <code>mirrored</code> is false, <code>why</code> says which (<code>practice</code> or
/// <code>off</code>) and the product is not read. Otherwise <code>lots</code> and <code>units</code> are the count and
/// the sum of <code>quantityReserved</code> of the product's lots that hold a reserved quantity and that a release of
/// the workspace reserved, and <code>items</code> those lots, at most <parameter>MAXLOTS</parameter>, each
/// <code>{uid, productId, quantity, quantityReserved}</code>. <code>contrast</code> is Contrast's own active
/// reservations in the current generation on lots the product holds, <code>{lots, units}</code>, which the product's
/// figures follow once each lot is written. A received lot is counted by its product uid once Contrast has added it to
/// the product's inventory (<class>Contrast.Handoff.ReceiptMirror</class>), like any other lot.
ClassMethod Lots(answer As %DynamicObject, context As %DynamicObject) [ Private ]
{
	Set lots = {}, workspaceId = context.workspaceId
	Set uid = ##class(Contrast.Handoff.ReceiptMirror).UidOf("lotId")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(DISTINCT %EXACT(lotId)) AS lots, SUM(quantity) AS units FROM Contrast_Data.Reservation WHERE workspaceId = ? AND generation = ? AND state = 'active' AND (%EXACT(lotId) IN (SELECT %EXACT(uid) FROM SC_Data.ProductInventory) OR "_uid_" IN (SELECT %EXACT(uid) FROM SC_Data.ProductInventory))", workspaceId, context.generation)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set ours = {"lots": 0, "units": 0}
	If rs.%Next() Do ours.%Set("lots", +rs.lots, "number"), ours.%Set("units", +rs.units, "number")
	Do lots.%Set("contrast", ours)
	Set why = ""
	If workspaceId '= "base" {
		Set why = "practice"
	} ElseIf (##class(Contrast.Setup).Setting("CONTRAST_RESERVATION_MIRROR") '= "1") || ($Get(^Contrast.Config("reservationMirrorOff")) = "1") {
		Set why = "off"
	}
	Do lots.%Set("mirrored", (why = ""), "boolean"), lots.%Set("why", why, $Select(why = "": "null", 1: "string"))
	Set items = [], count = 0, units = 0
	If why = "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, productId, quantity, quantityReserved FROM SC_Data.ProductInventory WHERE quantityReserved > 0 AND (%EXACT(uid) IN (SELECT %EXACT(lotId) FROM Contrast_Data.Reservation WHERE workspaceId = ?) OR %EXACT(uid) IN (SELECT "_uid_" FROM Contrast_Data.Reservation WHERE workspaceId = ?)) ORDER BY uid", workspaceId, workspaceId)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		While rs.%Next() {
			Set count = count + 1, units = units + rs.quantityReserved
			Continue:items.%Size()>=..#MAXLOTS
			Set item = {"uid": (rs.uid), "productId": (rs.productId)}
			Do item.%Set("quantity", +rs.quantity, "number"), item.%Set("quantityReserved", +rs.quantityReserved, "number")
			Do items.%Push(item)
		}
	}
	Do lots.%Set("lots", count, "number"), lots.%Set("units", +units, "number")
	Do lots.%Set("items", items), lots.%Set("more", count - items.%Size(), "number")
	Do answer.%Set("lots", lots)
}

/// The lots Contrast added to the product's inventory for the receipts recorded in the workspace,
/// <code>SC_Data.ProductInventory</code>, beside the newest <code>receipt_mirror</code> hand-off of each:
/// <code>{mirrored, why, lots, units, items}</code>. As for the reserved lots, only the base workspace adds them, so for
/// another workspace, and when this installation adds none, <code>mirrored</code> is false, <code>why</code> says which
/// (<code>practice</code> or <code>off</code>) and nothing is read. Otherwise <code>lots</code> and <code>units</code>
/// are the count and the quantity of those lots the product holds now, and <code>items</code> each lot that is held or
/// that a dock receipt of the current generation wants, as <code>{uid, productId, partName, quantity, expiryDate,
/// reserved, state, message, again}</code>: <code>written</code> when the product holds the lot a line wants;
/// <code>adding</code> while it does not hold it yet; <code>removing</code> while it holds a lot no line of the current
/// generation wants (a reset took its receipt out of the plan); and <code>failed</code>, with the hand-off's
/// <code>message</code>, when the newest hand-off of a lot still to add failed an attempt, <code>again</code> true while
/// the worker is to try it again. A held lot's figures are the product's own; a lot still to add shows the receipt
/// line's.</p>
ClassMethod Receipts(answer As %DynamicObject, context As %DynamicObject) [ Private ]
{
	Set receipts = {}, workspaceId = context.workspaceId
	Set why = $Select(workspaceId '= "base": "practice", '##class(Contrast.Handoff.ReceiptMirror).On(): "off", 1: "")
	Do receipts.%Set("mirrored", (why = ""), "boolean"), receipts.%Set("why", why, $Select(why = "": "null", 1: "string"))
	Set items = [], count = 0, units = 0
	If why = "" {
		// The lots the product holds of ours, by uid.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %EXACT(uid) AS uid, productId, quantity, %ODBCOUT(expirationDate) AS expiry, quantityReserved FROM SC_Data.ProductInventory WHERE NOT ("_##class(Contrast.Handoff.ReceiptMirror).NotOurs()_")")
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		While rs.%Next() {
			Set held(rs.uid) = $ListBuild(rs.productId, +rs.quantity, $Extract(rs.expiry, 1, 10), +rs.quantityReserved)
			Set count = count + 1, units = units + rs.quantity
		}
		// The lots the current generation's dock receipts want.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %EXACT(l.lotId) AS lotId, l.partId, l.quantity, %ODBCOUT(l.expiryDate) AS expiry FROM Contrast_Data.ReceiptLine l, Contrast_Data.Receipt r WHERE r.workspaceId = l.workspaceId AND r.id = l.receiptId AND r.kind = 'dock' AND l.workspaceId = ? AND l.generation = ?", workspaceId, context.generation)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		While rs.%Next() {
			Set uid = ##class(Contrast.Handoff.ReceiptMirror).ProductUid(rs.lotId)
			Set wanted(uid) = $ListBuild(rs.partId, +rs.quantity, rs.expiry, ##class(Contrast.Handoff.ReservationMirror).Target(workspaceId, context.generation, rs.lotId))
		}
		Set uid = ""
		For {
			Set uid = $Order(held(uid))
			Quit:uid=""
			Set all(uid) = ""
		}
		For {
			Set uid = $Order(wanted(uid))
			Quit:uid=""
			Set all(uid) = ""
		}
		For {
			Set uid = $Order(all(uid))
			Quit:uid=""
			Set figures = $Select($Data(held(uid)): held(uid), 1: wanted(uid))
			Set state = $Select($Data(wanted(uid)) && $Data(held(uid)): "written", $Data(wanted(uid)): "adding", 1: "removing")
			// A lot still to add whose newest hand-off failed an attempt: failed, and tried again unless it gave up.
			Set message = "", again = 0
			If state = "adding" {
				Set last = ..LastMirror(workspaceId, uid)
				If ($ListGet(last) = "failed") || (($ListGet(last, 2) '= "") && ($ListGet(last) '= "delivered") && ($ListGet(last) '= "cancelled")) {
					Set state = "failed", message = $ListGet(last, 2), again = ($ListGet(last) '= "failed")
				}
			}
			Set item = {"uid": (uid), "productId": ($List(figures, 1)), "partName": (..PartName($List(figures, 1)))}
			Do item.%Set("quantity", $List(figures, 2), "number"), item.%Set("expiryDate", $List(figures, 3))
			Do item.%Set("reserved", $List(figures, 4), "number"), item.%Set("state", state)
			Do item.%Set("message", message, $Select(message = "": "null", 1: "string"))
			Do item.%Set("again", again, "boolean")
			Do items.%Push(item)
		}
	}
	Do receipts.%Set("lots", count, "number"), receipts.%Set("units", +units, "number"), receipts.%Set("items", items)
	Do answer.%Set("receipts", receipts)
}

/// The state and the last error of the newest <code>receipt_mirror</code> hand-off of the workspace on lot
/// <var>uid</var>, as a list; "" when there is none.
ClassMethod LastMirror(workspaceId As %String, uid As %String) As %List [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 state, lastError FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'receipt_mirror' AND objectType = 'product_lot' AND objectId = ? ORDER BY createdAt DESC, ID DESC", workspaceId, uid)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): $ListBuild(rs.state, rs.lastError), 1: "")
}

/// The product's name of ingredient <var>partId</var>, or the id when it has none.
ClassMethod PartName(partId As %String) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ?", partId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set name = $Select(rs.%Next(): rs.name, 1: "")
	Quit $Select(name '= "": name, 1: partId)
}

/// Whether the product answered a group's first call with something to read: 1 when <var>httpStatus</var> is 200 and
/// <var>usable</var>; otherwise 0, with <code>failure</code> set: <code>no_answer</code> for no answer in time,
/// <code>refused</code> with the HTTP status for any other answer.
ClassMethod Answered(answer As %DynamicObject, httpStatus As %Integer, usable As %Boolean) As %Boolean [ Private ]
{
	If httpStatus = 0 {
		Do ..Failed(answer, "no_answer", "")
		Quit 0
	}
	If (httpStatus '= 200) || 'usable {
		Do ..Failed(answer, "refused", httpStatus)
		Quit 0
	}
	Quit 1
}

/// Sets <code>failure</code> of <var>answer</var> to <var>reason</var>, with the product's HTTP status when there is one.
ClassMethod Failed(answer As %DynamicObject, reason As %String, httpStatus As %String) [ Private ]
{
	Set failure = {"reason": (reason)}
	Do failure.%Set("httpStatus", httpStatus, $Select(httpStatus = "": "null", 1: "number"))
	Do answer.%Set("failure", failure)
}

/// Sets <var>key</var> of <var>to</var> to <var>from</var>'s field <var>name</var> with its own JSON type; null when it
/// is missing.
ClassMethod Copy(to As %DynamicObject, key As %String, from As %DynamicObject, name As %String) [ Private ]
{
	Set type = from.%GetTypeOf(name)
	If (type = "unassigned") || (type = "null") {
		Do to.%Set(key, "", "null")
	} ElseIf (type = "boolean") || (type = "number") {
		Do to.%Set(key, from.%Get(name), type)
	} Else {
		Do to.%Set(key, from.%Get(name))
	}
}

/// Sets <var>key</var> of <var>view</var> to <var>from</var>'s field <var>name</var> as a number, or null when it is
/// missing or not one.
ClassMethod Number(view As %DynamicObject, key As %String, from As %DynamicObject, name As %String) [ Private ]
{
	Set value = from.%Get(name), type = from.%GetTypeOf(name)
	If ((type = "number") || (type = "string")) && $IsValidNum(value) && (value '= "") {
		Do view.%Set(key, +value, "number")
	} Else {
		Do view.%Set(key, "", "null")
	}
}

/// The time now in whole seconds since 1 Jan 1841, UTC.
ClassMethod Now() As %Integer [ Private ]
{
	Set now = $ZTimestamp
	Quit ($Piece(now, ",") * 86400) + ($Piece(now, ",", 2) \ 1)
}

/// The instant of <var>seconds</var> (as <method>Now</method> counts them), <code>YYYY-MM-DDThh:mm:ssZ</code>.
ClassMethod Instant(seconds As %Integer) As %String [ Private ]
{
	Quit $Translate($ZDateTime((seconds \ 86400) _ "," _ (seconds # 86400), 3, 1, 0), " ", "T") _ "Z"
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
