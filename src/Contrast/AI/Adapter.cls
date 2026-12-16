/// The one class that holds a model provider's address or sends a request to one.
/// <p><method>Send</method> checks again at its own entry, whatever its caller decided and in the order the effective
/// mode judges them, that <code>CONTRAST_AI_MODE</code> is not <code>rules</code>, that a provider, a model and a key
/// are set, that the test double runs only in test mode, that the model has a dated price, that the address is <code>https://</code> and that the client TLS
/// configuration verifies the server; otherwise it sends nothing. A request goes out once, never again, over that
/// configuration with the host name checked. The key is read from the environment at each call, sent only in a
/// request header, and removed from every text this class returns or logs. Each request writes one line
/// <code>ai_request</code> and each refusal one line <code>ai_not_sent</code>; neither holds a header, a body, the
/// key, the prompt or the answer.</p>
Class Contrast.AI.Adapter [ Abstract ]
{

/// The client TLS configuration in %SYS every request uses: it verifies the server's certificate against the system's
/// certificate bundle. The configurations the image comes with accept any certificate, so none of them is used.
Parameter SSLCONFIG = "Contrast.Client.SSL";

/// The OpenAI API's address, used when <code>CONTRAST_AI_BASE_URL</code> is empty.
Parameter OPENAIBASE = "https://api.openai.com/v1";

/// The address of provider <code>anthropic</code>'s Messages API.
Parameter ANTHROPICURL = "https://api.anthropic.com/v1/messages";

/// The version of provider <code>anthropic</code>'s Messages API the request is written for: the latest one, which
/// refuses the sampling parameters the request never sends.
Parameter ANTHROPICVERSION = "2026-10-21";

/// The most tokens a request to provider <code>anthropic</code> may answer with, its thinking and its answer together.
/// Its models think before they answer, by default and on the largest always; the thinking is billed as output and
/// counts toward this limit, so a limit sized for the answer alone (about a hundred tokens of JSON) would cut it with no
/// text. 16,000 is the room the provider's own pages give an adaptive-thinking request, and stays under the
/// 21,333 above which its libraries require a streamed request; the reservation counts all of it.
Parameter ANTHROPICMAXTOKENS = 16000;

/// How much provider <code>anthropic</code>'s model thinks: <code>low</code>, the level its pages give simple tasks
/// that need the best speed and lowest cost. The task is a ranking of a few options under given rules with a short
/// answer that <class>Contrast.AI.Check</class> checks, and the answer must come within
/// <code>CONTRAST_AI_TIMEOUT_SECONDS</code>.
Parameter ANTHROPICEFFORT = "low";

/// Where provider <code>anthropic</code> runs the request: <code>global</code>, the routing its standard prices apply
/// to, which are the prices <class>Contrast.AI.Budget</class> lists. Left out, the key's workspace default would apply,
/// and a workspace that defaults to US-only inference is billed at 1.1 times those prices, so the recorded cost would
/// read low. A workspace that does not allow global routing refuses the request, which leaves the rules' order with
/// reason <code>provider_error</code>.
Parameter ANTHROPICGEO = "global";

/// The most of an answer that is kept or returned, in characters.
Parameter RAWMAX = 16384;

/// Sends <var>prompt</var> (<method>Contrast.AI.Prompt.Build</method>'s object) to the provider in force and returns
/// the status: <code>answered</code>, <code>timeout</code>, <code>provider_error</code>, or <code>output_refused</code>
/// for an answer the provider cut (<method>Outcome</method>); or, refused at the entry
/// with no request, the first that holds of <code>switched_off</code> (the installation's owner switched the model
/// off, whether or not a key is set), <code>no_key</code>, <code>provider_error</code> for the test double outside
/// test mode, <code>model_not_priced</code>, and <code>provider_error</code> for the address or the TLS configuration. <var>call</var> holds <code>status</code>, <code>provider</code>, <code>model</code>,
/// <code>raw</code> (the answer's text with the key removed; "" when nothing came back; only <method>Summary</method> of
/// an answer with no text to check), <code>inputTokens</code>, <code>outputTokens</code>, <code>durationMs</code> and
/// <code>stopReason</code> (the answer's stop reason where the provider gives one, else null). <var>correlationId</var>
/// and <var>workspaceId</var> go only to the log line, which also names the stop reason.
/// <p><var>provider</var> and <var>model</var>, when given, are the ones the request is for, so a caller that reserved
/// the day's budget for a provider and a model sends the request for those two and no others; left out, they are
/// read from <code>CONTRAST_AI_PROVIDER</code> and <code>CONTRAST_AI_MODEL</code>.</p>
ClassMethod Send(prompt As %DynamicObject, correlationId As %String, workspaceId As %String, Output call As %DynamicObject, provider As %String, model As %String) As %String
{
	If '$Data(provider) Set provider = ##class(Contrast.Setup).Setting("CONTRAST_AI_PROVIDER")
	If '$Data(model) Set model = ##class(Contrast.Setup).Setting("CONTRAST_AI_MODEL")
	Set call = ..Call("", provider, model)
	Set refused = "", why = ""
	If ##class(Contrast.Setup).Setting("CONTRAST_AI_MODE") = "rules" {
		Set refused = "switched_off", why = "switched_off"
	} ElseIf (provider = "") || (model = "") || ($SYSTEM.Util.GetEnviron("CONTRAST_AI_KEY") = "") {
		Set refused = "no_key", why = "no_key"
	} ElseIf (provider = "stub") && '##class(Contrast.AI.Stub).TestMode() {
		Set refused = "provider_error", why = "stub_refused"
	} ElseIf '##class(Contrast.AI.Budget).Price(provider, model, , , .listed) {
		Set refused = "model_not_priced", why = "model_not_priced"
	} ElseIf provider '= "stub" {
		If $ZConvert($Extract(..Address(provider), 1, 8), "L") '= "https://" {
			Set refused = "provider_error", why = "not_https"
		} ElseIf '..Tls(, .tlsWhy) {
			Set refused = "provider_error", why = "tls_unverified"
		}
	}
	If refused '= "" {
		Set call.status = refused
		Do ##class(Contrast.Log).Write("warn", "ai_not_sent", "reason=" _ why, correlationId, workspaceId)
		Quit refused
	}
	Set call.model = listed
	Set started = $ZHorolog
	Set stopReason = ""
	If provider = "stub" {
		Set status = ##class(Contrast.AI.Stub).Answer(prompt, .raw, .inputTokens, .outputTokens, .stopReason)
	} Else {
		Set status = ..Request(provider, listed, prompt, .raw, .inputTokens, .outputTokens, .stopReason)
	}
	Set ms = ..Since(started) * 1000 \ 1
	Set call.status = status, call.raw = $Extract(..Strip(raw), 1, ..#RAWMAX)
	Do call.%Set("inputTokens", inputTokens, $Select(inputTokens = "": "null", 1: "number"))
	Do call.%Set("outputTokens", outputTokens, $Select(outputTokens = "": "null", 1: "number"))
	Do call.%Set("durationMs", ms, "number")
	// Only a word of the provider's own list is kept as the stop reason, never other text of the answer.
	Set stopReason = $Select(..Word(stopReason) '= "": stopReason, 1: "")
	Do call.%Set("stopReason", stopReason, $Select(stopReason = "": "null", 1: "string"))
	Set detail = "provider=" _ provider _ " model=" _ listed _ " status=" _ status _ " ms=" _ ms _ $Select(stopReason = "": "", 1: " stop=" _ stopReason)
	Do ##class(Contrast.Log).Write($Select(status = "answered": "info", 1: "warn"), "ai_request", detail, correlationId, workspaceId)
	Quit status
}

/// Whether the client TLS configuration <parameter>SSLCONFIG</parameter> can carry a request: it exists in %SYS, is a
/// client configuration, is enabled, verifies the server's certificate, and its certificate file can be read (the same
/// rules as the weather service's). <var>why</var> says what is missing when it cannot.
ClassMethod Tls(Output config As %String, Output why As %String) As %Boolean
{
	Set config = ..#SSLCONFIG
	Quit ##class(Contrast.Weather.Live).Tls(config, .why)
}

/// <var>text</var> with every occurrence of the key's value removed.
ClassMethod Strip(text As %String) As %String
{
	Set key = $SYSTEM.Util.GetEnviron("CONTRAST_AI_KEY")
	If (key = "") || (text = "") Quit text
	Quit $Replace(text, key, "")
}

/// The address a request to <var>provider</var> goes to: for <code>openai</code>
/// <code>CONTRAST_AI_BASE_URL</code>, else <parameter>OPENAIBASE</parameter>, followed by
/// <code>/chat/completions</code>; for <code>anthropic</code> <parameter>ANTHROPICURL</parameter>; "" for any other.
ClassMethod Address(provider As %String) As %String
{
	If provider = "openai" {
		Set base = ##class(Contrast.Setup).Setting("CONTRAST_AI_BASE_URL")
		If base = "" Set base = ..#OPENAIBASE
		While $Extract(base, *) = "/" { Set base = $Extract(base, 1, * - 1) }
		Quit base _ "/chat/completions"
	}
	If provider = "anthropic" Quit ..#ANTHROPICURL
	Quit ""
}

/// The body of the request to <var>provider</var> for <var>model</var> and <var>prompt</var>, as each provider's API
/// takes it. For <code>anthropic</code>: the room of <method>MaxTokens</method>, the effort
/// <parameter>ANTHROPICEFFORT</parameter>, the answer held to <method>AnswerSchema</method> and the routing
/// <parameter>ANTHROPICGEO</parameter> whose prices the budget lists; thinking is left as
/// each model has it (adaptive), and nothing the API refuses is sent: no sampling parameter, no thinking budget, no
/// answer begun on the model's behalf.
ClassMethod Body(provider As %String, model As %String, prompt As %DynamicObject) As %DynamicObject
{
	If provider = "anthropic" {
		Set body = {"model": (model), "system": (prompt.system), "messages": [{"role": "user", "content": (prompt.user)}]}
		Do body.%Set("max_tokens", ..MaxTokens(provider, prompt), "number")
		Set body."output_config" = {"effort": (..#ANTHROPICEFFORT), "format": {"type": "json_schema", "schema": (..AnswerSchema())}}
		Set body."inference_geo" = ..#ANTHROPICGEO
		Quit body
	}
	Set body = {"model": (model), "messages": [{"role": "system", "content": (prompt.system)}, {"role": "user", "content": (prompt.user)}]}
	Do body.%Set("max_completion_tokens", ..MaxTokens(provider, prompt), "number")
	Set body."response_format" = {"type": "json_object"}
	Quit body
}

/// The most tokens a request to <var>provider</var> for <var>prompt</var> may answer with, as its body says and as the
/// day's budget reserves: <parameter>ANTHROPICMAXTOKENS</parameter> for <code>anthropic</code>, whose models think
/// first; the prompt's <code>maxOutputTokens</code> for any other.
ClassMethod MaxTokens(provider As %String, prompt As %DynamicObject) As %Integer
{
	If provider = "anthropic" Quit ..#ANTHROPICMAXTOKENS
	Quit $Select($IsObject(prompt): +prompt.maxOutputTokens, 1: 0)
}

/// The JSON schema the answer of provider <code>anthropic</code> is held to: the three keys of the prompt's
/// <code>answerShape</code> and no others, the options and questions by their fixed ids. It is the same for every
/// prompt, so the provider compiles it once. Holding the shape spares nothing of <class>Contrast.AI.Check</class>, which
/// still checks every id against the bundle.
ClassMethod AnswerSchema() As %DynamicObject
{
	Set options = [], list = ##class(Contrast.AI.Proposal).#LABELS
	For i = 1:1:$Length(list, ",") { Do options.%Push($Piece($Piece(list, ",", i), ":")) }
	Set questions = [], list = ##class(Contrast.AI.Prompt).#QUESTIONS
	For i = 1:1:$Length(list, ",") { Do questions.%Push($Piece(list, ",", i)) }
	Set reason = {"type": "object", "properties": {"sentenceId": {"type": "string"}, "factIds": {"type": "array", "items": {"type": "string"}, "minItems": 1}}, "required": ["sentenceId", "factIds"], "additionalProperties": false}
	Set properties = {"ranking": {"type": "array", "items": {"type": "string", "enum": (options)}, "minItems": 1}, "reasons": {"type": "array", "items": (reason), "minItems": 1}, "questionIds": {"type": "array", "items": {"type": "string", "enum": (questions)}}}
	Quit {"type": "object", "properties": (properties), "required": ["ranking", "reasons", "questionIds"], "additionalProperties": false}
}

/// Reads the answer <var>text</var> of a success from <var>provider</var>, and its token counts: for
/// <code>openai</code> <code>choices[0].message.content</code> and <code>usage.prompt_tokens</code>,
/// <code>usage.completion_tokens</code>; for <code>anthropic</code> the first <code>content</code> item of type
/// <code>text</code>, whatever comes before it (its models' thinking comes first), <var>stopReason</var> its
/// <code>stop_reason</code>, and as billed: every input token (<code>usage.input_tokens</code> with the cache's
/// <code>cache_creation_input_tokens</code> and <code>cache_read_input_tokens</code>, which the request never asks
/// for) and <code>usage.output_tokens</code>, its thinking included. False when the body is not such an answer or its
/// text is empty.
ClassMethod Read(provider As %String, body As %String, Output text As %String, Output inputTokens As %Integer, Output outputTokens As %Integer, Output stopReason As %String) As %Boolean
{
	Set text = "", inputTokens = "", outputTokens = "", stopReason = ""
	Try {
		Set answer = ##class(%DynamicAbstractObject).%FromJSON(body)
	} Catch {
		Set answer = ""
	}
	If '$IsObject(answer) || (answer.%ClassName(1) '= "%Library.DynamicObject") Quit 0
	If provider = "anthropic" {
		If answer.%GetTypeOf("stop_reason") = "string" Set stopReason = answer."stop_reason"
		If answer.%GetTypeOf("content") = "array" {
			Set iter = answer.content.%GetIterator()
			While iter.%GetNext(, .item) {
				If $IsObject(item) && (item.%ClassName(1) = "%Library.DynamicObject") && (item.type = "text") && (item.%GetTypeOf("text") = "string") {
					Set text = item.text
					Quit
				}
			}
		}
		If answer.%GetTypeOf("usage") = "object" {
			For name = "input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens" {
				If answer.usage.%GetTypeOf(name) = "number" Set inputTokens = inputTokens + answer.usage.%Get(name)
			}
			If answer.usage.%GetTypeOf("output_tokens") = "number" Set outputTokens = answer.usage."output_tokens"
		}
		Quit text '= ""
	}
	If answer.%GetTypeOf("choices") = "array" {
		Set first = answer.choices.%Get(0)
		If $IsObject(first) && $IsObject(first.message) && (first.message.%GetTypeOf("content") = "string") Set text = first.message.content
	}
	If answer.%GetTypeOf("usage") = "object" {
		If answer.usage.%GetTypeOf("prompt_tokens") = "number" Set inputTokens = answer.usage."prompt_tokens"
		If answer.usage.%GetTypeOf("completion_tokens") = "number" Set outputTokens = answer.usage."completion_tokens"
	}
	Quit text '= ""
}

/// The status of the answer <var>body</var> that <var>provider</var> gave with HTTP status <var>code</var>, with
/// <var>raw</var> what is kept of it, its tokens and its stop reason as <method>Read</method> reads them.
/// <p>For <code>anthropic</code> the stop reason is read before the content: <code>answered</code>, with the answer's
/// text, only for <code>end_turn</code> with a text; <code>output_refused</code> for an answer that was cut
/// (<code>max_tokens</code>, <code>model_context_window_exceeded</code>), since a cut answer is one the check could not
/// pass; <code>provider_error</code> for a refusal, any other stop reason, an answer that is not a success (a 429 or an
/// overloaded API too, none tried again) and a body that cannot be read. Of those it keeps only <method>Summary</method>,
/// never the body's free text: not a refusal's explanation, not an error's message, not a cut answer's half.</p>
/// <p>For any other provider: <code>answered</code> with the text; <code>provider_error</code> for an answer that is
/// not a success or cannot be read, keeping only <method>Summary</method> of it, as for <code>anthropic</code>.</p>
ClassMethod Outcome(provider As %String, code As %Integer, body As %String, Output raw As %String, Output inputTokens As %Integer, Output outputTokens As %Integer, Output stopReason As %String) As %String
{
	Set raw = "", inputTokens = "", outputTokens = "", stopReason = ""
	If provider = "anthropic" {
		If (code < 200) || (code > 299) {
			Set raw = ..Summary(code, body)
			Quit "provider_error"
		}
		Set read = ..Read(provider, body, .text, .inputTokens, .outputTokens, .stopReason)
		If (stopReason = "end_turn") && read {
			Set raw = text
			Quit "answered"
		}
		Set raw = ..Summary(code, body)
		If (stopReason = "max_tokens") || (stopReason = "model_context_window_exceeded") Quit "output_refused"
		Quit "provider_error"
	}
	If (code < 200) || (code > 299) {
		Set raw = ..Summary(code, body)
		Quit "provider_error"
	}
	If '..Read(provider, body, .raw, .inputTokens, .outputTokens) {
		Set raw = ..Summary(code, body)
		Quit "provider_error"
	}
	Quit "answered"
}

/// What is kept of an answer of provider <code>anthropic</code> that gives no text to check: a JSON text of the HTTP
/// <code>status</code> and, where the body has them, its <code>stopReason</code> and a refusal's
/// <code>category</code>, or an error's <code>type</code>, <code>errorCode</code> and <code>requestId</code>. Each is
/// kept only when it has the shape of such a value (lower-case words, a request id), so no free text of the body, and
/// no key, is ever kept.
ClassMethod Summary(code As %Integer, body As %String) As %String
{
	Set summary = {}
	Do summary.%Set("status", +code, "number")
	Try {
		Set answer = ##class(%DynamicAbstractObject).%FromJSON(body)
	} Catch {
		Set answer = ""
	}
	If $IsObject(answer) && (answer.%ClassName(1) = "%Library.DynamicObject") {
		If ..Word(answer.%Get("stop_reason")) '= "" Set summary.stopReason = answer."stop_reason"
		If (answer.%GetTypeOf("stop_details") = "object") && (..Word(answer."stop_details".category) '= "") Set summary.category = answer."stop_details".category
		If answer.%GetTypeOf("error") = "object" {
			Set error = answer.error
			If ..Word(error.type) '= "" Set summary.type = error.type
			If (error.%GetTypeOf("details") = "object") && (..Word(error.details."error_code") '= "") Set summary.errorCode = error.details."error_code"
		}
		Set id = answer.%Get("request_id")
		If ($Length(id) <= 64) && (id?1"req_"1.AN) Set summary.requestId = id
	}
	Quit summary.%ToJSON()
}

/// <var>value</var> when it is a word of an enumerated value, lower-case letters and underscores, at most 64; else "".
ClassMethod Word(value) As %String [ Private ]
{
	If $IsObject(value) || (value = "") || ($Length(value) > 64) Quit ""
	Quit $Select(value?1.(1L,1"_"): value, 1: "")
}

/// The one request to <var>provider</var>: <code>timeout</code> when no answer came within
/// <code>CONTRAST_AI_TIMEOUT_SECONDS</code>; <code>provider_error</code> for a refused connection (a certificate that
/// is not trusted, one that does not name the host); otherwise the status <method>Outcome</method> gives the answer,
/// with what it keeps in <var>raw</var>.
ClassMethod Request(provider As %String, model As %String, prompt As %DynamicObject, Output raw As %String, Output inputTokens As %Integer, Output outputTokens As %Integer, Output stopReason As %String) As %String [ Private ]
{
	Set raw = "", inputTokens = "", outputTokens = "", stopReason = ""
	Set address = ..Address(provider), timeout = ..Timeout()
	Set rest = $Piece(address, "://", 2, *), host = $Piece(rest, "/"), path = "/" _ $Piece(rest, "/", 2, *)
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(host, ":")
	If $Piece(host, ":", 2) '= "" Set request.Port = $Piece(host, ":", 2)
	Set request.Https = 1, request.SSLConfiguration = ..#SSLCONFIG, request.SSLCheckServerIdentity = 1
	Set request.Timeout = timeout, request.OpenTimeout = timeout
	Set request.ContentType = "application/json", request.ContentCharset = "UTF-8"
	If provider = "anthropic" {
		Do request.SetHeader("x-api-key", $SYSTEM.Util.GetEnviron("CONTRAST_AI_KEY"))
		Do request.SetHeader("anthropic-version", ..#ANTHROPICVERSION)
	} Else {
		Do request.SetHeader("Authorization", "Bearer " _ $SYSTEM.Util.GetEnviron("CONTRAST_AI_KEY"))
	}
	Do request.EntityBody.Write($ZConvert(..Body(provider, model, prompt).%ToJSON(), "O", "UTF8"))
	Set started = $ZHorolog
	Set sc = request.Post(path)
	If $$$ISERR(sc) {
		// A connection refused for its certificate or host name is the provider's error, and is not tried again.
		Quit $Select((..Since(started) >= (timeout - 0.5)) && '..Refused(sc): "timeout", 1: "provider_error")
	}
	Quit ..Outcome(provider, request.HttpResponse.StatusCode, ..Text(request.HttpResponse.Data), .raw, .inputTokens, .outputTokens, .stopReason)
}

/// Whether the error <var>sc</var> of a request is a refused secure connection: a certificate that is not trusted or
/// a failed handshake (6085), a certificate that does not name the host (6156), or no configuration (6159).
ClassMethod Refused(sc As %Status) As %Boolean
{
	Set codes = "," _ $SYSTEM.Status.GetErrorCodes(sc) _ ","
	Quit (codes [ ",6085,") || (codes [ ",6156,") || (codes [ ",6159,")
}

/// The seconds since <var>started</var>, a <code>$ZHorolog</code> value, across midnight too.
ClassMethod Since(started As %Numeric) As %Numeric [ Private ]
{
	Set seconds = $ZHorolog - started
	Quit $Select(seconds < 0: seconds + 86400, 1: seconds)
}

/// <code>CONTRAST_AI_TIMEOUT_SECONDS</code>, at least 1.
ClassMethod Timeout() As %Integer
{
	Set seconds = ##class(Contrast.Setup).Setting("CONTRAST_AI_TIMEOUT_SECONDS")
	If '$IsValidNum(seconds) || (seconds < 1) Quit 1
	Quit seconds \ 1
}

/// The text of the answer's body <var>data</var>, a stream or a string, read as UTF-8; at most a million characters.
ClassMethod Text(data) As %String [ Private ]
{
	If '$IsObject(data) Quit $ZConvert(data, "I", "UTF8")
	Set text = ""
	Do data.Rewind()
	While 'data.AtEnd && ($Length(text) < 1000000) {
		Set text = text _ data.Read(32000)
	}
	Quit $ZConvert(text, "I", "UTF8")
}

/// The fixed keys of <var>call</var>, with nothing yet sent.
ClassMethod Call(status As %String, provider As %String, model As %String) As %DynamicObject [ Private ]
{
	Set call = {"status": (status), "provider": (provider), "model": (model), "raw": ""}
	Do call.%Set("inputTokens", "", "null"), call.%Set("outputTokens", "", "null"), call.%Set("durationMs", "", "null"), call.%Set("stopReason", "", "null")
	Quit call
}

}
