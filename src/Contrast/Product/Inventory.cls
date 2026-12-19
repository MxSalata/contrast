/// The product's inventory lots: reading one lot record and writing it back whole with a new reserved quantity, and
/// creating and deleting the lot of a receipt recorded in Contrast (<class>Contrast.Handoff.ReceiptMirror</class>).
/// <p>This class is the only code that calls <code>scdata/v1/productinventories</code>. It reaches the product at the
/// setting <code>CONTRAST_PRODUCT_API_BASE</code>, read through <class>Contrast.Setup</class> at each call, and signs in
/// with the production credential <code>ContrastProductAPI</code>. It reads no environment variable and holds no default
/// address.</p>
/// <p>The product's <code>PUT</code> replaces the whole record, and erases every field the body leaves out. So a lot is
/// always read first, changed in the one field, and sent back whole with its date-time fields exactly as the read
/// returned them; <code>issues</code> is left out of the body, since the product refuses it on a write. A second read
/// then checks that nothing else changed.</p>
/// <p>No method runs inside a transaction or under a lock: a call waits on the product for seconds, and nothing of ours
/// may wait with it. A call made inside a transaction is refused before anything is sent. Nothing here retries: the
/// hand-off worker does.</p>
/// <p>Every method returns a <code>%Status</code> that is an error only when no answer came (no connection, or no answer
/// in time) or, for <method>SetReserved</method>, when the second read differs. <var>httpStatus</var> is 0 when no
/// answer came. <var>message</var> is <code>""</code> on a 2xx answer, otherwise the HTTP status, a space and the
/// product's own <code>Message</code>, at most 500 characters: it is meant for a hand-off's <code>lastError</code>, and it
/// never holds a header, the credential or a body.</p>
/// <p>Each call writes one <code>info</code> line, event <code>product_call</code>: the method, the path, the HTTP status,
/// the milliseconds it took and the caller's transaction level (<code>tlevel=0</code> outside any transaction).</p>
Class Contrast.Product.Inventory [ Abstract ]
{

/// The production credential the calls sign in with.
Parameter CREDENTIAL = "ContrastProductAPI";

/// Seconds a call may wait for its answer.
Parameter TIMEOUT = 15;

/// The longest <var>message</var> returned, in characters.
Parameter MAXMESSAGE = 500;

/// 0: the pinned product takes <code>quantityReserved</code> on its own, and <code>quantityReservedUom</code> is left
/// as the lot holds it. 1 would set <code>quantityReservedUom</code> to the lot's <code>quantityUom</code> with every
/// write of <code>quantityReserved</code>. A write of the quantity alone is accepted, read back unchanged, and counted
/// by the product's inventory cube, so 0 is what the product needs.
Parameter RESERVEDUOM = 0;

/// The fields the product sets itself on every write, which the check after a write does not compare.
Parameter RECORDTIMES = ",recordCreatedTime,lastUpdatedTime,";

/// Reads lot <var>lotUid</var> with <code>GET scdata/v1/productinventories/&lt;lotUid&gt;</code>. <var>record</var> is
/// the lot as the product holds it, or <code>""</code> when the answer is not a 2xx with a JSON object.
ClassMethod Read(lotUid As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output record As %DynamicObject) As %Status
{
	Set record = ""
	Set sc = ..Call("GET", ..Path(lotUid), "", correlationId, .httpStatus, .message, .body)
	If $$$ISOK(sc), (httpStatus >= 200), (httpStatus <= 299) {
		If $IsObject(body) && body.%IsA("%DynamicObject") {
			Set record = body
		} Else {
			Set message = httpStatus _ " the product answered with no lot record"
		}
	}
	Quit sc
}

/// Writes lot <var>lotUid</var> whole with <code>PUT scdata/v1/productinventories/&lt;lotUid&gt;</code>: every field
/// of <var>record</var> as it is, except <code>issues</code>, which is left out. <var>record</var> itself is not changed.
ClassMethod Write(lotUid As %String, record As %DynamicObject, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Set body = ..Copy(record)
	Do:body.%IsDefined("issues") body.%Remove("issues")
	Quit ..Call("PUT", ..Path(lotUid), body, correlationId, .httpStatus, .message)
}

/// Creates a lot with <code>POST scdata/v1/productinventories</code>: <var>record</var> as it is, its
/// <code>uid</code> included, since the product makes no uid of its own. A uid the product already holds is refused
/// with 400, not 409. <var>created</var> is the lot as the product answers it, or <code>""</code>.
ClassMethod Create(record As %DynamicObject, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output created As %DynamicObject) As %Status
{
	Set created = ""
	Set sc = ..Call("POST", "scdata/v1/productinventories", ..Copy(record), correlationId, .httpStatus, .message, .body)
	If $$$ISOK(sc), (httpStatus >= 200), (httpStatus <= 299), $IsObject(body), body.%IsA("%DynamicObject") Set created = body
	Quit sc
}

/// Deletes lot <var>lotUid</var> with <code>DELETE scdata/v1/productinventories/&lt;lotUid&gt;</code>. The product
/// deletes a lot that holds a reserved quantity, and answers 404 for a lot it does not hold.
ClassMethod Delete(lotUid As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Quit ..Call("DELETE", ..Path(lotUid), "", correlationId, .httpStatus, .message)
}

/// Sets the reserved quantity of lot <var>lotUid</var> to <var>quantity</var>, starting from <var>record</var>, the
/// caller's own <method>Read</method> of the lot: the record with <code>quantityReserved</code> changed is written with
/// <method>Write</method>, then the lot is read again into <var>readBack</var>. Every field of the second read must equal
/// the first, except <code>quantityReserved</code> (and <code>quantityReservedUom</code> when
/// <parameter>RESERVEDUOM</parameter> is 1) and the record times; otherwise the status is an error naming the field.
/// A write or a second read answered with another status than a 2xx returns OK with that <var>httpStatus</var> and
/// <var>message</var>, and the caller reads them. Whether the second read holds <var>quantity</var> is the caller's check.
ClassMethod SetReserved(lotUid As %String, quantity As %Integer, record As %DynamicObject, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output readBack As %DynamicObject) As %Status
{
	Set readBack = "", httpStatus = 0, message = ""
	Set changed = ..Copy(record)
	Do changed.%Set("quantityReserved", +quantity, "number")
	Do:..#RESERVEDUOM changed.%Set("quantityReservedUom", record.%Get("quantityUom"))
	Set sc = ..Write(lotUid, changed, correlationId, .httpStatus, .message)
	Quit:$$$ISERR(sc) sc
	Quit:(httpStatus < 200)||(httpStatus > 299) $$$OK
	Set sc = ..Read(lotUid, correlationId, .httpStatus, .message, .readBack)
	Quit:$$$ISERR(sc) sc
	Quit:'$IsObject(readBack) $$$OK
	Set skip = ..#RECORDTIMES _ "quantityReserved," _ $Select(..#RESERVEDUOM: "quantityReservedUom,", 1: "")
	Set field = ..Difference(record, readBack, skip)
	If field '= "" {
		Set message = "lot " _ lotUid _ " field " _ field _ " changed on write"
		Quit ##class(Contrast.Engine).Error("server_error", , message)
	}
	Quit $$$OK
}

