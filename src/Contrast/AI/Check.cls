/// The check of the optional language model's answer, before anything of it is used.
/// <p>The answer is ids only: <code>{"ranking": [optionId, ...], "reasons": [{"sentenceId", "factIds": [...]}],
/// "questionIds": [...]}</code>. It passes only when it ranks legal options, each once, and chooses offered sentences,
/// each once, each explaining the first-ranked option with at least one of kind <code>pick</code>, each citing facts of
/// the bundle that the sentence may cite. Otherwise it is refused at the first rule it breaks, and the proposal falls
/// back to the rules' own with the reason <code>output_refused</code>; the rule's code is kept only in the record's
/// <code>validation</code>.</p>
Class Contrast.AI.Check [ Abstract ]
{

/// The question ids an answer may name.
Parameter QUESTIONS = "why_blocked,lots_skipped,delivery_history";

/// Checks <var>raw</var>, the model's answer text, against <var>bundle</var>, the letters of its legal options
/// <var>legalOptions</var> and its offered sentences <var>offered</var> (<method>Contrast.AI.Proposal.Offered</method>).
/// True with <var>choice</var> the parsed answer and <var>validation</var> <code>{"passed": true}</code>; false with
/// <var>choice</var> "" and <var>validation</var> <code>{"passed": false, "reason": code}</code>, at the first of, in
/// this order: <code>not_json</code>, <code>shape</code>, <code>option_not_legal</code>, <code>option_repeated</code>,
/// <code>effect_not_computed</code>, <code>sentence_not_offered</code>, <code>sentence_repeated</code>,
/// <code>no_facts</code>, <code>fact_not_in_bundle</code>, <code>fact_not_bound</code>,
/// <code>sentence_not_for_first</code>, <code>no_sentence_for_first</code>, <code>question_not_offered</code>.
ClassMethod Answer(raw As %String, bundle As %DynamicObject, legalOptions As %String, offered As %DynamicArray, Output choice As %DynamicObject, Output validation As %DynamicObject) As %Boolean
{
	Set choice = "", reason = ..Refusal(raw, bundle, legalOptions, offered, .parsed)
	If reason '= "" {
		Set validation = {"passed": false, "reason": (reason)}
		Quit 0
	}
	Set choice = parsed, validation = {"passed": true}
	Quit 1
}

/// The code of the first rule <var>raw</var> breaks, "" when it breaks none; <var>parsed</var> the answer object.
ClassMethod Refusal(raw As %String, bundle As %DynamicObject, legalOptions As %String, offered As %DynamicArray, Output parsed As %DynamicObject) As %String [ Private ]
{
	Set parsed = ""
	Try {
		Set parsed = ##class(%DynamicAbstractObject).%FromJSON(raw)
	} Catch {
		Set parsed = ""
	}
	If '$IsObject(parsed) || (parsed.%ClassName(1) '= "%Library.DynamicObject") Quit "not_json"
	If '..Shape(parsed) Quit "shape"

	// The answer's ids are compared as list items, never used as subscripts, until each is known to be one of ours:
	// an empty or very long id is then refused like any other unknown one.
	Set legal = ""
	For i = 1:1:$Length(legalOptions, ",") {
		Set optionId = ##class(Contrast.Evidence).OptionOfLetter($Piece(legalOptions, ",", i))
		If optionId '= "" Set legal = legal _ $ListBuild(optionId)
	}
	Set iter = parsed.ranking.%GetIterator()
	While iter.%GetNext(, .optionId) {
		If '$ListFind(legal, optionId) Return "option_not_legal"
	}
	Set ranked = "", iter = parsed.ranking.%GetIterator()
	While iter.%GetNext(, .optionId) {
		If $ListFind(ranked, optionId) Return "option_repeated"
		Set ranked = ranked _ $ListBuild(optionId)
	}
	Set first = parsed.ranking.%Get(0)

	Set offeredIds = "", iter = offered.%GetIterator()
	While iter.%GetNext(, .sentence) {
		Set sentences(sentence.sentenceId) = sentence, offeredIds = offeredIds _ $ListBuild(sentence.sentenceId)
	}
	Set facts = ##class(Contrast.Evidence).Facts(bundle)
	Set iter = parsed.reasons.%GetIterator()
	While iter.%GetNext(, .reasonLine) {
		If (reasonLine.sentenceId = "effect_net") && '$Data(sentences("effect_net")) && ..EffectNotComputed(reasonLine, first, facts) Return "effect_not_computed"
	}
	Set iter = parsed.reasons.%GetIterator()
	While iter.%GetNext(, .reasonLine) {
		If '$ListFind(offeredIds, reasonLine.sentenceId) Return "sentence_not_offered"
	}
	Set iter = parsed.reasons.%GetIterator()
	While iter.%GetNext(, .reasonLine) {
		If $Data(chosen(reasonLine.sentenceId)) Return "sentence_repeated"
		Set chosen(reasonLine.sentenceId) = ""
	}
	Set iter = parsed.reasons.%GetIterator()
	While iter.%GetNext(, .reasonLine) {
		If reasonLine.factIds.%Size() = 0 Return "no_facts"
	}
	Set iter = parsed.reasons.%GetIterator()
	While iter.%GetNext(, .reasonLine) {
		Set factIter = reasonLine.factIds.%GetIterator()
		While factIter.%GetNext(, .factId) {
			If '$IsObject(facts.%Get(factId)) Return "fact_not_in_bundle"
		}
	}
	Set iter = parsed.reasons.%GetIterator()
	While iter.%GetNext(, .reasonLine) {
		Set factIter = reasonLine.factIds.%GetIterator()
		While factIter.%GetNext(, .factId) {
			If '..Holds(sentences(reasonLine.sentenceId).mayCite, factId) Return "fact_not_bound"
		}
	}
	Set iter = parsed.reasons.%GetIterator()
	While iter.%GetNext(, .reasonLine) {
		If '..Holds(sentences(reasonLine.sentenceId).optionIds, first) Return "sentence_not_for_first"
	}
	Set pick = 0, iter = parsed.reasons.%GetIterator()
	While iter.%GetNext(, .reasonLine) {
		If sentences(reasonLine.sentenceId).kind = "pick" Set pick = 1
	}
	If 'pick Quit "no_sentence_for_first"
	Set iter = parsed.questionIds.%GetIterator()
	While iter.%GetNext(, .questionId) {
		If '..Holds(..#QUESTIONS, questionId) Return "question_not_offered"
	}
	Quit ""
}

