/// The steps the check harness runs between two titles of a route spec (scripts/checks/lib/README.md, "Between two
/// titles of a spec: the step kind"). The harness loads this folder into the instance beside the instance tests, only
/// on a fixture that runs a step; it is never part of the package. Each step takes the titles' hand-over object and returns a status.
Class Contrast.Checks.Steps [ Abstract ]
{

/// The workspace the base install makes.
Parameter WORKSPACE = "base";

/// The day after the Friday snapshot: the planning date that makes the candy-cane shortage's evidence change.
Parameter NEXTDAY = "2026-12-12";

/// How long a step waits for the page's request, in seconds: the title that sends it may first wait up to four minutes
/// for the decision issue to await a decision.
Parameter SIGNALWAIT = 360;

/// For <code>tests/route/supersede.spec.ts</code>, alongside its title "evidence changed, then refresh": waits until a
/// line of the instance's log carries the correlation id <code>hand.signalCorrelationId</code>, which the title sends
/// with one read of the shortage once the page shows the proposal awaiting a decision, then moves the planning date of
/// the base workspace to the next day through the settings test hook. So the evidence changes while the page holds the
/// proposal, never before the page has it. The request's line is written only at log level debug, so the fixture is
/// written <code>+debug</code>. The planning date is read before and after the change and written to the hand-over as
/// <code>planningDateBefore</code> and <code>planningDate</code>. Fails, saying why, when the hand-over has no signal,
/// when no line carries it within <parameter>SIGNALWAIT</parameter> seconds, when the date is already the next day,
/// when the hook refuses the change (as it does outside test mode), or when the date read back is not the next day.
ClassMethod MovePlanningDateOnSignal(hand As %DynamicObject) As %Status
{
	Set cid = hand.signalCorrelationId
	If cid = "" Quit $$$ERROR($$$GeneralError, "hand.json has no signalCorrelationId: the title before this step did not write it")
	Set needle = """cid"":"""_cid_"""", seen = 0, sqlcode = 0
	For waited = 0:1:..#SIGNALWAIT {
		Set rows = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Ens_Util.Log WHERE Text [ ?", needle)
		If rows.%SQLCODE < 0 {
			Set sqlcode = rows.%SQLCODE
			Quit
		}
		If rows.%Next() && (rows.%Get("n") > 0) {
			Set seen = 1
			Quit
		}
		Hang 1
	}
	If sqlcode Quit $$$ERROR($$$GeneralError, "the event log could not be read (SQLCODE "_sqlcode_")")
	If 'seen Quit $$$ERROR($$$GeneralError, "no log line carries the correlation id "_cid_" after "_..#SIGNALWAIT_" s: the page's read of the shortage did not arrive, or the fixture does not log every request")
	Set hand.signalSeenAfterSeconds = waited
	Set before = ..PlanningDate()
	Set hand.planningDateBefore = before
	If before = ..#NEXTDAY Quit $$$ERROR($$$GeneralError, "the base workspace's planning date is already "_..#NEXTDAY_", so moving it would change no evidence")
	Set sc = ##class(Contrast.Workspace).TestSettings(..#WORKSPACE, {"planningDate": (..#NEXTDAY)})
	If $$$ISERR(sc) Quit $$$ERROR($$$GeneralError, "the settings hook did not move the planning date to "_..#NEXTDAY_": "_$System.Status.GetErrorText(sc))
	Set after = ..PlanningDate()
	Set hand.planningDate = after
	If after '= ..#NEXTDAY Quit $$$ERROR($$$GeneralError, "the settings hook answered, but the base workspace's planning date reads "_after_", not "_..#NEXTDAY)
	Quit $$$OK
}

/// For <code>tests/route/tasks.spec.ts</code> on F2, between its titles "view" and "packing": lets the hand-off worker go
/// again. F2 holds the worker after its one pass, so a packing start the page sends would wait for it for ever; with the
/// worker running, the start reaches the product as it does on any install. Fails, saying why, when the production does
/// not take the change.
ClassMethod LetHandoffWorkerGo(hand As %DynamicObject) As %Status
{
	Set sc = ##class(Ens.Director).EnableConfigItem("Contrast.BS.HandoffWorker", 1, 1)
	If $$$ISERR(sc) Quit $$$ERROR($$$GeneralError, "the hand-off worker could not be enabled: "_$System.Status.GetErrorText(sc))
	Set hand.handoffWorker = "running"
	Quit $$$OK
}

/// The base workspace's planning date as the workspace's context reads it, <code>YYYY-MM-DD</code>; "" when it has no row.
ClassMethod PlanningDate() As %String [ Private ]
{
	Set context = ##class(Contrast.Workspace).Context(..#WORKSPACE)
	If '$IsObject(context) Quit ""
	Quit context.planningDate
}

}
