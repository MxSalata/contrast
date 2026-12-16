/// Stub of stage <code>product_loop</code>'s body, its verify and the interval line of <code>AtStart</code>, for the
/// check of the stage runner only.
Class Contrast.Stage.ProductLoop [ Abstract ]
{

ClassMethod Run(mode As %String = "", Output detail As %String) As %Status
{
	Set ^ContrastCheck("product_loop", "calls") = $Get(^ContrastCheck("product_loop", "calls")) + 1, ^ContrastCheck("product_loop", "mode") = mode
	// A verify asked to fail until the body runs passes from now on, as the real body puts back what differed.
	Kill:$Get(^ContrastCheck("product_loop", "verify"))="until-run" ^ContrastCheck("product_loop", "verify")
	If $Get(^ContrastCheck("product_loop", "run")) = "fail" {
		Set detail = "stub product_loop run failed as asked"
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set detail = "stub product_loop run mode "_mode
	Quit $$$OK
}

/// The analysis interval line of <code>AtStart</code>: records the call, and fails with its sentence when the check
/// sets <code>^ContrastCheck("interval", "run")</code> to <code>"fail"</code>.
ClassMethod StepInterval(Output detail As %String) As %Status
{
	Set ^ContrastCheck("interval", "calls") = $Get(^ContrastCheck("interval", "calls")) + 1, detail = ""
	If $Get(^ContrastCheck("interval", "run")) = "fail" {
		Set detail = "stub interval failed as asked"
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Quit $$$OK
}

ClassMethod Verify(Output detail As %String) As %Status
{
	If $Case($Get(^ContrastCheck("product_loop", "verify")), "fail": 1, "until-run": 1, : 0) {
		Set detail = "stub product_loop verify failed as asked"
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set detail = "stub product_loop verify passed"
	Quit $$$OK
}

}