/// The first field, in name order, whose value differs between <var>before</var> and <var>after</var>, or is present in
/// only one of them; <code>""</code> when none does. The names in <var>skip</var> (a list such as
/// <code>,a,b,</code>) are not compared, nor is <code>issues</code>, which a write never sends.
ClassMethod Difference(before As %DynamicObject, after As %DynamicObject, skip As %String) As %String [ Internal ]
{
	Kill names
	For object = before, after {
		Set iterator = object.%GetIterator()
		While iterator.%GetNext(.key) {
			Set names(key) = ""
		}
	}
	Set key = "", found = ""
	For {
		Set key = $Order(names(key))
		Quit:key=""
		Continue:(skip [ (","_key_","))||(key = "issues")
		If ..Value(before, key) '= ..Value(after, key) {
			Set found = key
			Quit
		}
	}
	Quit found
}

/// A field's value as text to compare: absent and null read the same, numbers compare by value, and an object or array
/// compares by its JSON.
ClassMethod Value(object As %DynamicObject, key As %String) As %String [ Private ]
{
	Quit:'object.%IsDefined(key) ""
	Set type = object.%GetTypeOf(key)
	Quit:type="null" ""
	Set value = object.%Get(key)
	Quit:(type = "object")||(type = "array") value.%ToJSON()
	Quit:type="number" +value
	Quit:type="boolean" $Select(value: "true", 1: "false")
	Quit value
}

