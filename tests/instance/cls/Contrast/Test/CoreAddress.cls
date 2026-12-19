/// The address the core suite reads Contrast's own API at (<class>Contrast.Test.Core.Friday</class>, run by
/// zpm "test contrast -only"): an http address is reached on its own port, or 80; an https address over TLS on its own
/// port, or 443, through the product clients' own secure request, which checks the server's name against its
/// certificate; and where the install's client configuration cannot verify a server, no request is made and the reason
/// is given. Each case is a request object of its own, so no HTTP is needed.
Class Contrast.Test.CoreAddress Extends %UnitTest.TestCase
{

/// 1 when this test loaded the core suite's class, so it is taken away again at the end.
Property Loaded As %Boolean [ InitialExpression = 0 ];

/// The core suite is in the image beside the application, and is loaded only when the package manager runs it: it is
/// loaded here from that copy when the instance does not hold it yet.
Method OnBeforeAllTests() As %Status
{
	If ##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Test.Core.Friday") Quit $$$OK
	Set sc = $System.OBJ.Load("/opt/contrast/app/tests/core/Contrast/Test/Core/Friday.cls", "ck-d")
	Set ..Loaded = $System.Status.IsOK(sc)
	Quit sc
}

Method OnAfterAllTests() As %Status
{
	If ..Loaded Quit $System.OBJ.Delete("Contrast.Test.Core.Friday", "-d")
	Quit $$$OK
}

/// An https address: a secure request to its server on 443, over the install's client configuration with the server's
/// name checked; or, where that configuration cannot verify a server, no request and the reason it cannot.
Method TestHttps()
{
	Set config = ##class(Contrast.Setup).#CLIENTSSL
	Set can = ##class(Contrast.Weather.Live).Tls(config, .cannot)
	Set request = ##class(Contrast.Test.Core.Friday).Request("https://contrast.example/contrast/api/v1", .path, .why)
	Do $$$AssertEquals($IsObject(request), can, "a request is made exactly when the client configuration can verify a server")
	If 'can {
		Do $$$AssertTrue(why '= "", "the reason no request is made: "_why)
		Quit
	}
	Do $$$AssertEquals(request.Server, "contrast.example", "the server")
	Do $$$AssertEquals(request.Https, 1, "over TLS")
	Do $$$AssertEquals(request.Port, 443, "on 443, https's own port")
	Do $$$AssertEquals(request.SSLConfiguration, config, "through the install's client configuration")
	Do $$$AssertEquals(request.SSLCheckServerIdentity, 1, "with the server's name checked against its certificate")
	Do $$$AssertEquals(path, "/contrast/api/v1", "the address's path")
	Set other = ##class(Contrast.Test.Core.Friday).Request("HTTPS://contrast.example:8443/contrast/api/v1", .path)
	Do $$$AssertEquals(other.Port, 8443, "an https address's own port")
	Do $$$AssertEquals(other.Https, 1, "the scheme read in either case")
}

/// An http address: a plain request to its server on the address's own port, or 80.
Method TestHttp()
{
	Set request = ##class(Contrast.Test.Core.Friday).Request("http://localhost:52773/contrast/api/v1", .path, .why)
	Do $$$AssertTrue($IsObject(request), "a request is made")
	Do $$$AssertEquals(request.Server, "localhost", "the server")
	Do $$$AssertNotTrue(request.Https, "not over TLS")
	Do $$$AssertEquals(request.Port, 52773, "on the address's own port")
	Do $$$AssertEquals(path, "/contrast/api/v1", "the address's path")
	Do $$$AssertEquals(why, "", "no reason given")
	Set request = ##class(Contrast.Test.Core.Friday).Request("http://contrast.example/contrast/api/v1", .path)
	Do $$$AssertEquals(request.Port, 80, "on 80, http's own port, where the address names none")
	Do $$$AssertNotTrue(request.Https, "not over TLS")
}

}
