/// The product's KPI calls: read, post, replace and remove a KPI definition, list the names posted, read a KPI's
/// values (whole, or one row per supplier), and force the product's issue check for an issue KPI; and, with no product
/// call, our seven KPI files in <code>config/kpi/</code>, the names to post under the switches in force, and the
/// comparison of a stored definition with ours.
/// <p>Each product call is exactly one call to the product's REST API at the setting
/// <code>CONTRAST_PRODUCT_API_BASE</code>, read through <class>Contrast.Setup</class> at each call, signed in with the
/// production credential <code>ContrastProductAPI</code>. It never runs inside a transaction: with a transaction open
/// nothing is sent.</p>
/// <p>The methods that take <var>httpStatus</var> and <var>message</var> return a <code>%Status</code> that is an error
/// only when no answer came (no connection, no answer in time, or a transaction open), with <var>httpStatus</var> 0.
/// When the product answered, the status is OK whatever the HTTP status was, and the caller reads
/// <var>httpStatus</var>. <var>message</var> is <code>""</code> on a 2xx answer, otherwise the HTTP status, a space and
/// the product's own <code>Message</code> (or, when that is empty, the text of the answer's first error), at most 500
/// characters, as <method>Contrast.Product.Issues.Message</method> composes it: it is meant for a hand-off's
/// <code>lastError</code>,
/// and it never holds a header, the credential or a request body. <method>PostFile</method> returns a
/// <var>detail</var> in our own words only, never the product's text, because a stage's detail reaches the readiness
/// route.</p>
/// <p>Each call writes one <code>info</code> line, event <code>product_call</code>, with only the method, the path, the
/// HTTP status and the milliseconds it took: never a body and never the product's text.</p>
Class Contrast.Product.Kpi [ Abstract ]
{

/// The production credential the calls sign in with.
Parameter CREDENTIAL = "ContrastProductAPI";

/// The issue KPI that raises a part's decision issue, over the late cube on the product's records. Code that names
/// this KPI reads it here.
Parameter DECISIONKPI = "ContrastDecisionRequired";

/// The issue KPI that raises a location's damp-spell issue, over the late cube on the product's locations.
Parameter DAMPKPI = "ContrastDampSpell";

/// Seconds a call may wait for its answer. A forced issue check on a cube of a few hundred rows answers in well under
/// a second; the rest is room for a busy instance. A caller on a page's path passes a shorter one where it can.
Parameter TIMEOUT = 15;

/// The longest <var>message</var> returned, in characters.
Parameter MAXMESSAGE = 500;

/// The folder below the module's root, or the image's application folder, that holds one file per KPI.
Parameter SUBFOLDER = "config/kpi/";

/// Forces the product's issue check for issue KPI <var>kpiName</var> with <code>POST scbi/v1/kpiissues</code> and the
/// body <code>{"kpi": kpiName}</code>: the product raises an issue for each record its KPI now counts that has none,
/// and closes, as no longer valid, the open issues of records it no longer counts. It reads the KPI's cube as last
/// built, so a caller rebuilds the cube first.
/// <p><var>answer</var> holds the four counts of the product's answer, <code>totalImpactedRecords</code>,
/// <code>newIssue</code>, <code>existIssue</code> and <code>closedIssue</code>, each a whole number (0 for a count the
/// product left out), on a 2xx answer with JSON; otherwise it is <code>""</code>. A KPI that is not defined answers
/// 400. Nothing is retried.</p>
ClassMethod ForceIssueCheck(kpiName As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output answer As %DynamicObject) As %Status
{
	Set answer = ""
	Set sc = ..Call("POST", "scbi/v1/kpiissues", {"kpi": (kpiName)}, correlationId, ..#TIMEOUT, .httpStatus, .message, .body)
	Quit:(httpStatus<200)||(httpStatus>299)||'$IsObject(body)||'body.%IsA("%DynamicObject") sc
	Set answer = {}
	For count = "totalImpactedRecords", "newIssue", "existIssue", "closedIssue" {
		Do answer.%Set(count, +body.%Get(count), "number")
	}
	Quit sc
}

/// Whether the product holds a definition named <var>kpiName</var> now: true only when its read by name answers 200
/// with a definition of that name. False when it answers otherwise, and also when it does not answer, so a caller
/// that must tell those apart reads <method>ReadDefinition</method> instead. The read's <code>product_call</code> line
/// carries <var>correlationId</var>.
ClassMethod IsPosted(kpiName As %String, correlationId As %String = "") As %Boolean
{
	Set sc = ..ReadDefinition(kpiName, correlationId, .httpStatus, .message, .definition)
	Quit $$$ISOK(sc) && (httpStatus = 200) && $IsObject(definition) && (definition.%Get("name") = kpiName)
}

/// Reads KPI <var>kpiName</var>'s definition with <code>GET scbi/v1/kpi/definitions/&lt;name&gt;</code>.
/// <var>definition</var> is the definition as the product holds it, or <code>""</code> when the answer is not a 200
/// with a JSON object. A KPI that is not defined answers 404.
ClassMethod ReadDefinition(kpiName As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output definition As %DynamicObject) As %Status
{
	Set sc = ..Call("GET", "scbi/v1/kpi/definitions/" _ ..Segment(kpiName), "", correlationId, ..#TIMEOUT, .httpStatus, .message, .definition)
	Set:(httpStatus'=200)||'$IsObject(definition)||'definition.%IsA("%DynamicObject") definition = ""
	Quit sc
}

/// Posts <var>definition</var> with <code>POST scbi/v1/kpi/definitions</code>. A name the product already holds is
/// refused with 400, so a caller reads the definition by name first.
ClassMethod PostDefinition(definition As %DynamicObject, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Quit ..Call("POST", "scbi/v1/kpi/definitions", definition, correlationId, ..#TIMEOUT, .httpStatus, .message)
}

/// Replaces the stored definition of the same name with <var>definition</var>, with
/// <code>PUT scbi/v1/kpi/definitions/&lt;definition.name&gt;</code>.
ClassMethod ReplaceDefinition(definition As %DynamicObject, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Set name = $Select($IsObject(definition): definition.%Get("name"), 1: "")
	Quit ..Call("PUT", "scbi/v1/kpi/definitions/" _ ..Segment(name), definition, correlationId, ..#TIMEOUT, .httpStatus, .message)
}

/// Removes KPI <var>kpiName</var>'s definition with <code>DELETE scbi/v1/kpi/definitions/&lt;name&gt;</code>. A name
/// the product does not hold answers 404, returned as it comes: the caller reads it as already removed.
ClassMethod DeleteDefinition(kpiName As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Quit ..Call("DELETE", "scbi/v1/kpi/definitions/" _ ..Segment(kpiName), "", correlationId, ..#TIMEOUT, .httpStatus, .message)
}

/// Removes KPI <var>kpiName</var>'s definition with <code>DELETE scbi/v1/kpi/definitions/&lt;name&gt;</code>, then reads
/// it by name: <var>removed</var> is 1 only when that read answers 404, so a definition is never taken as gone on the
/// strength of the removal's answer alone. A removal answered 404 means the product held no such name, and the read
/// still decides. When the removal is refused (any answer but a 2xx or a 404), nothing is read, <var>removed</var> is
/// 0 and <var>httpStatus</var> and <var>message</var> are the removal's. When the read still finds the definition,
/// <var>httpStatus</var> is the read's and <var>message</var> says so. The status is an error only when no answer came.
ClassMethod Remove(kpiName As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output removed As %Boolean) As %Status
{
	Set removed = 0
	Set sc = ..DeleteDefinition(kpiName, correlationId, .httpStatus, .message)
	Quit:$$$ISERR(sc) sc
	Quit:..Outcome(httpStatus, "")="refused" $$$OK
	Set deleteStatus = httpStatus
	Set sc = ..ReadDefinition(kpiName, correlationId, .httpStatus, .message, .definition)
	Quit:$$$ISERR(sc) sc
	Set outcome = ..Outcome(deleteStatus, httpStatus)
	If outcome = "removed" {
		Set removed = 1, message = ""
	} ElseIf outcome = "kept" {
		Set message = "200 the definition of " _ kpiName _ " still reads after its removal"
	}
	Quit $$$OK
}

/// What a removal came to, from the HTTP status of its <code>DELETE</code> and of the read by name after it
/// (<var>readStatus</var> "" while no read was made): <code>refused</code> when the removal answered anything but a 2xx
/// or a 404; <code>removed</code> only when the read answered 404; <code>kept</code> when the read still finds the
/// definition; <code>unread</code> when the read answered anything else, or was not made, so nothing is known yet.
ClassMethod Outcome(deleteStatus As %Integer, readStatus As %String) As %String
{
	Quit:(((deleteStatus < 200) || (deleteStatus > 299)) && (deleteStatus '= 404)) "refused"
	Quit:readStatus=404 "removed"
	Quit:readStatus=200 "kept"
	Quit "unread"
}

/// Lists the names of every definition the product holds, with one <code>GET scbi/v1/kpi/definitions</code>.
/// <var>names</var> holds them in the product's order; it is <code>""</code>, an empty list, when the product holds
/// none (it then answers an object saying so, not an array) and when the answer is not a 200 with JSON.
/// <var>timeout</var> is the seconds the call may wait.
ClassMethod PostedNames(correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output names As %List, timeout As %Integer = 15) As %Status
{
	Set names = ""
	Set sc = ..Call("GET", "scbi/v1/kpi/definitions", "", correlationId, timeout, .httpStatus, .message, .list)
	Quit:(httpStatus'=200)||'$IsObject(list)||'list.%IsA("%DynamicArray") sc
	Set iter = list.%GetIterator()
	While iter.%GetNext(, .one) {
		Continue:'$IsObject(one)
		Set names = names _ $ListBuild(one.%Get("name"))
	}
	Quit sc
}

/// Reads KPI <var>kpiName</var>'s values with <code>GET scbi/v1/kpi/values/&lt;name&gt;</code>: with
/// <code>?expandDimension=supplier</code> when <var>bySupplier</var> is true, and with no parameter otherwise. A
/// percentage KPI is never asked with a filter, which could leave a row with no deliveries and make the product fail.
/// <p><var>values</var> is the product's <code>values</code> array as sent, each item <code>{"label", "value",
/// "details": {"rawValue", "baseValue"}}</code>: one item labelled <code>kpi</code> without the expansion, and one per
/// supplier with it, labelled with the supplier's name (a caller maps names to ids from <code>SC_Data.Supplier</code>).
/// The expansion works only for a definition that carries the <code>supplier</code> entry in
/// <code>kpiDimensions</code>. <var>values</var> is <code>""</code> when the answer is not a 200 with that array. A
/// KPI that is not defined answers 404. <var>timeout</var> is the seconds the call may wait.</p>
ClassMethod Values(kpiName As %String, bySupplier As %Boolean, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output values As %DynamicArray, timeout As %Integer = 15) As %Status
{
	Set values = ""
	Set path = "scbi/v1/kpi/values/" _ ..Segment(kpiName) _ $Select(bySupplier: "?expandDimension=supplier", 1: "")
	Set sc = ..Call("GET", path, "", correlationId, timeout, .httpStatus, .message, .answer)
	Quit:(httpStatus'=200)||'$IsObject(answer)||'answer.%IsA("%DynamicObject") sc
	Set array = answer.%Get("values")
	Set:$IsObject(array)&&array.%IsA("%DynamicArray") values = array
	Quit sc
}

/// Reads our file of KPI <var>kpiName</var>, <code>&lt;name&gt;.json</code> in <method>Folder</method>, into
/// <var>definition</var>. Makes no product call. An error naming the file when it is missing, is not a JSON object,
/// or names another KPI.
ClassMethod FileDefinition(kpiName As %String, Output definition As %DynamicObject) As %Status
{
	Set definition = ""
	Set path = ..Folder() _ kpiName _ ".json"
	If '##class(%File).Exists(path) Quit $$$ERROR($$$GeneralError, "The KPI file " _ path _ " is missing.")
	Try {
		Set stream = ##class(%Stream.FileCharacter).%New()
		Set stream.TranslateTable = "UTF8"
		Set sc = stream.LinkToFile(path)
		If $$$ISOK(sc) Set definition = ##class(%DynamicObject).%FromJSON(stream)
	} Catch {
		Set sc = $$$ERROR($$$GeneralError, "The KPI file " _ path _ " is not a JSON object.")
		Set definition = ""
	}
	Quit:$$$ISERR(sc) sc
	If '$IsObject(definition) || 'definition.%IsA("%DynamicObject") {
		Set definition = ""
		Quit $$$ERROR($$$GeneralError, "The KPI file " _ path _ " is not a JSON object.")
	}
	If definition.%Get("name") '= kpiName {
		Set definition = ""
		Quit $$$ERROR($$$GeneralError, "The KPI file " _ path _ " names another KPI.")
	}
	Quit $$$OK
}

/// The folder of the KPI files, with its trailing slash: <code>config/kpi/</code> in the folder of module
/// <code>contrast</code> that IPM records, otherwise in the image's application folder. The module's folder is found
/// as the dataset's is, by <method>Contrast.Stage.Data.Folder</method>, which names the dataset below that same folder.
/// Makes no product call.
ClassMethod Folder() As %String
{
	Set dataset = ##class(Contrast.Stage.Data).Folder()
	Set root = $Extract(dataset, 1, $Length(dataset) - $Length("data/dataset/"))
	Quit root _ ..#SUBFOLDER
}

/// Whether <var>stored</var> holds every field of <var>ours</var> with the same value, at every depth: an object's
/// fields one by one (fields only <var>stored</var> holds, such as those the product adds, are not a difference), an
/// array element by element in order and with the same length, and a value with the same JSON type and text, so the
/// number 0 is not the boolean false. <var>field</var> is <code>""</code> when they agree, otherwise the path of the
/// first field of ours that differs or is missing, such as <code>deepseeKpiSpec.kpiConditions</code> or
/// <code>deepseeKpiSpec.kpiDimensions[0].cubeDimension</code>.
ClassMethod Same(stored As %DynamicObject, ours As %DynamicObject, Output field As %String) As %Boolean
{
	Set field = ""
	Quit:'$IsObject(ours) 0
	Quit ..Holds(ours, stored, "", .field)
}

/// The seven KPIs, in the order they are posted: the five that only give values first, the two issue KPIs last, so
/// an issue KPI is posted only once everything it is shown beside exists.
ClassMethod All() As %List
{
	Quit $ListBuild("ContrastSupplierOnTimeRequested", "ContrastSupplierOnTimeCommitted", "ContrastPartsShort",
		"ContrastStockInsideWindow", "ContrastDampHours", ..#DECISIONKPI, ..#DAMPKPI)
}

/// The KPIs posted and expected under the switches in force, in <method>All</method>'s order. With
/// <code>CONTRAST_ISSUE_ROUTE</code> <code>api</code> the decision KPI is left out, and the damp spell KPI is left out
/// when the humidity route in force is <code>api</code>, which it is when <code>CONTRAST_HUMIDITY_ROUTE</code> or
/// <code>CONTRAST_ISSUE_ROUTE</code> says <code>api</code>. Their cubes are still built for the dashboard.
ClassMethod Expected() As %List
{
	Set issueRoute = ##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE")
	Set humidityApi = (##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_ROUTE") = "api") || (issueRoute = "api")
	Set all = ..All(), names = ""
	For i = 1:1:$ListLength(all) {
		Set name = $List(all, i)
		Continue:(name=..#DECISIONKPI)&&(issueRoute="api")
		Continue:(name=..#DAMPKPI)&&humidityApi
		Set names = names _ $ListBuild(name)
	}
	Quit names
}

/// Posts KPI <var>kpiName</var> from its file, unless the product already holds it. The definition is read by name
/// first, because a second post of a name that exists is refused. <var>outcome</var> is:
/// <ul><li><code>posted</code>: the product held none, and the post of the file was accepted;</li>
/// <li><code>equal</code>: the product holds it, equal to the file as <method>Same</method> says; nothing was
/// sent;</li>
/// <li><code>differs</code>: the product holds it and some field of the file differs; nothing was sent, and
/// <var>detail</var> names the first field that differs;</li>
/// <li><code>failed</code>: the file could not be read, the product did not answer, or it refused the read or the
/// post; the status is then an error.</li></ul>
/// <var>detail</var> says what happened in our own words, with the HTTP status where the product answered, and never
/// the product's text.
ClassMethod PostFile(kpiName As %String, correlationId As %String, Output outcome As %String, Output detail As %String) As %Status
{
	Set outcome = "failed", detail = ""
	Set sc = ..FileDefinition(kpiName, .file)
	If $$$ISERR(sc) {
		Set detail = ..ErrorText(sc)
		Quit sc
	}
	Set sc = ..ReadDefinition(kpiName, correlationId, .httpStatus, .message, .stored)
	If $$$ISERR(sc) {
		Set detail = "KPI " _ kpiName _ ": the product did not answer the read of its definition."
		Quit $$$ERROR($$$GeneralError, detail)
	}
	If httpStatus = 200 {
		If ..Same(stored, file, .field) {
			Set outcome = "equal", detail = "KPI " _ kpiName _ " is posted and equal to its file."
		} Else {
			Set outcome = "differs", detail = "KPI " _ kpiName _ " is posted and differs from its file at " _ field _ "."
		}
		Quit $$$OK
	}
	If httpStatus '= 404 {
		Set detail = "KPI " _ kpiName _ ": the read of its definition answered HTTP " _ httpStatus _ "."
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set sc = ..PostDefinition(file, correlationId, .httpStatus, .message)
	If $$$ISERR(sc) {
		Set detail = "KPI " _ kpiName _ ": the product did not answer the post of its definition."
		Quit $$$ERROR($$$GeneralError, detail)
	}
	If (httpStatus < 200) || (httpStatus > 299) {
		Set detail = "KPI " _ kpiName _ ": the post of its definition answered HTTP " _ httpStatus _ "."
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set outcome = "posted", detail = "KPI " _ kpiName _ " posted from its file."
	Quit $$$OK
}

/// Whether <var>have</var> (as stored) holds <var>want</var> (ours), as <method>Same</method> says, at the place
/// <var>path</var>; sets <var>where</var> to the first place that does not. The JSON types are compared where each
/// value is held, since a value read out of its object no longer tells a boolean from a number.
ClassMethod Holds(want As %DynamicAbstractObject, have, path As %String, ByRef where As %String) As %Boolean [ Private ]
{
	Set where = $Select(path = "": "the definition", 1: path)
	If want.%IsA("%DynamicObject") {
		Quit:'$IsObject(have) 0
		Quit:'have.%IsA("%DynamicObject") 0
		Set iter = want.%GetIterator()
		While iter.%GetNext(.key, .value) {
			Set at = $Select(path = "": key, 1: path _ "." _ key), where = at
			Return:'have.%IsDefined(key) 0
			Return:'..Agree(want, key, have, key, at, .where) 0
		}
	} Else {
		Quit:'$IsObject(have) 0
		Quit:'have.%IsA("%DynamicArray") 0
		Quit:have.%Size()'=want.%Size() 0
		For i = 0:1:want.%Size() - 1 {
			Set at = path _ "[" _ i _ "]", where = at
			Return:'..Agree(want, i, have, i, at, .where) 0
		}
	}
	Set where = ""
	Quit 1
}

/// Whether the value at <var>wantKey</var> of <var>wantIn</var> agrees with the value at <var>haveKey</var> of
/// <var>haveIn</var>: the same JSON type, and the same text for a scalar or the same fields for an object or array.
ClassMethod Agree(wantIn As %DynamicAbstractObject, wantKey, haveIn As %DynamicAbstractObject, haveKey, path As %String, ByRef where As %String) As %Boolean [ Private ]
{
	Set type = wantIn.%GetTypeOf(wantKey)
	Quit:haveIn.%GetTypeOf(haveKey)'=type 0
	If (type = "object") || (type = "array") Quit ..Holds(wantIn.%Get(wantKey), haveIn.%Get(haveKey), path, .where)
	Quit wantIn.%Get(wantKey) = haveIn.%Get(haveKey)
}

/// One call to the product: <var>method</var> on <var>path</var> (below the base, with its query string when it has
/// one) with the JSON <var>payload</var> when it is an object, waiting at most <var>timeout</var> seconds. Fills
/// <var>httpStatus</var>, <var>message</var> and <var>body</var> as the class description says, and writes the one
/// <code>product_call</code> line.
ClassMethod Call(method As %String, path As %String, payload As %DynamicObject, correlationId As %String, timeout As %Integer, Output httpStatus As %Integer, Output message As %String, Output body As %DynamicAbstractObject) As %Status [ Private ]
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
		Set sent = base _ "/" _ path
		If $IsObject(payload) {
			Set request.ContentType = "application/json"
			Do request.EntityBody.Write(payload.%ToJSON())
		}
		Set status = request.Send(method, sent)
		If $$$ISERR(status) {
			Set reason = $Select($System.Status.Equals(status, 6059): "could not connect", 1: "no answer within " _ request.Timeout _ " s")
			Set message = "0 the product did not answer: " _ reason
			Set sc = $$$ERROR($$$GeneralError, "The product did not answer " _ method _ " " _ $Piece(path, "?") _ ": " _ reason _ ".")
			Quit
		}
		Set httpStatus = request.HttpResponse.StatusCode
		Set answer = ..Answer(request.HttpResponse)
		Set body = answer
		Set:(httpStatus < 200)||(httpStatus > 299) message = $Extract(##class(Contrast.Product.Issues).Message(httpStatus, answer), 1, ..#MAXMESSAGE)
	} Catch ex {
		Set sc = ex.AsStatus()
		Set message = "0 no call made: " _ $Extract(..ErrorText(sc), 1, ..#MAXMESSAGE - 15)
	}
	Set:'$IsObject(body) body = ""
	Set ms = ($ZHorolog - started) * 1000 \ 1
	Do ##class(Contrast.Log).Write("info", "product_call", method _ " " _ $Select(sent '= "": sent, 1: path) _ " " _ httpStatus _ " " _ ms _ "ms", correlationId)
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

/// Where a call made now would go and how, without sending anything and without the credential
/// (<method>Contrast.Product.Issues.Describe</method>), or "" with <var>why</var> saying why it would make none.
ClassMethod Target(Output why As %String, timeout As %Integer = "") As %DynamicObject
{
	Set request = ..Request(timeout, .why, .path)
	Quit ##class(Contrast.Product.Issues).Describe(request, path)
}

/// A request to the product, signed in with the credential, waiting at most <var>timeout</var> seconds (the class's
/// timeout when it is not a positive number), or "" with <var>why</var> saying in our own words why there is none.
/// <var>basePath</var> is the base's path (for example <code>/api/SC</code>).
/// An https address is reached only through <method>Contrast.Product.Issues.Secure</method>. Nothing is sent.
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
	Do request.SetHeader("Accept", "application/json")
	Quit request
}

/// <var>name</var> as one segment of a path: our KPI names hold only letters, and anything else is escaped so it
/// cannot change the path.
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

/// Reads every definition the product holds, with one <code>GET scbi/v1/kpi/definitions</code>, for a reader that
/// shows them: <var>definitions</var> is the product's list as sent, in its order; an empty array when the product
/// holds none (it then answers an object saying so, not an array); and <code>""</code> when the answer is not a 200
/// with JSON. <var>timeout</var> is the seconds the call may wait. <method>PostedNames</method> makes the same call and
/// keeps only the names.
ClassMethod Definitions(correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output definitions As %DynamicArray, timeout As %Integer = 15) As %Status
{
	Set definitions = ""
	Set sc = ..Call("GET", "scbi/v1/kpi/definitions", "", correlationId, timeout, .httpStatus, .message, .list)
	Quit:(httpStatus'=200)||'$IsObject(list) sc
	Set definitions = $Select(list.%IsA("%DynamicArray"): list, 1: [])
	Quit sc
}

}
