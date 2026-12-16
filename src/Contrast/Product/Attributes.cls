/// The product's two custom attributes that Contrast uses: <code>contrastDecisionRequired</code> on
/// <code>Product</code> and <code>contrastHumidityAlert</code> on <code>Location</code>, both <code>Boolean</code>.
/// <p>This class is the only code that calls the product's custom-attribute API. It reaches the product at the setting
/// <code>CONTRAST_PRODUCT_API_BASE</code>, read through <class>Contrast.Setup</class>, and signs in with the production
/// credential <code>ContrastProductAPI</code>. It reads no environment variable and holds no default address.</p>
/// <p>A detail never holds a password, a header or the product's own error text: only the call and its HTTP status.</p>
Class Contrast.Product.Attributes [ Abstract ]
{

/// The production credential the calls sign in with.
Parameter CREDENTIAL = "ContrastProductAPI";

/// Seconds between two tries while <method>Exist</method> waits for the product to answer.
Parameter RETRYSECONDS = 2;

/// Seconds a call of <method>SetFlag</method> may wait for its answer.
Parameter WRITESECONDS = 15;

/// The longest message <method>SetFlag</method> returns, in characters.
Parameter MAXMESSAGE = 500;

/// The fields of a record that the product itself changes on every write, which <method>SetFlag</method> does not
/// compare: the two a product record carries on the pinned image.
Parameter RECORDTIMES = {$ListBuild("recordCreatedTime", "lastUpdatedTime")};

/// Returns 1 only when both attributes exist with <code>dataType</code> <code>Boolean</code>, read from
/// <code>GET scmodel/v1/objects/Product</code> and <code>.../Location</code>.
/// <p>Otherwise returns 0, and <var>detail</var> names the attribute that is missing or has another type, or the call
/// that failed. With <var>waitSeconds</var> above 0 a call is tried again, for at most that many seconds in all, while it
/// cannot connect or the answer is 502, 503 or 504 (the product is still starting); never after any other answer. When
/// the time is up the detail is <code>product API did not answer in &lt;n&gt; s at &lt;base&gt;</code>.</p>
ClassMethod Exist(Output detail As %String, waitSeconds As %Integer = 0) As %Boolean
{
	Set detail = "", ok = 0
	Try {
		Set deadline = $ZHorolog + $Select(waitSeconds > 0: waitSeconds, 1: 0)
		Set missing = ""
		For object = "Product", "Location" {
			Set name = ..AttributeName(object)
			If '..ReadObject(object, .found, .detail, waitSeconds, deadline) {
				Quit
			}
			If found(name) = "" {
				Set missing = missing _ $ListBuild(name _ " on " _ object _ " is missing")
			} ElseIf found(name) '= "Boolean" {
				Set missing = missing _ $ListBuild(name _ " on " _ object _ " has dataType " _ found(name) _ ", not Boolean")
			}
		}
		If detail '= "" {
			Quit
		}
		If missing = "" {
			Set ok = 1, detail = "contrastDecisionRequired and contrastHumidityAlert exist as Boolean"
		} Else {
			Set detail = $ListToString(missing, "; ")
		}
	} Catch ex {
		Set ok = 0, detail = ..ErrorText(ex.AsStatus())
	}
	Quit ok
}

