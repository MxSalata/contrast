/// The test double of the optional language model, provider <code>stub</code>: it answers from the prompt alone and
/// opens no connection. It runs only with <code>CONTRAST_TEST_MODE</code> 1, and is called only by
/// <method>Contrast.AI.Adapter.Send</method>, so its calls are counted and logged like any provider's.
/// <p>Its answer ranks first the option of the first offered sentence of kind <code>pick</code>, then the other legal
/// options in letter order, and gives as reasons every offered sentence bound to that option, each citing the first
/// fact it may cite. A test can make one answer go wrong in one of four ways by setting a point of
/// <code>^Contrast.TestFailAt</code>, which the stub removes once used: <code>ai_unknown_fact</code> (the first
/// reason cites a shipment that is not in the bundle), <code>ai_extra_option</code> (an option that is not legal is
/// ranked last), <code>ai_number</code> (free text with a figure stands where the first sentence id belongs) and
/// <code>ai_timeout</code> (no answer in time). A fifth point, <code>ai_reply</code>, set to
/// <code>$ListBuild(provider, httpStatus, body)</code>, has the stub answer as that provider's API would have with that
/// status and body, read by <method>Contrast.AI.Adapter.Outcome</method> as a real answer is. These change only what
/// the stub answers: the check and the fall-back that follow are the ones a real provider's answer meets.</p>
/// <p>A test can also have every answer take as long as a real one does (<method>TestWait</method>): the stub then
/// waits that long before it answers, and a wait as long as <code>CONTRAST_AI_TIMEOUT_SECONDS</code> or longer ends
/// at that timeout with no answer, as a request to a provider does.</p>
Class Contrast.AI.Stub [ Abstract ]
{

/// The stub's model, as the price table lists it.
Parameter MODEL = "stub-ranker";

/// The test points the stub reads, in the order it reads them.
Parameter POINTS = "ai_timeout,ai_reply,ai_unknown_fact,ai_extra_option,ai_number";

/// Answers <var>prompt</var> (<method>Contrast.AI.Prompt.Build</method>'s object): <code>answered</code> with the
/// JSON text <var>raw</var> and the token counts, or <code>timeout</code> with no text; at point <code>ai_reply</code>,
/// the status, kept text, tokens and <var>stopReason</var> its given answer has. Outside test mode it answers
/// <code>provider_error</code> and nothing else.
ClassMethod Answer(prompt As %DynamicObject, Output raw As %String, Output inputTokens As %Integer, Output outputTokens As %Integer, Output stopReason As %String) As %String
{
	Set raw = "", inputTokens = "", outputTokens = "", stopReason = ""
	If '..TestMode() Quit "provider_error"
	Set wait = +$Get(^Contrast.TestDelay("aiAnswer"))
	If wait > 0 {
		Set timeout = ##class(Contrast.AI.Adapter).Timeout()
		If wait >= timeout {
			Hang timeout
			Quit "timeout"
		}
		Hang wait
	}
	Set point = "", given = ""
	For i = 1:1:$Length(..#POINTS, ",") {
		Set name = $Piece(..#POINTS, ",", i)
		If $Data(^Contrast.TestFailAt(name)) {
			Set point = name, given = $Get(^Contrast.TestFailAt(name))
			Kill ^Contrast.TestFailAt(name)
			Quit
		}
	}
	If point = "ai_timeout" Quit "timeout"
	If point = "ai_reply" {
		If '$ListValid(given) || ($ListLength(given) < 3) Quit "provider_error"
		Quit ##class(Contrast.AI.Adapter).Outcome($List(given, 1), $List(given, 2), $List(given, 3), .raw, .inputTokens, .outputTokens, .stopReason)
	}
	Try {
		Set asked = ##class(%DynamicObject).%FromJSON(prompt.user)
	} Catch {
		Set asked = ""
	}
	If '$IsObject(asked) Quit "provider_error"
	Set answer = ..Normal(asked)
	If point = "ai_unknown_fact" {
		Set first = answer.reasons.%Get(0)
		If $IsObject(first) Do first.factIds.%Set(0, "shipment:00000000-0000-0000-0000-000000000000")
	} ElseIf point = "ai_extra_option" {
		Do answer.ranking.%Push("call_customer")
	} ElseIf point = "ai_number" {
		Set first = answer.reasons.%Get(0)
		If $IsObject(first) Set first.sentenceId = "113 more orders ready"
	}
	Set raw = answer.%ToJSON()
	Set inputTokens = ($Length(prompt.system) + $Length(prompt.user) + 3) \ 4, outputTokens = ($Length(raw) + 3) \ 4
	Quit "answered"
}

/// The stub's answer when no test point is set, from the legal options and the offered sentences of the prompt's
/// <var>asked</var> object.
ClassMethod Normal(asked As %DynamicObject) As %DynamicObject [ Private ]
{
	Set first = "", sentences = asked.sentences
	If $IsObject(sentences) {
		Set iter = sentences.%GetIterator()
		While iter.%GetNext(, .sentence) {
			If (sentence.kind = "pick") && $IsObject(sentence.optionIds) && (sentence.optionIds.%Size() > 0) {
				Set first = sentence.optionIds.%Get(0)
				Quit
			}
		}
	}
	Set ranking = [], reasons = []
	If first '= "" Do ranking.%Push(first)
	If $IsObject(asked.options) {
		Set iter = asked.options.%GetIterator()
		While iter.%GetNext(, .option) {
			If option.optionId '= first Do ranking.%Push(option.optionId)
		}
	}
	If (first '= "") && $IsObject(sentences) {
		Set iter = sentences.%GetIterator()
		While iter.%GetNext(, .sentence) {
			Set bound = 0, optionIter = sentence.optionIds.%GetIterator()
			While optionIter.%GetNext(, .optionId) {
				If optionId = first Set bound = 1
			}
			Continue:'bound
			Do reasons.%Push({"sentenceId": (sentence.sentenceId), "factIds": [(sentence.mayCite.%Get(0))]})
		}
	}
	Quit {"ranking": (ranking), "reasons": (reasons), "questionIds": []}
}

/// Test hook: from now on, every answer of the stub waits <var>seconds</var> first, in every process of the instance;
/// 0 ends the wait. Refused, and nothing changed, unless <code>CONTRAST_TEST_MODE</code> is 1.
ClassMethod TestWait(seconds As %Numeric) As %Status
{
	If '..TestMode() Quit $$$ERROR($$$GeneralError, "test hooks are off (CONTRAST_TEST_MODE is not 1)")
	If (seconds '= +seconds) || (seconds < 0) Quit $$$ERROR($$$GeneralError, "a wait is a number of seconds, 0 or more")
	If seconds = 0 {
		Kill ^Contrast.TestDelay("aiAnswer")
	} Else {
		Set ^Contrast.TestDelay("aiAnswer") = seconds
	}
	Quit $$$OK
}

/// Whether <code>CONTRAST_TEST_MODE</code> is 1. A setting that cannot be read is test mode off.
ClassMethod TestMode() As %Boolean
{
	Set on = 0
	Try {
		Set on = (##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1")
	} Catch {
		Set on = 0
	}
	Quit on
}

}
