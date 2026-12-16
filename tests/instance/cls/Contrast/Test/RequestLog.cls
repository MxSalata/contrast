/// Instance tests of the request's log line as a real call through the gateway writes it: a refused call can be found
/// in the event log by the correlation id its caller sent, at the level the instance runs at by default.
/// <p>Every call is a read that changes nothing, sent with a correlation id of the test's own, so the lines it looks for
/// are its own.</p>
Class Contrast.Test.RequestLog Extends %UnitTest.TestCase
{

/// A read answered 400 through the gateway, with the caller's own correlation id, writes exactly one request line that
/// holds that id, at <code>info</code>: the method, the path without its query, the status and the time; never the
/// query's value. The same read answered 200 writes no line at <code>info</code>, so the line is the refusal's.
Method TestRefusedReadIsLogged()
{
	Set level = ##class(Contrast.Setup).Setting("CONTRAST_LOG_LEVEL")
	If '$$$AssertEquals(level, "info", "the instance runs at the default level, info") Quit
	Set stamp = $Translate($ZDateTime($ZTimeStamp, 8, 1, 3), ": .")
	Set cid = "c-refused-" _ $Extract(stamp, * - 13, *), value = $Translate($Justify("", 2100), " ", "q")
	Set last = ##class(Contrast.Test.API).LastLogId()
	Do $$$AssertStatusOK(##class(Contrast.Test.API).Http("GET", "/health/live?a=" _ value, cid, .status, .headers, .text), "the call is sent through the gateway")
	Do $$$AssertEquals(status, 400, "a query string over its limit is refused with 400")
	Do $$$AssertEquals($Get(headers("X-CORRELATION-ID")), cid, "and the answer carries the caller's correlation id")
	Set lines = ..Lines(last, cid)
	If '$$$AssertEquals($ListLength(lines), 1, "one log line holds the correlation id (" _ $ListToString(lines, " | ") _ ")") Quit
	Set line = {}.%FromJSON($List(lines, 1))
	Do $$$AssertEquals(line.event _ " " _ line.level _ " " _ line.cid, "request " _ level _ " " _ cid, "it is the request line, at info, with the id")
	Do $$$AssertEquals($Piece(line.detail, " ", 1, 3), "GET /contrast/api/v1/health/live 400", "it names the method, the path and the status")
	Do $$$AssertTrue($Piece(line.detail, " ", 4) ? 1.N1"ms", "and the time the answer took (" _ line.detail _ ")")
	Do $$$AssertNotTrue($List(lines, 1) [ value, "it holds no value of the query")

	// The same read, answered: no line at info.
	Set cid = cid _ "-ok", last = ##class(Contrast.Test.API).LastLogId()
	Do $$$AssertStatusOK(##class(Contrast.Test.API).Http("GET", "/health/live", cid, .status, .headers, .text), "the read is sent again, without the query")
	Do $$$AssertEquals(status, 200, "and answered")
	Do $$$AssertEquals($ListLength(..Lines(last, cid, 3)), 0, "a read answered 200 writes no line at info")
}

/// The texts of the event log's request lines after row <var>after</var> that hold correlation id <var>cid</var>,
/// oldest first, read again for up to <var>seconds</var> seconds until one is there, since the request's process may
/// still be writing it when the answer arrives.
ClassMethod Lines(after As %Integer, cid As %String, seconds As %Integer = 10) As %List
{
	Set t0 = $ZHorolog
	For {
		Set out = ""
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = 'request' AND Text [ ? ORDER BY ID", after, """cid"":""" _ cid _ """")
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		While rs.%Next() { Set out = out _ $ListBuild(rs.Text) }
		Quit:(out '= "")||(($ZHorolog - t0) >= seconds)
		Hang 0.5
	}
	Quit out
}

}