/// A copy of a record, so a caller's record is never changed.
ClassMethod Copy(record As %DynamicObject) As %DynamicObject [ Private ]
{
	Quit {}.%FromJSON(record.%ToJSON())
}

/// The path of one lot record.
ClassMethod Path(lotUid As %String) As %String [ Private ]
{
	Quit "scdata/v1/productinventories/" _ $ZConvert(lotUid, "O", "URL")
}

/// Makes one call and writes its line. <var>payload</var>, when it is an object, is sent as the JSON body.
ClassMethod Call(method As %String, path As %String, payload As %DynamicObject, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output body As %DynamicObject) As %Status [ Private ]
{
	Set httpStatus = 0, message = "", body = "", sc = $$$OK, sent = "", level = $TLevel
	Set started = $ZHorolog
	Try {
		If level > 0 {
			Set sc = $$$ERROR($$$GeneralError, "A product call was made inside a transaction; nothing was sent.")
			Set message = "0 no call made: a product call never runs inside a transaction"
			Quit
		}
		Set request = ..Request(.message, .base)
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
			Set reason = $Select($System.Status.Equals(status, 6059): "could not connect", 1: "no answer within " _ ..#TIMEOUT _ " s")
			Set message = "0 the product did not answer: " _ reason
			Set sc = $$$ERROR($$$GeneralError, "The product did not answer " _ method _ " " _ path _ ": " _ reason _ ".")
			Quit
		}
		Set httpStatus = request.HttpResponse.StatusCode
		Set body = ..Answer(request.HttpResponse)
		If (httpStatus < 200) || (httpStatus > 299) {
			Set text = ""
			Set:$IsObject(body)&&body.%IsA("%DynamicObject") text = body.%Get("Message")
			Set:$IsObject(text) text = ""
			Set message = $Extract($ZStrip(httpStatus _ " " _ text, ">W"), 1, ..#MAXMESSAGE)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
		Set message = "0 no call made: " _ $Extract(..ErrorText(sc), 1, ..#MAXMESSAGE - 15)
	}
	Set:'$IsObject(body) body = ""
	Set ms = ($ZHorolog - started) * 1000 \ 1
	Do ##class(Contrast.Log).Write("info", "product_call", method _ " " _ $Select(sent '= "": sent, 1: path) _ " " _ httpStatus _ " " _ ms _ "ms tlevel=" _ level, correlationId)
	Quit sc
}

/// Where a call made now would go and how, without sending anything and without the credential
/// (<method>Contrast.Product.Issues.Describe</method>), or "" with <var>why</var> saying why it would make none.
ClassMethod Target(Output why As %String) As %DynamicObject
{
	Set request = ..Request(.why, .path)
	Quit ##class(Contrast.Product.Issues).Describe(request, path)
}

/// A request to the product, signed in with the credential, or "" with <var>why</var> saying why there is none.
/// <var>basePath</var> is the base's path (for example <code>/api/SC</code>), which the call puts before its own path.
/// An https address is reached only through <method>Contrast.Product.Issues.Secure</method>. Nothing is sent.
ClassMethod Request(Output why As %String, Output basePath As %String) As %Net.HttpRequest [ Private ]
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
	Set request.Timeout = ..#TIMEOUT
	Do request.SetHeader("Accept", "application/json")
	Quit request
}

/// The answer's body as JSON, or "" when it is empty or not JSON.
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

/// The text of a status without its error number.
ClassMethod ErrorText(sc As %Status) As %String [ Private ]
{
	Set text = $System.Status.GetErrorText(sc)
	Set:text?1"ERROR #"1.N1": ".E text = $Piece(text, ": ", 2, *)
	Quit text
}

}
