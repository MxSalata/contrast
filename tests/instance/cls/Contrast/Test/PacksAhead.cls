/// Instance tests of the work ahead of the first packs read (<method>Contrast.Engine.PacksAhead</method>): it is asked
/// for only once the publication's transaction has committed, so a publication undone leaves no mark and no queued
/// plan; and in demo mode a plan with more plans ahead of it than the bound is not queued.
/// <p>They run on a first start, local or demo, once the base workspace's own work ahead has ended. They ask again for
/// the base workspace's current plan, whose packs are kept by then, so the work ends quickly and changes no figure. The
/// bound is given to <method>Contrast.Engine.PacksAhead</method> by the test, so it holds in either mode; the bound in
/// force is compared with the mode. The made-up plans the bound test puts on the queue are of a workspace that does
/// not exist (<parameter>NOWS</parameter>), so the work ahead ends each at once, and every mark they leave is removed.</p>
Class Contrast.Test.PacksAhead Extends %UnitTest.TestCase
{

/// The workspace whose current plan the tests ask the work ahead for.
Parameter WS = "base";

/// The longest a test waits for the work ahead to end, in seconds.
Parameter WAIT = 900;

/// A workspace id no workspace has: the made-up plans of the bound test belong to it.
Parameter NOWS = "contrast-test-ahead";

/// Asked inside a transaction, as every publication asks, the work ahead marks and queues nothing while the transaction
/// is open; once it has committed, with the plan current, the plan is asked for once and worked out to its end.
Method TestAskedOnceCommitted()
{
	If '..Settled(.generation, .planId) Quit
	Set mark = ..Mark(generation, planId)
	Kill @mark
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock(..#WS), "the workspace lock is granted") Quit
	TStart
	Do ##class(Contrast.Engine).PacksAhead(..#WS, generation, planId)
	Hang 1.5
	Set during = $Data(@mark)_" "_..Queued(planId)
	TCommit
	Do ##class(Contrast.Workspace).Unlock(..#WS)
	Do $$$AssertEquals(during, "0 0", "while the transaction is open the plan is neither marked nor queued")
	Set t0 = $ZHorolog
	While ($Get(@mark@("asked")) = "") && (($ZHorolog - t0) < 30) { Hang 0.2 }
	Do $$$AssertEquals($Get(@mark@("asked")), 1, "once it has committed, the plan is asked for once")
	If '$$$AssertTrue(..Ended(mark), "and its work ahead ended") Quit
	Set done = @mark@("done")
	Do $$$AssertEquals($List(done, 5), "", "it ran to its end: "_$ListToString(done))
	Do $$$AssertEquals($List(done, 2) + $List(done, 3), $List(done, 1), "each shipment worked out or found kept: "_$ListToString(done))
}

/// A publication undone leaves no mark: asked inside a transaction that sets the workspace's plan to the plan id the next
/// publication would take and is then rolled back, the work ahead marks nothing, queues nothing, and once the
/// transaction has ended finds the plan was never committed. The workspace keeps its plan.
Method TestRolledBackLeavesNoMark()
{
	If '..Settled(.generation, .planId) Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT planRevision FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
	If '$$$AssertTrue(rs.%Next(), "the workspace row") Quit
	Set next = "pl-"_generation_"-"_(rs.planRevision + 1), mark = ..Mark(generation, next), ws = ..#WS
	Do $$$AssertEquals($Data(@mark), 0, "no mark for "_next_" before the test")
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock(..#WS), "the workspace lock is granted") Quit
	TStart
	&sql(UPDATE Contrast_Data.Workspace SET currentPlanId = :next WHERE id = :ws)
	Set updated = SQLCODE
	Do ##class(Contrast.Engine).PacksAhead(..#WS, generation, next)
	Hang 1
	Set during = $Data(@mark)_" "_..Queued(next)
	TRollback
	Do ##class(Contrast.Workspace).Unlock(..#WS)
	Do $$$AssertEquals(updated, 0, "the transaction pointed the workspace at "_next)
	Do $$$AssertEquals(during, "0 0", "while it is open the plan is neither marked nor queued")
	Hang 3
	Do $$$AssertEquals($Data(@mark)_" "_..Queued(next), "0 0", "once it is rolled back, still no mark and nothing queued")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
	Do $$$AssertEquals($Select(rs.%Next(): rs.currentPlanId, 1: ""), planId, "the workspace keeps its plan")
	Kill @mark
}

/// The bound of the queue: with more plans ahead than the bound, a plan is not queued, its mark ends at once saying
/// why, and no process starts; with no more than the bound ahead it is queued and worked out after them. The bound in
/// force is <code>CONTRAST_MAX_PACKS_AHEAD</code> in demo mode and none otherwise.
Method TestBound()
{
	If '..Settled(.generation, .planId) Quit
	Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	Set expected = $Select(demo: +##class(Contrast.Setup).Setting("CONTRAST_MAX_PACKS_AHEAD"), 1: "")
	Do $$$AssertEquals(##class(Contrast.Engine).PacksAheadBound(), expected, "the bound in force, "_$Select(demo: "the setting's in demo mode", 1: "none outside demo mode"))
	Do $$$AssertTrue(##class(Contrast.Setup).Setting("CONTRAST_MAX_PACKS_AHEAD")?1.N, "the setting is a whole number: "_##class(Contrast.Setup).Setting("CONTRAST_MAX_PACKS_AHEAD"))

	Set queue = $Name(^IRIS.Temp.ContrastPacksAhead($Namespace, " queue")), mark = ..Mark(generation, planId)
	Set keys = ""
	Try {
		Do $$$AssertEquals(##class(Contrast.Engine).PacksAheadWaiting(), 0, "nothing ahead before the test")
		For i = 1:1:2 {
			Set key = $Increment(@queue), @queue@(key) = $ListBuild(..#NOWS, 1, "pl-1-"_i), keys = keys_$ListBuild(key)
		}
		Do $$$AssertEquals(##class(Contrast.Engine).PacksAheadWaiting(), 2, "two made-up plans ahead")
		Kill @mark
		Do ##class(Contrast.Engine).PacksAhead(..#WS, generation, planId, 1)
		Do $$$AssertEquals($Get(@mark@("asked")), 1, "with a bound of 1, the plan is asked for")
		Do $$$AssertEquals($ListToString($Get(@mark@("done"))), "0,0,0,0,2 plans were ahead of it, more than the 1 of CONTRAST_MAX_PACKS_AHEAD", "and not queued: its mark ends at once, saying why")
		Do $$$AssertEquals(##class(Contrast.Engine).PacksAheadWaiting()_" "_..Queued(planId), "2 0", "nothing was added to the queue and no process started")
		Kill @mark
		Do ##class(Contrast.Engine).PacksAhead(..#WS, generation, planId, 2)
		If $$$AssertTrue(..Ended(mark), "with a bound of 2, the plan is queued and worked out") {
			Do $$$AssertEquals($List(@mark@("done"), 5), "", "to its end: "_$ListToString(@mark@("done")))
		}
		// The made-up plans were ahead of it on the queue: the process took them off first, and ended each at once.
		For i = 1:1:2 {
			Set fake = $Get(^IRIS.Temp.ContrastPacksAhead($Namespace, ..#NOWS, 1, "pl-1-"_i, "done"))
			Do $$$AssertEquals($Data(@queue@($List(keys, i)))_" "_$ListGet(fake, 1)_" "_($ListGet(fake, 5) '= ""), "0 0 1", "made-up plan "_i_" was taken off the queue and ended with nothing worked out: "_$ListToString(fake))
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	For i = 1:1:$ListLength(keys) { Kill @queue@($List(keys, i)) }
	Kill ^IRIS.Temp.ContrastPacksAhead($Namespace, ..#NOWS)
}

// ---- Helpers ----

/// Waits, at most <parameter>WAIT</parameter> seconds, until the workspace's current plan has its work ahead ended and
/// no process of the work ahead runs; gives the generation and the plan. 0, with a failure, when it does not settle.
Method Settled(Output generation As %Integer, Output planId As %String) As %Boolean
{
	Set generation = "", planId = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
	If '$$$AssertTrue(rs.%Next() && (rs.currentPlanId '= ""), "the workspace has its plan") Quit 0
	Set generation = rs.generation, planId = rs.currentPlanId
	Set mark = ..Mark(generation, planId), t0 = $ZHorolog
	While (($Data(@mark@("asked")) && '$Data(@mark@("done"))) || ..Running()) && (($ZHorolog - t0) < ..#WAIT) { Hang 0.5 }
	Quit $$$AssertNotTrue(($Data(@mark@("asked")) && '$Data(@mark@("done"))) || ..Running(), "the work ahead of plan "_planId_" has ended")
}

/// Whether a process of the work ahead is running.
ClassMethod Running() As %Boolean
{
	Set worker = $Get(^IRIS.Temp.ContrastPacksAhead($Namespace, " worker"))
	Quit (worker '= "") && ''$Data(^$JOB(worker))
}

/// The name of the work ahead's mark of plan <var>planId</var> of the workspace.
ClassMethod Mark(generation As %Integer, planId As %String) As %String
{
	Quit $Name(^IRIS.Temp.ContrastPacksAhead($Namespace, ..#WS, generation, planId))
}

/// How many entries of the queue name plan <var>planId</var> of the workspace.
ClassMethod Queued(planId As %String) As %Integer
{
	Set queue = $Name(^IRIS.Temp.ContrastPacksAhead($Namespace, " queue")), key = "", count = 0
	For {
		Set key = $Order(@queue@(key), 1, entry)
		Quit:key=""
		If ($ListGet(entry, 1) = ..#WS) && ($ListGet(entry, 3) = planId) Set count = count + 1
	}
	Quit count
}

/// Waits, at most <parameter>WAIT</parameter> seconds, for the work ahead whose mark is <var>mark</var> to end;
/// answers whether it has.
ClassMethod Ended(mark As %String) As %Boolean
{
	Set t0 = $ZHorolog
	While '$Data(@mark@("done")) && (($ZHorolog - t0) < ..#WAIT) { Hang 0.5 }
	Quit ''$Data(@mark@("done"))
}

}