/// Creates whichever of the two attributes is missing, each with <code>POST scmodel/v1/attributes/&lt;Object&gt;</code>
/// and the exact body of <method>Body</method>, after reading the object first. An attribute that already exists as
/// <code>Boolean</code> is left alone, and an answer saying it already exists counts as done. Fails, naming it, when an
/// attribute exists with another type. Returns OK when both exist as <code>Boolean</code> afterwards. With
/// <var>waitSeconds</var> above 0, each read and each <code>POST</code> is tried again, every
/// <parameter>RETRYSECONDS</parameter> seconds and for at most that many seconds in all, while the product cannot be
/// reached or its gateway answers 502, 503 or 504, as <method>Exist</method> waits: a product that has just started
/// may answer one call and not the next. A <code>POST</code> that went through before the connection failed is found
/// by the read after the next answer, which says the attribute exists.
ClassMethod Create(Output detail As %String, waitSeconds As %Integer = 0) As %Status
{
	Set detail = "", sc = $$$OK
	Try {
		Set deadline = $ZHorolog + $Select(waitSeconds > 0: waitSeconds, 1: 0)
		For object = "Product", "Location" {
			Set name = ..AttributeName(object)
			If '..ReadObject(object, .found, .detail, waitSeconds, deadline) {
				Quit
			}
			If found(name) = "Boolean" {
				Continue
			}
			If found(name) '= "" {
				Set detail = name _ " on " _ object _ " exists with dataType " _ found(name) _ ", not Boolean; an attribute cannot be changed or removed, so start from a fresh instance"
				Quit
			}
			Set call = "POST scmodel/v1/attributes/" _ object, code = ""
			For {
				Set request = ..Request(.detail, waitSeconds, deadline, .path)
				If '$IsObject(request) {
					Quit
				}
				Do request.EntityBody.Write(..Body(object))
				Set request.ContentType = "application/json"
				Set status = request.Post(path _ "/scmodel/v1/attributes/" _ object)
				Set code = $Select($$$ISERR(status): "", 1: request.HttpResponse.StatusCode)
				If (code '= "") && '$ListFind($ListBuild(502, 503, 504), code) {
					Quit
				}
				If (waitSeconds '> 0) || ($ZHorolog + ..#RETRYSECONDS > deadline) {
					Set detail = $Select(waitSeconds > 0: "product API did not answer in " _ waitSeconds _ " s at " _ ..Base(), code = "": call _ " could not connect to " _ ..Base(), 1: call _ " answered HTTP " _ code)
					Quit
				}
				Hang ..#RETRYSECONDS
			}
			Quit:detail'=""
			If (code = 200) || (code = 201) {
				Continue
			}
			// The product refuses a name that is already taken; read again to tell that from any other refusal.
			Kill found
			If ..ReadObject(object, .found, .reread, waitSeconds, deadline), found(name) = "Boolean" {
				Continue
			}
			Set detail = call _ " answered HTTP " _ code
			Quit
		}
		// Both are read again, so the answer is what the product holds now.
		If (detail = "") && ..Exist(.detail) {
			Quit
		}
		Set sc = $$$ERROR($$$GeneralError, detail)
	} Catch ex {
		Set sc = ex.AsStatus(), detail = ..ErrorText(sc)
	}
	Quit sc
}

