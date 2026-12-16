/// Instance tests of the thin slice's installs: what a person meets once a start or an install has ended.
/// <p><method>TestDockerStart</method> runs on an instance the Docker route started, and <method>TestIpmInstall</method>
/// on an empty instance of the plain product image that the package manager installed into with the load on. On both,
/// liveness answers 200, readiness answers 200 (before 10 Dec 2026 also a 503 whose only failing check is
/// <code>bi</code>, <code>not built</code>, as the harness reads it), and the page answers at both forms of its
/// address. Every route is called through the gateway, at <method>Contrast.Test.Health.Base</method>'s address. Both
/// only read: nothing they do is left behind on the instance.</p>
Class Contrast.Test.Slice Extends %UnitTest.TestCase
{

/// The first day readiness must answer 200 with no failing check at all.
Parameter READYFROM = "2026-12-10";

/// The page's own title, in its first lines.
Parameter TITLE = "<title>Contrast</title>";

/// A Docker first start: every stage done, liveness and readiness as above, and the page at <code>/contrast</code>
/// and <code>/contrast/</code>: each answers the page itself, or a redirect to <code>/contrast/index.html</code> that,
/// followed, answers the page.
Method TestDockerStart()
{
	Do $$$AssertEquals($Get(^Contrast.Config("route")), "docker", "the instance was started by the Docker route")
	Do ..StagesDone()
	Do ..Answers()
}

/// An install by the package manager on an empty instance of the plain pinned product image, with the load on
/// (<code>-Dload=1</code>), as the install guide's second route has a judge type it: the package manager lists the
/// module; the install's own record shows the package manager's route, load mode 1 and every stage done, so the install
/// ended without an error; the 17 tables hold the counts the data stage loads on a first start; and liveness,
/// readiness and the page answer through the gateway as after a Docker start.
Method TestIpmInstall()
{
	Set listed = 0
	Try {
		Set listed = ##class(%IPM.Storage.Module).NameExists("contrast")
	} Catch {
	}
	Do $$$AssertTrue(listed, "the package manager lists the module contrast")
	Do $$$AssertEquals($Get(^Contrast.Config("route")), "", "the instance was installed by the package manager, not started by the Docker route")
	Do $$$AssertEquals($Get(^Contrast.Import("loadMode")), "1", "the install ran with the load on (-Dload=1)")
	Do ..StagesDone()

	Do ##class(Contrast.Test.Import).Counted(.counts)
	Set pairs = ##class(Contrast.Test.Import).#COUNTS
	For i = 1:1:$Length(pairs, ",") {
		Set pair = $Piece(pairs, ",", i), table = $Piece(pair, ":", 1)
		Do $$$AssertEquals($Get(counts(table)), $Piece(pair, ":", 2), "SC_Data." _ table _ " holds " _ $Piece(pair, ":", 2) _ " rows")
	}

	Do ..Answers()
}

/// Every first-start stage has its row, and each reads <code>done</code>.
Method StagesDone()
{
	Do ##class(Contrast.Test.Health).RecordedStages(.recorded)
	Set stages = ##class(Contrast.Test.Health).#STAGES
	For i = 1:1:$Length(stages, ",") {
		Set stage = $Piece(stages, ",", i)
		Do $$$AssertEquals(recorded(stage), "done", "stage " _ stage _ " is done")
	}
}

/// Liveness, readiness and the page, each through the gateway, as a person meets them once the start has ended.
Method Answers()
{
	If ..Call(..Base() _ "/health/live", 0, .status, .type, .text) {
		Do $$$AssertEquals(status, 200, "GET /health/live answers 200")
	}
	If ..Call(..Base() _ "/health/ready", 0, .status, .type, .text) {
		Set body = ..Json(text)
		If $$$AssertTrue($IsObject(body), "GET /health/ready answers JSON") {
			Set failing = ..Failing(body)
			If status = 200 {
				Do $$$AssertEquals(body.state, "ok", "readiness answers 200 with state ok")
				Do $$$AssertEquals(failing, "", "and no check fails")
			} ElseIf ..Before() {
				Do $$$AssertEquals(status, 503, "readiness answers 200, or 503 before " _ ..#READYFROM)
				Do $$$AssertEquals(failing, "bi:not built", "a 503 whose only failing check is bi, not built (" _ failing _ ")")
			} Else {
				Do $$$AssertEquals(status, 200, "readiness answers 200 from " _ ..#READYFROM)
			}
		}
	}

	Set host = $Piece(..Base(), "/contrast/api/v1")
	For path = "/contrast", "/contrast/" {
		If '..Call(host _ path, 0, .status, .type, .text, .location) Continue
		If status = 200 {
			Do $$$AssertTrue(text [ ..#TITLE, "GET " _ path _ " answers the page")
		} Else {
			Do $$$AssertEquals(status, 302, "GET " _ path _ " answers the page or a redirect to it (" _ status _ ")")
			Do $$$AssertEquals($Piece(location, "/", 4, *), "contrast/index.html", "the redirect of " _ path _ " leads to /contrast/index.html (" _ location _ ")")
		}
		If ..Call(host _ path, 1, .status, .type, .text) {
			Do $$$AssertEquals(status, 200, "GET " _ path _ ", followed, answers 200")
			Do $$$AssertTrue($ZConvert(type, "L") [ "text/html", "as HTML (" _ type _ ")")
			Do $$$AssertTrue(text [ ..#TITLE, "and is the page")
		}
	}
}

/// The base address of our routes, the one every instance test calls.
ClassMethod Base() As %String
{
	Quit ##class(Contrast.Test.Health).Base()
}

/// Whether today, in UTC, is before the first day readiness must answer 200 only.
ClassMethod Before() As %Boolean
{
	Quit $Piece($ZTimeStamp, ",") < $ZDateH(..#READYFROM, 3)
}

/// The failing checks of a readiness answer, each <code>id:detail</code>, joined by commas.
ClassMethod Failing(body As %DynamicObject) As %String
{
	Set out = ""
	Set checks = body.%Get("checks")
	Quit:'$IsObject(checks) "no checks"
	Set iter = checks.%GetIterator()
	While iter.%GetNext(, .check) {
		Continue:check.%Get("state")="pass"
		Set out = out _ $ListBuild(check.%Get("id") _ ":" _ check.%Get("detail"))
	}
	Quit $ListToString(out)
}

/// <var>text</var> as JSON, or "" when it is not.
ClassMethod Json(text As %String) As %DynamicAbstractObject
{
	Try {
		Set json = {}.%FromJSON(text)
	} Catch {
		Set json = ""
	}
	Quit json
}

/// GET <var>url</var>, following a redirect when <var>follow</var> is 1. Returns 1 with the status, the content type,
/// the body's text and the <code>Location</code> header, or 0 after a failed assertion.
Method Call(url As %String, follow As %Boolean, Output status As %Integer, Output type As %String, Output text As %String, Output location As %String) As %Boolean
{
	Set (status, type, text, location) = ""
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Timeout = 30, request.FollowRedirect = follow
	Set sc = request.Get(url)
	If '$$$AssertStatusOK(sc, "GET " _ url _ " through the gateway") Quit 0
	Set response = request.HttpResponse
	Set status = response.StatusCode, type = response.ContentType, location = response.GetHeader("LOCATION")
	If $IsObject(response.Data) {
		Do response.Data.Rewind()
		Set text = response.Data.Read(1000000)
	} Else {
		Set text = response.Data
	}
	Quit 1
}

}
