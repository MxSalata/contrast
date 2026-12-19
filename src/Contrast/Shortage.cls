/// <p><b>In short.</b> Works out shortage episodes, their states, evidence revisions and decision issues from each
/// published plan, and records the steps of a decision on them. The plan's publication enters by <method>Step</method>;
/// the routes by <method>Decide</method>, <method>Analyse</method>, <method>Read</method> and <method>List</method>;
/// the hand-off handlers and the analysis process's callbacks by <method>RecordAnalysing</method>,
/// <method>RecordDecided</method>, <method>RecordFailed</method>, <method>BeginAnalysis</method>,
/// <method>TaskCreated</method> and <method>DecisionCompleted</method>. It never reserves stock and never writes a
/// release: those belong to <class>Contrast.Release</class>.</p>
/// Shortages: episodes, shortage states, evidence revisions and decision issues, worked out from each published plan,
/// and the steps of a decision on them.
/// <p>The shortage step runs inside every plan publication. The transitions are recorded by the hand-off handlers and
/// by the analysis process's callbacks alike, through the same methods. The decision, the analyse route and the read
/// model serve the shortage routes. No method of this class calls the product.</p>
Class Contrast.Shortage [ Abstract ]
{

/// Blocker causes that make a part short.
Parameter SHORTAGECAUSES = ",no_free_stock,taken_by_earlier_orders,";

/// The decision issue states after which nothing moves.
Parameter FINALSTATES = ",decided,superseded,cancelled,";

/// Seconds an analysis may take from the moment the product was asked.
Parameter ANALYSISSECONDS = 120;

/// Seconds a decision may take from the first attempt of its hand-off.
Parameter DECISIONSECONDS = 60;

/// The product's issue statuses, longest first, so a message that starts with one is read as that status.
Parameter PRODUCTSTATUSES = "workflow action triggered,workflow action success,workflow action error,workflow,closed,open";

/// The Business KPI that raises a part's first decision issue on the KPI route.
Parameter DECISIONKPI = "ContrastDecisionRequired";

/// The longest <method>TaskCreated</method> looks for the task the process's call made, in seconds.
Parameter TASKWAIT = 5;

/// What the decision task says of itself, after the page's address: the task records that a decision waits, the
/// decision is made on the page, and the worklist's own Approve only ends the task and fails the decision.
Parameter TASKWORDS = "This task shows that a decision waits: Contrast completes it with the choice made on its page. An answer given here ends the task and records no decision.";

/// The sentence a decision issue failed by an answer given in the product's worklist is read with.
Parameter WORKLISTWORDS = "The task was answered in Supply Chain Orchestrator's worklist. Decisions are made here: try again to open a new one.";

/// The shortage step, called by the plan's publication inside its transaction and under the workspace lock, after the
/// plan's rows are written. <var>plan</var> is the plan document. For every part the plan shows short it opens or
/// updates the part's episode; it resolves every open episode whose part is no longer short; for each episode that
/// now wants a decision in the base workspace it writes the decision issue (<code>raising</code>), its analysis
/// operation and, for a row raised through the issue API, the raise hand-off; and in the base workspace it queues a
/// flag sync for every part whose flag must change. It makes no product call; an error status rolls the whole
/// publication back. <var>trigger</var> is the re-review trigger recorded by this plan, "" when none was.
/// <p>With <var>deferEffects</var> 1 each decision issue raised takes its options from <var>input</var>, the input the
/// plan was made from, and no bundle is built under the lock; <var>deferred</var> names the parts raised so, comma
/// separated, in part id order. In any other workspace than the base one, where no issue is raised here,
/// <var>deferred</var> names instead every part the plan shows short that has an undelivered shipment in
/// <var>input</var> (<method>Shipped</method>), in part id order. Otherwise <var>deferred</var> is "".</p>
ClassMethod Step(workspaceId As %String, generation As %Integer, planId As %String, plan, Output trigger As %String, input As %String = "", deferEffects As %Boolean = 0, Output deferred As %String) As %Status
{
	Set trigger = "", deferred = "", sc = $$$OK
	If ($TLevel = 0) || ($Get(^||Contrast.Request("locked")) '= workspaceId) {
		Quit ##class(Contrast.Engine).Error("server_error", , "the shortage step runs only inside a publication, under its lock")
	}
	Try {
		Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
		If '$IsObject(workspace) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no workspace "_workspaceId))
		Set run = ..Load("Contrast.Data.PlanRun", workspaceId, planId)
		If '$IsObject(run) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "no plan "_planId_" to run the shortage step on"))
		Set cid = run.correlationId, base = (workspace.kind = "base"), now = ..Now()

		// 1. The parts the plan shows short, and their figures.
		Do ..PlanFigures(plan, .all, .only)
		Set short = ""
		For {
			Set short = $Order(all(short), 1, part) Quit:short=""
			If part.short Set parts(short) = part
		}

		// 2. Each short part: a new episode, or an open one kept, moved to new evidence or left as it is.
		Set partId = ""
		For {
			Set partId = $Order(parts(partId), 1, part) Quit:partId=""
			Set episode = ##class(Contrast.Data.ShortageEpisode).WsGenOpenSlotIdxOpen(workspaceId, generation, partId)
			If '$IsObject(episode) {
				Set episode = ..Open(workspace, run, part, now)
				$$$ThrowOnError(..WriteState(episode, run, part, $Get(only(partId)), now))
				$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "shortage_opened", "system", cid, "shortage", episode.id, {"partId": (partId), "evidenceRevision": 1}))
				Set raise(partId) = episode, flag(partId) = ""
				Continue
			}
			If episode.state = "decision_required" {
				If episode.decisionDigest '= part.decisionDigest {
					Set episode.evidenceRevision = episode.evidenceRevision + 1, episode.decisionDigest = part.decisionDigest
					$$$ThrowOnError(episode.%Save())
					Set old = ..Supersede(episode, cid)
					Set detail = {"evidenceRevision": (episode.evidenceRevision)}
					Do detail.%Set("decisionIssueId", old, $Select(old = "": "null", 1: "string"))
					$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "decision_superseded", "system", cid, "shortage", episode.id, detail))
					Set raise(partId) = episode
				}
				$$$ThrowOnError(..WriteState(episode, run, part, $Get(only(partId)), now))
				Continue
			}
			// action_outstanding: a new decision only when a re-review trigger holds.
			Set held = ..Trigger(workspace, episode, part)
			If held '= "" {
				If (episode.decisionDigest '= part.decisionDigest) || ..HasIssue(episode) {
					Set episode.evidenceRevision = episode.evidenceRevision + 1
				}
				Set episode.decisionDigest = part.decisionDigest, episode.state = "decision_required", episode.lastTrigger = held
				$$$ThrowOnError(episode.%Save())
				Set raise(partId) = episode, flag(partId) = ""
				If trigger = "" Set trigger = held
			}
			$$$ThrowOnError(..WriteState(episode, run, part, $Get(only(partId)), now))
		}

		// 3. Each open episode whose part is no longer short is resolved.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state <> 'resolved' ORDER BY partId", workspaceId, generation)
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the open episodes were not read: SQLCODE "_rs.%SQLCODE))
		While rs.%Next() {
			Set episode = ..Load("Contrast.Data.ShortageEpisode", workspaceId, rs.%GetData(1))
			If $Data(parts(episode.partId)) Continue
			Set wanted = (episode.state = "decision_required")
			Set episode.state = "resolved", episode.openSlot = episode.id, episode.resolvedPlanId = planId, episode.resolvedAt = now
			$$$ThrowOnError(episode.%Save())
			Do ..Cancel(episode, "Contrast: resolved", cid)
			$$$ThrowOnError(..WriteState(episode, run, $Get(all(episode.partId)), 0, now))
			$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "shortage_resolved", "system", cid, "shortage", episode.id, {"partId": (episode.partId), "planId": (planId)}))
			If wanted Set flag(episode.partId) = ""
		}

		// 4. The base workspace raises a decision issue for each episode that now wants a decision, in part id order.
		If base {
			Set partId = ""
			For {
				Set partId = $Order(raise(partId), 1, episode) Quit:partId=""
				If ..Raise(workspace, episode, cid, now, input, deferEffects) {
					Set deferred = deferred_$Select(deferred = "": "", 1: ",")_partId
				}
			}
		} ElseIf deferEffects {
			// Any other workspace raises no issue here, but its shortages are read straight after a receipt all the
			// same: each short part with an undelivered shipment is left to the job after the commit, so that read
			// answers at once instead of computing every effect of the new plan itself.
			Do ..Shipped(input, .shipped)
			Set partId = ""
			For {
				Set partId = $Order(parts(partId)) Quit:partId=""
				If $Data(shipped(partId)) Set deferred = deferred_$Select(deferred = "": "", 1: ",")_partId
			}
		}

		// 5. The base workspace's flag syncs: one per part whose flag changed.
		If base {
			Set partId = ""
			For {
				Set partId = $Order(flag(partId)) Quit:partId=""
				Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "decision_flag_sync", "product_part", partId, {}, cid)
			}
		}
	} Catch ex {
		Set sc = ex.AsStatus(), deferred = ""
	}
	Quit sc
}

/// The plan's part rows by part id in <var>parts</var>, and in <var>only</var> the number of orders each part blocks
/// with a shortage cause that have no other blocker.
ClassMethod PlanFigures(plan As %DynamicObject, Output parts, Output only) [ Private ]
{
	Kill parts, only
	Set iter = plan.parts.%GetIterator()
	While iter.%GetNext(, .part) {
		Set parts(part.partId) = part
	}
	Set iter = plan.orders.%GetIterator()
	While iter.%GetNext(, .order) {
		If '$IsObject(order.blockers) || (order.blockers.%Size() '= 1) Continue
		Set blocker = order.blockers.%Get(0)
		If ..#SHORTAGECAUSES [ (","_blocker.cause_",") Set only(blocker.partId) = $Get(only(blocker.partId)) + 1
	}
}

/// The parts with an undelivered shipment in <var>input</var>, the engine's input a plan was made from, as the
/// subscripts of <var>shipped</var>: a shipment of status <code>Shipped</code> that no receipt of the input names, as
/// the engine counts a shipment whose effect it computes. An input that does not read gives none.
ClassMethod Shipped(input As %String, Output shipped) [ Private ]
{
	Kill shipped
	Try {
		Set document = ##class(%DynamicObject).%FromJSON(input)
	} Catch {
		Set document = ""
	}
	If '$IsObject(document) || '$IsObject(document.inbound) Quit
	If $IsObject(document.receipts) {
		Set iter = document.receipts.%GetIterator()
		While iter.%GetNext(, .receipt) {
			If $IsObject(receipt) && (receipt.%GetTypeOf("shipmentId") = "string") Set received(" "_receipt.shipmentId) = ""
		}
	}
	Set iter = document.inbound.%GetIterator()
	While iter.%GetNext(, .shipment) {
		If '$IsObject(shipment) || (shipment.status '= "Shipped") || $Data(received(" "_shipment.shipmentId)) || '$IsObject(shipment.lines) Continue
		Set lines = shipment.lines.%GetIterator()
		While lines.%GetNext(, .line) {
			If $IsObject(line) && (line.partId '= "") Set shipped(line.partId) = ""
		}
	}
}

/// A new episode of a part, <code>decision_required</code> at evidence revision 1.
ClassMethod Open(workspace As Contrast.Data.Workspace, run As Contrast.Data.PlanRun, part As %DynamicObject, now As %String) As Contrast.Data.ShortageEpisode [ Private ]
{
	Set workspaceId = workspace.id, generation = workspace.generation, partId = part.partId
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND partId = ?", workspaceId, generation, partId)
	Set n = $Select(rs.%Next(): rs.%GetData(1), 1: 0) + 1
	Set episode = ##class(Contrast.Data.ShortageEpisode).%New()
	Set episode.workspaceId = workspaceId, episode.generation = generation
	Set episode.id = "se-"_generation_"-"_partId_"-"_n, episode.partId = partId, episode.state = "decision_required"
	Set episode.openSlot = partId, episode.evidenceRevision = 1, episode.decisionDigest = part.decisionDigest
	Set episode.openedPlanId = run.id, episode.openedPlanningDate = run.planningDate, episode.openedAt = now
	$$$ThrowOnError(episode.%Save())
	Quit episode
}

/// The episode's <code>ShortageState</code> row, written or updated with this plan's figures.
ClassMethod WriteState(episode As Contrast.Data.ShortageEpisode, run As Contrast.Data.PlanRun, part, onlyBlocker As %Integer, now As %String) As %Status [ Private ]
{
	Set row = ..Load("Contrast.Data.ShortageState", episode.workspaceId, episode.id)
	If '$IsObject(row) {
		Set row = ##class(Contrast.Data.ShortageState).%New()
		Set row.workspaceId = episode.workspaceId, row.generation = episode.generation
		Set row.episodeId = episode.id, row.partId = episode.partId
	}
	Set row.planId = run.id, row.planRevision = run.planRevision, row.planningDate = run.planningDate
	Set row.state = episode.state, row.decisionRequired = (episode.state = "decision_required")
	Set groups = $Select($IsObject(part) && part.short: part.shortageByDueGroup, 1: {})
	Set row.ordersOverdue = +groups.overdue, row.ordersToday = +groups.today
	Set row.ordersNext7Days = +groups.next7Days, row.ordersLater = +groups.later
	Set row.ordersBlocked = row.ordersOverdue + row.ordersToday + row.ordersNext7Days + row.ordersLater
	Set row.ordersOnlyBlocker = +onlyBlocker
	Set row.unitsShort = $Select($IsObject(part) && part.short: +part.unitsShort, 1: 0)
	Set row.eligibleUnits = $Select($IsObject(part) && $IsObject(part.stock): +part.stock.eligible, 1: 0)
	Set row.evidenceRevision = episode.evidenceRevision, row.isCurrent = 1, row.updatedAt = now
	Quit row.%Save()
}

/// The first re-review trigger that holds for an episode in <code>action_outstanding</code> ("" for none): a receipt
/// with a line of the part recorded since the decision, the planning date moved forward since the decision, or the
/// part's decision digest changed.
ClassMethod Trigger(workspace As Contrast.Data.Workspace, episode As Contrast.Data.ShortageEpisode, part As %DynamicObject) As %String [ Private ]
{
	Set sql = "SELECT COUNT(*) FROM Contrast_Data.Receipt r, Contrast_Data.ReceiptLine l WHERE l.workspaceId = r.workspaceId AND l.receiptId = r.id"
	Set sql = sql_" AND r.workspaceId = ? AND r.generation = ? AND l.partId = ? AND r.recordedAt > ?"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, workspace.id, workspace.generation, episode.partId, episode.decidedAt)
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the receipts were not read: SQLCODE "_rs.%SQLCODE))
	If rs.%Next() && (rs.%GetData(1) > 0) Quit "receipt"
	// The planning date in force when the decision was recorded is on its audit row.
	Set decidedOn = episode.openedPlanningDate
	Set sql = "SELECT TOP 1 planningDate FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND type = 'decision_recorded' AND objectId = ? ORDER BY seq DESC"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, workspace.id, workspace.generation, episode.lastDecisionIssueId)
	If rs.%Next() Set decidedOn = rs.%GetData(1)
	If workspace.planningDate > decidedOn Quit "next_day_review"
	If episode.decisionDigest '= part.decisionDigest Quit "evidence_changed"
	Quit ""
}

/// Whether the episode already has a decision issue for its current evidence revision.
ClassMethod HasIssue(episode As Contrast.Data.ShortageEpisode) As %Boolean [ Private ]
{
	Quit ##class(Contrast.Data.DecisionIssue).WsGenEpisodeIdEvidenceRevisionSubjectKindIdxExists(episode.workspaceId, episode.generation, episode.id, episode.evidenceRevision, "shortage")
}

/// When the evidence changes: the episode's open decision issue, if it has one that is not final, is
/// <code>superseded</code>, its analysis operation fails when it has not ended, and the product's issue is closed by a
/// hand-off. Returns its id, or "".
ClassMethod Supersede(episode As Contrast.Data.ShortageEpisode, correlationId As %String) As %String [ Private ]
{
	If episode.lastDecisionIssueId = "" Quit ""
	Set row = ..Load("Contrast.Data.DecisionIssue", episode.workspaceId, episode.lastDecisionIssueId)
	If '$IsObject(row) || ..IsFinal(row.state) Quit ""
	Do ..Close(row, "superseded", "Contrast: superseded by r"_episode.evidenceRevision, correlationId)
	Quit row.id
}