/// Whether <var>answer</var> has exactly the keys <code>ranking</code>, <code>reasons</code> and
/// <code>questionIds</code>; <code>ranking</code> a list of one or more strings; <code>reasons</code> a list of one or
/// more objects of exactly <code>sentenceId</code>, a string, and <code>factIds</code>, a list of strings;
/// <code>questionIds</code> a list of strings.
ClassMethod Shape(answer As %DynamicObject) As %Boolean [ Private ]
{
	Set count = 0, iter = answer.%GetIterator()
	While iter.%GetNext(.key) {
		If (key '= "ranking") && (key '= "reasons") && (key '= "questionIds") Return 0
		Set count = count + 1
	}
	If count '= 3 Quit 0
	If (answer.%GetTypeOf("ranking") '= "array") || (answer.%GetTypeOf("reasons") '= "array") || (answer.%GetTypeOf("questionIds") '= "array") Quit 0
	If (answer.ranking.%Size() = 0) || (answer.reasons.%Size() = 0) Quit 0
	If '..Strings(answer.ranking) || '..Strings(answer.questionIds) Quit 0
	Set iter = answer.reasons.%GetIterator()
	While iter.%GetNext(.n) {
		If answer.reasons.%GetTypeOf(n) '= "object" Return 0
		Set reasonLine = answer.reasons.%Get(n), keys = 0, keyIter = reasonLine.%GetIterator()
		While keyIter.%GetNext(.key) {
			If (key '= "sentenceId") && (key '= "factIds") Return 0
			Set keys = keys + 1
		}
		If keys '= 2 Return 0
		If (reasonLine.%GetTypeOf("sentenceId") '= "string") || (reasonLine.%GetTypeOf("factIds") '= "array") Return 0
		If '..Strings(reasonLine.factIds) Return 0
	}
	Quit 1
}

/// Whether every item of <var>list</var> is a string.
ClassMethod Strings(list As %DynamicArray) As %Boolean [ Private ]
{
	Set iter = list.%GetIterator()
	While iter.%GetNext(.n) {
		If list.%GetTypeOf(n) '= "string" Return 0
	}
	Quit 1
}

/// Whether <var>list</var>, a list or a comma-separated text, holds <var>item</var>.
ClassMethod Holds(list, item As %String) As %Boolean [ Private ]
{
	If '$IsObject(list) Quit ("," _ list _ ",") [ ("," _ item _ ",")
	Set iter = list.%GetIterator()
	While iter.%GetNext(, .value) {
		If value = item Return 1
	}
	Quit 0
}

/// Whether the effect a chosen <code>effect_net</code> would describe was not computed: the effect of the shipment
/// the first-ranked option names, or an effect fact the reason cites, with <code>computed</code> false.
ClassMethod EffectNotComputed(reasonLine As %DynamicObject, first As %String, facts As %DynamicObject) As %Boolean [ Private ]
{
	Set option = facts.%Get("option:" _ first)
	If $IsObject(option) && (option.shipmentId '= "") {
		Set effect = facts.%Get("effect:" _ option.shipmentId)
		If $IsObject(effect) && 'effect.computed Quit 1
	}
	Set iter = reasonLine.factIds.%GetIterator()
	While iter.%GetNext(, .factId) {
		Set effect = facts.%Get(factId)
		If $IsObject(effect) && (effect.type = "effect") && 'effect.computed Return 1
	}
	Quit 0
}

}
