/// The product's issue calls that the shortage loop makes: create an issue, read it, start its analysis, send the
/// planner's choice and close it, and find the issues an issue KPI of ours raised; and the one delete, of a closed
/// issue a KPI of ours raised, that an administrator's command makes.
/// <p>Each method makes exactly one call to the product's REST API at the setting <code>CONTRAST_PRODUCT_API_BASE</code>,
/// read through <class>Contrast.Setup</class> at each call, signed in with the production credential
/// <code>ContrastProductAPI</code>. It never runs inside a transaction: the call waits on the product for seconds, and
/// no lock or open transaction of ours may wait with it. An https address is reached only through the install's own
/// client configuration, with the server's name checked against its certificate (<method>Secure</method>).</p>
/// <p>Every method returns a <code>%Status</code> that is an error only when no answer came (no connection, or no
/// answer in time), with <var>httpStatus</var> 0. When the product answered, the status is OK whatever the HTTP status
/// was, and the caller reads <var>httpStatus</var>. <var>message</var> is <code>""</code> on a 2xx answer, otherwise the
/// HTTP status, a space and the product's own <code>Message</code> (or, when that is empty, the text of the answer's first
/// error), at most 500 characters: it is meant for a hand-off's
/// <code>lastError</code>, and it never holds a header, the credential or a request body.</p>
/// <p>Each call writes one <code>info</code> line, event <code>product_call</code>, with only the method, the path, the
/// HTTP status, the milliseconds it took and the caller's transaction level (<code>tlevel=0</code> outside any
/// transaction): never a body and never the product's text.</p>
Class Contrast.Product.Issues [ Abstract ]
{

/// The production credential the calls sign in with.
Parameter CREDENTIAL = "ContrastProductAPI";

/// Seconds a call may wait for its answer. An issue read waits up to 5 seconds while the product records a choice, and
/// recording a choice or closing an issue in workflow takes 5 seconds itself, so every call has room for both.
Parameter TIMEOUT = 15;

/// The longest <var>message</var> returned, in characters.
Parameter MAXMESSAGE = 500;

/// Creates an issue with <code>POST scdata/v1/issues</code> and the body <var>issue</var> as the caller built it
/// (for a shortage: <code>uid</code>, <code>triggerType</code>, <code>impactedObjectType</code>,
/// <code>impactedObjectId</code>, <code>severity</code> and <code>processName</code>). <var>body</var> is the product's
/// answer when it is JSON. A uid that already exists answers 400: the caller reads the issue to tell its state.
ClassMethod Create(issue As %DynamicObject, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output body As %DynamicObject) As %Status
{
	Quit ..Call("POST", "scdata/v1/issues", issue, correlationId, .httpStatus, .message, .body)
}

/// Reads the issue <var>uid</var> with <code>GET scdata/v1/issues/&lt;uid&gt;</code>. <var>issue</var> is the issue
/// as the product holds it now, with its <code>latestAnalysis</code> when it has one; <code>""</code> when the answer
/// is not a 200 with JSON. The read waits <var>timeout</var> seconds at most (the class's
/// <parameter>TIMEOUT</parameter> unless the caller gives a shorter bound, as the read behind the product's record
/// does), and the message of a read with no answer names that bound.
/// <p>With <code>CONTRAST_TEST_MODE</code> 1, a delay set by <method>TestDelay</method> holds the read back first: a
/// delay as long as the bound or longer sends nothing and answers as a read with no answer in that time.</p>
/// <p>The bound is the request's own <code>Timeout</code>, which limits each wait of the read (for the connection, and
/// for each part of the answer), not the read as a whole: a server that answers a little at a time can take longer.</p>
ClassMethod Read(uid As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output issue As %DynamicObject, timeout As %Integer = "") As %Status
{
	Set sc = ..Call("GET", "scdata/v1/issues/" _ ..Segment(uid), "", correlationId, .httpStatus, .message, .issue, timeout, ..Delay())
	Set:httpStatus'=200 issue = ""
	Quit sc
}

/// Test hook: from now on, issue reads (<method>Read</method>) wait <var>seconds</var> before they are sent, as a
/// product that is slow to answer would make them wait; 0 ends the delay. With <var>process</var> given, only the reads
/// of that process (its <code>$Job</code>) wait, so a test holds back its own reads and leaves the production's alone;
/// without it, every issue read of the instance waits, the production's own included, until the delay is ended.
/// <code>TestDelay(0)</code> ends every delay set, also one left by a test that was stopped before its end; the
/// uninstall removes them with the rest of <code>^Contrast.</code>. Refused, and nothing changed, unless
/// <code>CONTRAST_TEST_MODE</code> is 1.
ClassMethod TestDelay(seconds As %Numeric, process As %String = "") As %Status
{
	If '..TestMode() Quit $$$ERROR($$$GeneralError, "test hooks are off (CONTRAST_TEST_MODE is not 1)")
	If (seconds '= +seconds) || (seconds < 0) Quit $$$ERROR($$$GeneralError, "a delay is a number of seconds, 0 or more")
	If (process '= "") && (process '? 1.N) Quit $$$ERROR($$$GeneralError, "a process is given by its number")
	If process = "" {
		If seconds = 0 {
			Kill ^Contrast.TestDelay("issueRead")
		} Else {
			Set ^Contrast.TestDelay("issueRead") = seconds
		}
	} ElseIf seconds = 0 {
		Kill ^Contrast.TestDelay("issueRead", process)
	} Else {
		Set ^Contrast.TestDelay("issueRead", process) = seconds
	}
	Quit $$$OK
}

/// The delay <method>TestDelay</method> set for this process, else the one set for every process, in seconds; 0 when
/// none is set or the test hooks are off.
ClassMethod Delay() As %Numeric [ Private ]
{
	If '$Data(^Contrast.TestDelay("issueRead")) Quit 0
	If '..TestMode() Quit 0
	If $Data(^Contrast.TestDelay("issueRead", $Job), seconds) # 2 Quit +seconds
	Quit +$Get(^Contrast.TestDelay("issueRead"))
}

/// Whether the test hooks are on: <code>CONTRAST_TEST_MODE</code> is 1. A setting that cannot be read is "off".
ClassMethod TestMode() As %Boolean [ Private ]
{
	Set on = 0
	Try {
		Set on = (##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1")
	} Catch {
		Set on = 0
	}
	Quit on
}

/// Starts the analysis of issue <var>uid</var> with <code>POST scbi/v1/runissueanalysis/&lt;uid&gt;</code>, naming
/// the production item <var>processName</var> in the body. The product starts the analysis of an issue that names its
/// process by itself, so the raise handlers call this once at most, and only while the issue reads <code>open</code>
/// with no analysis yet: on an issue in <code>workflow</code> the product would restart the analysis and cancel the
/// planner's open task.
ClassMethod RunAnalysis(uid As %String, processName As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Quit ..Call("POST", "scbi/v1/runissueanalysis/" _ ..Segment(uid), {"processName": (processName)}, correlationId, .httpStatus, .message)
}

/// Sends the planner's choice for issue <var>uid</var> with <code>POST scbi/v1/completeissueworkflow/&lt;uid&gt;</code>:
/// <var>letter</var> is the option's letter, and the comment is <var>comment</var> followed by the correlation id in
/// brackets, so the product's record of the choice names the request that made it. The product answers after about
/// 5 seconds, once our analysis process has reported the action.
ClassMethod CompleteWorkflow(uid As %String, letter As %String, comment As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Set body = {"comment": (..WithId(comment, correlationId)), "selectedOption": (letter)}
	Quit ..Call("POST", "scbi/v1/completeissueworkflow/" _ ..Segment(uid), body, correlationId, .httpStatus, .message)
}

/// Closes issue <var>uid</var> with <code>POST scbi/v1/closeissue/&lt;uid&gt;</code>. The comment is <var>note</var>
/// followed by the correlation id in brackets, so the product's <code>resolutionNote</code> starts with the note. The
/// product cancels the issue's open decision task, and the analysis process waiting on it ends.
ClassMethod Close(uid As %String, note As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Quit ..Call("POST", "scbi/v1/closeissue/" _ ..Segment(uid), {"comment": (..WithId(note, correlationId))}, correlationId, .httpStatus, .message)
}

/// Deletes issue <var>uid</var> with <code>DELETE scdata/v1/issues/&lt;uid&gt;</code>; the product answers 200 when it
/// deleted the issue. A closed issue that an issue KPI raised keeps that KPI from raising another for the same record
/// while it exists, and deleting it frees the record. Only <class>Contrast.Operator</class>'s
/// <method>Contrast.Operator.ForgetKpiIssues</method> calls it, and only for a closed KPI issue of ours.
ClassMethod Delete(uid As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Quit ..Call("DELETE", "scdata/v1/issues/" _ ..Segment(uid), "", correlationId, .httpStatus, .message)
}

/// Lists the open issues KPI <var>kpiName</var> raised, with <code>GET scdata/v1/issues?triggerObjectId=&lt;name&gt;</code>:
/// <var>uids</var> holds the uid of each issue of that KPI whose <code>status</code> is not <code>closed</code>, and is
/// empty when the answer is not a 200 with a JSON array. The product keeps a KPI's issues open when the KPI's
/// definition is deleted, so the uninstall closes these before it deletes it.
ClassMethod OpenForKpi(kpiName As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output uids As %List) As %Status
{
	Set uids = ""
	Set sc = ..Call("GET", "scdata/v1/issues?triggerObjectId=" _ $ZConvert(kpiName, "O", "URL"), "", correlationId, .httpStatus, .message, .body)
	Quit:((httpStatus '= 200) || '$IsObject(body)) sc
	Quit:'body.%IsA("%DynamicArray") sc
	Set iter = body.%GetIterator()
	While iter.%GetNext(, .issue) {
		Continue:'$IsObject(issue)
		Continue:(issue.%Get("triggerObjectId") '= kpiName)
		Continue:(issue.%Get("status") = "closed")
		Set uids = uids _ $ListBuild(issue.%Get("uid"))
	}
	Quit sc
}

/// The issues our issue KPI raised for one record, whatever their status, with <code>GET scdata/v1/issues</code> and
/// four filters: <code>triggerType=KPI</code>, <code>triggerObjectId</code> the KPI of <var>objectType</var>,
/// <code>impactedObjectType</code> <var>objectType</var> and <code>impactedObjectId</code> <var>objectId</var>.
/// <var>objectType</var> is <code>Product</code> (the KPI <code>ContrastDecisionRequired</code>, with a part id) or
/// <code>Location</code> (the KPI <code>ContrastDampSpell</code>, with a location id); for any other value nothing is
/// sent, the status is an error, <var>httpStatus</var> is 0 and <var>message</var> says why.
/// <p>On a 200 with a JSON list, <var>issues</var> holds <code>{"uid", "status"}</code> for each issue returned that
/// <method>IsKpiRecord</method> accepts, in the product's order, and is an empty list when none is; otherwise it is
/// <code>""</code>. The product ignores a filter whose name it does not know and answers as if it had not been sent,
/// so the filter names come from this method's own text, never from an argument, and every record returned is checked
/// again here.</p>
ClassMethod FindKpiIssues(objectType As %String, objectId As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output issues As %DynamicArray) As %Status
{
	Set issues = "", httpStatus = 0, message = ""
	Set kpiName = ..KpiOf(objectType)
	If kpiName = "" {
		Set message = $Extract("0 no call made: no KPI issue search for " _ objectType, 1, ..#MAXMESSAGE)
		Quit $$$ERROR($$$GeneralError, "There is no KPI issue search for the object type " _ objectType _ "; nothing was sent.")
	}
	Set query = "triggerType=KPI&triggerObjectId=" _ kpiName _ "&impactedObjectType=" _ objectType _ "&impactedObjectId=" _ $ZConvert(objectId, "O", "URL")
	Set sc = ..Call("GET", "scdata/v1/issues?" _ query, "", correlationId, .httpStatus, .message, .body)
	Quit:((httpStatus '= 200) || '$IsObject(body)) sc
	Quit:'body.%IsA("%DynamicArray") sc
	Set issues = []
	Set iter = body.%GetIterator()
	While iter.%GetNext(, .issue) {
		Continue:'..IsKpiRecord(issue, kpiName, objectType, objectId)
		Do issues.%Push({"uid": (issue.%Get("uid")), "status": (issue.%Get("status"))})
	}
	Quit sc
}

/// 1 when <var>record</var>, one issue as the product returns it, was raised by KPI <var>kpiName</var> for the record
/// <var>objectType</var> <var>objectId</var>: its <code>triggerType</code> is <code>KPI</code>, its
/// <code>triggerObjectId</code> is <var>kpiName</var> whatever the case (the product matches that filter without regard
/// to case), and its <code>impactedObjectType</code> and <code>impactedObjectId</code> are the record's.
ClassMethod IsKpiRecord(record, kpiName As %String, objectType As %String, objectId As %String) As %Boolean
{
	Quit:'$IsObject(record) 0
	Quit:'record.%IsA("%DynamicObject") 0
	Quit:(record.%Get("triggerType") '= "KPI") 0
	Quit:($ZConvert(record.%Get("triggerObjectId"), "L") '= $ZConvert(kpiName, "L")) 0
	Quit:(record.%Get("impactedObjectType") '= objectType) 0
	Quit (record.%Get("impactedObjectId") = objectId)
}

/// The issue KPI that raises issues on records of <var>objectType</var>, or <code>""</code> for a type no KPI of ours
/// watches.
ClassMethod KpiOf(objectType As %String) As %String [ Private ]
{
	Quit $Case(objectType, "Product": "ContrastDecisionRequired", "Location": "ContrastDampSpell", : "")
}

/// One call to the product: <var>method</var> on <var>path</var> (below the base) with the JSON <var>payload</var>
/// when it is an object, waiting <var>timeout</var> seconds at most (<parameter>TIMEOUT</parameter> when it is not a
/// positive number), after a test's <var>delay</var> when one is given. Fills <var>httpStatus</var>,
/// <var>message</var> and <var>body</var> as the class description says, and writes the one
/// <code>product_call</code> line.
ClassMethod Call(method As %String, path As %String, payload As %DynamicObject, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output body As %DynamicObject, timeout As %Integer = "", delay As %Numeric = 0) As %Status [ Private ]
{
	Set httpStatus = 0, message = "", body = "", sc = $$$OK, sent = "", level = $TLevel
	Set bound = $Select(+timeout > 0: +timeout, 1: ..#TIMEOUT)
	Set started = $ZHorolog
	Try {
		If level > 0 {
			Set sc = $$$ERROR($$$GeneralError, "A product call was made inside a transaction; nothing was sent.")
			Set message = "0 no call made: a product call never runs inside a transaction"
			Quit
		}
		Set request = ..Request(.message, .base, bound)
		If '$IsObject(request) {
			Set sc = $$$ERROR($$$GeneralError, message)
			Set message = "0 " _ message
			Quit
		}
		Set sent = base _ "/" _ path
		If $IsObject(payload) {
			Set request.ContentType = "application/json"
			Do request.EntityBody.Write(payload.%ToJSON())
		}
		If delay > 0 {
			// A test's slow product: the wait counts against the bound, and a wait that uses all of it sends nothing.
			Hang $Select(delay < bound: delay, 1: bound)
			Set left = bound - delay
			If left <= 0 {
				Set message = "0 the product did not answer: no answer within " _ bound _ " s"
				Set sc = $$$ERROR($$$GeneralError, "The product did not answer " _ method _ " " _ path _ ": no answer within " _ bound _ " s.")
				Quit
			}
			Set request.Timeout = $Select(left < 1: 1, 1: left \ 1)
		}
		Set status = request.Send(method, sent)
		If $$$ISERR(status) {
			Set reason = $Select($System.Status.Equals(status, 6059): "could not connect", 1: "no answer within " _ bound _ " s")
			Set message = "0 the product did not answer: " _ reason
			Set sc = $$$ERROR($$$GeneralError, "The product did not answer " _ method _ " " _ path _ ": " _ reason _ ".")
			Quit
		}
		Set httpStatus = request.HttpResponse.StatusCode
		Set answer = ..Answer(request.HttpResponse)
		Set body = answer
		Set:(httpStatus < 200)||(httpStatus > 299) message = ..Message(httpStatus, answer)
	} Catch ex {
		Set sc = ex.AsStatus()
		Set message = "0 no call made: " _ $Extract(..ErrorText(sc), 1, ..#MAXMESSAGE - 15)
	}
	Set:'$IsObject(body) body = ""
	Set ms = ($ZHorolog - started) * 1000 \ 1
	Do ##class(Contrast.Log).Write("info", "product_call", method _ " " _ $Select(sent '= "": sent, 1: path) _ " " _ httpStatus _ " " _ ms _ "ms tlevel=" _ level, correlationId)
	Quit sc
}

/// The <var>message</var> of an answer that is not 2xx: the HTTP status, a space and the answer's
/// <code>Message</code>, or, when that is empty, the text of its first error; the status alone when the answer holds
/// neither or is not a JSON object. At most <parameter>MAXMESSAGE</parameter> characters.
ClassMethod Message(httpStatus As %Integer, answer) As %String
{
	Set text = ""
	Set:$IsObject(answer)&&answer.%IsA("%DynamicObject") text = answer.%Get("Message")
	Set:$IsObject(text) text = ""
	// Some answers leave Message empty and name the fault only in their first error, as the 500 while an
	// analysis runs does (GetIssueById), and the caller tells "not yet" from a real fault by that text.
	If (text = "") && $IsObject(answer) && answer.%IsA("%DynamicObject") {
		Set errors = answer.%Get("errors")
		If $IsObject(errors) && errors.%IsA("%DynamicArray") {
			Set first = errors.%Get(0)
			Set:$IsObject(first)&&first.%IsA("%DynamicObject") text = first.%Get("error")
			Set:$IsObject(text) text = ""
		}
	}
	Quit $Extract($ZStrip(httpStatus _ " " _ text, ">W"), 1, ..#MAXMESSAGE)
}

/// The product's answer as JSON, or "" when it sent none or sent something else.
ClassMethod Answer(response As %Net.HttpResponse) As %DynamicAbstractObject [ Private ]
{
	Set data = response.Data
	Quit:'$IsObject(data) ""
	Quit:data.Size=0 ""
	Try {
		Do data.Rewind()
		Set answer = {}.%FromJSON(data)
	} Catch {
		Set answer = ""
	}
	Quit answer
}

/// A request to the product, signed in with the credential, waiting <var>timeout</var> seconds at most (the class's
/// timeout when it is not a positive number), or "" with <var>why</var> saying in our own words why there is none.
/// <var>basePath</var> is the base's path (for example <code>/api/SC</code>). Nothing is sent.
ClassMethod Request(Output why As %String, Output basePath As %String, timeout As %Integer = "") As %Net.HttpRequest [ Private ]
{
	Set why = "", basePath = ""
	Set base = ##class(Contrast.Setup).Setting("CONTRAST_PRODUCT_API_BASE")
	Set scheme = $ZConvert($Piece(base, "://"), "L"), rest = $Piece(base, "://", 2, *)
	If ((scheme '= "http") && (scheme '= "https")) || (rest = "") {
		Set why = "no call made: CONTRAST_PRODUCT_API_BASE is not an http or https address"
		Quit ""
	}
	Set credential = ##class(Ens.Config.Credentials).%OpenId(..#CREDENTIAL)
	If '$IsObject(credential) {
		Set why = "no call made: the credential " _ ..#CREDENTIAL _ " is missing"
		Quit ""
	}
	Set hostPort = $Piece(rest, "/"), basePath = "/" _ $Piece(rest, "/", 2, *)
	Set:$Extract(basePath, *)="/" basePath = $Extract(basePath, 1, *-1)
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(hostPort, ":")
	Set request.Port = $Select($Piece(hostPort, ":", 2) '= "": $Piece(hostPort, ":", 2), scheme = "https": 443, 1: 80)
	If (scheme = "https") && '..Secure(request, .why) {
		Set why = "no call made: " _ why
		Quit ""
	}
	Set request.Username = credential.Username, request.Password = credential.Password
	Set request.Timeout = $Select(+timeout > 0: +timeout, 1: ..#TIMEOUT)
	Do request.SetHeader("Accept", "application/json")
	Quit request
}

/// Where a call made now would go and how, without sending anything and without the credential: <method>Describe</method>
/// of the request a call waiting <var>timeout</var> seconds at most would make, or "" with <var>why</var> saying why
/// it would make none.
ClassMethod Target(Output why As %String, timeout As %Integer = "") As %DynamicObject
{
	Set request = ..Request(.why, .path, timeout)
	Quit ..Describe(request, path)
}

/// The connection of <var>request</var>, one of the requests the product's clients make, as an object that holds no
/// credential: <code>https</code> and <code>checkServerIdentity</code> (0 or 1), <code>sslConfiguration</code>,
/// <code>server</code>, <code>port</code>, <code>path</code> (<var>path</var>, the base's path) and <code>timeout</code>
/// in seconds. "" when <var>request</var> is not a request.
ClassMethod Describe(request As %Net.HttpRequest, path As %String) As %DynamicObject
{
	If '$IsObject(request) Quit ""
	Set target = {"server": (request.Server), "port": (+request.Port), "path": (path), "sslConfiguration": (request.SSLConfiguration)}
	Do target.%Set("https", +request.Https, "number"), target.%Set("checkServerIdentity", +request.SSLCheckServerIdentity, "number")
	Do target.%Set("timeout", +request.Timeout, "number")
	Quit target
}

/// Makes <var>request</var> a secure one over the install's client configuration (<code>Contrast.Setup</code>'s
/// <code>CLIENTSSL</code>), checking the server's name against its certificate: the one way the product's clients
/// (issues, KPIs, attributes, inventory) reach an https address, since the configurations the image comes with accept
/// any certificate. Returns 0, and leaves <var>request</var> as it was, with <var>why</var> saying what is missing,
/// when that configuration cannot verify a server (<method>Contrast.Weather.Live.Tls</method>).
ClassMethod Secure(request As %Net.HttpRequest, Output why As %String) As %Boolean
{
	Set why = "", config = ##class(Contrast.Setup).#CLIENTSSL
	If '##class(Contrast.Weather.Live).Tls(config, .why) Quit 0
	Set request.Https = 1, request.SSLConfiguration = config, request.SSLCheckServerIdentity = 1
	Quit 1
}

/// <var>text</var> followed by the correlation id in brackets, as the product keeps it in the issue's record.
ClassMethod WithId(text As %String, correlationId As %String) As %String [ Private ]
{
	Quit:correlationId="" text
	Quit text _ " (cid " _ correlationId _ ")"
}

/// <var>uid</var> as one segment of a path: our uids hold only letters, digits and hyphens, and anything else is
/// escaped so it cannot change the path.
ClassMethod Segment(uid As %String) As %String [ Private ]
{
	Quit $ZConvert(uid, "O", "URL")
}

/// The text of a status without its error number.
ClassMethod ErrorText(sc As %Status) As %String [ Private ]
{
	Set text = $System.Status.GetErrorText(sc)
	Set:text?1"ERROR #"1.N1": ".E text = $Piece(text, ": ", 2, *)
	Quit text
}

}