/// When the shortage ends: every decision issue of the episode that is not final is <code>cancelled</code>, as
/// <method>Supersede</method> does it.
ClassMethod Cancel(episode As Contrast.Data.ShortageEpisode, note As %String, correlationId As %String) [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND generation = ? AND episodeId = ? AND subjectKind = 'shortage'", episode.workspaceId, episode.generation, episode.id)
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the decision issues were not read: SQLCODE "_rs.%SQLCODE))
	While rs.%Next() {
		If ..IsFinal(rs.%GetData(2)) Continue
		Set row = ..Load("Contrast.Data.DecisionIssue", episode.workspaceId, rs.%GetData(1))
		Do ..Close(row, "cancelled", note, correlationId)
	}
}

/// Closes one decision issue in our tables as <var>state</var> (<code>superseded</code> or <code>cancelled</code>):
/// its open operation fails, and a hand-off closes the product's issue with <var>note</var>. A simulated row has no
/// product issue and gets no hand-off.
ClassMethod Close(row As Contrast.Data.DecisionIssue, state As %String, note As %String, correlationId As %String) [ Private ]
{
	Set row.state = state
	$$$ThrowOnError(row.%Save())
	For kind = "analysis", "decision" {
		Set operationId = $Select(kind = "analysis": row.analysisOperationId, 1: ..DecisionOperationId(row.workspaceId, row.id))
		If (operationId '= "") && '..Ended(row.workspaceId, operationId) {
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(row.workspaceId, row.generation, .operationId, "", "", "", "failed", correlationId))
		}
	}
	If 'row.simulated {
		Do ##class(Contrast.Handoff).Enqueue(row.workspaceId, row.generation, "decision_task_cancel", "decision_issue", row.id, {"note": (note)}, correlationId)
	}
}

