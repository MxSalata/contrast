/// Tests of <code>GET /operations/{operationId}</code> and <code>GET /audit</code>, through the gateway as the page
/// calls them.
/// <p>They need an instance in F1's state. Each test writes its own rows into the base workspace's current generation
/// (operation, hand-off and audit ids whose number starts at <parameter>FIRST</parameter>, far above any the
/// installation reaches on a test run; one audit row of another workspace is numbered one below it), and removes
/// them by id when it ends, so it leaves F1 as it found it. The tests' hand-off rows are parked: no worker pass
/// claims them.</p>
Class Contrast.Test.Operations Extends %UnitTest.TestCase
{

/// The first number of the tests' own ids.
Parameter FIRST = 900001;

/// The next attempt of the tests' hand-off rows: no worker pass reaches it.
Parameter PARKED = "2999-12-31 00:00:00";

/// The correlation id of every row the tests write.
Parameter CID = "c-operations-test-0000000001";

/// Every field of an operation, in the order the route answers them.
Parameter FIELDS = "operationId,kind,state,subject,step,createdAt,updatedAt,deadlineAt,pollAfterSeconds,result,error,correlationId";

/// A packing start that is waiting and then ends: while its start hand-off is queued the operation answers
/// <code>pending</code> with that state as its step, a null deadline and one second to the next poll; once the
/// hand-off is delivered and the operation has succeeded, it answers <code>succeeded</code>, step
/// <code>delivered</code>, its result, its end as its last change, and no further poll. Never cached.
Method TestPackingStart()
{
	Set g = ..Generation(), op = ..Id("op", g, 0), task = ..Id("pk", g, 0)
	Try {
		Do ..Operation(op, g, "handoff", "packing_task", task, "pending")
		Do ..Handoff(..Id("ho", g, 0), g, "packing_task_start", task, "queued", {"operationId": (op)})
		// Another start of the same task, naming another operation, must not lend this one its step.
		Do ..Handoff(..Id("ho", g, 1), g, "packing_task_start", task, "failed", {"operationId": (..Id("op", g, 9))})
		If ..Expect("/operations/"_op, 200, .answer, .got) {
			Do $$$AssertEquals(..Keys(answer), "operation,context", "the envelope")
			Do $$$AssertEquals($Get(got("CACHE-CONTROL")), "no-store", "an operation is never cached")
			Do $$$AssertEquals($Get(got("ETAG")), "", "and carries no entity tag")
			Set view = answer.operation
			Do $$$AssertEquals(..Keys(view), ..#FIELDS, "every field of the operation, in order")
			Do $$$AssertEquals(view.operationId_" "_view.kind_" "_view.state, op_" handoff pending", "the operation's id, kind and state")
			Do $$$AssertEquals(view.subject.type_" "_view.subject.id, "packing_task "_task, "its subject is the packing task")
			Do $$$AssertEquals(view.step, "queued", "its step is the state of the start hand-off that names it")
			Do $$$AssertEquals(view.%GetTypeOf("deadlineAt"), "null", "no deadline")
			Do $$$AssertEquals(view.pollAfterSeconds, 1, "poll again in a second")
			Do $$$AssertEquals(view.%GetTypeOf("result")_" "_view.%GetTypeOf("error"), "null null", "no result and no error yet")
			Do $$$AssertEquals(view.correlationId, ..#CID, "the correlation id of the request that started it")
			Do $$$AssertTrue($Match(view.createdAt, "\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ"), "createdAt is an instant")
			Do $$$AssertEquals(view.updatedAt, view.createdAt, "nothing has moved it since")
			Do $$$AssertEquals(answer.context.workspaceId_" "_answer.context.generation, "base "_g, "the base workspace's context")
		}
		Set start = ..Id("ho", g, 0)
		&sql(UPDATE Contrast_Data.Handoff SET state = 'delivered' WHERE workspaceId = 'base' AND id = :start)
		Set ended = "2026-11-30 01:02:03"
		&sql(UPDATE Contrast_Data.Operation SET state = 'succeeded', endedAt = :ended, result = '{"packingTaskId":"x"}' WHERE workspaceId = 'base' AND id = :op)
		If ..Expect("/operations/"_op, 200, .answer, .got) {
			Set view = answer.operation
			Do $$$AssertEquals(view.state_" "_view.step, "succeeded delivered", "the ended operation and its delivered hand-off")
			Do $$$AssertEquals(view.pollAfterSeconds, 0, "no further poll once it has ended")
			Do $$$AssertEquals(view.updatedAt, "2026-11-30T01:02:03Z", "its last change is its end")
			Do $$$AssertEquals(view.result.%ToJSON(), "{""packingTaskId"":""x""}", "its result")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..Clean(g)
}

/// A packing operation is answered as the release logic shows it: a start's operation, which its start hand-off
/// names, and a packing task sent again, which waits on the task's newest create hand-off, each read through the
/// route exactly as <method>Contrast.Release.OperationView</method> gives it, with the hand-off's state as its step.
Method TestReleaseView()
{
	Set g = ..Generation(), start = ..Id("op", g, 0), sent = ..Id("op", g, 1), task = ..Id("pk", g, 0), other = ..Id("pk", g, 1)
	Try {
		Do ..Operation(start, g, "handoff", "packing_task", task, "pending")
		Do ..Handoff(..Id("ho", g, 0), g, "packing_task_start", task, "running", {"operationId": (start)})
		Do ..Operation(sent, g, "handoff", "packing_task", other, "pending")
		Do ..Handoff(..Id("ho", g, 1), g, "packing_task_create", other, "failed", {})
		Set first = ..Id("ho", g, 1), earlier = "2026-11-30 00:00:00"
		&sql(UPDATE Contrast_Data.Handoff SET createdAt = :earlier WHERE workspaceId = 'base' AND id = :first)
		Do ..Handoff(..Id("ho", g, 2), g, "packing_task_create", other, "queued", {})
		For op = start, sent {
			If ..Expect("/operations/"_op, 200, .answer) {
				Set view = ##class(Contrast.Release).OperationView("base", op)
				If $$$AssertTrue($IsObject(view), "the release logic shows "_op) {
					Do $$$AssertEquals(answer.operation.%ToJSON(), view.%ToJSON(), op_" is read as the release logic shows it")
				}
			}
		}
		If ..Expect("/operations/"_start, 200, .answer) {
			Do $$$AssertEquals(answer.operation.step, "running", "the start's step is its start hand-off's state")
		}
		If ..Expect("/operations/"_sent, 200, .answer) {
			Do $$$AssertEquals(answer.operation.step, "queued", "a packing task sent again shows its newest create hand-off's state")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..Clean(g)
}

/// The approval's packing operation waits on its task's create hand-off, and shows that row's state as its step; an
/// operation that waits on no hand-off has a null step; a failed one shows its error's code and sentence.
Method TestOtherSteps()
{
	Set g = ..Generation(), task = ..Id("pk", g, 0)
	Try {
		Do ..Operation(..Id("op", g, 0), g, "handoff", "packing_task", task, "pending")
		Do ..Handoff(..Id("ho", g, 0), g, "packing_task_create", task, "running", {})
		Do ..Operation(..Id("op", g, 1), g, "plan_refresh", "workspace", "base", "running")
		Do ..Operation(..Id("op", g, 2), g, "handoff", "packing_task", ..Id("pk", g, 2), "failed", "product_call_failed")
		If ..Expect("/operations/"_..Id("op", g, 0), 200, .answer) {
			Do $$$AssertEquals(answer.operation.step, "running", "the approval's operation shows its create hand-off's state")
		}
		If ..Expect("/operations/"_..Id("op", g, 1), 200, .answer) {
			Do $$$AssertEquals(answer.operation.%GetTypeOf("step"), "null", "an operation that waits on no hand-off has no step")
			Do $$$AssertEquals(answer.operation.kind_" "_answer.operation.subject.type_" "_answer.operation.subject.id, "plan_refresh workspace base", "its kind and subject")
		}
		If ..Expect("/operations/"_..Id("op", g, 2), 200, .answer) {
			Set view = answer.operation
			Do $$$AssertEquals(view.state_" "_view.error.code, "failed product_call_failed", "a failed operation names its error")
			Do $$$AssertTrue((view.error.message '= "") && ($Extract(view.error.message, *) = "."), "with a sentence")
			Do $$$AssertEquals(view.pollAfterSeconds, 0, "and asks for no further poll")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..Clean(g)
}

/// An operation about a decision issue is shown as the shortage logic shows it: an analysis of an issue raised on the
/// issue API's route and awaiting its decision has the issue's state as its step and a deadline 120 seconds after the
/// first attempt of its raise hand-off.
Method TestDecisionIssueOperation()
{
	Set g = ..Generation(), op = ..Id("op", g, 0), issue = ..Id("di", g, 0)
	Try {
		Set raised = "2026-11-30 01:00:00"
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = "base", row.generation = g, row.id = issue, row.subjectKind = "shortage"
		Set row.episodeId = "se-"_g_"-PART999-1", row.evidenceRevision = 1, row.route = "api", row.simulated = 0
		Set row.state = "awaiting_decision", row.decisionDigest = $Translate($Justify("", 64), " ", "0")
		Set row.legalOptions = "ABC", row.rulesPick = "ask_dock", row.raisedAt = raised, row.correlationId = ..#CID
		Set row.analysisOperationId = op
		$$$ThrowOnError(row.%Save())
		Do ..Handoff(..Id("ho", g, 0), g, "decision_issue_raise", issue, "delivered", {}, "decision_issue")
		Do ..Operation(op, g, "analysis", "decision_issue", issue, "succeeded")
		If ..Expect("/operations/"_op, 200, .answer) {
			Set view = answer.operation
			Do $$$AssertEquals(..Keys(view), ..#FIELDS, "every field of the operation, in order")
			Do $$$AssertEquals(view.kind_" "_view.state_" "_view.subject.type_" "_view.subject.id, "analysis succeeded decision_issue "_issue, "the analysis")
			Do $$$AssertEquals(view.step, "awaiting_decision", "its step is the decision issue's state")
			Do $$$AssertTrue($Match(view.deadlineAt, "\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ") && (view.deadlineAt ] view.createdAt), "a deadline, counted from the raise hand-off")
			Do $$$AssertEquals(view.pollAfterSeconds, 0, "no further poll once it has ended")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..Clean(g)
}

/// What the route answers for the ids that name no operation of the caller's: an operation of this workspace written
/// before its last reset answers <code>409 generation_ended</code> with the current generation; one of another
/// workspace, an unknown id and an id of the wrong form answer <code>404 not_found</code>; a parameter the route does
/// not take answers <code>400 bad_request</code>.
Method TestRefusals()
{
	Set g = ..Generation(), before = ..Id("op", g - 1, 0), other = ..Id("op", g, 1)
	Try {
		Do ..Operation(before, g - 1, "handoff", "packing_task", ..Id("pk", g - 1, 0), "pending")
		Do ..Operation(other, g, "handoff", "packing_task", ..Id("pk", g, 1), "pending", , "c50test-other")
		If ..Refused("/operations/"_before, 409, "generation_ended", .answer) {
			Do $$$AssertEquals(answer.details.currentGeneration, g, "an earlier generation's operation names the current one")
		}
		// Another workspace's id, one that never existed and one of the wrong form are answered alike.
		Set alike = ""
		If ..Refused("/operations/"_other, 404, "not_found", .answer) Set alike = ..Said(answer)
		If ..Refused("/operations/"_..Id("op", g, 8), 404, "not_found", .answer) {
			Do $$$AssertEquals(..Said(answer), alike, "an unknown id is answered as another workspace's")
		}
		For bad = "op-1", "OP-1-1", "op-1-1-1", "op-a-1", "pk-1-1", "op-1-1234567890123" {
			If ..Refused("/operations/"_bad, 404, "not_found", .answer) {
				Do $$$AssertEquals(..Said(answer), alike, bad_" is answered as another workspace's")
			}
		}
		If ..Refused("/operations/"_other_"?limit=1", 400, "bad_request", .answer) {
			Do $$$AssertEquals(answer.details.field_" "_answer.details.reason, "limit unknown", "a parameter the route does not take")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..Clean(g)
	Do ..Clean(g - 1)
	&sql(DELETE FROM Contrast_Data.Operation WHERE workspaceId = 'c50test-other')
}

/// The record, newest first: the items in the form the page reads, a summary of ids and whole numbers only (never a
/// reason a caller typed), the subject of an event that names none and the workspace's id finding it, the filters on
/// type and subject, none of another workspace's events, and an empty list (never a 404) for a type the workspace
/// has not recorded.
Method TestAudit()
{
	Set g = ..Generation()
	Try {
		Set detail = {"releaseId": "rel-1-1", "orders": 94, "ratio": 1.5, "flag": true, "nested": {"a": 1}, "list": [1], "route": "table"}
		Do ..Audit(0, g, "release_approved", "release", "rel-"_g_"-900001", detail)
		Do ..Audit(1, g, "settings_changed", "", "", {"revision": 2})
		Set detail = {"reason": "Customer phoned: wrong basket", "planningDate": "2026-12-11", "packingTaskId": "pk-1-1", "packingStateBefore": "pending", "planIdAfter": "pl-1-4", "noteId": "call me back"}
		Do ..Audit(2, g, "release_cancelled", "release", "rel-"_g_"-900001", detail)
		// Another workspace's event about the same release, of the same type and the same second, numbered below ours.
		Do ..Audit(-1, g, "release_cancelled", "release", "rel-"_g_"-900001", {}, , "c50test-other")
		Set total = ..Total(g, "", "")
		If ..Expect("/audit", 200, .answer, .got) {
			Do $$$AssertEquals(..Keys(answer), "context,items,page", "the list's fields")
			Do $$$AssertEquals(answer.page.limit_" "_answer.page.total, "50 "_total, "the default limit and the total")
			Set first = answer.items.%Get(0)
			Do $$$AssertEquals(first.auditId, ..Id("au", g, 2), "the newest first, and none of another workspace's")
			Do $$$AssertEquals(first.summary.%ToJSON(), "{""packingTaskId"":""pk-1-1"",""planIdAfter"":""pl-1-4""}", "the caller's reason, a date, a code and text under an id's name stay out of the summary")
			Do $$$AssertEquals(answer.items.%Get(1).auditId_" "_answer.items.%Get(2).auditId, ..Id("au", g, 1)_" "_..Id("au", g, 0), "then the older ones")
			Do $$$AssertEquals(..Keys(first), "auditId,type,at,planningDate,actor,subject,summary,correlationId", "an item's fields")
			Do $$$AssertTrue($Match(first.at, "\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ"), "at is an instant")
			Do $$$AssertTrue($Match(first.planningDate, "\d{4}-\d\d-\d\d"), "the planning date is a date")
			Do $$$AssertEquals(first.actor, "local", "the actor as stored")
			Set second = answer.items.%Get(1)
			Do $$$AssertEquals(second.subject.type_" "_second.subject.id, "workspace base", "an event that names no object is about the workspace")
			Set third = answer.items.%Get(2)
			Do $$$AssertEquals(third.summary.%ToJSON(), "{""releaseId"":""rel-1-1"",""orders"":94}", "the summary keeps ids and whole numbers only")
			Do $$$AssertEquals($Get(got("CACHE-CONTROL")), "private, no-cache", "workspace data")
		}
		If ..Expect("/audit?type=release_cancelled&subject=rel-"_g_"-900001", 200, .answer) {
			Do $$$AssertEquals(answer.items.%Size()_" "_answer.page.total, "1 1", "both filters hold, in this workspace only")
			Do $$$AssertEquals(answer.items.%Get(0).auditId, ..Id("au", g, 2), "and find the one event")
		}
		If ..Expect("/audit?subject=rel-"_g_"-900001", 200, .answer) {
			Do $$$AssertEquals(answer.page.total, 2, "the subject alone finds both events about the release")
		}
		If ..Expect("/audit?subject=base&limit=200", 200, .answer) {
			Do $$$AssertEquals(answer.items.%Get(0).auditId, ..Id("au", g, 1), "the workspace's id finds the event that names no object")
			Set others = 0
			Set iter = answer.items.%GetIterator()
			While iter.%GetNext(, .item) {
				If item.subject.id '= "base" Set others = others + 1
			}
			Do $$$AssertEquals(others, 0, "and only events shown as about the workspace")
		}
		// The page asks this at every board load: an empty list is an answer.
		Set resets = ..Total(g, "workspace_reset", "")
		If ..Expect("/audit?type=workspace_reset", 200, .answer) {
			Do $$$AssertEquals(answer.items.%Size()_" "_answer.page.total, resets_" "_resets, "the resets recorded, none on a first start")
			Do $$$AssertEquals(answer.page.%GetTypeOf("nextCursor"), "null", "one page")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..Clean(g)
}

/// The record holds only what has been committed: while another process holds an event in a transaction it has not
/// ended, the list neither shows nor counts it, and once that process rolls back the event was never there. Two
/// committed events about the same subject are both counted and both listed, from the one read.
Method TestAuditCommitted()
{
	Set g = ..Generation(), subject = ..Id("pk", g, 5)
	Try {
		Kill ^IRIS.Temp.ContrastOperationsTest
		Job ##class(Contrast.Test.Operations).HoldAudit(g, subject, 3)
		For i = 1:1:50 { Quit:$Get(^IRIS.Temp.ContrastOperationsTest)  Hang 0.1 }
		If $$$AssertTrue($Get(^IRIS.Temp.ContrastOperationsTest), "another process holds an event it has not committed") {
			If ..Expect("/audit?subject="_subject, 200, .answer) {
				Do $$$AssertEquals(answer.items.%Size()_" "_answer.page.total, "0 0", "it is neither listed nor counted")
			}
		}
		For i = 1:1:80 { Quit:$Get(^IRIS.Temp.ContrastOperationsTest)=2  Hang 0.1 }
		Do $$$AssertEquals($Get(^IRIS.Temp.ContrastOperationsTest), 2, "the other process rolled back")
		Do $$$AssertEquals(..Total(g, "", subject), 0, "and its event was never there")
		Do ..Audit(6, g, "packing_started", "packing_task", subject, {})
		Do ..Audit(7, g, "packing_started", "packing_task", subject, {})
		If ..Expect("/audit?subject="_subject, 200, .answer) {
			Do $$$AssertEquals(answer.items.%Size()_" "_answer.page.total, "2 2", "two committed events, listed and counted")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Kill ^IRIS.Temp.ContrastOperationsTest
	Do ..Clean(g)
}

/// For <method>TestAuditCommitted</method>: in its own process, writes one audit event about <var>subject</var> in a
/// transaction, says so, holds it for <var>seconds</var>, then rolls it back and says so.
ClassMethod HoldAudit(generation As %Integer, subject As %String, seconds As %Integer)
{
	TStart
	Do ..Audit(5, generation, "packing_started", "packing_task", subject, {})
	Set ^IRIS.Temp.ContrastOperationsTest = 1
	Hang seconds
	TRollback
	Set ^IRIS.Temp.ContrastOperationsTest = 2
}

/// Pages of the record: newest first by the time recorded, then by the id's number, whatever order the ids were
/// given in; a cursor carries on after the last item of the page before, also between two events of the same second,
/// and the last page has none; a cursor of another generation, workspace or filter, or one not minted here, and
/// every parameter that is not valid answer <code>400 bad_request</code> naming it.
Method TestAuditPages()
{
	Set g = ..Generation()
	Try {
		// Recorded in this order of time: 0 now, 2 and 3 in the same second a minute ago, 1 two minutes ago.
		Set at(0) = ..Ago(0), at(1) = ..Ago(120), (at(2), at(3)) = ..Ago(60)
		For i = 0:1:3 { Do ..Audit(i, g, "late_work_refused", "packing_task", "pk-"_g_"-900001", {"generation": (g)}, at(i)) }
		Set path = "/audit?type=late_work_refused&subject=pk-"_g_"-900001&limit=2", next = ""
		If ..Expect(path, 200, .answer) {
			Do $$$AssertEquals(answer.items.%Size()_" "_answer.page.total, "2 4", "a page of two of four")
			Do $$$AssertEquals(answer.items.%Get(0).auditId_" "_answer.items.%Get(1).auditId, ..Id("au", g, 0)_" "_..Id("au", g, 3), "the newest by time, then the higher id of the same second")
			Set next = answer.page.nextCursor
			If $$$AssertTrue(next '= "", "a cursor to the next page") {
				If ..Expect(path_"&cursor="_next, 200, .answer) {
					Do $$$AssertEquals(answer.items.%Size(), 2, "the last page holds the other two")
					Do $$$AssertEquals(answer.items.%Get(0).auditId_" "_answer.items.%Get(1).auditId, ..Id("au", g, 2)_" "_..Id("au", g, 1), "the rest of that second, then the oldest")
					Do $$$AssertEquals(answer.page.%GetTypeOf("nextCursor"), "null", "and no cursor")
				}
			}
		}
		If next '= "" {
			// The cursor is good only for the filter it was minted under.
			Do ..Refused("/audit?type=late_work_refused&limit=2&cursor="_next, 400, "bad_request", , "cursor", "malformed")
			Do ..Refused("/audit?subject=pk-"_g_"-900001&limit=2&cursor="_next, 400, "bad_request", , "cursor", "malformed")
			Do ..Refused("/audit?cursor="_next, 400, "bad_request", , "cursor", "malformed")
			// The same cursor of another generation or workspace, or with a part that is not of its form.
			Set plain = ..Plain(next), n = $Length(plain, ".")
			Do $$$AssertEquals($Piece(plain, ".", 1, n - 3), "base."_g, "the cursor names the workspace and the generation")
			Set bad(1) = "base."_(g + 1)_"."_$Piece(plain, ".", n - 2, n)
			Set bad(2) = "monday."_g_"."_$Piece(plain, ".", n - 2, n)
			Set bad(3) = $Piece(plain, ".", 1, n - 1)_".abc"
			Set bad(4) = $Piece(plain, ".", 1, n - 2)_".20261399000000."_$Piece(plain, ".", n)
			Set bad(5) = $Piece(plain, ".", 1, n - 3)_".0."_$Piece(plain, ".", n - 1, n)
			For i = 1:1:5 { Do ..Refused(path_"&cursor="_..Cursor(bad(i)), 400, "bad_request", , "cursor", "malformed") }
		}
		Do ..Refused("/audit?cursor=***", 400, "bad_request", , "cursor", "malformed")
		Do ..Refused("/audit?cursor=", 400, "bad_request", , "cursor", "malformed")
		Do ..Refused("/audit?limit=0", 400, "bad_request", , "limit", "out_of_range")
		Do ..Refused("/audit?limit=201", 400, "bad_request", , "limit", "out_of_range")
		Do ..Refused("/audit?limit=ten", 400, "bad_request", , "limit", "malformed")
		Do ..Refused("/audit?type=reset", 400, "bad_request", , "type", "out_of_range")
		Do ..Refused("/audit?type=", 400, "bad_request", , "type", "malformed")
		Do ..Refused("/audit?subject=", 400, "bad_request", , "subject", "malformed")
		Do ..Refused("/audit?subject="_$Translate($Justify("", 129), " ", "x"), 400, "bad_request", , "subject", "out_of_range")
		Do ..Refused("/audit?actor=local", 400, "bad_request", , "actor", "unknown")
		If ..Expect("/audit?limit=200", 200, .answer) {
			Do $$$AssertEquals(answer.page.limit, 200, "the largest limit")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..Clean(g)
}

/// The record's entity tag: a matching <code>If-None-Match</code> answers <code>304</code> with no body, and an
/// event recorded without a new plan or revision changes the tag, so the old tag gets the new body.
Method TestAuditTag()
{
	Set g = ..Generation()
	Try {
		Do ..Audit(0, g, "handoff_delivered", "handoff", "ho-"_g_"-900001", {})
		If ..Expect("/audit", 200, .answer, .got) {
			Set tag = $Get(got("ETAG"))
			Do $$$AssertTrue($Match(tag, """pl-[0-9]+-[0-9]+\.[0-9]+\.[0-9a-f]{16}"""), "the tag: plan, revision and a digest of the items")
			Set sc = ..Call("/audit", {"If-None-Match": (tag)}, .status, .got, .text)
			Do $$$AssertEquals(status_" "_$Length(text), "304 0", "the same tag: 304 with no body")
			Do ..Audit(1, g, "handoff_delivered", "handoff", "ho-"_g_"-900002", {})
			Set sc = ..Call("/audit", {"If-None-Match": (tag)}, .status, .got, .text)
			Do $$$AssertEquals(status, 200, "a new event: the old tag gets the body")
			Do $$$AssertTrue($Get(got("ETAG")) '= tag, "under a new tag")
			Set answer = ##class(%DynamicObject).%FromJSON(text)
			Do $$$AssertEquals(answer.items.%Get(0).auditId, ..Id("au", g, 1), "with the new event first")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do ..Clean(g)
}

/// The base workspace's current generation.
ClassMethod Generation() As %Integer
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	If '$IsObject(row) $$$ThrowStatus($$$ERROR($$$GeneralError, "the base workspace has no row"))
	Quit row.generation
}

/// One of the tests' ids: <var>prefix</var>, the generation and the number <var>n</var> above the first.
ClassMethod Id(prefix As %String, generation As %Integer, n As %Integer) As %String
{
	Quit prefix_"-"_generation_"-"_(..#FIRST + n)
}

/// Writes one operation row, created now, in workspace <var>ws</var>.
ClassMethod Operation(id As %String, generation As %Integer, kind As %String, objectType As %String, objectId As %String, state As %String, errorCode As %String = "", ws As %String = "base")
{
	Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Set row = ##class(Contrast.Data.Operation).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = id, row.kind = kind, row.state = state
	Set row.objectType = objectType, row.objectId = objectId, row.errorCode = errorCode
	Set row.createdAt = now, row.correlationId = ..#CID
	If (state = "succeeded") || (state = "failed") Set row.endedAt = now
	$$$ThrowOnError(row.%Save())
}

/// Writes one parked hand-off row of the base workspace about <var>objectId</var>, a packing task unless
/// <var>objectType</var> says otherwise; a row past <code>queued</code> has had its first attempt now.
ClassMethod Handoff(id As %String, generation As %Integer, kind As %String, objectId As %String, state As %String, payload As %DynamicObject, objectType As %String = "packing_task")
{
	Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Set row = ##class(Contrast.Data.Handoff).%New()
	Set row.workspaceId = "base", row.generation = generation, row.id = id, row.kind = kind, row.state = state
	Set row.targetGeneration = generation, row.objectType = objectType, row.objectId = objectId
	Set row.payload = payload.%ToJSON(), row.attempts = 0, row.nextAttemptAt = ..#PARKED
	Set row.createdAt = now, row.correlationId = ..#CID
	If state '= "queued" Set row.firstAttemptAt = now, row.claimedAt = now
	$$$ThrowOnError(row.%Save())
}

/// Writes the audit row number <var>n</var> above the first of workspace <var>ws</var>, by the local actor, at
/// <var>at</var> (now when not given).
ClassMethod Audit(n As %Integer, generation As %Integer, type As %String, objectType As %String, objectId As %String, detail As %DynamicObject, at As %String = "", ws As %String = "base")
{
	Set row = ##class(Contrast.Data.AuditEvent).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = ..Id("au", generation, n), row.seq = ..#FIRST + n
	Set row.type = type, row.at = $Select(at = "": $ZDateTime($ZTimeStamp, 3, 1, 0), 1: at), row.planningDate = +$Horolog
	Set row.workspaceRevision = 0, row.actor = "local", row.objectType = objectType, row.objectId = objectId
	Set row.detail = detail.%ToJSON(), row.correlationId = ..#CID
	$$$ThrowOnError(row.%Save())
}

/// The number of the base workspace's audit rows of <var>generation</var>, of a type and about a subject when given.
ClassMethod Total(generation As %Integer, type As %String, subject As %String) As %Integer
{
	Set sql = "SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND generation = ?", args = 1, args(1) = generation
	If type '= "" Set sql = sql_" AND type = ?", args = args + 1, args(args) = type
	If subject '= "" Set sql = sql_" AND objectId = ?", args = args + 1, args(args) = subject
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: -1)
}

/// The time <var>seconds</var> ago, to the second, as the audit rows record it.
ClassMethod Ago(seconds As %Integer) As %String
{
	Set now = $ZTimeStamp, t = ($Piece(now, ",") * 86400) + ($Piece(now, ",", 2) \ 1) - seconds
	Quit $ZDateTime((t \ 86400)_","_(t # 86400), 3, 1, 0)
}

/// The cursor the route would mint for <var>plain</var>.
ClassMethod Cursor(plain As %String) As %String
{
	Quit $Translate($System.Encryption.Base64Encode($ZConvert(plain, "O", "UTF8"), 1), "+/=", "-_")
}

/// The text a cursor carries.
ClassMethod Plain(cursor As %String) As %String
{
	Set text = $Translate(cursor, "-_", "+/")
	Quit $ZConvert($System.Encryption.Base64Decode(text_$Extract("===", 1, (4 - ($Length(text) # 4)) # 4)), "I", "UTF8")
}

/// Removes the tests' rows of the base workspace in <var>generation</var>, every id from one below the first number
/// up, and the audit rows they wrote for another workspace.
ClassMethod Clean(generation As %Integer)
{
	For prefix = "op", "ho", "au", "di" {
		For n = -1:1:9 {
			Set id = ..Id(prefix, generation, n)
			&sql(DELETE FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND id = :id)
			&sql(DELETE FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND id = :id)
			&sql(DELETE FROM Contrast_Data.AuditEvent WHERE workspaceId IN ('base', 'c50test-other') AND id = :id)
			&sql(DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = :id)
		}
	}
}

/// Sends a GET of <var>path</var> (under the API's base) through the gateway, with <var>headers</var>, and returns
/// the status, the headers by upper-case name and the body's text.
ClassMethod Call(path As %String, headers As %DynamicObject = "", Output status As %Integer, Output got, Output text As %String) As %Status
{
	Kill got
	Set status = "", text = ""
	Set base = ##class(Contrast.Test.Health).Base(), hostport = $Piece(base, "/", 3)
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(hostport, ":", 1)
	If $Piece(hostport, ":", 2) '= "" Set request.Port = $Piece(hostport, ":", 2)
	Set request.Timeout = 30
	If $IsObject(headers) {
		Set iter = headers.%GetIterator()
		While iter.%GetNext(.name, .value) { Do request.SetHeader(name, value) }
	}
	Set sc = request.Send("GET", "/"_$Piece(base, "/", 4, *)_path)
	If $$$ISERR(sc) Quit sc
	Set response = request.HttpResponse, status = response.StatusCode
	Set name = "" For { Set name = response.GetNextHeader(name) Quit:name=""  Set got($ZConvert(name, "U")) = response.GetHeader(name) }
	If $IsObject(response.Data) {
		Do response.Data.Rewind()
		While 'response.Data.AtEnd { Set text = text_response.Data.Read(32000) }
	} Else {
		Set text = response.Data
	}
	Set text = $ZConvert(text, "I", "UTF8")
	Quit $$$OK
}

/// Sends a GET of <var>path</var> and asserts its status and the headers every JSON answer carries. Returns 1 with the
/// parsed body when the status is <var>want</var> and the body is a JSON object.
Method Expect(path As %String, want As %Integer, Output answer As %DynamicObject, Output got) As %Boolean
{
	Set answer = "", name = "GET "_path
	Set sc = ..Call(path, , .status, .got, .text)
	If '$$$AssertStatusOK(sc, name) Quit 0
	If '$$$AssertEquals(status, want, name_": the status") Do $$$LogMessage($Extract(text, 1, 300)) Quit 0
	Try { Set answer = ##class(%DynamicObject).%FromJSON(text) } Catch { Set answer = "" }
	If '$$$AssertTrue($IsObject(answer), name_" answers JSON") Quit 0
	Do $$$AssertEquals($ZConvert($Translate($Get(got("CONTENT-TYPE")), " "), "L"), "application/json;charset=utf-8", name_": Content-Type")
	Do $$$AssertTrue($Get(got("X-CORRELATION-ID")) '= "", name_": X-Correlation-Id")
	Quit 1
}

/// Asserts an error answer: the status, the code, a message of one sentence, <code>no-store</code> and, when given,
/// the field and the reason of a bad request. Returns 1 with the body when the status and the code are right.
Method Refused(path As %String, want As %Integer, code As %String, Output answer As %DynamicObject, field As %String = "", reason As %String = "") As %Boolean
{
	Set name = "GET "_path
	If '..Expect(path, want, .answer, .got) Quit 0
	If '$$$AssertEquals(answer.code, code, name_" answers "_code) Quit 0
	Do $$$AssertTrue((answer.message '= "") && ($Extract(answer.message, *) = "."), name_": the message is a sentence")
	Do $$$AssertEquals($Get(got("CACHE-CONTROL")), "no-store", name_": no-store")
	If field '= "" {
		Do $$$AssertEquals(answer.details.field_" "_answer.details.reason, field_" "_reason, name_": details.field and details.reason")
	}
	Quit 1
}

/// What an error answer says, apart from its correlation id: its code, its message and its details.
ClassMethod Said(answer As %DynamicObject) As %String
{
	Quit answer.code_" "_answer.message_" "_$Select($IsObject(answer.details): answer.details.%ToJSON(), 1: "")
}

/// The names of an object's fields, in order, joined by commas.
ClassMethod Keys(object As %DynamicObject) As %String
{
	Set keys = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set keys = keys_$Select(keys = "": "", 1: ",")_key }
	Quit keys
}

}
