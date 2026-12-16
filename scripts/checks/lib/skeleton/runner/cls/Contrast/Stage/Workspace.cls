/// Stub of stage <code>workspace</code>'s body and verify, for the check of the stage runner only.
Class Contrast.Stage.Workspace [ Abstract ]
{

ClassMethod Run(mode As %String = "", Output detail As %String) As %Status
{
	Set ^ContrastCheck("workspace", "calls") = $Get(^ContrastCheck("workspace", "calls")) + 1, ^ContrastCheck("workspace", "mode") = mode
	If $Get(^ContrastCheck("workspace", "run")) = "fail" {
		Set detail = "stub workspace run failed as asked"
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set detail = "stub workspace run mode "_mode
	Quit $$$OK
}

ClassMethod Verify(Output detail As %String) As %Status
{
	If $Get(^ContrastCheck("workspace", "verify")) = "fail" {
		Set detail = "stub workspace verify failed as asked"
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set detail = "stub workspace verify passed"
	Quit $$$OK
}

}