/// "Raise": the episode's decision issue for its current evidence revision, state <code>raising</code>, with its
/// route, its product uid on the issue API's route, the options and the rules' pick of the episode's bundle, its
/// analysis operation (<code>pending</code>), and for that route the raise hand-off. The base workspace chooses the
/// route per row; every other workspace raises through the issue API. With <var>simulated</var> 1 (a visitor's issue
/// where the profile simulates them) the row is marked simulated and holds no product uid, and its raise hand-off runs
/// the analysis in our code (<method>Simulate</method>). With <var>deferEffects</var> 1 the options are read from
/// <var>input</var> alone and no bundle is built: with no effect at hand the dock is asked about an overdue shipment,
/// and the row takes the options of its evidence when its proposal is made (<method>Proposal</method>). Returns 1
/// when a row was raised that way, else 0.
ClassMethod Raise(workspace As Contrast.Data.Workspace, episode As Contrast.Data.ShortageEpisode, correlationId As %String, now As %String, input As %String = "", deferEffects As %Boolean = 0, simulated As %Boolean = 0) As %Boolean [ Private ]
{
	Set workspaceId = workspace.id, generation = workspace.generation
	If ..HasIssue(episode) Quit 0
	If deferEffects {
		// The options are all the row needs, and they come from the input alone. The bundle would also compute the
		// effect of every undelivered shipment of the part, seconds of work that can be done again at any time, so a
		// receipt leaves it until after its commit instead of holding the workspace for it.
		$$$ThrowOnError(##class(Contrast.Evidence).OptionsOf(##class(Contrast.Engine).ShortageOptions(input, episode.partId), .legalOptions, .rulesPick, .rulesPickShipmentId))
	} Else {
		$$$ThrowOnError(##class(Contrast.Evidence).ShortageBundle(workspaceId, generation, episode.id, .bundle))
		$$$ThrowOnError(##class(Contrast.Evidence).Options(bundle, .legalOptions, .rulesPick, .rulesPickShipmentId))
	}
	Set route = "api"
	If (workspace.kind = "base") && (##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE") = "kpi") && '$Data(^Contrast.KpiIssued("Product", episode.partId)) Set route = "kpi"
	Set n = $Piece(episode.id, "-", $Length(episode.id, "-"))
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = workspaceId, row.generation = generation
	Set row.id = "di-"_generation_"-"_episode.partId_"-"_n_"-r"_episode.evidenceRevision
	Set row.subjectKind = "shortage", row.episodeId = episode.id, row.evidenceRevision = episode.evidenceRevision
	Set row.route = route, row.simulated = ''simulated, row.state = "raising", row.decisionDigest = episode.decisionDigest
	If (route = "api") && 'simulated Set row.productIssueUid = ..IssueUid(workspaceId, row.id)
	Set row.legalOptions = legalOptions, row.rulesPick = rulesPick, row.rulesPickShipmentId = rulesPickShipmentId
	Set row.raisedAt = now, row.correlationId = correlationId
	Set operationId = ""
	$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "analysis", "decision_issue", row.id, "pending", correlationId))
	Set row.analysisOperationId = operationId
	$$$ThrowOnError(row.%Save())
	Set episode.lastDecisionIssueId = row.id
	$$$ThrowOnError(episode.%Save())
	If route = "api" {
		Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "decision_issue_raise", "decision_issue", row.id, {}, correlationId)
	}
	Quit deferEffects
}

/// The product issue's uid on the issue API's route: <code>CONTRAST-D-</code> and the first 24 hexadecimal characters,
/// upper case, of SHA-256 over the installation id, the workspace id and the decision issue id, joined by bars. A
/// retry that has to leave the row's issue behind gives <var>attempt</var>, which is joined on in the same way, so
/// each attempt has an issue of its own and the first attempt keeps the stable uid.
ClassMethod IssueUid(workspaceId As %String, decisionIssueId As %String, attempt As %String = "") As %String
{
	Set text = $Get(^Contrast.Config("installationId"))_"|"_workspaceId_"|"_decisionIssueId
	If attempt '= "" Set text = text_"|"_attempt
	Set hex = ##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, $ZConvert(text, "O", "UTF8")))
	Quit "CONTRAST-D-"_$ZConvert($Extract(hex, 1, 24), "U")
}

// ---- The transitions a hand-off handler and a callback both record ----

/// The analysis starts: <code>raising</code> (or <code>failed</code>, when the analysis starts after its deadline) to
/// <code>analysing</code>, its operation <code>running</code>, <code>linkedAt</code> set the first time, and
/// <var>productStatus</var> kept when given. <var>outcome</var>: <code>recorded</code>, <code>already</code>,
/// <code>final</code>, <code>ended</code> or <code>busy</code>. With <var>issueUid</var>, a row that no longer holds
/// that product issue is <code>final</code> (<method>Row</method>).
ClassMethod RecordAnalysing(workspaceId As %String, decisionIssueId As %String, productStatus As %String, correlationId As %String, Output outcome As %String, issueUid As %String = "") As %Status
{
	Set outcome = "", sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Set outcome = "busy" Quit $$$OK
	Try {
		Set row = ..Row(workspaceId, decisionIssueId, "analysing", correlationId, .outcome, , , issueUid)
		If outcome '= "" Quit
		If (row.state '= "raising") && (row.state '= "failed") Set outcome = "already" Quit
		// Only a row failed by the analysis deadline, before any choice, moves on; any other failure waits for the
		// operator's retry.
		If (row.state = "failed") && ((row.selectedOption '= "") || '..FailedByDeadline(row)) {
			Do ..Refused(row, "analysing", correlationId)
			Set outcome = "final"
			Quit
		}
		Set operationId = row.analysisOperationId
		If (row.state = "failed") || (operationId = "") || ..Ended(workspaceId, operationId) {
			// A late start after the deadline: the failed operation has ended, so the analysis gets a new one.
			Set operationId = ""
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "analysis", "decision_issue", row.id, "running", correlationId))
			Set row.analysisOperationId = operationId
		} Else {
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "", "", "", "running", correlationId))
		}
		Set row.state = "analysing"
		If row.linkedAt = "" Set row.linkedAt = ..Now()
		If productStatus '= "" Set row.productStatus = productStatus
		$$$ThrowOnError(row.%Save())
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// The decision is confirmed: <code>deciding</code> to <code>decided</code> once the product confirms the choice (and
/// <code>failed</code> to <code>decided</code> for a row that holds a choice made on the page, when the product
/// confirms it after the decision failed while it waited): the
/// issue reads <code>closed</code> with <code>resolutionType</code> <code>bpl</code> and <var>actionTaken</var> the
/// letter sent; for a choice made in the product's worklist, <code>closed</code> with <code>bpl</code> or
/// <code>manual</code>. Then <code>closedAt</code>, the product's resolution type, the decision operation
/// <code>succeeded</code>, and in the base workspace a flag sync for the part. A guard that fails writes nothing, logs
/// one warning and answers <code>final</code>. With <var>issueUid</var>, a row that no longer holds that product issue
/// is <code>final</code> (<method>Row</method>).
ClassMethod RecordDecided(workspaceId As %String, decisionIssueId As %String, productStatus As %String, resolutionType As %String, actionTaken As %String, correlationId As %String, Output outcome As %String, issueUid As %String = "") As %Status
{
	Set outcome = "", sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Set outcome = "busy" Quit $$$OK
	Try {
		Set row = ..Row(workspaceId, decisionIssueId, "decided", correlationId, .outcome, , , issueUid)
		If (outcome = "final") && (row.state = "decided") Set outcome = "already"
		If outcome '= "" Quit
		Set worklist = (row.choiceSource = "product_worklist")
		Set letter = ##class(Contrast.Evidence).Letter(row.selectedOption)
		If worklist {
			Set confirmed = (productStatus = "closed") && ((resolutionType = "bpl") || (resolutionType = "manual"))
		} Else {
			Set confirmed = (productStatus = "closed") && (resolutionType = "bpl") && (actionTaken = letter) && (letter '= "")
		}
		// A choice made on the page whose decision failed while it waited (the minute ran out on a loaded server) is
		// recorded all the same once the product confirms it: the product holds it, so the page must say so.
		Set late = (row.state = "failed") && (row.selectedOption '= "") && 'worklist
		If ((row.state '= "deciding") && 'late) || 'confirmed {
			Do ##class(Contrast.Log).Write("warn", "decision_not_confirmed", decisionIssueId_" in state "_row.state_" was not marked decided: the product's answer does not confirm the choice", correlationId, workspaceId, row.generation)
			Set outcome = "final"
			Quit
		}
		If late Do ##class(Contrast.Log).Write("info", "decision_confirmed_late", decisionIssueId_" failed while it waited, and the product has since confirmed the choice "_letter_": it is recorded decided", correlationId, workspaceId, row.generation)
		Set row.state = "decided", row.closedAt = ..Now(), row.productStatus = productStatus, row.productResolutionType = resolutionType
		$$$ThrowOnError(row.%Save())
		Set operationId = ..DecisionOperationId(workspaceId, row.id)
		If (operationId '= "") && '..Ended(workspaceId, operationId) {
			Set result = {"decisionIssueId": (row.id), "state": "decided"}
			Do result.%Set("actionOutstanding", ..Outstanding(workspaceId, row.episodeId))
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "", "", "", "succeeded", correlationId, result))
		}
		Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
		If workspace.kind = "base" {
			Set episode = ..Load("Contrast.Data.ShortageEpisode", workspaceId, row.episodeId)
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, row.generation, "decision_flag_sync", "product_part", episode.partId, {}, correlationId)
		}
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// A failure: any state that is not final to <code>failed</code>; the open operation fails with
/// <code>product_call_failed</code>; <code>productStatus</code> is set when <var>message</var> starts with one of the
/// product's issue statuses; <code>handoff_failed</code> is audited. The message itself is not stored here.
/// <var>cause</var> names what failed, for the sentence the failed operation is read with (<method>Failure</method>).
/// With <var>issueUid</var>, a row that no longer holds that product issue is <code>final</code>
/// (<method>Row</method>).
ClassMethod RecordFailed(workspaceId As %String, decisionIssueId As %String, message As %String, correlationId As %String, Output outcome As %String, cause As %String = "", issueUid As %String = "") As %Status
{
	Set outcome = "", sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Set outcome = "busy" Quit $$$OK
	Try {
		Set row = ..Row(workspaceId, decisionIssueId, "failed", correlationId, .outcome, , , issueUid)
		If outcome '= "" Quit
		If row.state = "failed" Set outcome = "already" Quit
		Do ..Fail(row, message, correlationId, cause)
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// Writes a failure on a row that is not final, under the lock and inside the transaction.
/// <var>cause</var> names what failed in the audit's detail (<code>deadline</code> marks a failure by the analysis
/// deadline; <method>Failure</method> lists the others), with the operation this failure ended, so that the operation
/// is read with a sentence saying what failed.
ClassMethod Fail(row As Contrast.Data.DecisionIssue, message As %String, correlationId As %String, cause As %String = "") [ Private ]
{
	Set from = row.state, ended = ""
	Set decision = (from = "deciding") || (from = "awaiting_decision")
	Set operationId = $Select(from = "deciding": ..DecisionOperationId(row.workspaceId, row.id), 1: row.analysisOperationId)
	If (operationId '= "") && '..Ended(row.workspaceId, operationId) {
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(row.workspaceId, row.generation, .operationId, "", "", "", "failed", correlationId, "", "product_call_failed"))
		Set ended = operationId
	} ElseIf (from = "awaiting_decision") && (cause = "worklist") {
		// An answer given in the worklist ends no operation of ours: the failure gets a decision operation of its own,
		// so it is read with the sentence that says where a decision is made.
		Set operationId = ""
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(row.workspaceId, row.generation, .operationId, "decision", "decision_issue", row.id, "failed", correlationId, "", "product_call_failed"))
		Set ended = operationId
	}
	Set status = ..ProductStatus(message)
	If status '= "" Set row.productStatus = status
	Set row.state = "failed"
	$$$ThrowOnError(row.%Save())
	Set detail = {"kind": ($Select(decision: "decision", 1: "analysis")), "state": (from)}
	If cause '= "" Set detail.cause = cause
	If ended '= "" Set detail.operationId = ended
	$$$ThrowOnError(##class(Contrast.Engine).Audit(row.workspaceId, row.generation, "handoff_failed", "system", correlationId, "decision_issue", row.id, detail))
}

/// The sentence a failed operation of a decision issue is read with: what failed, as <method>Fail</method> audited it
/// for that operation, and that another attempt is offered; "" when no failure of ours names it.
ClassMethod Failure(workspaceId As %String, operation As Contrast.Data.Operation) As %String [ Private ]
{
	Set detail = ..Ending(workspaceId, operation, "handoff_failed")
	If '$IsObject(detail) Quit ""
	Quit $Case(detail.cause,
		"deadline": "Supply Chain Orchestrator's analysis did not finish in time; try again.",
		"raise": "The issue could not be raised in Supply Chain Orchestrator; try again.",
		"decision": "The choice could not be sent to Supply Chain Orchestrator's decision task; try again.",
		"reported": "Supply Chain Orchestrator's analysis of the issue stopped with a fault; try again.",
		"evidence": "The evidence for this decision could not be put together; try again.",
		"analysis_refused": "Supply Chain Orchestrator refused a new analysis of this issue; try again.",
		"analysis_unanswered": "Supply Chain Orchestrator did not answer when a new analysis was asked for; try again.",
		"worklist": ..#WORKLISTWORDS,
		: "")
}

/// The detail of the newest audit row of <var>type</var> about the operation's decision issue that names
/// <var>operation</var> as the one it ended, or "".
ClassMethod Ending(workspaceId As %String, operation As Contrast.Data.Operation, type As %String) As %DynamicObject [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND type = ? AND objectType = 'decision_issue' AND objectId = ? ORDER BY seq DESC", workspaceId, operation.generation, type, operation.objectId)
	If rs.%SQLCODE < 0 Quit ""
	While rs.%Next() {
		Set detail = {}.%FromJSON(rs.%GetData(1))
		If detail.operationId = operation.id Return detail
	}
	Quit ""
}

/// Whether the newest failure audited for a row was the analysis deadline's.
ClassMethod FailedByDeadline(row As Contrast.Data.DecisionIssue) As %Boolean [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND generation = ? AND type = 'handoff_failed' AND objectType = 'decision_issue' AND objectId = ? ORDER BY seq DESC", row.workspaceId, row.generation, row.id)
	If (rs.%SQLCODE < 0) || 'rs.%Next() Quit 0
	Set detail = {}.%FromJSON(rs.%GetData(1))
	Quit (detail.cause = "deadline") && (detail.kind = "analysis")
}

/// The product issue status a message starts with, or "".
ClassMethod ProductStatus(message As %String) As %String [ Private ]
{
	Set text = $ZConvert($ZStrip(message, "<W"), "L")
	// A message of the product calls starts with the HTTP status; the status text may follow it.
	If $Piece(text, " ") ? 3N Set text = $Piece(text, " ", 2, *)
	For i = 1:1:$Length(..#PRODUCTSTATUSES, ",") {
		Set status = $Piece(..#PRODUCTSTATUSES, ",", i)
		If $Extract(text, 1, $Length(status)) = status Return status
	}
	Quit ""
}

/// The worker's call point after it has recorded a hand-off as failed, inside its transaction and under its lock: a
/// hand-off of a shortage decision issue fails that issue with the hand-off's last error. Any other row is left alone,
/// and so is the row of a raise hand-off that a retry has left behind (<method>LeftBehind</method>): a raise the
/// worker had already claimed when the row was reopened ends on its own hand-off and never fails the fresh attempt.
ClassMethod HandoffFailed(handoff As Contrast.Data.Handoff) As %Status
{
	If (handoff.objectType '= "decision_issue") || ($Extract(handoff.objectId, 1, 3) '= "di-") Quit $$$OK
	If ..LeftBehind(handoff) {
		Do ##class(Contrast.Log).Write("info", "handoff_left_behind", "the failed raise "_handoff.id_" of "_handoff.objectId_" belongs to an attempt a retry replaced, so the decision issue is left as it is", handoff.correlationId, handoff.workspaceId, handoff.generation)
		Quit $$$OK
	}
	Set cause = $Case(handoff.kind, "decision_issue_raise": "raise", "decision_complete": "decision", : "")
	Quit ..RecordFailed(handoff.workspaceId, handoff.objectId, handoff.lastError, handoff.correlationId, .outcome, cause)
}

/// Whether <var>handoff</var>, a raise of a decision issue, belongs to an attempt the row has left behind: it was
/// written before the row's current analysis operation was made. Each attempt makes its operation first and then its
/// raise hand-off, in one transaction, so the current attempt's raise is never older than its operation; a retry
/// makes a fresh operation, which every raise of the attempts before it predates. A hand-off with no time of its own
/// is taken as the current attempt's.
ClassMethod LeftBehind(handoff As Contrast.Data.Handoff) As %Boolean [ Private ]
{
	If (handoff.kind '= "decision_issue_raise") || (handoff.createdAt = "") Quit 0
	Set row = ..Load("Contrast.Data.DecisionIssue", handoff.workspaceId, handoff.objectId)
	If '$IsObject(row) || (row.analysisOperationId = "") Quit 0
	Set operation = ..Load("Contrast.Data.Operation", row.workspaceId, row.analysisOperationId)
	Quit $IsObject(operation) && (operation.createdAt ] handoff.createdAt)
}

/// The worker's call point at the start of every pass, outside any transaction: every shortage decision issue in
/// <code>raising</code> or <code>analysing</code>, of its workspace's current generation, whose analysis has had its
/// 120 seconds since the product was asked goes <code>failed</code>, one row per lock and transaction. A lock not
/// granted leaves the row for the next pass. Rows of a generation a reset ended are never read. Never throws.
ClassMethod FailLateAnalyses() As %Status
{
	Set sc = $$$OK
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT d.workspaceId, d.id FROM Contrast_Data.DecisionIssue d JOIN Contrast_Data.Workspace w ON w.id = d.workspaceId AND w.generation = d.generation WHERE d.subjectKind = 'shortage' AND d.state IN ('raising', 'analysing')")
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the analyses in flight were not read: SQLCODE "_rs.%SQLCODE))
		While rs.%Next() {
			Set workspaceId = rs.%GetData(1), decisionIssueId = rs.%GetData(2)
			Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
			If '$IsObject(row) || '..Late(row) Continue
			Set one = ..FailLate(workspaceId, decisionIssueId)
			If $$$ISERR(one) Set sc = $System.Status.AppendStatus(sc, one)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Do ##class(Contrast.Log).Write("error", "late_analyses", "the late analyses were not all failed: "_$Extract($System.Status.GetErrorText(sc), 1, 200))
	Quit sc
}

/// Fails one late analysis under its own lock, when it is still late once the lock is held.
ClassMethod FailLate(workspaceId As %String, decisionIssueId As %String) As %Status [ Private ]
{
	Set sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Quit $$$OK
	Try {
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
		Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
		If '$IsObject(row) || '$IsObject(workspace) || (workspace.generation '= row.generation) Quit
		If ((row.state '= "raising") && (row.state '= "analysing")) || '..Late(row) Quit
		Do ..Fail(row, "", row.correlationId, "deadline")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// Whether a row's analysis has had its seconds since the product was asked.
ClassMethod Late(row As Contrast.Data.DecisionIssue) As %Boolean [ Private ]
{
	Set start = ..DeadlineStart(row)
	If start = "" Quit 0
	Quit ..Seconds(start, ..Now()) >= ..#ANALYSISSECONDS
}

/// Where a row's analysis deadline runs from: when the product was asked, or, for an analysis that started again
/// after its deadline with an operation of its own, when that operation was made. "" while the product has not been
/// asked.
ClassMethod DeadlineStart(row As Contrast.Data.DecisionIssue) As %String [ Private ]
{
	Set start = ..AnalysisStart(row)
	If start = "" Quit ""
	Set operation = ..Load("Contrast.Data.Operation", row.workspaceId, row.analysisOperationId)
	If $IsObject(operation) && (operation.createdAt ] start) Set start = operation.createdAt
	Quit start
}

/// When the product was asked for a row's analysis, "" while it has not been: for the issue API's route the first
/// attempt of its raise hand-off (a humidity alert's own kind for a humidity row); for the KPI route the delivery of
/// the flag sync written with the row, or the row's <code>raisedAt</code> when none was.
ClassMethod AnalysisStart(row As Contrast.Data.DecisionIssue) As %String [ Private ]
{
	If row.route = "api" {
		Set kind = $Select(row.subjectKind = "humidity": "humidity_issue_raise", 1: "decision_issue_raise")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT firstAttemptAt FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND objectId = ? ORDER BY createdAt DESC", row.workspaceId, kind, row.id)
		Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
	}
	Set episode = ..Load("Contrast.Data.ShortageEpisode", row.workspaceId, row.episodeId)
	Set sql = "SELECT deliveredAt FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_flag_sync' AND objectId = ? AND createdAt >= ? ORDER BY createdAt"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, row.workspaceId, episode.partId, row.raisedAt)
	If rs.%Next() Quit rs.%GetData(1)
	Quit row.raisedAt
}

// ---- The callbacks of the analysis process ----

/// The analysis of a product issue begins. The five inputs after <var>issueUid</var> are the issue's own fields as
/// the analysis process read them, each "" when it could not. They are read only for an issue of no row of ours: an
/// open issue of our decision KPI on a part is linked to that part's row of the KPI route that still waits for it
/// (<method>LinkKpiIssue</method>). Answers <code>go</code> with the row's workspace, generation, id, episode and
/// evidence revision; <code>done</code>, with nothing written, for a row past its analysis (awaiting its decision or
/// deciding), since its decision task was already made and this is a second delivery of the same issue;
/// <code>stop</code> for an issue that is not ours or not linked, a row that is final or whose generation ended;
/// <code>retry</code> when the lock was not granted.
ClassMethod BeginAnalysis(issueUid As %String, impactedObjectType As %String, impactedObjectId As %String, triggerType As %String, triggerObjectId As %String, status As %String, Output workspaceId As %String, Output generation As %Integer, Output decisionIssueId As %String, Output episodeId As %String, Output evidenceRevision As %Integer) As %String
{
	Set (workspaceId, generation, decisionIssueId, episodeId, evidenceRevision) = ""
	Set row = $Select(issueUid = "": "", 1: ##class(Contrast.Data.DecisionIssue).ProductIssueUidIdxOpen(issueUid))
	If $IsObject(row) {
		Set answer = ..Begun(row)
	} ElseIf (issueUid '= "") && (impactedObjectId '= "") && ..OurKpiIssue(impactedObjectType, triggerType, triggerObjectId) {
		Set answer = ..LinkKpiIssue(issueUid, impactedObjectId, status, .row)
	} Else {
		Do ##class(Contrast.Log).Write("warn", "unknown_issue", "a begin callback named an issue of no decision issue of ours")
		Set answer = "stop"
	}
	If answer = "go" {
		Set workspaceId = row.workspaceId, generation = row.generation, decisionIssueId = row.id
		Set episodeId = row.episodeId, evidenceRevision = row.evidenceRevision
	}
	Quit answer
}

/// Whether an issue's fields name our decision KPI on a part: trigger type <code>KPI</code> and the KPI's name, both
/// without regard to case, on an impacted object of type <code>Product</code>.
ClassMethod OurKpiIssue(impactedObjectType As %String, triggerType As %String, triggerObjectId As %String) As %Boolean
{
	If $ZConvert(triggerType, "U") '= "KPI" Quit 0
	If $ZConvert(triggerObjectId, "L") '= $ZConvert(..#DECISIONKPI, "L") Quit 0
	Quit (impactedObjectType = "Product")
}

/// Links an open issue of our decision KPI on part <var>partId</var> to the part's decision issue in the base
/// workspace, under that workspace's lock and in one transaction. The issue is linked when the part's open episode is
/// <code>decision_required</code> and its decision issue for the current evidence revision is of the KPI route, has
/// no product uid, and is <code>raising</code> (or <code>failed</code> by the analysis deadline, before any choice):
/// the row records the uid and moves to <code>analysing</code>, <code>decision_issue_raised</code> is audited, and the
/// answer is <code>go</code> with <var>row</var>. In every other case the issue is not needed: a hand-off closes it
/// with the note <code>Contrast: not needed</code>, once per uid (with no active base workspace there is no
/// generation to queue it under, so none is queued), and the answer is <code>stop</code>. Either way
/// <code>^Contrast.KpiIssued("Product", partId)</code> holds the uid, because the issue keeps the KPI from raising
/// another on that record. A row that already holds the uid when the lock is granted was linked by another start of
/// the same issue while this one waited: it is answered as a row of ours, as <method>BeginAnalysis</method> answers
/// one it finds by the uid, and no cancel is considered. <code>retry</code> when the lock was not granted.
ClassMethod LinkKpiIssue(issueUid As %String, partId As %String, status As %String, Output row As Contrast.Data.DecisionIssue) As %String [ Private ]
{
	Set row = "", answer = "stop", sc = $$$OK, cid = ##class(Contrast.API.Errors).NewCid()
	Set workspaceId = ..KpiWorkspace(partId)
	If workspaceId = "" {
		// The issue keeps the KPI from raising another on that record whether it is linked or not.
		Set ^Contrast.KpiIssued("Product", partId) = issueUid
		Do ##class(Contrast.Log).Write("warn", "kpi_issue_not_linked", "issue "_issueUid_" of the decision KPI on "_partId_" was not linked: there is no base workspace", cid)
		Quit "stop"
	}
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		// The caller looked for the uid before the lock; a start of the same issue may have linked it since.
		Set linked = ##class(Contrast.Data.DecisionIssue).ProductIssueUidIdxOpen(issueUid)
		If $IsObject(linked) {
			Set row = linked, answer = "linked"
			Quit
		}
		Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
		Set episode = ##class(Contrast.Handoff.DecisionIssueRaise).Fresh(##class(Contrast.Data.ShortageEpisode).WsGenOpenSlotIdxOpen(workspaceId, workspace.generation, partId))
		Set candidate = ""
		If $IsObject(episode) && (episode.lastDecisionIssueId '= "") Set candidate = ..Load("Contrast.Data.DecisionIssue", workspaceId, episode.lastDecisionIssueId)
		If ..Linkable(workspace, episode, candidate, status) {
			Set candidate.productIssueUid = issueUid
			$$$ThrowOnError(candidate.%Save())
			Set ^Contrast.KpiIssued("Product", partId) = issueUid
			$$$ThrowOnError(..RecordAnalysing(workspaceId, candidate.id, "", candidate.correlationId, .outcome))
			If outcome '= "recorded" $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "issue "_issueUid_" was not linked to "_candidate.id_": "_outcome))
			Set detail = {"decisionIssueId": (candidate.id), "issueUid": (issueUid), "route": "kpi"}
			$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, workspace.generation, "decision_issue_raised", "system", candidate.correlationId, "decision_issue", candidate.id, detail))
			Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, candidate.id), answer = "go"
			Quit
		}
		Set ^Contrast.KpiIssued("Product", partId) = issueUid
		If '..CancelAsked(workspaceId, issueUid) {
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, workspace.generation, "decision_task_cancel", "product_issue", issueUid, {"note": "Contrast: not needed"}, cid)
		}
		Do ##class(Contrast.Log).Write("info", "kpi_issue_not_linked", "issue "_issueUid_" of the decision KPI on "_partId_" is not needed by any decision of ours, so it is closed", cid, workspaceId, workspace.generation)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "callback_failed", "the begin callback of issue "_issueUid_" failed: "_$Extract($System.Status.GetErrorText(sc), 1, 200), cid, workspaceId)
		Set row = ""
		Quit "stop"
	}
	If answer = "linked" Set answer = ..Begun(row)
	Quit answer
}

/// Starts the analysis of <var>row</var>, a row of ours found by its product uid, and answers as
/// <method>BeginAnalysis</method> does: <code>go</code> while the row is analysing (or has just started),
/// <code>done</code> once it is past its analysis, so a second delivery of the issue writes no scenarios over the
/// analysis that holds the open decision task and records no action on it.
ClassMethod Begun(row As Contrast.Data.DecisionIssue) As %String [ Private ]
{
	Set sc = ..RecordAnalysing(row.workspaceId, row.id, "", row.correlationId, .outcome, row.productIssueUid)
	Set answer = ..Answer(sc, outcome, "begin", row)
	If (answer = "go") && (outcome = "already") {
		Do row.%Reload()
		If row.state '= "analysing" Quit "done"
	}
	Quit answer
}

/// Whether a KPI issue whose status is <var>status</var> may be linked to <var>row</var>, the current decision issue
/// of <var>episode</var> in <var>workspace</var>, also late, after the analysis deadline failed the row.
ClassMethod Linkable(workspace As Contrast.Data.Workspace, episode As Contrast.Data.ShortageEpisode, row As Contrast.Data.DecisionIssue, status As %String) As %Boolean [ Private ]
{
	If $ZConvert(status, "L") = "closed" Quit 0
	If '$IsObject(workspace) || (workspace.kind '= "base") || (workspace.state '= "active") Quit 0
	If '$IsObject(episode) || (episode.state '= "decision_required") Quit 0
	If '$IsObject(row) || (row.generation '= workspace.generation) || (row.subjectKind '= "shortage") Quit 0
	If (row.route '= "kpi") || (row.productIssueUid '= "") || row.simulated Quit 0
	If row.evidenceRevision '= episode.evidenceRevision Quit 0
	If row.state = "raising" Quit 1
	Quit (row.state = "failed") && (row.selectedOption = "") && ..FailedByDeadline(row)
}

/// The base workspace a KPI issue on part <var>partId</var> belongs to: the active base workspace that holds the
/// part's open episode, else the one named <code>base</code>, else the first active base workspace; "" when there is
/// none.
ClassMethod KpiWorkspace(partId As %String) As %String [ Private ]
{
	Set sql = "SELECT w.id FROM Contrast_Data.Workspace w WHERE w.kind = 'base' AND w.state = 'active'"
	Set sql = sql_" AND EXISTS (SELECT 1 FROM Contrast_Data.ShortageEpisode e WHERE e.workspaceId = w.id AND e.generation = w.generation AND e.openSlot = ?) ORDER BY w.id"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, partId)
	If rs.%Next() Quit rs.%GetData(1)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.Workspace WHERE kind = 'base' AND state = 'active' ORDER BY CASE WHEN id = 'base' THEN 0 ELSE 1 END, id")
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Whether a cancel of the product issue <var>issueUid</var> was already asked in <var>workspaceId</var> and has not
/// failed or been cancelled.
ClassMethod CancelAsked(workspaceId As %String, issueUid As %String) As %Boolean [ Private ]
{
	Set sql = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectType = 'product_issue' AND objectId = ? AND state IN ('queued', 'running', 'delivered')"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, workspaceId, issueUid)
	Quit $Select(rs.%Next(): rs.%GetData(1) > 0, 1: 0)
}

// ---- What the product holds of our issues ----

/// The product closed issue <var>issueUid</var> of our row <var>decisionIssueId</var>, or (the flag sync's search) a
/// raising row of the KPI route has only that closed KPI issue on its part's record. <var>resolutionType</var> is the
/// issue's own, "" when unknown. Under the workspace lock and in one transaction, in this order:
/// <ul><li>the row's generation ended, or its workspace or the row itself is gone: nothing, <var>outcome</var>
/// <code>ended</code>;</li>
/// <li>a humidity row, or a row with another product uid (it was raised again already): nothing, <code>final</code>
/// or <code>already</code>;</li>
/// <li>the part still wants a decision (a row of the KPI route, <code>raising</code>, <code>analysing</code> or
/// <code>awaiting_decision</code>, the current one of its episode, which is <code>decision_required</code>), with
/// that uid or, still raising, none: the row is raised again through the issue API (<var>transition</var>
/// is <code>I10a</code>): <code>raising</code>, route <code>api</code>, its own <code>CONTRAST-D-</code> uid, its
/// analysis operation <code>pending</code>, a cancel of the old issue's task when it had that uid, the raise
/// hand-off, and <code>decision_issue_raised</code> audited with the old uid;</li>
/// <li>a final row: nothing, <code>final</code>;</li>
/// <li>any other row (<var>transition</var> is <code>I10</code>): <code>cancelled</code> with the product's
/// status and resolution, its open operations failed, and a cancel of its task unless one is queued or running.</li>
/// </ul><var>outcome</var> is <code>recorded</code>, <code>already</code>, <code>final</code>, <code>ended</code> or
/// <code>busy</code>; <var>transition</var> is "" when nothing was written. No flag sync is written.
ClassMethod RecordProductClosed(workspaceId As %String, decisionIssueId As %String, issueUid As %String, resolutionType As %String, correlationId As %String, Output outcome As %String, Output transition As %String) As %Status
{
	Set outcome = "", transition = "", sc = $$$OK
	If '$IsObject(..Load("Contrast.Data.Workspace", workspaceId)) Set outcome = "ended" Quit $$$OK
	If '..Enter(workspaceId, .own, .entry) Set outcome = "busy" Quit $$$OK
	Try {
		If '$IsObject(..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)) Set outcome = "ended" Quit
		Set row = ..Row(workspaceId, decisionIssueId, "product_closed", correlationId, .outcome)
		If outcome = "ended" Quit
		If row.subjectKind '= "shortage" Set outcome = "final" Quit
		If (row.productIssueUid '= "") && (row.productIssueUid '= issueUid) Set outcome = "already" Quit
		If outcome = "final" Quit
		If ..StillWanted(row) && ((row.productIssueUid = issueUid) || ((row.productIssueUid = "") && (row.state = "raising"))) {
			Do ..RaiseAgain(row, issueUid, resolutionType, correlationId)
			Set outcome = "recorded", transition = "I10a"
			Quit
		}
		Set row.state = "cancelled", row.closedAt = ..Now(), row.productStatus = "closed"
		If resolutionType '= "" Set row.productResolutionType = $Extract(resolutionType, 1, 32)
		$$$ThrowOnError(row.%Save())
		For kind = "analysis", "decision" {
			Set operationId = $Select(kind = "analysis": row.analysisOperationId, 1: ..DecisionOperationId(workspaceId, row.id))
			If (operationId '= "") && '..Ended(workspaceId, operationId) {
				$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "", "", "", "failed", correlationId))
			}
		}
		If 'row.simulated && '..CancelPending(workspaceId, row.id) {
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, row.generation, "decision_task_cancel", "decision_issue", row.id, {"note": "Contrast: closed by the product"}, correlationId)
		}
		Set outcome = "recorded", transition = "I10"
	} Catch ex {
		Set sc = ex.AsStatus(), transition = ""
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// Whether a row of the KPI route still stands for a decision its part wants: it is <code>raising</code>,
/// <code>analysing</code> or <code>awaiting_decision</code>, and it is the current decision issue of the part's open
/// episode, which is <code>decision_required</code>.
ClassMethod StillWanted(row As Contrast.Data.DecisionIssue) As %Boolean [ Private ]
{
	If row.route '= "kpi" Quit 0
	If (row.state '= "raising") && (row.state '= "analysing") && (row.state '= "awaiting_decision") Quit 0
	Set episode = ..Load("Contrast.Data.ShortageEpisode", row.workspaceId, row.episodeId)
	If '$IsObject(episode) || (episode.state '= "decision_required") || (episode.openSlot '= episode.partId) Quit 0
	Quit (episode.lastDecisionIssueId = row.id)
}

/// Raises a row of the KPI route again through the issue API, under the caller's lock and inside its transaction,
/// after the product closed its issue <var>issueUid</var> while the part still wants a decision.
ClassMethod RaiseAgain(row As Contrast.Data.DecisionIssue, issueUid As %String, resolutionType As %String, correlationId As %String) [ Private ]
{
	Set workspaceId = row.workspaceId, hadUid = (row.productIssueUid '= "")
	Set row.state = "raising", row.route = "api", row.productIssueUid = ..IssueUid(workspaceId, row.id)
	Set row.productResolutionType = $Extract($Select(resolutionType '= "": resolutionType, 1: "noLongerValid"), 1, 32)
	Set row.productStatus = "", row.workflowTaskId = "", row.linkedAt = ""
	Set operationId = row.analysisOperationId
	If (operationId = "") || ..Ended(workspaceId, operationId) {
		Set operationId = ""
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "analysis", "decision_issue", row.id, "pending", correlationId))
		Set row.analysisOperationId = operationId
	} Else {
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "", "", "", "pending", correlationId))
	}
	$$$ThrowOnError(row.%Save())
	If hadUid {
		Do ##class(Contrast.Handoff).Enqueue(workspaceId, row.generation, "decision_task_cancel", "product_issue", issueUid, {"note": "Contrast: closed by the product, raised again"}, correlationId)
	}
	Do ##class(Contrast.Handoff).Enqueue(workspaceId, row.generation, "decision_issue_raise", "decision_issue", row.id, {}, correlationId)
	Set detail = {"decisionIssueId": (row.id), "issueUid": (row.productIssueUid), "oldIssueUid": (issueUid), "route": "api"}
	$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, row.generation, "decision_issue_raised", "system", correlationId, "decision_issue", row.id, detail))
}

