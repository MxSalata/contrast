/// Stub of stage <code>code</code>'s steps and verify, for the check of the stage runner only. Each step records its
/// call, the folder it was given and the transaction level it ran at; the last records the module's version, as the
/// real one does. The verify records the setting CONTRAST_SHELF_LIFE_DAYS it reads.
Class Contrast.Stage.Code [ Abstract ]
{

ClassMethod Step(n As %Integer, root As %String) As %Status [ Private ]
{
	Set ^ContrastCheck("steps") = $Get(^ContrastCheck("steps")) _ n, ^ContrastCheck("root") = root
	Set ^ContrastCheck("tlevel", n) = $TLevel
	If $Get(^ContrastCheck("code", "step")) = n {
		Quit $$$ERROR($$$GeneralError, "Step"_n_": stub step failed as asked")
	}
	Quit $$$OK
}

ClassMethod Step1Roles(root As %String) As %Status
{
	Quit ..Step(1, root)
}

ClassMethod Step2Workflow(root As %String) As %Status
{
	Quit ..Step(2, root)
}

ClassMethod Step3Credential(root As %String) As %Status
{
	Quit ..Step(3, root)
}

ClassMethod Step4Attributes(root As %String) As %Status
{
	Quit ..Step(4, root)
}

ClassMethod Step5LateCubes(root As %String) As %Status
{
	Quit ..Step(5, root)
}

ClassMethod Step6WebApps(root As %String) As %Status
{
	Quit ..Step(6, root)
}

ClassMethod Step7Python(root As %String) As %Status
{
	Set sc = ..Step(7, root)
	Set:sc ^Contrast.Config("version") = "0.1.0"
	Quit sc
}

ClassMethod Run(mode As %String = "", Output detail As %String) As %Status
{
	Set detail = "stub code run"
	Quit $$$OK
}

ClassMethod Verify(Output detail As %String) As %Status
{
	// The value of one setting as this check reads it, so the check of the runner sees which start's value was in force.
	Set ^ContrastCheck("code", "shelf") = ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_DAYS")
	If $Get(^ContrastCheck("code", "verify")) = "fail" {
		Set detail = "stub code verify failed as asked"
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set module = ##class(%IPM.Storage.Module).NameOpen("contrast")
	If '$IsObject(module) {
		Set detail = "module contrast is not registered"
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set detail = "stub code verify passed: module contrast "_module.VersionString
	Quit $$$OK
}

}
