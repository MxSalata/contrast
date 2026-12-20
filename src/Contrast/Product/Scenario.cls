/// The product's Scenario Analysis calls for Contrast's template <code>ContrastDeliveries</code>: read the template,
/// post it, remove it with its parts, start a run, read a run, read a run's notes, and clean a run up by resolving it
/// with its hold snapshot.
/// <p>The reads, the run and the clean-up are each exactly one call to the product's REST API at the setting
/// <code>CONTRAST_PRODUCT_API_BASE</code>, signed in with the production credential <code>ContrastProductAPI</code>.
/// That account may read templates and run them but not write them, so posting and removing the template go to the
/// product's own template service inside this instance, with the rights of the install that calls them; their answers
/// have the same form. No call runs inside a transaction: with a transaction open nothing is sent.</p>
/// <p>Each method returns a <code>%Status</code> that is an error only when no answer came (no connection, no answer
/// in time, a transaction open), with <var>httpStatus</var> 0. When the product answered the status is OK whatever its
/// HTTP status was, and the caller reads <var>httpStatus</var>. <var>message</var> is <code>""</code> on a 2xx answer,
/// otherwise the HTTP status, a space and the product's own message, at most 500 characters, as
/// <method>Contrast.Product.Issues.Message</method> composes it. Each call writes one <code>info</code> line, event
/// <code>product_call</code>, with only the method, the path, the HTTP status and the milliseconds it took.</p>
Class Contrast.Product.Scenario [ Abstract ]
{

/// The production credential the REST calls sign in with.
Parameter CREDENTIAL = "ContrastProductAPI";

/// The path of the product's Scenario Analysis API below the base.
Parameter API = "scsam/v1/";

/// Seconds a call waits for its answer unless the caller gives another.
Parameter TIMEOUT = 15;

/// The longest <var>message</var> returned, in characters.
Parameter MAXMESSAGE = 500;

/// The parts of the template, in the order they are removed: the template, its three components, then the five
/// rules (rule names are global in the namespace, and a component cannot go while a template uses it). Each element
/// is <code>$ListBuild(path, kind, object name)</code>: the REST path, <code>template</code>, <code>component</code>
/// or <code>rule</code>, and the name the product's template service gives that kind of object.
ClassMethod Parts() As %List
{
	Quit $ListBuild($ListBuild("templates/ContrastDeliveries", "template", ""),
		$ListBuild("transformations/ContrastDeliveriesReceive", "component", "Transformation"),
		$ListBuild("validations/ContrastDeliveriesValid", "component", "Validation"),
		$ListBuild("impacts/ContrastDeliveriesEffect", "component", "Impact"),
		$ListBuild("transformationrules/ContrastReceive", "rule", "TransformationRule"),
		$ListBuild("transformationrules/ContrastHold", "rule", "TransformationRule"),
		$ListBuild("validationrules/ContrastReceiptInSnapshot", "rule", "ValidationRule"),
		$ListBuild("impactrules/ContrastOrdersMadeReady", "rule", "ImpactRule"),
		$ListBuild("impactrules/ContrastReadyOrdersMadeShort", "rule", "ImpactRule"))
}

/// Reads part <var>part</var> (an element of <method>Parts</method>) through the product's template service:
/// <var>httpStatus</var> is 200 when the product holds it, 404 when not.
ClassMethod ReadPart(part As %List, Output httpStatus As %Integer) As %Status
{
	Set httpStatus = 0, kind = $List(part, 2), object = $List(part, 3), name = $Piece($List(part, 1), "/", 2), code = ""
	Try {
		If kind = "template" {
			Do ##class(SC.Core.Analytics.SAM.API.TemplateApiImpl).GetTemplateByName(name, .code)
		} ElseIf kind = "component" {
			Do ##class(SC.Core.Analytics.SAM.API.TemplateComponentApiImpl).GetTemplateComponentByName(object, name, .code)
		} Else {
			Do ##class(SC.Core.Analytics.SAM.API.RuleApiImpl).GetRuleByName(object, name, .code)
		}
	} Catch ex {
		Quit
	}
	Set httpStatus = +code
	Quit $$$OK
}

/// Reads template <var>name</var> with <code>GET scsam/v1/templates/&lt;name&gt;</code>. <var>template</var> is the
/// template as the product holds it, or <code>""</code> when the answer is not a 200 with a JSON object. A template the
/// product does not hold answers 404.
ClassMethod ReadTemplate(name As %String, cid As %String, Output httpStatus As %Integer, Output message As %String, Output template As %DynamicObject) As %Status
{
	Set sc = ..Call("GET", "templates/" _ ..Segment(name), "", cid, ..#TIMEOUT, .httpStatus, .message, .template)
	Set:(httpStatus'=200)||'$IsObject(template)||'template.%IsA("%DynamicObject") template = ""
	Quit sc
}

/// Posts <var>template</var>, as <code>POST scsam/v1/templates</code> would, through the product's template service.
/// A name or a part the product already holds is refused with 400, so the caller removes the parts first. The service
/// writes into the object it is given (each rule's version), and refuses an object holding them, so it gets a copy and
/// <var>template</var> stays as it was.
ClassMethod PostTemplate(template As %DynamicObject, cid As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Set copy = $Select($IsObject(template): ##class(%DynamicObject).%FromJSON(template.%ToJSON()), 1: template)
	Quit ..Local("POST", "templates", copy, "", cid, .httpStatus, .message)
}

/// Removes the template and every part of it, in the order of <method>Parts</method>, as the matching
/// <code>DELETE scsam/v1/...</code> calls would, through the product's template service. A part the product does not
/// hold (404) counts as already gone. Stops at the first refusal: the status is then an error naming the part and the
/// product's answer. <var>detail</var> says what was removed.
ClassMethod DeleteTemplateParts(cid As %String, Output detail As %String) As %Status
{
	Set detail = "", removed = 0, sc = $$$OK, parts = ..Parts(), p = 0
	While $ListNext(parts, p, part) {
		Set path = $List(part, 1)
		Set sc = ..Local("DELETE", path, "", part, cid, .httpStatus, .message)
		If $$$ISERR(sc) Quit
		If httpStatus = 404 Continue
		If (httpStatus < 200) || (httpStatus > 299) {
			Set sc = $$$ERROR($$$GeneralError, "the product refused to remove " _ path _ ": " _ message)
			Quit
		}
		Set removed = removed + 1
	}
	Set detail = removed _ " of " _ $ListLength(parts) _ " parts of the template removed"
	Quit sc
}

/// Starts a run with <code>POST scsam/v1/scenarioanalysis</code> and <var>body</var> (<code>uid</code>,
/// <code>templateName</code>, <code>contexts</code>). <var>answer</var> is the product's answer, or <code>""</code>
/// when it is not JSON. A context value longer than 128 characters is refused with 400.
ClassMethod StartRun(body As %DynamicObject, cid As %String, Output httpStatus As %Integer, Output message As %String, Output answer As %DynamicObject, timeout As %Integer = 10) As %Status
{
	Set sc = ..Call("POST", "scenarioanalysis", body, cid, timeout, .httpStatus, .message, .answer)
	Set:'$IsObject(answer)||'answer.%IsA("%DynamicObject") answer = ""
	Quit sc
}

/// Reads run <var>uid</var> with <code>GET scsam/v1/scenarioanalysis/&lt;uid&gt;</code>, waiting at most
/// <var>timeout</var> seconds. <var>record</var> is the run as the product holds it (<code>status</code>,
/// <code>startTime</code>, <code>endTime</code>, <code>recommendation</code>, <code>contextId</code>,
/// <code>report</code>), or <code>""</code> when the answer is not a 200 with a JSON object.
ClassMethod ReadRun(uid As %String, cid As %String, Output httpStatus As %Integer, Output message As %String, Output record As %DynamicObject, timeout As %Integer = 2) As %Status
{
	Set sc = ..Call("GET", "scenarioanalysis/" _ ..Segment(uid), "", cid, timeout, .httpStatus, .message, .record)
	Set:(httpStatus'=200)||'$IsObject(record)||'record.%IsA("%DynamicObject") record = ""
	Quit sc
}

/// The notes a run's rules wrote on snapshot <var>snapshotId</var> of the run whose context is <var>contextId</var>,
/// read from the product's table in this instance (its REST list takes no filter): <var>notes</var> holds each note's
/// value by its name.
ClassMethod RunNotes(contextId As %String, snapshotId As %String, Output notes As %DynamicObject) As %Status
{
	Set notes = {}, sc = $$$OK
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT parameterName, value FROM SC_Core_Analytics_SAM_Data.ContextParameter WHERE contextId = ? AND snapshotId = ?", contextId, snapshotId)
		If rs.%SQLCODE < 0 {
			Set sc = $$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message)
			Quit
		}
		While rs.%Next() {
			Continue:rs.%GetData(1)=""
			Do notes.%Set(rs.%GetData(1), rs.%GetData(2), "string")
		}
		If rs.%SQLCODE < 0 Set sc = $$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Cleans run <var>uid</var> up with <code>POST scsam/v1/resolvescenarioanalysis</code>, resolving it with its hold
/// snapshot <var>holdSnapshotId</var>: the product then marks the run's other snapshots inactive and keeps them, with
/// their tables in the namespace's package SAM, and keeps the hold snapshot, which received nothing. Live data is not
/// touched. The product
/// reads the run's id from <code>scenarioanalysisId</code> (that spelling only); a run already resolved answers 400.
ClassMethod CleanRun(uid As %String, holdSnapshotId As %String, cid As %String, Output httpStatus As %Integer, Output message As %String, timeout As %Integer = 15) As %Status
{
	Quit ..Call("POST", "resolvescenarioanalysis", {"scenarioanalysisId": (uid), "snapshotId": (holdSnapshotId)}, cid, timeout, .httpStatus, .message)
}

/// A template write through the product's own template service in this instance: <var>method</var>
/// <code>POST</code> of the template <var>payload</var>, or <code>DELETE</code> of <var>part</var> (an element of
/// <method>Parts</method>). The answer is read as the REST call's would be; one <code>product_call</code> line.
ClassMethod Local(method As %String, path As %String, payload As %DynamicObject, part As %List, cid As %String, Output httpStatus As %Integer, Output message As %String) As %Status [ Private ]
{
	Set httpStatus = 0, message = "", sc = $$$OK, started = $ZHorolog
	Try {
		If $TLevel > 0 {
			Set sc = $$$ERROR($$$GeneralError, "A product call was made inside a transaction; nothing was sent.")
			Set message = "0 no call made: a product call never runs inside a transaction"
			Quit
		}
		Set code = ""
		If method = "POST" {
			Set answer = ##class(SC.Core.Analytics.SAM.API.TemplateApiImpl).CreateTemplate(payload, .code)
		} Else {
			Set kind = $List(part, 2), object = $List(part, 3), name = $Piece($List(part, 1), "/", 2)
			If kind = "template" {
				Set answer = ##class(SC.Core.Analytics.SAM.API.TemplateApiImpl).DeleteTemplate(name, .code)
			} ElseIf kind = "component" {
				Set answer = ##class(SC.Core.Analytics.SAM.API.TemplateComponentApiImpl).DeleteTemplateComponent(object, name, .code)
			} Else {
				Set answer = ##class(SC.Core.Analytics.SAM.API.RuleApiImpl).DeleteRule(object, name, .code)
			}
		}
		Set httpStatus = +code
		Set:'$IsObject(answer) answer = ""
		Set:(httpStatus < 200)||(httpStatus > 299) message = $Extract(##class(Contrast.Product.Issues).Message(httpStatus, answer), 1, ..#MAXMESSAGE)
	} Catch ex {
		Set sc = ex.AsStatus(), httpStatus = 0
		Set message = "0 no call made: " _ $Extract(..ErrorText(sc), 1, ..#MAXMESSAGE - 15)
	}
	Set ms = ($ZHorolog - started) * 1000 \ 1
	Do ##class(Contrast.Log).Write("info", "product_call", method _ " " _ ..#API _ path _ " " _ httpStatus _ " " _ ms _ "ms", cid)
	Quit sc
}

/// One REST call: <var>method</var> on <var>path</var> below the API, with <var>payload</var> as JSON when it is an
/// object, waiting at most <var>timeout</var> seconds. <var>body</var> is the answer as JSON, or "".
ClassMethod Call(method As %String, path As %String, payload As %DynamicObject, cid As %String, timeout As %Integer, Output httpStatus As %Integer, Output message As %String, Output body As %DynamicAbstractObject) As %Status [ Private ]
{
	Set httpStatus = 0, message = "", body = "", sc = $$$OK, sent = ""
	Set started = $ZHorolog
	Try {
		If $TLevel > 0 {
			Set sc = $$$ERROR($$$GeneralError, "A product call was made inside a transaction; nothing was sent.")
			Set message = "0 no call made: a product call never runs inside a transaction"
			Quit
		}
		Set request = ..Request(timeout, .message, .base)
		If '$IsObject(request) {
			Set sc = $$$ERROR($$$GeneralError, message)
			Set message = "0 " _ message
			Quit
		}
		Set sent = base _ "/" _ ..#API _ path
		If $IsObject(payload) {
			Set request.ContentType = "application/json"
			Do request.EntityBody.Write(payload.%ToJSON())
		}
		Set status = request.Send(method, sent)
		If $$$ISERR(status) {
			Set reason = $Select($System.Status.Equals(status, 6059): "could not connect", 1: "no answer within " _ request.Timeout _ " s")
			Set message = "0 the product did not answer: " _ reason
			Set sc = $$$ERROR($$$GeneralError, "The product did not answer " _ method _ " " _ ..#API _ $Piece(path, "?") _ ": " _ reason _ ".")
			Quit
		}
		Set httpStatus = request.HttpResponse.StatusCode
		Set body = ..Answer(request.HttpResponse)
		Set:(httpStatus < 200)||(httpStatus > 299) message = $Extract(##class(Contrast.Product.Issues).Message(httpStatus, body), 1, ..#MAXMESSAGE)
	} Catch ex {
		Set sc = ex.AsStatus()
		Set message = "0 no call made: " _ $Extract(..ErrorText(sc), 1, ..#MAXMESSAGE - 15)
	}
	Set:'$IsObject(body) body = ""
	Set ms = ($ZHorolog - started) * 1000 \ 1
	Do ##class(Contrast.Log).Write("info", "product_call", method _ " " _ $Select(sent '= "": sent, 1: ..#API _ path) _ " " _ httpStatus _ " " _ ms _ "ms", cid)
	Quit sc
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

/// A request to the product, signed in with the credential, waiting at most <var>timeout</var> seconds, or "" with
/// <var>why</var> saying in our own words why there is none. <var>basePath</var> is the base's path (for example
/// <code>/api/SC</code>). An https address is reached only through
/// <method>Contrast.Product.Issues.Secure</method>. It sends no Accept header: the Scenario Analysis API answers 406 to
/// <code>Accept: application/json</code>. Nothing is sent.
ClassMethod Request(timeout As %Integer, Output why As %String, Output basePath As %String) As %Net.HttpRequest [ Private ]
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
	If (scheme = "https") && '##class(Contrast.Product.Issues).Secure(request, .why) {
		Set why = "no call made: " _ why
		Quit ""
	}
	Set request.Username = credential.Username, request.Password = credential.Password
	Set request.Timeout = $Select(+$Get(timeout) > 0: +timeout, 1: ..#TIMEOUT)
	Quit request
}

/// <var>name</var> as one segment of a path, escaped so it cannot change the path.
ClassMethod Segment(name As %String) As %String [ Private ]
{
	Quit $ZConvert(name, "O", "URL")
}

/// The text of a status without its error number.
ClassMethod ErrorText(sc As %Status) As %String [ Private ]
{
	Set text = $System.Status.GetErrorText(sc)
	Set:text?1"ERROR #"1.N1": ".E text = $Piece(text, ": ", 2, *)
	Quit text
}

}