/// Whether a cancel of the decision issue <var>decisionIssueId</var> is queued or running.
ClassMethod CancelPending(workspaceId As %String, decisionIssueId As %String) As %Boolean [ Private ]
{
	Set sql = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectType = 'decision_issue' AND objectId = ? AND state IN ('queued', 'running')"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, workspaceId, decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1) > 0, 1: 0)
}

/// What the product holds after a cancel of our issue: <var>productStatus</var>, <var>resolutionType</var> and
/// <var>closedAt</var> (an instant, the issue's own) on the row the hand-off names, each written when it is given.
/// The row is final already, so its state is left as it is. A <code>product_issue</code> hand-off whose uid is no
/// row's, or a row that is gone, writes nothing. <var>outcome</var>: <code>recorded</code>, <code>already</code> when
/// every value given is the one stored, or <code>busy</code>.
ClassMethod RecordCancelResult(handoff As Contrast.Data.Handoff, productStatus As %String, resolutionType As %String, closedAt As %String, Output outcome As %String) As %Status
{
	Set outcome = "", sc = $$$OK, workspaceId = handoff.workspaceId
	If handoff.objectType = "product_issue" {
		Set row = ##class(Contrast.Data.DecisionIssue).ProductIssueUidIdxOpen(handoff.objectId)
		If '$IsObject(row) Set outcome = "already" Quit $$$OK
		Set workspaceId = row.workspaceId, decisionIssueId = row.id
	} Else {
		Set decisionIssueId = handoff.objectId
	}
	Set closed = ""
	If closedAt ? 4N1"-"2N1"-"2N1"T"2N1":"2N1":"2N.E Set closed = $Translate($Extract(closedAt, 1, 19), "T", " ")
	If '..Enter(workspaceId, .own, .entry) Set outcome = "busy" Quit $$$OK
	Try {
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
		If '$IsObject(row) Set outcome = "already" Quit
		Set status = $Extract(productStatus, 1, 32), resolution = $Extract(resolutionType, 1, 32), changed = 0
		If (status '= "") && (row.productStatus '= status) Set row.productStatus = status, changed = 1
		If (resolution '= "") && (row.productResolutionType '= resolution) Set row.productResolutionType = resolution, changed = 1
		If (closed '= "") && ($Extract(row.closedAt, 1, 19) '= closed) Set row.closedAt = closed, changed = 1
		If 'changed Set outcome = "already" Quit
		$$$ThrowOnError(row.%Save())
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// The evidence step: builds the episode's evidence bundle with no lock held, then under the lock answers
/// <code>stop</code> when the episode's evidence revision is no longer <var>evidenceRevision</var>, else stores the
/// bundle's hash on the row.
ClassMethod PrepareEvidence(issueUid As %String, evidenceRevision As %Integer, Output bundleHash As %String) As %String
{
	Set bundleHash = ""
	Set row = ..ByUid(issueUid, "evidence")
	If '$IsObject(row) Quit "stop"
	Quit ..Evidence(row, evidenceRevision, issueUid, .bundleHash)
}

/// The evidence step of <method>PrepareEvidence</method> for the decision issue <var>row</var>, with the same answers;
/// <var>issueUid</var> "" for a row that holds no product issue (<method>Simulate</method>).
ClassMethod Evidence(row As Contrast.Data.DecisionIssue, evidenceRevision As %Integer, issueUid As %String, Output bundleHash As %String) As %String [ Private ]
{
	Set bundleHash = ""
	Set sc = ##class(Contrast.Evidence).ShortageBundle(row.workspaceId, row.generation, row.episodeId, .bundle)
	If $$$ISERR(sc) Quit ..Unbuilt(sc, row, "evidence")
	Set answer = "", workspaceId = row.workspaceId
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Row(workspaceId, row.id, "evidence", row.correlationId, .outcome, evidenceRevision, , issueUid)
		If outcome '= "" Set answer = "stop" Quit
		Set row.bundleHash = bundle.bundleHash
		$$$ThrowOnError(row.%Save())
		Set bundleHash = row.bundleHash, answer = "go"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit ..Answer(sc, $Select(answer = "go": "recorded", 1: "final"), "evidence", row)
}

/// The proposal of the row. A row that already has its AI record keeps it; otherwise the rules' proposal is made
/// and recorded under the lock. <var>proposal</var> is the API's <code>Proposal</code>.
ClassMethod Propose(issueUid As %String, Output proposal As %DynamicObject) As %String
{
	Set proposal = ""
	Set row = ..ByUid(issueUid, "propose")
	If '$IsObject(row) Quit "stop"
	Quit ..Proposal(row, issueUid, .proposal)
}

/// The proposal step of <method>Propose</method> for the decision issue <var>row</var>, with the same answers;
/// <var>issueUid</var> "" for a row that holds no product issue (<method>Simulate</method>).
ClassMethod Proposal(row As Contrast.Data.DecisionIssue, issueUid As %String, Output proposal As %DynamicObject) As %String [ Private ]
{
	Set proposal = "", aiAnswer = "", stoppedBy = ""
	If row.aiRecordId = "" {
		Set sc = ##class(Contrast.Evidence).ShortageBundle(row.workspaceId, row.generation, row.episodeId, .bundle)
		If $$$ISERR(sc) Quit ..Unbuilt(sc, row, "propose")
		// The model, when it is in force, is asked here, before the lock, so no transaction waits on a provider, and
		// once for the revision, however often this step runs; an answer kept by an earlier ask is used whatever the
		// mode is now, and an answer that cannot be had is recorded under the lock as the rules' proposal with the
		// reason that stopped it.
		If $$$ISERR(##class(Contrast.AI.Proposal).AskOnce(row.workspaceId, row.generation, row.episodeId, row.evidenceRevision, bundle, row.correlationId, .aiAnswer, .stoppedBy)) Set aiAnswer = "", stoppedBy = ""
	}
	Set answer = "", workspaceId = row.workspaceId, sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Row(workspaceId, row.id, "propose", row.correlationId, .outcome, row.evidenceRevision, , issueUid)
		If outcome '= "" Set answer = "stop" Quit
		If row.aiRecordId '= "" {
			Set proposal = ##class(Contrast.AI.Proposal).Stored(workspaceId, row.aiRecordId)
		} Else {
			$$$ThrowOnError(##class(Contrast.AI.Proposal).Propose(workspaceId, row.generation, row.id, bundle, row.correlationId, .aiRecordId, .proposal, aiAnswer, stoppedBy))
			Set row.aiRecordId = aiRecordId
			// The row's options are those of the evidence its proposal is made on. A row raised from the input alone,
			// before any effect was computed, could not yet name the shipment whose receipt harms no order: it does now.
			$$$ThrowOnError(##class(Contrast.Evidence).Options(bundle, .legalOptions, .rulesPick, .rulesPickShipmentId))
			Set row.legalOptions = legalOptions, row.rulesPick = rulesPick, row.rulesPickShipmentId = rulesPickShipmentId
			$$$ThrowOnError(row.%Save())
		}
		Set answer = "go"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit ..Answer(sc, $Select(answer = "go": "recorded", 1: "final"), "propose", row)
}

/// The analysis text the process saves on the product's issue. Writes nothing: <code>{severity, urgency, rootCause,
/// impact, scenarios: [{letter, optionId, title, description, recommended}]}</code>, one scenario per legal option in
/// letter order, the proposal's first option recommended.
ClassMethod AnalysisText(issueUid As %String, Output analysis As %DynamicObject) As %String
{
	Set analysis = ""
	Set row = ##class(Contrast.Data.DecisionIssue).ProductIssueUidIdxOpen(issueUid)
	If '$IsObject(row) || ..IsFinal(row.state) Quit "stop"
	Set state = ..Load("Contrast.Data.ShortageState", row.workspaceId, row.episodeId)
	If '$IsObject(state) Quit "stop"
	Set severity = ..Severity(row.workspaceId, row.generation, row.episodeId)
	Set name = ..PartName(state.partId)
	Set dueNow = state.ordersOverdue + state.ordersToday
	Set analysis = {}
	Do analysis.%Set("severity", severity, "number"), analysis.%Set("urgency", severity, "number")
	Do analysis.%Set("rootCause", ..Capital(##class(Contrast.Evidence).ShortName(name))_" short: "_..BlockedWords(dueNow, state.ordersBlocked)_".")
	Do analysis.%Set("impact", state.ordersBlocked_" orders blocked; "_##class(Contrast.Evidence).Quantity(state.unitsShort, name)_" short.")
	Set proposal = $Select(row.aiRecordId '= "": ##class(Contrast.AI.Proposal).Stored(row.workspaceId, row.aiRecordId), 1: "")
	Set first = $Select($IsObject(proposal): proposal.ranking.%Get(0), 1: row.rulesPick)
	Set scenarios = []
	For i = 1:1:$Length(row.legalOptions, ",") {
		Set letter = $Piece(row.legalOptions, ",", i), optionId = ##class(Contrast.Evidence).OptionOfLetter(letter)
		If optionId = "" Continue
		Set scenario = {"letter": (letter), "optionId": (optionId)}
		Do scenario.%Set("title", ##class(Contrast.AI.Proposal).Label(optionId))
		Do scenario.%Set("description", ##class(Contrast.Evidence).Description(optionId))
		Do scenario.%Set("recommended", (optionId = first), "boolean")
		Do scenarios.%Push(scenario)
	}
	Do analysis.%Set("scenarios", scenarios)
	Quit "go"
}

/// Before the decision task is made: <code>go</code> only while the row is <code>analysing</code> and its evidence
/// revision current, with the task's <var>subject</var>, a sentence that names the part and what is asked, then the
/// key <code>&lt;workspaceId&gt;/&lt;decisionIssueId&gt;</code> in square brackets (<method>TaskSentence</method>),
/// <var>actions</var> the legal letters in table order (the answers the process takes as a choice; the task itself
/// offers none, since the decision is made on Contrast's page), and <var>message</var> in four lines: where the
/// decision is made, with the shortage's address on the page (<method>TaskAddress</method>); what the task shows;
/// the proposal's first sentence, which names the shipment it is about and its quantity; and last the line
/// <code>cid &lt;correlationId&gt;</code>, which a search finds. The proposal's other sentences are in the issue's
/// analysis and on the page, not in the task.
ClassMethod ReadyForTask(issueUid As %String, Output subject As %String, Output actions As %String, Output message As %String) As %String
{
	Set (subject, actions, message) = ""
	Set row = ..ByUid(issueUid, "task")
	If '$IsObject(row) Quit "stop"
	Set answer = "", workspaceId = row.workspaceId, sc = $$$OK
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Row(workspaceId, row.id, "task", row.correlationId, .outcome, row.evidenceRevision, "analysing", issueUid)
		If outcome '= "" Set answer = "stop" Quit
		Set subject = ##class(Contrast.Product.Workflow).Subject(..TaskSentence(workspaceId, row.episodeId), workspaceId_"/"_row.id), actions = row.legalOptions
		Set message = "Decide on Contrast's page: "_..TaskAddress(row.episodeId)
		Set message = message_$Char(10)_..#TASKWORDS
		Set proposal = $Select(row.aiRecordId '= "": ##class(Contrast.AI.Proposal).Stored(workspaceId, row.aiRecordId), 1: "")
		If $IsObject(proposal) && (proposal.rendered.%Size() > 0) {
			Set message = message_$Char(10)_proposal.rendered.%Get(0)
		}
		Set message = message_$Char(10)_"cid "_row.correlationId
		Set answer = "go"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit ..Answer(sc, $Select(answer = "go": "recorded", 1: "final"), "task", row)
}

/// What the decision task of shortage <var>episodeId</var> asks, as the product's worklist shows it:
/// <code>Candy canes short: decide what to do</code>, with the part's name as the product holds it, short and with
/// a capital; the part's id when the product holds no name, and <code>Shortage: decide what to do</code> when the
/// shortage is not found.
ClassMethod TaskSentence(workspaceId As %String, episodeId As %String) As %String
{
	Set episode = ##class(Contrast.Data.ShortageEpisode).KeyIdxOpen(workspaceId, episodeId, 0)
	If '$IsObject(episode) Quit "Shortage: decide what to do"
	Set name = ..PartName(episode.partId)
	Set name = $Select(name '= "": ##class(Contrast.Evidence).ShortName(name), 1: episode.partId)
	Quit $ZConvert($Extract(name), "U")_$Extract(name, 2, *)_" short: decide what to do"
}

/// Right after the process's call that created the decision task: <code>awaiting_decision</code>, the task's id
/// when a task with the row's subject is found (left empty otherwise, and taken from the task's answer when it comes,
/// <method>DecisionCompleted</method>), the analysis operation <code>succeeded</code>, and
/// <code>analysis_completed</code> audited. The process's call hands the task to the workflow's own item, which makes
/// it a moment later, so the task is looked for before the lock is taken, again and again for at most
/// <parameter>TASKWAIT</parameter> seconds.
ClassMethod TaskCreated(issueUid As %String) As %String
{
	Set row = ..ByUid(issueUid, "task_created")
	If '$IsObject(row) Quit "stop"
	Set subject = row.workspaceId_"/"_row.id, until = $ZHorolog + ..#TASKWAIT
	For {
		Set taskId = ..TaskId(subject)
		Quit:(taskId'="")||($ZHorolog>=until)
		Hang 0.25
	}
	Set sc = ..Awaiting(row, taskId, issueUid, .outcome)
	Quit ..Answer(sc, outcome, "task_created", row)
}

/// The analysis of the decision issue <var>row</var> is complete: <code>analysing</code> to
/// <code>awaiting_decision</code> with the decision task <var>taskId</var> ("" when none is known, or none exists for a
/// simulated row), the analysis operation <code>succeeded</code> with the proposal's source, and
/// <code>analysis_completed</code> audited, under the workspace's lock. <var>outcome</var>: <code>recorded</code>,
/// <code>already</code> when the row awaits its decision already, <code>busy</code> when the lock was not granted, or
/// as <method>Row</method> gives it, with <var>issueUid</var> "" for a row that holds no product issue.
ClassMethod Awaiting(row As Contrast.Data.DecisionIssue, taskId As %String, issueUid As %String, Output outcome As %String) As %Status [ Private ]
{
	Set workspaceId = row.workspaceId, sc = $$$OK, outcome = ""
	If '..Enter(workspaceId, .own, .entry) Set outcome = "busy" Quit $$$OK
	Try {
		Set row = ..Row(workspaceId, row.id, "task_created", row.correlationId, .outcome, , , issueUid)
		If outcome '= "" Quit
		If row.state = "awaiting_decision" Set outcome = "already" Quit
		If row.state '= "analysing" {
			Do ..Refused(row, "task_created", row.correlationId)
			Set outcome = "final"
			Quit
		}
		Set row.state = "awaiting_decision", row.workflowTaskId = taskId
		$$$ThrowOnError(row.%Save())
		Set record = $Select(row.aiRecordId '= "": ..Load("Contrast.Data.AiRecord", workspaceId, row.aiRecordId), 1: "")
		Set source = $Select($IsObject(record): record.source, 1: "rules")
		Set operationId = row.analysisOperationId
		If (operationId '= "") && '..Ended(workspaceId, operationId) {
			Set result = {"decisionIssueId": (row.id), "state": "awaiting_decision", "proposalSource": (source)}
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, row.generation, .operationId, "", "", "", "succeeded", row.correlationId, result))
		}
		Set detail = {"decisionIssueId": (row.id), "proposalSource": (source)}
		Do detail.%Set("workflowTaskId", row.workflowTaskId, $Select(row.workflowTaskId = "": "null", 1: "string"))
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, row.generation, "analysis_completed", "system", row.correlationId, "decision_issue", row.id, detail))
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit sc
}

/// The analysis of a simulated decision issue, which its raise hand-off runs in the worker where the product would run
/// it: no product issue exists, so nothing is asked of the product and the row never holds an id of the product's.
/// The steps are the analysis process's own, in its order: the row <code>analysing</code>
/// (<method>RecordAnalysing</method>), its evidence (<method>Evidence</method>), its proposal
/// (<method>Proposal</method>), then <code>awaiting_decision</code> with no decision task (<method>Awaiting</method>).
/// Each step is safe to run again, so an attempt cut short is taken up by the next. Answers as a raise does:
/// <code>raised</code> once the row awaits its decision; <code>done</code> for a row that is final or past its analysis,
/// or that a step has ended; <code>cancelled</code> when its generation ended; <code>not_yet</code> while the workspace
/// is busy; <code>failed</code>, with <var>message</var>, when a step could not be recorded, which the worker tries again.
ClassMethod Simulate(workspaceId As %String, decisionIssueId As %String, correlationId As %String, Output message As %String) As %String
{
	Set message = ""
	Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
	If '$IsObject(row) || 'row.simulated {
		Set message = "Decision issue "_decisionIssueId_" of workspace "_workspaceId_" is not a simulated issue."
		Quit "failed"
	}
	Set sc = ..RecordAnalysing(workspaceId, decisionIssueId, "", correlationId, .outcome)
	If $$$ISERR(sc) Set message = "The simulated analysis of "_decisionIssueId_" did not start: "_$Extract($System.Status.GetErrorText(sc), 1, 200) Quit "failed"
	If outcome = "busy" Quit "not_yet"
	If outcome = "ended" Quit "cancelled"
	If outcome = "final" Quit "done"
	Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
	If row.state '= "analysing" Quit "done"
	For step = "evidence", "proposal" {
		Set answer = $Select(step = "evidence": ..Evidence(row, row.evidenceRevision, "", .hash), 1: ..Proposal(row, "", .proposal))
		Quit:answer'="go"
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
	}
	If answer = "retry" Quit "not_yet"
	If answer '= "go" {
		// A step that stopped either ended the row (failed, replaced or cancelled) or left it analysing after a fault.
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
		If $IsObject(row) && (row.state = "analysing") {
			Set message = "The simulated analysis of "_decisionIssueId_" stopped at its "_step_" step."
			Quit "failed"
		}
		Quit "done"
	}
	Set sc = ..Awaiting(row, "", "", .outcome)
	If $$$ISERR(sc) Set message = "The simulated analysis of "_decisionIssueId_" was not completed: "_$Extract($System.Status.GetErrorText(sc), 1, 200) Quit "failed"
	Quit $Case(outcome, "recorded": "raised", "already": "raised", "busy": "not_yet", "ended": "cancelled", : "done")
}

/// The id of the open decision task whose subject is exactly <var>subject</var>, never the inspection task that may
/// share it; "" when none is found, or when the lookup fails, which is logged.
ClassMethod TaskId(subject As %String) As %String [ Private ]
{
	Try {
		Set id = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
	} Catch ex {
		Set id = ""
		Do ##class(Contrast.Log).Write("warn", "task_lookup", "the decision task was not looked up: "_$System.Status.GetOneErrorText(ex.AsStatus()))
	}
	Quit id
}

/// The address of shortage <var>episodeId</var> on Contrast's page, in the form the install's closing line gives the
/// page's address. On the Docker route the page is published by the web gateway at
/// <code>CONTRAST_BIND_ADDRESS</code> and <code>CONTRAST_WEB_PORT</code>:
/// <code>http://localhost:&lt;port&gt;/contrast/#/shortages/&lt;episodeId&gt;</code> while the bind address is a
/// loopback or every address, else that address in place of <code>localhost</code> (an IPv6 address in brackets,
/// given with or without them); a port setting that is not a port number gives the page's own default, 8080. On the package manager's route the page is served by the
/// instance's own web server, whose host and port only the reader knows, so the address is given as the closing line
/// gives it there: <code>/contrast/index.html#/shortages/&lt;episodeId&gt; at this instance's Management Portal
/// address</code>.
ClassMethod PageAddress(episodeId As %String) As %String
{
	Set view = "#/shortages/"_episodeId
	If $Get(^Contrast.Config("route")) '= "docker" Quit "/contrast/index.html"_view_" at this instance's Management Portal address"
	Set port = "", bind = ""
	Try {
		Set port = ##class(Contrast.Setup).Setting("CONTRAST_WEB_PORT")
		Set bind = ##class(Contrast.Setup).Setting("CONTRAST_BIND_ADDRESS")
	} Catch ex {
	}
	If port '? 1.5N Set port = 8080
	Set host = $ZStrip(bind, "<>W")
	// An IPv6 address may be given in brackets, as in an address; the rule reads it without them.
	If ($Extract(host) = "[") && ($Extract(host, *) = "]") Set host = $Extract(host, 2, *-1)
	If (host = "") || (host = "0.0.0.0") || (host = "::") || (host = "::1") || (host = "localhost") || ($Piece(host, ".") = "127") {
		Set host = "localhost"
	} ElseIf host [ ":" {
		Set host = "["_host_"]"
	}
	Quit "http://"_host_":"_port_"/contrast/"_view
}

/// The address of shortage <var>episodeId</var> as a task's message gives it. On the public demo
/// (<code>CONTRAST_DEMO</code> 1) the instance is published at an address inside the demo's host, which no visitor can
/// reach and none should read, so the message gives the page's path, <code>/contrast/#/shortages/&lt;episodeId&gt;</code>,
/// which is the shortage's address under the demo's own address. Otherwise the page's address
/// (<method>PageAddress</method>), as the install's closing line gives it.
ClassMethod TaskAddress(episodeId As %String) As %String
{
	Set demo = 0
	Try {
		Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	} Catch ex {
	}
	If demo Quit "/contrast/#/shortages/"_episodeId
	Quit ..PageAddress(episodeId)
}

/// The process has the task's answer. A choice recorded on our page is confirmed (through
/// <method>RecordDecided</method>, the issue closed by the workflow with <var>action</var>). A task answered in the
/// product's worklist, with no recorded choice, is recorded as that choice when the row still awaits it; otherwise
/// nothing is recorded and the callback answers <code>stop</code>. <var>taskId</var>, when the process gives it, is the
/// id of the task that was answered: a row that does not know its task yet takes it, and an answer of a task that is
/// not the row's own is refused as late work.
ClassMethod DecisionCompleted(issueUid As %String, action As %String, taskId As %String = "") As %String
{
	Set row = ..ByUid(issueUid, "decision")
	If '$IsObject(row) Quit "stop"
	If row.selectedOption '= "" {
		Set sc = ..RecordDecided(row.workspaceId, row.id, "closed", "bpl", action, row.correlationId, .outcome, issueUid)
		Quit ..Answer(sc, outcome, "decision", row)
	}
	Set workspaceId = row.workspaceId, sc = $$$OK, outcome = ""
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Row(workspaceId, row.id, "decision", row.correlationId, .outcome, , , issueUid)
		If outcome '= "" Quit
		If (taskId '= "") && (row.workflowTaskId '= "") && (row.workflowTaskId '= taskId) {
			Do ..Refused(row, "decision", row.correlationId)
			Set outcome = "final"
			Quit
		}
		If (taskId '= "") && (row.workflowTaskId = "") {
			Set row.workflowTaskId = taskId
			$$$ThrowOnError(row.%Save())
		}
		Set optionId = ##class(Contrast.Evidence).OptionOfLetter(action), decided = 0
		If (row.state = "awaiting_decision") && (optionId '= "") {
			Set one = ..Decide(workspaceId, row.generation, row.episodeId, row.id, row.evidenceRevision, optionId, "", "product", "product_worklist", row.correlationId, .operation)
			// A refusal writes nothing; a fault of ours rolls the whole callback back.
			If $$$ISERR(one) && (##class(Contrast.Engine).ErrorCode(one) = "server_error") $$$ThrowStatus(one)
			Set decided = $$$ISOK(one)
		}
		If 'decided {
			Do ..Refused(row, "decision", row.correlationId)
			Set outcome = "final"
			Quit
		}
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit ..Answer(sc, outcome, "decision", row)
}

/// The process reports a failure, and the row is failed, under the workspace's lock. A row still awaiting its
/// decision with no choice recorded was answered in the product's worklist, an answer that is not the decision (the
/// worklist's own answer to a task with no actions, or a letter whose action the product refused): its failure's
/// cause is <code>worklist</code>, read with the sentence that says where a decision is made. Any other row's cause is
/// <code>reported</code>. A row deciding with a choice made on the page is not failed here: the hand-off that sends
/// the choice reads the product's issue and settles it, so the callback writes nothing and answers <code>stop</code>.
/// Only words of ours reach the log.
ClassMethod AnalysisFailed(issueUid As %String, message As %String) As %String
{
	Set row = ..ByUid(issueUid, "failed")
	If '$IsObject(row) Quit "stop"
	Set workspaceId = row.workspaceId, sc = $$$OK, outcome = ""
	If '..Enter(workspaceId, .own, .entry) Quit "retry"
	Try {
		Set row = ..Row(workspaceId, row.id, "failed", row.correlationId, .outcome, , , issueUid)
		If outcome '= "" Quit
		If row.state = "failed" Set outcome = "already" Quit
		If (row.state = "deciding") && (row.choiceSource = "panel") {
			Do ##class(Contrast.Log).Write("info", "analysis_failed", "the product's status call for the page's choice on "_row.id_" failed; the hand-off that sends the choice reads the issue and settles it", row.correlationId, workspaceId, row.generation)
			Set outcome = "final"
			Quit
		}
		Set worklist = (row.state = "awaiting_decision") && (row.selectedOption = "")
		Do ##class(Contrast.Log).Write("error", "analysis_failed", $Select(worklist: "the decision task of "_row.id_" was answered in the product's worklist, not on the page", 1: "the analysis of "_row.id_" reported a failure"), row.correlationId, workspaceId, row.generation)
		Do ..Fail(row, message, row.correlationId, $Select(worklist: "worklist", 1: "reported"))
		Set outcome = "recorded"
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Do ..Leave(workspaceId, own, entry, sc)
	Quit ..Answer(sc, outcome, "failed", row)
}

/// The row of a product issue uid; for no row of ours, one warning and "".
ClassMethod ByUid(issueUid As %String, kind As %String) As Contrast.Data.DecisionIssue [ Private ]
{
	Set row = $Select(issueUid = "": "", 1: ##class(Contrast.Data.DecisionIssue).ProductIssueUidIdxOpen(issueUid))
	If '$IsObject(row) Do ##class(Contrast.Log).Write("warn", "unknown_issue", "a "_kind_" callback named an issue of no decision issue of ours")
	Quit row
}

/// A callback's answer from a status and an outcome: <code>go</code>, <code>stop</code> or <code>retry</code>. A fault
/// of ours is logged and answers <code>stop</code>.
ClassMethod Answer(sc As %Status, outcome As %String, kind As %String, row As Contrast.Data.DecisionIssue) As %String [ Private ]
{
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "callback_failed", "the "_kind_" callback of "_row.id_" failed: "_$Extract($System.Status.GetErrorText(sc), 1, 200), row.correlationId, row.workspaceId, row.generation)
		Quit "stop"
	}
	Quit $Case(outcome, "recorded": "go", "already": "go", "busy": "retry", : "stop")
}

/// The answer of a callback whose bundle could not be built: <code>retry</code> while the workspace is busy; otherwise
/// the analysis is failed and the callback answers <code>stop</code>.
ClassMethod Unbuilt(sc As %Status, row As Contrast.Data.DecisionIssue, kind As %String) As %String [ Private ]
{
	Set code = ##class(Contrast.Engine).ErrorCode(sc)
	If code = "workspace_busy" Quit "retry"
	// A generation that ended is refused as late work by the transition itself.
	If code '= "generation_ended" Do ##class(Contrast.Log).Write("error", "evidence_not_built", "the evidence of "_row.id_" was not built for the "_kind_" callback: "_code, row.correlationId, row.workspaceId, row.generation)
	Set one = ..RecordFailed(row.workspaceId, row.id, "", row.correlationId, .outcome, "evidence", row.productIssueUid)
	Quit "stop"
}

/// The retry of a failed shortage decision issue, under the caller's lock and inside its transaction. The row goes back
/// to the step <var>how</var> names, with a fresh operation whose id is returned in <var>operationId</var>:
/// <ul>
/// <li><code>raise</code>: <code>raising</code> through the issue API, on the uid it already has on that route or else
/// the stable one, with one raise hand-off, which finds an issue an earlier attempt created and creates it otherwise;</li>
/// <li><code>replace</code>: the same, but a row of the issue API's route gets a uid of its own for this attempt
/// (<method>IssueUid</method> with the new operation's id), so whatever is still running for the old issue names an
/// issue no row holds and moves nothing; the old issue is closed by a hand-off when <var>closeOld</var> is 1;</li>
/// <li><code>analyse</code>: <code>raising</code> with the same issue; the caller then asks the product for one new
/// analysis, and the analysis deadline runs from the new operation;</li>
/// <li><code>task</code>: <code>awaiting_decision</code> with the product's open decision task <var>taskId</var>, the
/// operation <code>succeeded</code> at once, and <code>analysis_completed</code> audited;</li>
/// <li><code>deciding</code>: the choice the row holds is sent again to the open task <var>taskId</var>: the row
/// <code>deciding</code>, a decision operation and one <code>decision_complete</code>.</li>
/// </ul>
/// A simulated row (no product issue) is raised again with no uid in the first two, so its raise hand-off runs the
/// simulated analysis again and nothing later asks the product about it.
/// In the first three a raise hand-off of the row that still waits is cancelled, so the attempt left behind cannot
/// fail this one when its window ends. Every case but <code>task</code> and <code>deciding</code> audits
/// <code>decision_issue_raised</code> with <code>retry</code> naming the case. Only a <code>failed</code> row is reopened; any other is a
/// <code>server_error</code>, since the caller checks the state first.
ClassMethod Reopen(workspaceId As %String, decisionIssueId As %String, how As %String, taskId As %String, closeOld As %Boolean, correlationId As %String, Output operationId As %String) As %Status
{
	Set operationId = "", sc = ..UnderLock(workspaceId)
	If $$$ISERR(sc) Quit sc
	Try {
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
		If '$IsObject(row) || (row.state '= "failed") || '$ListFind($ListBuild("raise", "replace", "analyse", "task", "deciding"), how) {
			$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "decision issue "_decisionIssueId_" is not reopened by "_how))
		}
		Set generation = row.generation, oldUid = row.productIssueUid
		If how = "deciding" {
			Set row.state = "deciding", row.workflowTaskId = taskId
			$$$ThrowOnError(row.%Save())
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "decision_complete", "decision_issue", row.id, {}, correlationId)
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "decision", "decision_issue", row.id, "pending", correlationId))
			Quit
		}
		If how = "task" {
			Set record = $Select(row.aiRecordId '= "": ..Load("Contrast.Data.AiRecord", workspaceId, row.aiRecordId), 1: "")
			Set source = $Select($IsObject(record): record.source, 1: "rules")
			Set result = {"decisionIssueId": (row.id), "state": "awaiting_decision", "proposalSource": (source)}
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "analysis", "decision_issue", row.id, "succeeded", correlationId, result))
			Set row.state = "awaiting_decision", row.workflowTaskId = taskId, row.analysisOperationId = operationId
			$$$ThrowOnError(row.%Save())
			Set detail = {"decisionIssueId": (row.id), "proposalSource": (source), "retry": "task", "operationId": (operationId)}
			Do detail.%Set("workflowTaskId", taskId, $Select(taskId = "": "null", 1: "string"))
			$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "analysis_completed", "system", correlationId, "decision_issue", row.id, detail))
			Quit
		}
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "analysis", "decision_issue", row.id, "pending", correlationId))
		Set row.state = "raising", row.analysisOperationId = operationId
		// A raise hand-off of the attempt left behind that still waits would fail this attempt when its own window ends.
		Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'cancelled' WHERE workspaceId = ? AND kind = 'decision_issue_raise' AND objectType = 'decision_issue' AND objectId = ? AND state = 'queued'", workspaceId, row.id)
		If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
		If how '= "analyse" {
			If row.simulated {
				// A simulated issue has no product issue: its raise hand-off runs the simulated analysis again, so the
				// row keeps no uid and nothing later reads, retries or cleans up an issue in the product for it.
				Set uid = ""
			} ElseIf (how = "replace") && (row.route = "api") {
				Set uid = ..IssueUid(workspaceId, row.id, operationId)
			} Else {
				Set uid = $Select((row.route = "api") && (oldUid '= ""): oldUid, 1: ..IssueUid(workspaceId, row.id))
			}
			Set row.route = "api", row.productIssueUid = uid, row.productStatus = "", row.workflowTaskId = "", row.linkedAt = ""
		}
		$$$ThrowOnError(row.%Save())
		If closeOld && (oldUid '= "") && (oldUid '= row.productIssueUid) {
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "decision_task_cancel", "product_issue", oldUid, {"note": "Contrast: replaced by a new attempt"}, correlationId)
		}
		If how '= "analyse" {
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "decision_issue_raise", "decision_issue", row.id, {}, correlationId)
		}
		Set detail = {"decisionIssueId": (row.id)}
		Do detail.%Set("issueUid", row.productIssueUid, $Select(row.productIssueUid = "": "null", 1: "string"))
		Do detail.%Set("route", "api"), detail.%Set("retry", how)
		If oldUid '= row.productIssueUid Do detail.%Set("oldIssueUid", oldUid, $Select(oldUid = "": "null", 1: "string"))
		If row.simulated Do detail.%Set("simulated", 1, "boolean")
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "decision_issue_raised", "system", correlationId, "decision_issue", row.id, detail))
	} Catch ex {
		Set sc = ex.AsStatus(), operationId = ""
	}
	Quit sc
}

