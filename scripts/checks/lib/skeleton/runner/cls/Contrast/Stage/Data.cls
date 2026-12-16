/// Stub of stage <code>data</code>'s body and verify, for the check of the stage runner only.
Class Contrast.Stage.Data [ Abstract ]
{

ClassMethod Run(mode As %String = "", Output detail As %String) As %Status
{
	Set ^ContrastCheck("data", "calls") = $Get(^ContrastCheck("data", "calls")) + 1, ^ContrastCheck("data", "mode") = mode
	If $Get(^ContrastCheck("data", "run")) = "fail" {
		Set detail = "stub data run failed as asked"
		Do ##class(Contrast.Log).Write("error", "stub_data", "stub data's own reason, as asked")
		Do ##class(Contrast.Log).Write("error", "stub_data", detail)
		Do ##class(Contrast.Log).Write("info", "stub_data", "stub data's step, as asked")
		Quit $$$ERROR($$$GeneralError, detail)
	}
	If $Get(^ContrastCheck("data", "run")) = "long" {
		Set detail = "stub data's sentence, as asked (the system said: "_$Translate($Justify("", 240), " ", "x")_"): remove that line from .env, or set it to 1, 0 or bom"
		Quit $$$ERROR($$$GeneralError, detail)
	}
	// As the real stage keeps it, for the sentence of a failed report.
	Set ^Contrast.Import("loadMode") = mode
	Set run = $Get(^ContrastCheck("data", "run"))
	Set report = ..Report((run = "errors") || (run = "existing"))
	Set:run="existing" report.mode = "existing"
	Set detail = report.%ToJSON(), ^ContrastCheck("data", "length") = $Length(detail)
	Quit:report.errors $$$ERROR($$$GeneralError, "the check report has errors")
	Quit $$$OK
}

/// A check report of the real stage's shape, longer than 2,000 characters; with <var>errors</var>, one error check
/// failed and one differs from the snapshot, which does not fail the stage.
ClassMethod Report(errors As %Boolean) As %DynamicObject [ Private ]
{
	Set report = {"snapshotId": "stub", "mode": "loaded", "loadedAt": ($ZDateTime($ZTimeStamp, 3, 1)), "files": [], "checks": [], "errors": 0, "snapshotMatch": true}
	For i = 1:1:40 {
		Do report.files.%Push({"file": ("stub"_i_".csv"), "sha256": ($Translate($Justify("", 64), " ", "a")), "expectedSha256": ($Translate($Justify("", 64), " ", "a")), "dataRows": (i), "tableRows": (i)})
	}
	Do report.checks.%Push({"id": "IC-01", "severity": "error", "expected": 40, "actual": 40, "result": "passed", "examples": []})
	Do report.checks.%Push({"id": "IC-26", "severity": "error", "expected": 0, "actual": ($Select(errors: 2, 1: 0)), "result": ($Select(errors: "failed", 1: "passed")), "examples": []})
	If errors {
		Do report.checks.%Push({"id": "IC-02", "severity": "error", "expected": 40, "actual": 41, "result": "differs", "examples": []})
		Set report.errors = 1
		Do report.%Set("snapshotMatch", 0, "boolean")
	}
	Quit report
}

ClassMethod Verify(Output detail As %String) As %Status
{
	If $Get(^ContrastCheck("data", "verify")) = "fail" {
		Set detail = "stub data verify failed as asked"
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set detail = "stub data verify passed"
	Quit $$$OK
}

}
