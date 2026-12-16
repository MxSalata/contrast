/// Stub of the checks that refuse an instance before the module loads, for the check of the stage runner only: it
/// counts its calls, and refuses when the check sets <code>^ContrastCheck("preflight", "run")</code> to <code>"fail"</code>.
Class Contrast.Preflight [ Abstract ]
{

ClassMethod Check() As %Status
{
	Set ^ContrastCheck("preflight", "calls") = $Get(^ContrastCheck("preflight", "calls")) + 1
	Quit:($Get(^ContrastCheck("preflight", "run")) = "fail") $$$ERROR($$$GeneralError, "stub preflight refused as asked")
	Quit $$$OK
}

/// What the module's file runs: the stub's check, given the folder and the load mode as the real one is.
ClassMethod Before(root As %String = "", load As %String = "") As %Status
{
	Quit ..Check()
}

}