// ---- The decision, the analyse route and the read model ----

/// The decision event, under the caller's lock and inside its transaction. Refused in this order: an episode of another
/// workspace (<code>not_found</code>) or generation (<code>generation_ended</code>); an evidence revision that is not
/// the episode's current one (<code>stale_evidence</code> with <code>currentEvidenceRevision</code>); a decision issue
/// that is not the episode's current one and <code>awaiting_decision</code> (<code>already_decided</code> when it is
/// <code>deciding</code> or <code>decided</code>; <code>stale_evidence</code> when <code>superseded</code>;
/// <code>invalid_state</code> with its <code>state</code> otherwise); an option outside its legal options.
/// Then, once: the choice on the row and state <code>deciding</code>; the episode
/// <code>action_outstanding</code>; the workspace revision plus 1; <code>decision_recorded</code> audited;
/// <code>decision_complete</code> queued; and an operation of kind <code>decision</code>, returned as the API's
/// <code>Operation</code>. A simulated issue has no product issue to tell, so it skips <code>deciding</code>: the row
/// goes <code>decided</code> at once, nothing is queued, and the operation has <code>succeeded</code>. A refusal is an
/// error status carrying the API's error code and writes nothing.
ClassMethod Decide(workspaceId As %String, generation As %Integer, episodeId As %String, decisionIssueId As %String, evidenceRevision As %Integer, optionId As %String, comment As %String, actor As %String, choiceSource As %String, correlationId As %String, Output operation As %DynamicObject) As %Status
{
	Set operation = "", sc = $$$OK
	Set sc = ..UnderLock(workspaceId)
	If $$$ISERR(sc) Quit sc
	Try {
		// The checks in their order: the episode and its generation, the evidence revision named, the decision issue's
		// state, then the option.
		Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
		If '$IsObject(workspace) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no workspace "_workspaceId))
		If workspace.generation '= generation $$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+workspace.generation)}, "the workspace is in another generation"))
		Set episode = ..Load("Contrast.Data.ShortageEpisode", workspaceId, episodeId)
		If '$IsObject(episode) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no shortage "_episodeId))
		If episode.generation '= generation $$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+workspace.generation)}, episodeId_" is of an earlier generation"))
		Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
		If '$IsObject(row) || (row.episodeId '= episode.id) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no decision issue "_decisionIssueId_" of "_episodeId))
		If row.generation '= generation $$$ThrowStatus(##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": (+workspace.generation)}, decisionIssueId_" is of an earlier generation"))
		If +evidenceRevision '= episode.evidenceRevision {
			$$$ThrowStatus(##class(Contrast.Engine).Error("stale_evidence", {"currentEvidenceRevision": (episode.evidenceRevision)}, "evidence revision "_evidenceRevision_" is not the current one"))
		}
		If (row.state = "deciding") || (row.state = "decided") $$$ThrowStatus(##class(Contrast.Engine).Error("already_decided", , decisionIssueId_" is "_row.state))
		If (row.state = "superseded") || (row.evidenceRevision '= episode.evidenceRevision) {
			$$$ThrowStatus(##class(Contrast.Engine).Error("stale_evidence", {"currentEvidenceRevision": (episode.evidenceRevision)}, decisionIssueId_" is not for the current evidence"))
		}
		If (row.state '= "awaiting_decision") || (episode.state '= "decision_required") {
			$$$ThrowStatus(##class(Contrast.Engine).Error("invalid_state", {"state": (row.state)}, decisionIssueId_" is "_row.state))
		}
		Set letter = ##class(Contrast.Evidence).Letter(optionId)
		If (letter = "") || '((","_row.legalOptions_",") [ (","_letter_",")) $$$ThrowStatus(##class(Contrast.Engine).Error("option_not_legal", , optionId_" is not a legal option of "_decisionIssueId))

		Set now = ..Now()
		Set row.selectedOption = optionId, row.comment = $Extract(comment, 1, 500), row.decidedBy = actor
		Set row.choiceSource = choiceSource, row.decidedAt = now, row.state = "deciding"
		// A simulated issue has no product issue to tell: the choice ends it, with no deciding step between.
		If row.simulated Set row.state = "decided", row.closedAt = now
		$$$ThrowOnError(row.%Save())
		Set episode.state = "action_outstanding", episode.lastOption = optionId, episode.decidedAt = now
		Set episode.lastShipmentId = ##class(Contrast.Evidence).RowShipment(row, optionId)
		Set episode.lastDecisionIssueId = row.id
		$$$ThrowOnError(episode.%Save())
		Set state = ..Load("Contrast.Data.ShortageState", workspaceId, episode.id)
		If $IsObject(state) {
			Set state.state = episode.state, state.decisionRequired = 0, state.updatedAt = now
			$$$ThrowOnError(state.%Save())
		}
		&sql(UPDATE Contrast_Data.Workspace SET revision = revision + 1, decisionsTotal = decisionsTotal + 1 WHERE id = :workspaceId)
		If (SQLCODE '= 0) || (%ROWCOUNT '= 1) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the workspace revision was not moved: SQLCODE "_SQLCODE))
		Set detail = {"decisionIssueId": (row.id), "optionId": (optionId), "evidenceRevision": (row.evidenceRevision), "choiceSource": (choiceSource)}
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "decision_recorded", actor, correlationId, "decision_issue", row.id, detail))
		Set operationId = ""
		If row.simulated {
			Set result = {"decisionIssueId": (row.id), "state": "decided"}
			Do result.%Set("actionOutstanding", ..Outstanding(workspaceId, row.episodeId))
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "decision", "decision_issue", row.id, "succeeded", correlationId, result))
		} Else {
			Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "decision_complete", "decision_issue", row.id, {}, correlationId)
			$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(workspaceId, generation, .operationId, "decision", "decision_issue", row.id, "pending", correlationId))
		}
		Set operation = ..OperationView(workspaceId, operationId)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The analyse route's work, under the caller's lock and inside its transaction: <code>not_found</code> for an
