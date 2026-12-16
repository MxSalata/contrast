/// The prompt the optional language model is sent for one shortage decision: the bundle's facts, the legal options,
/// the sentences offered for the bundle, the question ids, and the shape of the answer, which holds ids only.
/// <p>The prompt never holds a workspace, visitor or correlation id, an installation value or a setting's value: the
/// model ranks the options and picks prepared sentences and the facts they rest on, and our own code writes every
/// word a person reads.</p>
Class Contrast.AI.Prompt [ Abstract ]
{

/// The version of the prompt and of the answer's shape, kept with every record.
Parameter VERSION = 1;

/// The question ids the model may name.
Parameter QUESTIONS = "why_blocked,lots_skipped,delivery_history";

/// The most tokens the model may answer with.
Parameter MAXOUTPUT = 1024;

/// Builds <var>prompt</var> = <code>{promptVersion, system, user, maxOutputTokens}</code> for <var>bundle</var>.
/// <var>offered</var> is the list <method>Contrast.AI.Proposal.Offered</method> gives for it and
/// <var>legalOptions</var> the letters of the legal options in table order, as
/// <method>Contrast.Evidence.Options</method> gives them. <code>user</code> is a JSON text holding only
/// <code>facts</code>, <code>options</code> (<code>[{optionId, letter}]</code>), <code>sentences</code>,
/// <code>questionIds</code> and <code>answerShape</code>.
ClassMethod Build(bundle As %DynamicObject, offered As %DynamicArray, legalOptions As %String, Output prompt As %DynamicObject) As %Status
{
	Set prompt = ""
	If '$IsObject(bundle) || '$IsObject(bundle.facts) Quit ##class(Contrast.Engine).Error("server_error", , "no bundle to build the prompt from")
	If '$IsObject(offered) Quit ##class(Contrast.Engine).Error("server_error", , "no offered sentences to build the prompt from")
	Set options = []
	For i = 1:1:$Length(legalOptions, ",") {
		Set letter = $Piece(legalOptions, ",", i)
		Continue:letter=""
		Set optionId = ##class(Contrast.Evidence).OptionOfLetter(letter)
		If optionId '= "" Do options.%Push({"optionId": (optionId), "letter": (letter)})
	}
	If options.%Size() = 0 Quit ##class(Contrast.Engine).Error("server_error", , "no legal option to rank")
	Set sentences = []
	Set iter = offered.%GetIterator()
	While iter.%GetNext(, .sentence) {
		Do sentences.%Push({"sentenceId": (sentence.sentenceId), "kind": (sentence.kind), "optionIds": (sentence.optionIds), "mayCite": (sentence.mayCite), "text": (sentence.text)})
	}
	Set questions = []
	For i = 1:1:$Length(..#QUESTIONS, ",") { Do questions.%Push($Piece(..#QUESTIONS, ",", i)) }
	Set shape = {"ranking": ["<optionId>"], "reasons": [{"sentenceId": "<sentenceId>", "factIds": ["<factId>"]}], "questionIds": ["<questionId>"]}
	Set user = {"facts": (bundle.facts), "options": (options), "sentences": (sentences), "questionIds": (questions), "answerShape": (shape)}
	Set prompt = {"promptVersion": (""_..#VERSION), "system": (..Instruction()), "user": (user.%ToJSON())}
	Do prompt.%Set("maxOutputTokens", ..#MAXOUTPUT, "number")
	Quit $$$OK
}

/// The instruction the model is given with every prompt.
ClassMethod Instruction() As %String
{
	Set text = "You rank the options of one part shortage: which action to take first. "
	Set text = text _ "The user message is a JSON object: facts (the evidence, each with its factId), options (the legal options), "
	Set text = text _ "sentences (prepared reasons, each with the options it may explain in optionIds and the facts it may cite in mayCite), "
	Set text = text _ "questionIds and answerShape. "
	Set text = text _ "Rank only optionIds from options, each at most once, the best first. "
	Set text = text _ "Choose reasons only from sentences, each at most once, each one listing the first-ranked option in its optionIds, "
	Set text = text _ "and at least one of kind pick. "
	Set text = text _ "For each reason cite one or more factIds, only from that sentence's mayCite. "
	Set text = text _ "questionIds may hold only ids from questionIds, or be empty. "
	Set text = text _ "Answer with one JSON object of exactly the keys ranking, reasons and questionIds, as answerShape shows, and nothing else: "
	Set text = text _ "no other text, no figures and no words of your own."
	Quit text
}

}