/// Sets the Boolean attribute <var>attribute</var> of the record <var>uid</var> in <var>collection</var>
/// (<code>products</code> or <code>locations</code>) to <var>value</var>, as the product changes a record: it reads
/// <code>GET scdata/v1/&lt;collection&gt;/&lt;uid&gt;</code>; a record that already reads the value is left as it is;
/// otherwise the whole record goes back with <code>PUT</code>, its <code>issues</code> removed (the product refuses
/// them) and the attribute as JSON <code>true</code> or <code>false</code> (it refuses <code>1</code>); then it is
/// read again, and every field but the attribute and the product's record times must read as before.
/// <p>Returns an error status only when no answer came, with <var>httpStatus</var> 0. When the product answered, the
/// status is OK and <var>message</var> is "" once the record reads the value; otherwise it says what went wrong: the
/// HTTP status and the product's <code>Message</code>, or the fields that changed. It never holds a header, the
/// credential or a body. Each call writes one <code>info</code> line, event <code>product_call</code>, with the
/// method, the path, the status and the milliseconds. It never runs inside a transaction.</p>
ClassMethod SetFlag(collection As %String, uid As %String, attribute As %String, value As %Boolean, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Set httpStatus = 0, message = ""
	If (collection '= "products") && (collection '= "locations") {
		Set message = "0 no call made: records of " _ collection _ " are not written by Contrast"
		Quit $$$ERROR($$$GeneralError, message)
	}
	Set path = "scdata/v1/" _ collection _ "/" _ $ZConvert(uid, "O", "URL")
	Set sc = ..Call("GET", path, "", correlationId, .httpStatus, .message, .before)
	If $$$ISERR(sc) || (httpStatus '= 200) Quit sc
	If '$IsObject(before) Set message = httpStatus _ " the record " _ uid _ " was not answered as JSON" Quit $$$OK
	If before.%GetTypeOf(attribute) = "boolean", before.%Get(attribute) = ''value Quit $$$OK
	If 'value && $ListFind($ListBuild("unassigned", "null"), before.%GetTypeOf(attribute)) Quit $$$OK
	Set record = {}.%FromJSON(before.%ToJSON())
	Do record.%Remove("issues")
	Do record.%Set(attribute, ''value, "boolean")
	Set sc = ..Call("PUT", path, record, correlationId, .httpStatus, .message)
	If $$$ISERR(sc) || (httpStatus < 200) || (httpStatus > 299) Quit sc
	Set sc = ..Call("GET", path, "", correlationId, .httpStatus, .message, .after)
	If $$$ISERR(sc) || (httpStatus '= 200) Quit sc
	If '$IsObject(after) || (after.%GetTypeOf(attribute) '= "boolean") || (after.%Get(attribute) '= ''value) {
		Set message = httpStatus _ " the record " _ uid _ " does not read " _ attribute _ " " _ $Select(value: "true", 1: "false") _ " after it was written"
		Quit $$$OK
	}
	Set changed = ""
	Set iterator = before.%GetIterator()
	While iterator.%GetNext(.key, .old) {
		Continue:(key = attribute)||(key = "issues")||$ListFind(..#RECORDTIMES, key)
		If ..Text(before, key) '= ..Text(after, key) Set changed = changed _ $Select(changed = "": "", 1: ", ") _ key
	}
	// A field the write added is a change too.
	Set iterator = after.%GetIterator()
	While iterator.%GetNext(.key, .new) {
		Continue:(key = attribute)||(key = "issues")||$ListFind(..#RECORDTIMES, key)
		If before.%GetTypeOf(key) = "unassigned" Set changed = changed _ $Select(changed = "": "", 1: ", ") _ key
	}
	If changed '= "" Set message = $Extract(httpStatus _ " the write of " _ attribute _ " on " _ uid _ " also changed " _ changed, 1, ..#MAXMESSAGE)
	Quit $$$OK
}

/// The value of <var>key</var> in <var>object</var> with its JSON type, so two reads compare exactly.
ClassMethod Text(object As %DynamicObject, key As %String) As %String [ Private ]
{
	Set type = object.%GetTypeOf(key), value = object.%Get(key)
	Quit type _ ":" _ $Select($IsObject(value): value.%ToJSON(), 1: value)
}

/// One call of <method>SetFlag</method>: <var>method</var> on <var>path</var> below the base, with the JSON
/// <var>payload</var> when it is an object, waiting at most <parameter>WRITESECONDS</parameter> seconds. Fills
/// <var>httpStatus</var>, <var>message</var> ("" on a 2xx) and <var>body</var> (the answer when it is JSON), and writes
/// the one <code>product_call</code> line.
ClassMethod Call(method As %String, path As %String, payload As %DynamicObject, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output body As %DynamicObject) As %Status [ Private ]
{
	Set httpStatus = 0, message = "", body = "", sc = $$$OK, sent = path, started = $ZHorolog
	Try {
		If $TLevel > 0 {
			Set message = "0 no call made: a product call never runs inside a transaction"
			Set sc = $$$ERROR($$$GeneralError, "A product call was made inside a transaction; nothing was sent.")
			Quit
		}
		Set request = ..Request(.detail, 0, 0, .basePath)
		If '$IsObject(request) {
			Set message = "0 no call made: " _ detail
			Set sc = $$$ERROR($$$GeneralError, message)
			Quit
		}
		Set request.Timeout = ..#WRITESECONDS
		Do request.SetHeader("Accept", "application/json")
		Set sent = basePath _ "/" _ path
		If $IsObject(payload) {
			Set request.ContentType = "application/json"
			Do request.EntityBody.Write(payload.%ToJSON())
		}
		Set status = request.Send(method, sent)
		If $$$ISERR(status) {
			Set reason = $Select($System.Status.Equals(status, 6059): "could not connect", 1: "no answer within " _ ..#WRITESECONDS _ " s")
			Set message = "0 the product did not answer: " _ reason
			Set sc = $$$ERROR($$$GeneralError, "The product did not answer " _ method _ " " _ path _ ": " _ reason _ ".")
			Quit
		}
		Set httpStatus = request.HttpResponse.StatusCode
		Set data = request.HttpResponse.Data
		If $IsObject(data) && (data.Size > 0) {
			Do data.Rewind()
			Try {
				Set body = {}.%FromJSON(data)
			} Catch {
				Set body = ""
			}
		}
		If (httpStatus < 200) || (httpStatus > 299) {
			Set text = $Select($IsObject(body) && body.%IsA("%DynamicObject"): body.%Get("Message"), 1: "")
			Set:$IsObject(text) text = ""
			Set message = $Extract($ZStrip(httpStatus _ " " _ text, ">W"), 1, ..#MAXMESSAGE)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
		Set message = "0 no call made: " _ $Extract(..ErrorText(sc), 1, ..#MAXMESSAGE - 15)
	}
	Set:'$IsObject(body) body = ""
	Set ms = ($ZHorolog - started) * 1000 \ 1
	Do ##class(Contrast.Log).Write("info", "product_call", method _ " " _ sent _ " " _ httpStatus _ " " _ ms _ "ms", correlationId)
	Quit sc
}

/// The attribute Contrast keeps on <var>object</var>.
ClassMethod AttributeName(object As %String) As %String [ Private ]
{
	Quit $Case(object, "Product": "contrastDecisionRequired", "Location": "contrastHumidityAlert")
}

/// The exact body that creates the attribute on <var>object</var>. A Boolean needs no length, and the attribute is
/// never required, since a required attribute breaks the product's existing rows. The product refuses a description
/// that holds a colon or a hyphen ("Invalid description"), so each says in plain words that Contrast sets it.
ClassMethod Body(object As %String) As %String [ Private ]
{
	If object = "Product" {
		Quit "{""name"":""contrastDecisionRequired"",""description"":""Set by Contrast when a decision is required for this ingredient (base workspace)"",""dataType"":""Boolean"",""required"":false}"
	}
	Quit "{""name"":""contrastHumidityAlert"",""description"":""Set by Contrast when a damp spell needs an inspection decision (base workspace)"",""dataType"":""Boolean"",""required"":false}"
}

/// Reads <code>GET scmodel/v1/objects/&lt;object&gt;</code> and sets <var>found(name)</var> to the
/// <code>dataType</code> of our attribute, or to "" when it is missing. Returns 0 with <var>detail</var> naming the
/// call when it fails. With <var>waitSeconds</var> above 0 it tries again until <var>deadline</var> (a
/// <code>$ZHorolog</code> value) while there is no connection or the answer is 502, 503 or 504.
ClassMethod ReadObject(object As %String, Output found, Output detail As %String, waitSeconds As %Integer = 0, deadline As %Numeric = 0) As %Boolean [ Private ]
{
	Kill found
	Set name = ..AttributeName(object), found(name) = "", detail = ""
	Set call = "GET scmodel/v1/objects/" _ object
	For {
		Set request = ..Request(.detail, waitSeconds, deadline, .path)
		If '$IsObject(request) {
			Quit
		}
		Set status = request.Get(path _ "/scmodel/v1/objects/" _ object)
		Set code = $Select($$$ISERR(status): "", 1: request.HttpResponse.StatusCode)
		If (code '= "") && '$ListFind($ListBuild(502, 503, 504), code) {
			Quit
		}
		If (waitSeconds '> 0) || ($ZHorolog + ..#RETRYSECONDS > deadline) {
			Set detail = $Select(waitSeconds > 0: "product API did not answer in " _ waitSeconds _ " s at " _ ..Base(), code = "": call _ " could not connect to " _ ..Base(), 1: call _ " answered HTTP " _ code)
			Quit
		}
		Hang ..#RETRYSECONDS
	}
	If detail '= "" {
		Quit 0
	}
	If code '= 200 {
		Set detail = call _ " answered HTTP " _ code
		Quit 0
	}
	Try {
		Set answer = {}.%FromJSON(request.HttpResponse.Data)
		Set attributes = answer.attributes
		If '$IsObject(attributes) {
			Set detail = call _ " answered with no attribute list"
			Quit
		}
		Set iterator = attributes.%GetIterator()
		While iterator.%GetNext(, .attribute) {
			If $IsObject(attribute), attribute.name = name {
				Set found(name) = attribute.dataType
			}
		}
	} Catch {
		Set detail = call _ " answered with a body that is not JSON"
	}
	Quit detail = ""
}

/// Where a call made now with no wait would go and how, without sending anything and without the credential
/// (<method>Contrast.Product.Issues.Describe</method>), or "" with <var>detail</var> saying why it would make none.
ClassMethod Target(Output detail As %String) As %DynamicObject
{
	Set request = ..Request(.detail, 0, $ZHorolog + 2, .path)
	Quit ##class(Contrast.Product.Issues).Describe(request, path)
}

/// A request to the product, signed in with the credential, or "" with <var>detail</var> saying why there is none.
/// <var>path</var> is the base's path (for example <code>/api/SC</code>), which the caller puts before the call's own
/// path. Without a wait each call has 2 seconds, so a readiness check stays inside its limit; with one, each call has
/// at most 10 seconds and never runs past <var>deadline</var> (a <code>$ZHorolog</code> value).
/// An https address is reached only through <method>Contrast.Product.Issues.Secure</method>. Nothing is sent.
ClassMethod Request(Output detail As %String, waitSeconds As %Integer, deadline As %Numeric, Output path As %String) As %Net.HttpRequest [ Private ]
{
	Set detail = "", path = "", base = ""
	Try {
		Set base = ..Base()
	} Catch ex {
		Set detail = ..ErrorText(ex.AsStatus())
	}
	Quit:detail'="" ""
	Set credential = ##class(Ens.Config.Credentials).%OpenId(..#CREDENTIAL)
	If '$IsObject(credential) {
		Set detail = "credential " _ ..#CREDENTIAL _ " is missing"
		Quit ""
	}
	Set scheme = $ZConvert($Piece(base, "://"), "L"), rest = $Piece(base, "://", 2, *)
	If ((scheme '= "http") && (scheme '= "https")) || (rest = "") {
		Set detail = "CONTRAST_PRODUCT_API_BASE is not an http or https address: " _ base
		Quit ""
	}
	Set hostPort = $Piece(rest, "/"), path = "/" _ $Piece(rest, "/", 2, *)
	If $Extract(path, *) = "/" {
		Set path = $Extract(path, 1, *-1)
	}
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(hostPort, ":")
	Set request.Port = $Select($Piece(hostPort, ":", 2) '= "": $Piece(hostPort, ":", 2), scheme = "https": 443, 1: 80)
	If (scheme = "https") && '##class(Contrast.Product.Issues).Secure(request, .detail) {
		Quit ""
	}
	Set request.Username = credential.Username, request.Password = credential.Password
	Set left = deadline - $ZHorolog
	Set request.Timeout = $Select(waitSeconds '> 0: 2, left > 10: 10, left > 1: left \ 1, 1: 1)
	Quit request
}

/// The base address of the product's REST API, read through the one reader of the settings at each call.
ClassMethod Base() As %String [ Private ]
{
	Quit ##class(Contrast.Setup).Setting("CONTRAST_PRODUCT_API_BASE")
}

/// The text of a status without its error number.
ClassMethod ErrorText(sc As %Status) As %String [ Private ]
{
	Set text = $SYSTEM.Status.GetErrorText(sc)
	If text ?1"ERROR #"1.N1": ".E {
		Set text = $Piece(text, ": ", 2, *)
	}
	Quit text
}

}