/// episode of another generation or none; <code>invalid_state</code> with the episode's state for an episode that
/// wants no decision; the operation of the decision issue for the current evidence revision when it exists, so calls
/// made at once join one operation and none is counted. Otherwise, in any workspace but the base one, whose shortage
/// step raised its rows at publication: the visitors' limits are taken first, before any write
/// (<method>Contrast.Workspace:Quota</method>: <code>issues</code>, <code>open_issues</code>, <code>daily_issues</code>
/// and <code>analyses</code>, the two counters every visitor shares locked for their counting only, so analyses asked
/// at one moment do not wait for one another; only <code>analyses</code> for a simulated issue,
/// since no product issue exists), then the episode's decision issue is raised through the issue API
/// (<method>Raise</method>), simulated where the profile simulates a visitor's issues
/// (<code>CONTRAST_VISITOR_ISSUES=simulated</code>), and <code>decision_issue_raised</code> is audited. A limit reached
/// is refused with <code>quota_exceeded</code> and writes nothing. The base workspace with no row is a fault
/// (<code>server_error</code>), never a raise. With <var>input</var>, the plan's input of the workspace's current plan,
/// the options are read from that input alone and no bundle is built (<method>RaiseAhead</method>, which asks while the
/// workspace is made or reset); the product's analysis sets them from the evidence all the same.
ClassMethod Analyse(workspaceId As %String, generation As %Integer, episodeId As %String, correlationId As %String, Output operation As %DynamicObject, input As %String = "") As %Status
{
	Set operation = "", sc = $$$OK
	Set sc = ..UnderLock(workspaceId)
	If $$$ISERR(sc) Quit sc
	Try {
		Set episode = ..Load("Contrast.Data.ShortageEpisode", workspaceId, episodeId)
		If '$IsObject(episode) || (episode.generation '= generation) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no shortage "_episodeId))
		If episode.state '= "decision_required" $$$ThrowStatus(##class(Contrast.Engine).Error("invalid_state", {"state": (episode.state)}, episodeId_" is "_episode.state))
		Set row = ##class(Contrast.Data.DecisionIssue).WsGenEpisodeIdEvidenceRevisionSubjectKindIdxOpen(workspaceId, generation, episode.id, episode.evidenceRevision, "shortage")
		If '$IsObject(row) {
			Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
			If '$IsObject(workspace) || (workspace.kind = "base") {
				Do ##class(Contrast.Log).Write("error", "server_error", "the base workspace has no decision issue for "_episodeId_" at its current evidence", correlationId, workspaceId, generation)
				$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the base workspace has no decision issue for "_episodeId_" at its current evidence"))
			}
			Set simulated = (workspace.kind = "visitor") && (##class(Contrast.Setup).Setting("CONTRAST_VISITOR_ISSUES") = "simulated")
			// The limits before any write, read under this transaction's locks: a replay never reaches here, a join
			// above is not counted, and a refusal or a fault after gives every count back with the rollback.
			Set ws = {"workspaceId": (workspaceId), "kind": (workspace.kind)}
			Set utcDate = $ZDate($ZTimeStamp, 3)
			If simulated {
				$$$ThrowOnError(##class(Contrast.Workspace).Quota(ws, "analyses", utcDate))
			} Else {
				$$$ThrowOnError(##class(Contrast.Workspace).Quota(ws, "issues", utcDate))
				$$$ThrowOnError(##class(Contrast.Workspace).Quota(ws, "open_issues", utcDate))
				$$$ThrowOnError(##class(Contrast.Workspace).Quota(ws, "daily_issues", utcDate))
				$$$ThrowOnError(##class(Contrast.Workspace).Quota(ws, "analyses", utcDate))
			}
			// The workspace object read above is never saved: the limits may have set its counters since.
			Do ..Raise(workspace, episode, correlationId, ..Now(), input, (input '= ""), simulated)
			// The row is written: it counts among the open issues itself from here on.
			If 'simulated Do ##class(Contrast.Workspace).OpenIssueWritten()
			Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, episode.lastDecisionIssueId)
			If '$IsObject(row) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "no decision issue was raised for "_episodeId))
			Set detail = {"decisionIssueId": (row.id), "route": (row.route)}
			Do detail.%Set("simulated", ''row.simulated, "boolean")
			Do detail.%Set("issueUid", row.productIssueUid, $Select(row.productIssueUid = "": "null", 1: "string"))
			$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "decision_issue_raised", "system", correlationId, "decision_issue", row.id, detail))
		}
		Set operation = ..OperationView(workspaceId, row.analysisOperationId)
		If '$IsObject(operation) $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "no operation for "_row.id))
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Starts the analysis of a visitor's workspace while it is made or reset, before its answer is sent, so the board's
/// first read finds each shortage that wants a decision already being analysed, as the base workspace's is. It acts only
/// on the demo (<code>CONTRAST_DEMO=1</code>) with <code>CONTRAST_MAX_ANALYSES_AHEAD</code> 1 or more
/// (<method>AheadBound</method>), for a visitor's workspace, under the workspace's lock and inside the caller's open
/// transaction; anywhere else it does nothing. Room is kept for the analyses asked on the page
/// (<method>AheadRoom</method>); without room nothing is written. Otherwise each shortage of generation
/// <var>generation</var> in <code>decision_required</code> with no decision issue at its evidence revision goes through
/// <method>Analyse</method> with the plan's input <var>input</var>: the same limits, in the same order, and the same
/// raise and audit. Its writes are a level of their own inside the caller's transaction: a limit reached or a fault rolls
/// back that level alone, so the workspace is made or reset as it would be without it. Nothing here calls the product:
/// the raise hand-off is delivered once the caller has committed.
/// <p>The outcome is kept for the checks under <code>^IRIS.Temp.ContrastAnalysisAhead($Namespace, workspaceId,
/// generation)</code> as <code>$ListBuild(outcome, detail, milliseconds)</code>, outside every transaction:
/// <code>raised</code> (the decision issues' ids, comma separated), <code>none</code> (no shortage wants a decision),
/// <code>no_room</code> (what holds the room), <code>refused</code> (the limit reached) or <code>failed</code> (the
/// error's text). Each outcome but <code>raised</code> and <code>none</code> writes one log line, code
/// <code>analysis_ahead</code>. It never throws, and leaves <code>$TLevel</code> as it found it.</p>
ClassMethod RaiseAhead(workspaceId As %String, generation As %Integer, input As %String, correlationId As %String)
{
	Set entry = $TLevel, started = $ZHorolog, mark = $Name(^IRIS.Temp.ContrastAnalysisAhead($Namespace, workspaceId, generation))
	Set said = "no analysis was started ahead for workspace "_workspaceId_": "
	Try {
		If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" Quit
		Set bound = ..AheadBound()
		If bound < 1 Quit
		If (entry = 0) || ($Get(^||Contrast.Request("locked")) '= workspaceId) Quit
		Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
		If '$IsObject(workspace) || (workspace.kind '= "visitor") Quit
		Kill @mark
		If '..AheadRoom(workspaceId, bound, .why) {
			Set @mark = $ListBuild("no_room", why, ..Millis(started))
			Do ##class(Contrast.Log).Write("info", "analysis_ahead", said_why, correlationId, workspaceId, generation)
			Quit
		}
		// The shortages that want a decision and have no issue at their evidence yet, in part id order.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, evidenceRevision FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state = 'decision_required' ORDER BY partId", workspaceId, generation)
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the shortages were not read: SQLCODE "_rs.%SQLCODE))
		Set episodes = ""
		While rs.%Next() {
			If '##class(Contrast.Data.DecisionIssue).WsGenEpisodeIdEvidenceRevisionSubjectKindIdxExists(workspaceId, generation, rs.%GetData(1), rs.%GetData(2), "shortage") Set episodes = episodes_$ListBuild(rs.%GetData(1))
		}
		If episodes = "" {
			Set @mark = $ListBuild("none", "", ..Millis(started))
			Quit
		}
		Set raised = "", sc = $$$OK
		TStart
		Try {
			Set p = 0
			While $ListNext(episodes, p, episodeId) {
				Set sc = ..Analyse(workspaceId, generation, episodeId, correlationId, .operation, input)
				Quit:$$$ISERR(sc)
				Set raised = raised_$Select(raised = "": "", 1: ",")_..Load("Contrast.Data.ShortageEpisode", workspaceId, episodeId).lastDecisionIssueId
			}
		} Catch inner {
			Set sc = inner.AsStatus()
		}
		If $$$ISOK(sc) {
			TCommit
			Set @mark = $ListBuild("raised", raised, ..Millis(started))
			Quit
		}
		// A limit reached or a fault: this level's writes go, and the caller's stay as they were.
		While $TLevel > (entry + 1) { TRollback 1 }
		If $TLevel > entry TRollback 1
		If ##class(Contrast.Engine).ErrorCode(sc, .details) = "quota_exceeded" {
			Set limit = $Select($IsObject(details): details.limit, 1: "")
			Set @mark = $ListBuild("refused", limit, ..Millis(started))
			Do ##class(Contrast.Log).Write("info", "analysis_ahead", said_"limit "_limit_" reached", correlationId, workspaceId, generation)
		} Else {
			Set text = $Extract($System.Status.GetErrorText(sc), 1, 200)
			Set @mark = $ListBuild("failed", text, ..Millis(started))
			Do ##class(Contrast.Log).Write("warn", "analysis_ahead", said_text, correlationId, workspaceId, generation)
		}
	} Catch ex {
		While $TLevel > entry { TRollback 1 }
		Set text = $Extract(ex.DisplayString(), 1, 200)
		Set @mark = $ListBuild("failed", text, ..Millis(started))
		Do ##class(Contrast.Log).Write("warn", "analysis_ahead", said_text, correlationId, workspaceId, generation)
	}
}

/// <code>CONTRAST_MAX_ANALYSES_AHEAD</code> as a whole number: how many visitors' analyses may be under way for a
/// workspace's creation or reset to start one more (<method>RaiseAhead</method>). Anything but a whole number counts as 0,
/// which starts none.
ClassMethod AheadBound() As %Integer
{
	Set value = ##class(Contrast.Setup).Setting("CONTRAST_MAX_ANALYSES_AHEAD")
	Quit $Select($Match(value, "\d{1,9}"): +value, 1: 0)
}

/// Whether <method>RaiseAhead</method> has room to start an analysis for workspace <var>workspaceId</var>, read without
/// a lock: fewer than <var>bound</var> visitors' decision issues are <code>raising</code> or <code>analysing</code> (in
/// their workspaces' current generations, not simulated), so the product's queue stays short; fewer than half of
/// <code>open_issues</code> and of the day's <code>daily_issues</code> are taken; and the visitor's address holds fewer
/// than half of its own share of each (<method>Contrast.Workspace:AddressShare</method>). The other half of every pool
/// is kept for the analyses visitors ask for on the page. <var>why</var> says what holds the room, in the log's words.
ClassMethod AheadRoom(workspaceId As %String, bound As %Integer, Output why As %String) As %Boolean [ Private ]
{
	Set why = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.DecisionIssue d, Contrast_Data.Workspace w WHERE w.kind = 'visitor' AND d.workspaceId = w.id AND d.generation = w.generation AND d.simulated = 0 AND d.state IN ('raising', 'analysing')")
	Set busy = $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
	If busy >= bound {
		Set why = busy_" visitors' analyses are under way, the most CONTRAST_MAX_ANALYSES_AHEAD allows"
		Quit 0
	}
	Set utcDate = $ZDate($ZTimeStamp, 3)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT v.sourceHash FROM Contrast_Data.Visitor v, Contrast_Data.Workspace w WHERE w.id = ? AND v.visitorId = w.visitorId", workspaceId)
	Set address = $Select(rs.%Next(): rs.%GetData(1), 1: "")
	For limit = "open_issues", "daily_issues" {
		Set value = +##class(Contrast.Setup).Setting($Select(limit = "open_issues": "CONTRAST_MAX_OPEN_VISITOR_ISSUES", 1: "CONTRAST_MAX_VISITOR_ISSUES_PER_DAY"))
		Set words = $Select(limit = "open_issues": "open issues", 1: "of today's issues")
		Set count = ##class(Contrast.Workspace).SharedCount(limit, utcDate)
		If count >= (value \ 2) {
			Set why = count_" of "_value_" "_words_" are taken, half are kept for analyses asked on the page"
			Quit
		}
		Continue:address=""
		Set share = ##class(Contrast.Workspace).AddressShare(value)
		Set count = ##class(Contrast.Workspace).SharedCount(limit, utcDate, address)
		If count >= (share \ 2) {
			Set why = "its address holds "_count_" of its share of "_share_" "_words_", half are kept for analyses asked on the page"
			Quit
		}
	}
	Quit (why = "")
}

/// The whole milliseconds since <var>started</var>, a <code>$ZHorolog</code> of today or, past midnight, of yesterday.
ClassMethod Millis(started As %Numeric) As %Integer [ Private ]
{
	Set ms = (($ZHorolog - started) * 1000) \ 1
	Quit $Select(ms < 0: ms + 86400000, 1: ms)
}

/// The API's <code>Shortage</code> of one episode, and with <var>withEvidence</var> 1 its <code>evidence</code>, each
/// option of its decision issue that names a shipment then carrying that shipment's effect;
/// <code>not_found</code> for an episode of another workspace or generation. Writes nothing but the engine's effect
/// cache.
ClassMethod Read(workspaceId As %String, generation As %Integer, episodeId As %String, withEvidence As %Boolean, Output shortage As %DynamicObject, Output evidence As %DynamicObject) As %Status
{
	Set (shortage, evidence) = "", sc = $$$OK
	Try {
		Set episode = ..Load("Contrast.Data.ShortageEpisode", workspaceId, episodeId)
		If '$IsObject(episode) || (episode.generation '= generation) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no shortage "_episodeId))
		Set shortage = ..View(episode)
		If withEvidence {
			$$$ThrowOnError(##class(Contrast.Evidence).View(workspaceId, generation, episodeId, .evidence, .bundleOptions))
			If $IsObject(shortage.decisionIssue) {
				// Until the proposal is recorded the row holds the pick's shipment alone: the other option that asks about a
				// shipment takes its own from the same evidence. Each option that names a shipment then says what
				// receiving it would change.
				Do ##class(Contrast.Evidence).NameFromEvidence(shortage.decisionIssue.options, bundleOptions)
				Do ##class(Contrast.Evidence).OptionEffects(shortage.decisionIssue.options, evidence.inbound)
			}
		}
	} Catch ex {
		Set sc = ex.AsStatus(), (shortage, evidence) = ""
	}
	Quit sc
}

/// The shortage list's page: the episodes of the workspace generation (of <var>state</var> when given) in part id order
/// after <var>afterPartId</var>, at most <var>limit</var> parts' worth; <var>nextPartId</var> is "" on the last page
/// and <var>total</var> counts every matching episode.
ClassMethod List(workspaceId As %String, generation As %Integer, state As %String, limit As %Integer, afterPartId As %String, Output items As %DynamicArray, Output nextPartId As %String, Output total As %Integer) As %Status
{
	Set items = [], nextPartId = "", total = 0, sc = $$$OK
	Try {
		Set where = " FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ?"_$Select(state '= "": " AND state = ?", 1: "")
		Set rs = $Select(state '= "": ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*)"_where, workspaceId, generation, state), 1: ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*)"_where, workspaceId, generation))
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the shortages were not counted: SQLCODE "_rs.%SQLCODE))
		Set total = $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
		// The cursor's part id is a string ("" for the first page), never read as SQL's null.
		Set sql = "SELECT id, partId"_where_" AND %EXACT(partId) > %EXACT(?) ORDER BY partId, id"
		Set after = $Select(afterPartId = "": " ", 1: afterPartId)
		Set rs = $Select(state '= "": ##class(%SQL.Statement).%ExecDirect(, sql, workspaceId, generation, state, after), 1: ##class(%SQL.Statement).%ExecDirect(, sql, workspaceId, generation, after))
		If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "the shortages were not read: SQLCODE "_rs.%SQLCODE))
		Set last = "", limit = $Select(+limit > 0: +limit, 1: 50)
		While rs.%Next() {
			Set partId = rs.%GetData(2)
			// A part's episodes stay on one page.
			If (items.%Size() >= limit) && (partId '= last) Set nextPartId = last Quit
			Set episode = ..Load("Contrast.Data.ShortageEpisode", workspaceId, rs.%GetData(1))
			Do items.%Push(..View(episode))
			Set last = partId
		}
	} Catch ex {
		Set sc = ex.AsStatus(), items = [], nextPartId = "", total = 0
	}
	Quit sc
}

/// The API's <code>Shortage</code> of an episode row.
ClassMethod View(episode As Contrast.Data.ShortageEpisode) As %DynamicObject [ Private ]
{
	Set workspaceId = episode.workspaceId
	Set view = {"episodeId": (episode.id), "partId": (episode.partId)}
	Set name = ..PartName(episode.partId)
	Do view.%Set("partName", $Select(name '= "": name, 1: episode.partId))
	Do view.%Set("state", episode.state)
	Do view.%Set("decisionRequired", (episode.state = "decision_required"), "boolean")
	Do view.%Set("openedAt", ..Instant(episode.openedAt))
	Do ..SetOrNull(view, "resolvedAt", ..Instant(episode.resolvedAt))
	Do view.%Set("evidenceRevision", episode.evidenceRevision, "number")
	Set state = ..Load("Contrast.Data.ShortageState", workspaceId, episode.id)
	Set counts = {}
	For key = "overdue", "today", "next_7_days", "later" {
		Set value = 0
		If $IsObject(state) Set value = $Case(key, "overdue": state.ordersOverdue, "today": state.ordersToday, "next_7_days": state.ordersNext7Days, : state.ordersLater)
		Do counts.%Set(key, +value, "number")
	}
	Do counts.%Set("total", $Select($IsObject(state): +state.ordersBlocked, 1: 0), "number")
	Set figures = {"blockedOrders": (counts)}
	Do figures.%Set("unitsShort", $Select($IsObject(state): +state.unitsShort, 1: 0), "number")
	Do view.%Set("figures", figures)
	Set row = $Select(episode.lastDecisionIssueId '= "": ..Load("Contrast.Data.DecisionIssue", workspaceId, episode.lastDecisionIssueId), 1: "")
	If $IsObject(row) {
		Do view.%Set("decisionIssue", ..IssueView(row))
	} Else {
		Do view.%Set("decisionIssue", "", "null")
	}
	Set outstanding = ..Outstanding(workspaceId, episode.id)
	If $IsObject(outstanding) {
		Do view.%Set("actionOutstanding", outstanding)
	} Else {
		Do view.%Set("actionOutstanding", "", "null")
	}
	Do ..LoopFields(episode, view)
	Quit view
}

/// The three fields of the decision loop on a <code>Shortage</code>, each always present: <code>lastTrigger</code>,
/// why the episode asks for a decision again after a choice (null unless it is <code>decision_required</code> after
/// a re-review); <code>resolvedPlanId</code>, the plan that found the part no longer short (null unless
/// <code>resolved</code>); <code>previousAction</code>, the choice in force before the re-review, as
/// <code>actionOutstanding</code> carried it, null exactly when <code>lastTrigger</code> is null.
ClassMethod LoopFields(episode As Contrast.Data.ShortageEpisode, view As %DynamicObject) [ Private ]
{
	Set trigger = $Select(episode.state = "decision_required": episode.lastTrigger, 1: "")
	Set previous = ""
	If trigger '= "" {
		// The newest choice recorded on the episode's earlier decision issues, confirmed or not.
		Set sql = "SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND generation = ? AND episodeId = ? AND subjectKind = 'shortage' AND selectedOption IS NOT NULL AND selectedOption <> '' ORDER BY evidenceRevision DESC, decidedAt DESC"
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, episode.workspaceId, episode.generation, episode.id)
		Set row = $Select(rs.%Next(): ..Load("Contrast.Data.DecisionIssue", episode.workspaceId, rs.%GetData(1)), 1: "")
		If $IsObject(row) {
			Set previous = {"optionId": (row.selectedOption), "decidedAt": (..Instant(row.decidedAt))}
			Do previous.%Set("sentence", ..ActionSentence(episode.workspaceId, row.id))
		} Else {
			// No decision issue holds the choice: the episode's own record of it.
			Set previous = {"optionId": (episode.lastOption), "decidedAt": (..Instant(episode.decidedAt)), "sentence": ""}
		}
	}
	Do ..SetOrNull(view, "lastTrigger", trigger)
	Do ..SetOrNull(view, "resolvedPlanId", $Select(episode.state = "resolved": episode.resolvedPlanId, 1: ""))
	If $IsObject(previous) {
		Do view.%Set("previousAction", previous)
	} Else {
		Do view.%Set("previousAction", "", "null")
	}
}

/// The API's <code>DecisionIssue</code> of a row.
ClassMethod IssueView(row As Contrast.Data.DecisionIssue) As %DynamicObject [ Private ]
{
	Set view = {"decisionIssueId": (row.id)}
	Do view.%Set("evidenceRevision", row.evidenceRevision, "number")
	Do view.%Set("state", row.state), view.%Set("route", row.route)
	Do ..SetOrNull(view, "productIssueUid", row.productIssueUid)
	Do ..SetOrNull(view, "workflowTaskId", row.workflowTaskId)
	Do view.%Set("options", ##class(Contrast.Evidence).RowOptions(row.legalOptions, row.rulesPickShipmentId, ##class(Contrast.Evidence).RowShipment(row, "chase_supplier")))
	If row.selectedOption '= "" {
		Set chosen = {"optionId": (row.selectedOption), "comment": (row.comment), "decidedAt": (..Instant(row.decidedAt))}
		Do view.%Set("chosen", chosen)
	} Else {
		Do view.%Set("chosen", "", "null")
	}
	Quit view
}

/// The episode's <code>actionOutstanding</code> while it is <code>action_outstanding</code>:
/// <code>{optionId, decidedAt, sentence}</code>; "" in any other state.
ClassMethod Outstanding(workspaceId As %String, episodeId As %String) As %DynamicObject [ Private ]
{
	Set episode = ..Load("Contrast.Data.ShortageEpisode", workspaceId, episodeId)
	If '$IsObject(episode) || (episode.state '= "action_outstanding") Quit ""
	Set outstanding = {"optionId": (episode.lastOption), "decidedAt": (..Instant(episode.decidedAt))}
	Do outstanding.%Set("sentence", ..ActionSentence(workspaceId, episode.lastDecisionIssueId))
	Quit outstanding
}

/// The severity sent to the product, and the urgency: 4 when the episode blocks an order due now, 3 when it blocks one
/// due in the next seven days, otherwise 2.
ClassMethod Severity(workspaceId As %String, generation As %Integer, episodeId As %String) As %Integer
{
	Set state = ..Load("Contrast.Data.ShortageState", workspaceId, episodeId)
	If '$IsObject(state) || (state.generation '= generation) Quit 2
	If (state.ordersOverdue + state.ordersToday) > 0 Quit 4
	If state.ordersNext7Days > 0 Quit 3
	Quit 2
}

/// The first sentence of the outstanding action: what was decided, never that it was done, with the time of the choice
/// in warehouse time and the shipment the chosen option names, with a date of it without its year inside the planning
/// date's week: the date its supplier promised and, when the dock is asked about a shipment that is not past that
/// date, the day it is expected too, which is why the dock is asked:
/// "Decided 20:25: ask the dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec.",
/// "Decided 20:25: ask the dock about Cocoa Ridge Chocolatiers' 440 packs of candy canes, promised Wed 9 Dec.",
/// "Decided 20:25: chase Cocoa Ridge Chocolatiers for a firm date for 440 packs of candy canes, promised Wed 9 Dec.",
/// "Decided 20:25: hold the blocked orders and review tomorrow."
ClassMethod ActionSentence(workspaceId As %String, decisionIssueId As %String) As %String
{
	Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
	If '$IsObject(row) || (row.selectedOption = "") Quit ""
	Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
	Set time = ..LocalTime(row.decidedAt, workspace.timeZone)
	Set decided = "Decided "_time_": "
	If row.selectedOption = "hold_review" Quit decided_"hold the blocked orders and review tomorrow."
	Set ask = (row.selectedOption = "ask_dock")
	Set shipmentId = ##class(Contrast.Evidence).RowShipment(row, row.selectedOption)
	If shipmentId = "" Quit decided_$Select(ask: "ask the dock.", 1: "chase the supplier for a firm date.")
	Set episode = ..Load("Contrast.Data.ShortageEpisode", workspaceId, row.episodeId)
	Set (supplier, due, expected) = "", quantity = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT s.supplierId, %ODBCOUT(s.committedTimeOfArrival), p.name, %ODBCOUT(s.estimatedTimeOfArrival) FROM SC_Data.SupplyShipment s LEFT JOIN SC_Data.Supplier p ON p.uid = s.supplierId WHERE s.uid = ?", shipmentId)
	If rs.%Next() Set supplier = $Select(rs.%GetData(3) '= "": rs.%GetData(3), 1: rs.%GetData(1)), due = $Extract(rs.%GetData(2), 1, 10), expected = $Extract(rs.%GetData(4), 1, 10)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SUM(quantityShipped) FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? AND productId = ?", shipmentId, episode.partId)
	If rs.%Next() Set quantity = +rs.%GetData(1)
	Set planningDate = $ZDate(workspace.planningDate, 3)
	Set what = ##class(Contrast.Evidence).Quantity(quantity, ..PartName(episode.partId))
	If ask {
		Set sentence = decided_"ask the dock about "_$Select(supplier = "": "", $Extract(supplier, *) = "s": supplier_"' ", 1: supplier_"'s ")_what
	} Else {
		Set sentence = decided_"chase "_$Select(supplier = "": "the supplier", 1: supplier)_" for a firm date for "_what
	}
	If due '= "" Set sentence = sentence_", promised "_##class(Contrast.Evidence).SentenceDate(due, planningDate)
	// A shipment that is not past its promised date is asked about because of the day it is expected.
	If ask && (expected '= "") && ((due = "") || (due ]] planningDate) || (due = planningDate)) Set sentence = sentence_", expected "_##class(Contrast.Evidence).SentenceDate(expected, planningDate)
	Quit sentence_"."
}

/// The API's <code>Operation</code> of a row, "" when there is none. Its step is the state of its decision issue; its
/// deadline runs from the moment the product was asked (an analysis) or from the first attempt of the decision's
/// hand-off (a decision), and is null until then.
ClassMethod OperationView(workspaceId As %String, operationId As %String) As %DynamicObject
{
	Set row = ..Load("Contrast.Data.Operation", workspaceId, operationId)
	If '$IsObject(row) Quit ""
	Set view = {"operationId": (row.id), "kind": (row.kind), "state": (row.state)}
	Do view.%Set("subject", {"type": (row.objectType), "id": (row.objectId)})
	Set issue = $Select(row.objectType = "decision_issue": ..Load("Contrast.Data.DecisionIssue", workspaceId, row.objectId), 1: "")
	Do ..SetOrNull(view, "step", $Select($IsObject(issue): issue.state, 1: ""))
	Do view.%Set("createdAt", ..Instant(row.createdAt))
	Set updated = $Select(row.endedAt '= "": row.endedAt, row.startedAt '= "": row.startedAt, 1: row.createdAt)
	Do view.%Set("updatedAt", ..Instant(updated))
	Set deadline = ""
	// A retry that found the decision task open ends its operation at once: no analysis ran under it, so no deadline.
	If $IsObject(issue) && (row.kind = "analysis") && (row.state = "succeeded") && $IsObject(..Ending(workspaceId, row, "analysis_completed")) Set issue = ""
	If $IsObject(issue) {
		If row.kind = "analysis" {
			Set start = ..DeadlineStart(issue)
			If start '= "" Set deadline = ..AddSeconds(start, ..#ANALYSISSECONDS)
		} ElseIf row.kind = "decision" {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT firstAttemptAt FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_complete' AND objectId = ? ORDER BY createdAt DESC", workspaceId, issue.id)
			If rs.%Next() && (rs.%GetData(1) '= "") Set deadline = ..AddSeconds(rs.%GetData(1), ..#DECISIONSECONDS)
		}
	}
	Do ..SetOrNull(view, "deadlineAt", ..Instant(deadline))
	Do view.%Set("pollAfterSeconds", 1, "number")
	If row.result '= "" {
		Do view.%Set("result", ##class(%DynamicObject).%FromJSON(row.result))
	} Else {
		Do view.%Set("result", "", "null")
	}
	If row.errorCode '= "" {
		Set message = $Select(row.errorCode = "product_call_failed": ..Failure(workspaceId, row), 1: "")
		Do view.%Set("error", {"code": (row.errorCode), "message": ($Select(message '= "": message, 1: ##class(Contrast.API.Errors).Sentence(row.errorCode)))})
	} Else {
		Do view.%Set("error", "", "null")
	}
	Do view.%Set("correlationId", row.correlationId)
	Quit view
}

// ---- Helpers ----

/// Refuses work outside the caller's lock (and, with <var>transaction</var> 1, outside its transaction).
ClassMethod UnderLock(workspaceId As %String, transaction As %Boolean = 1) As %Status [ Private ]
{
	If $Get(^||Contrast.Request("locked")) '= workspaceId Quit ##class(Contrast.Engine).Error("server_error", , "this step runs only under the workspace lock")
	If transaction && ($TLevel = 0) Quit ##class(Contrast.Engine).Error("server_error", , "this step runs only inside the caller's transaction")
	Quit $$$OK
}

/// Opens a transition's writes: under the lock and transaction the caller already holds, or under its own lock and in
/// its own transaction. Returns 0 when the lock was not granted.
ClassMethod Enter(workspaceId As %String, Output own As %Boolean, Output entry As %Integer) As %Boolean [ Private ]
{
	Set own = 0, entry = $TLevel
	If ($Get(^||Contrast.Request("locked")) = workspaceId) && ($TLevel > 0) Quit 1
	If '##class(Contrast.Workspace).Lock(workspaceId) Quit 0
	Set own = 1
	TStart
	Quit 1
}

/// Closes what <method>Enter</method> opened: commits, or rolls back to the entry level on an error, and unlocks.
/// Under the caller's lock it leaves both to the caller.
ClassMethod Leave(workspaceId As %String, own As %Boolean, entry As %Integer, sc As %Status) [ Private ]
{
	If 'own Quit
	If $$$ISOK(sc) {
		TCommit:$TLevel>entry
	}
	While $TLevel > entry {
		TRollback 1
	}
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
}

/// Opens a decision issue under the lock for a transition. <var>outcome</var> stays "" when the work may go on;
/// <code>ended</code> when the row's generation ended or the workspace expired (<code>late_work_refused</code> audited
/// in the current generation); <code>final</code> when the row is <code>decided</code>, <code>superseded</code> or
/// <code>cancelled</code>, when its evidence revision is not <var>evidenceRevision</var> (when given), when its state
/// is not <var>wantState</var> (when given), or when it no longer holds the product issue <var>issueUid</var> (when
/// given): a callback that found the row by its issue before the lock was granted belongs to an attempt a retry has
/// since left behind, and must not move the attempt that replaced it. A refusal other than a final row is audited as
/// late work.
ClassMethod Row(workspaceId As %String, decisionIssueId As %String, kind As %String, correlationId As %String, Output outcome As %String, evidenceRevision As %Integer = "", wantState As %String = "", issueUid As %String = "") As Contrast.Data.DecisionIssue [ Private ]
{
	Set outcome = ""
	Set row = ..Load("Contrast.Data.DecisionIssue", workspaceId, decisionIssueId)
	If '$IsObject(row) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no decision issue "_decisionIssueId))
	Set workspace = ..Load("Contrast.Data.Workspace", workspaceId)
	If '$IsObject(workspace) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no workspace "_workspaceId))
	If (workspace.generation '= row.generation) || (workspace.state '= "active") {
		Set detail = {"kind": (kind), "generation": (row.generation)}
		// The task the late work concerns, so the audit names it as the sweep's own audit does; null when none is known.
		If row.workflowTaskId '= "" { Do detail.%Set("workflowTaskId", row.workflowTaskId) } Else { Do detail.%Set("workflowTaskId", "", "null") }
		$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, workspace.generation, "late_work_refused", "system", correlationId, "decision_issue", row.id, detail))
		Set outcome = "ended"
		Quit row
	}
	If ..IsFinal(row.state) Set outcome = "final" Quit row
	If (issueUid '= "") && (row.productIssueUid '= issueUid) {
		Do ..Refused(row, kind, correlationId)
		Set outcome = "final"
		Quit row
	}
	If (evidenceRevision '= "") || (wantState '= "") {
		Set episode = ..Load("Contrast.Data.ShortageEpisode", workspaceId, row.episodeId)
		Set stale = (evidenceRevision '= "") && ((row.evidenceRevision '= evidenceRevision) || '$IsObject(episode) || (episode.evidenceRevision '= evidenceRevision))
		If stale || ((wantState '= "") && (row.state '= wantState)) {
			Do ..Refused(row, kind, correlationId)
			Set outcome = "final"
		}
	}
	Quit row
}

/// Opens a row of <var>class</var> by its key index and reads it again from the database, so a copy this process
/// already holds (opened before the lock, or changed by work that was rolled back) is never used stale. "" for none.
ClassMethod Load(class As %String, keys...) As %Persistent [ Private ]
{
	Set row = $ClassMethod(class, "KeyIdxOpen", keys...)
	If $IsObject(row) $$$ThrowOnError(row.%Reload())
	Quit row
}

/// Audits late work refused on a row of the current generation, naming the row's decision task as the audit of an
/// ended generation does (null when none is known).
ClassMethod Refused(row As Contrast.Data.DecisionIssue, kind As %String, correlationId As %String) [ Private ]
{
	Set detail = {"kind": (kind), "generation": (row.generation), "state": (row.state)}
	If row.workflowTaskId '= "" { Do detail.%Set("workflowTaskId", row.workflowTaskId) } Else { Do detail.%Set("workflowTaskId", "", "null") }
	$$$ThrowOnError(##class(Contrast.Engine).Audit(row.workspaceId, row.generation, "late_work_refused", "system", correlationId, "decision_issue", row.id, detail))
}

ClassMethod IsFinal(state As %String) As %Boolean [ Private ]
{
	Quit ..#FINALSTATES [ (","_state_",")
}

/// Whether an operation has ended (or does not exist).
ClassMethod Ended(workspaceId As %String, operationId As %String) As %Boolean [ Private ]
{
	Set row = ..Load("Contrast.Data.Operation", workspaceId, operationId)
	If '$IsObject(row) Quit 1
	Quit (row.state = "succeeded") || (row.state = "failed")
}

/// The id of the newest decision operation of a decision issue, "" when there is none.
ClassMethod DecisionOperationId(workspaceId As %String, decisionIssueId As %String) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.Operation WHERE workspaceId = ? AND kind = 'decision' AND objectType = 'decision_issue' AND objectId = ? ORDER BY createdAt DESC, ID DESC", workspaceId, decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The name of a part as the product holds it, "" when it has none.
ClassMethod PartName(partId As %String) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ?", partId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// "3 due now blocked", or with nothing due now "249 orders blocked".
ClassMethod BlockedWords(dueNow As %Integer, total As %Integer) As %String [ Private ]
{
	If dueNow > 0 Quit dueNow_" due now blocked"
	Quit total_" orders blocked"
}

ClassMethod Capital(text As %String) As %String [ Private ]
{
	Quit $ZConvert($Extract(text), "U")_$Extract(text, 2, *)
}

/// Sets a key to a string, or to JSON null when the string is empty.
ClassMethod SetOrNull(object As %DynamicObject, key As %String, value As %String) [ Private ]
{
	If value = "" {
		Do object.%Set(key, "", "null")
	} Else {
		Do object.%Set(key, value)
	}
}

/// UTC now, as a timestamp.
ClassMethod Now() As %String [ Private ]
{
	Quit $ZDateTime($ZTimeStamp, 3, 1, 0)
}

/// A UTC timestamp as the API's instant, "" for "".
ClassMethod Instant(timestamp As %String) As %String [ Private ]
{
	If timestamp = "" Quit ""
	Quit $Translate($Extract(timestamp, 1, 19), " ", "T")_"Z"
}

/// The whole seconds from one timestamp to another.
ClassMethod Seconds(from As %String, to As %String) As %Integer [ Private ]
{
	Set a = $ZDateTimeH($Extract(from, 1, 19), 3), b = $ZDateTimeH($Extract(to, 1, 19), 3)
	Quit (($Piece(b, ",") - $Piece(a, ",")) * 86400) + ($Piece(b, ",", 2) - $Piece(a, ",", 2))
}

/// A timestamp moved on by whole seconds.
ClassMethod AddSeconds(timestamp As %String, seconds As %Integer) As %String [ Private ]
{
	Set h = $ZDateTimeH($Extract(timestamp, 1, 19), 3)
	Set total = $Piece(h, ",", 2) + seconds
	Quit $ZDateTime(($Piece(h, ",") + (total \ 86400))_","_(total # 86400), 3, 1, 0)
}

/// The hour and minute of a UTC timestamp in a time zone, as <code>HH:MM</code>.
ClassMethod LocalTime(timestamp As %String, zone As %String) As %String [ Language = python ]
{
    import datetime
    import zoneinfo
    moment = datetime.datetime.strptime(str(timestamp)[:19], "%Y-%m-%d %H:%M:%S").replace(tzinfo=datetime.timezone.utc)
    return moment.astimezone(zoneinfo.ZoneInfo(str(zone))).strftime("%H:%M")
}

}
