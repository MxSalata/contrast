/// The day's spend on the optional language model, against <code>CONTRAST_AI_DAILY_BUDGET_USD</code>.
/// <p>Prices are per million tokens in micro-USD (one millionth of a dollar), each with the page it was read from and
/// the day it was read. A model with no dated price is not priced, and no request is ever made for it. The day is the
/// UTC day. Before each request the most the call can cost is reserved in one step; after it, the reservation is
/// settled to what the call cost. The day's total is <code>^Contrast.Count("ai_spend", YYYY-MM-DD)</code>, so a call
/// whose answer is later dropped is counted too.</p>
Class Contrast.AI.Budget [ Abstract ]
{

/// The dated prices, by <code>provider/model</code>. A provider's model that is not listed here is not priced, and
/// the installation then stays in Rules mode. The test double's price is not zero, so that a limit means something in
/// tests. A model priced by the prompt's length has <code>over</code>: <code>{promptTokens, inputMicroUsdPerMillion,
/// outputMicroUsdPerMillion}</code>, the prices of a request whose prompt has more than <code>promptTokens</code>
/// input tokens.
Parameter PRICES = "{""openai/gpt-4.1-mini"": {""inputMicroUsdPerMillion"": 400000, ""outputMicroUsdPerMillion"": 1600000, ""source"": ""https://developers.openai.com/api/docs/models/gpt-4.1-mini"", ""date"": ""2026-11-30""}, ""anthropic/claude-haiku-5-5"": {""inputMicroUsdPerMillion"": 100000, ""outputMicroUsdPerMillion"": 500000, ""over"": {""promptTokens"": 100000, ""inputMicroUsdPerMillion"": 500000, ""outputMicroUsdPerMillion"": 2500000}, ""source"": ""https://www.anthropic.com/pricing#api"", ""date"": ""2026-12-05""}, ""anthropic/claude-sonnet-5-5"": {""inputMicroUsdPerMillion"": 2000000, ""outputMicroUsdPerMillion"": 10000000, ""source"": ""https://www.anthropic.com/pricing#api"", ""date"": ""2026-12-05""}, ""anthropic/claude-opus-5-5"": {""inputMicroUsdPerMillion"": 4000000, ""outputMicroUsdPerMillion"": 20000000, ""source"": ""https://www.anthropic.com/pricing#api"", ""date"": ""2026-12-05""}, ""stub/stub-ranker"": {""inputMicroUsdPerMillion"": 1000000, ""outputMicroUsdPerMillion"": 4000000, ""source"": ""test double"", ""date"": ""2026-11-30""}}";

/// Characters counted as one input token when the test double's prompt is bounded before the call: the double counts
/// four characters a token, so three is above what it reports.
Parameter CHARSPERTOKEN = 3;

/// Tokens added to the bound of a prompt to provider <code>anthropic</code> for what the API adds to the text it is
/// sent: the turns' framing, and the instruction it gives a model whose answer is held to a schema, which its pages
/// say costs tokens without saying how many.
Parameter ANTHROPICALLOWANCE = 1000;

/// Tokens added to the bound of a prompt to provider <code>openai</code> for the framing of its two messages, which
/// the API counts as input too.
Parameter OPENAIALLOWANCE = 1000;

/// Whether <var>provider</var> and <var>model</var> have a dated price. The model is matched without regard to case;
/// <var>modelAsListed</var> is its spelling in the table, the one a request and a log line use; <var>over</var> the
/// prices of a long prompt when the model has them, else "".
ClassMethod Price(provider As %String, model As %String, Output inputPerMillion As %Integer, Output outputPerMillion As %Integer, Output modelAsListed As %String, Output over As %DynamicObject) As %Boolean
{
	Set inputPerMillion = "", outputPerMillion = "", modelAsListed = "", over = ""
	If (provider = "") || (model = "") Quit 0
	Set table = ##class(%DynamicObject).%FromJSON(..#PRICES)
	Set wanted = $ZConvert(provider _ "/" _ model, "L"), iter = table.%GetIterator()
	While iter.%GetNext(.key, .row) {
		Continue:$ZConvert(key, "L")'=wanted
		If '$IsObject(row) || (row.date = "") || (row.%GetTypeOf("inputMicroUsdPerMillion") '= "number") || (row.%GetTypeOf("outputMicroUsdPerMillion") '= "number") Return 0
		If row.%GetTypeOf("over") = "object" {
			Set tier = row.over
			If (tier.%GetTypeOf("promptTokens") '= "number") || (tier.%GetTypeOf("inputMicroUsdPerMillion") '= "number") || (tier.%GetTypeOf("outputMicroUsdPerMillion") '= "number") Return 0
			Set over = tier
		}
		Set inputPerMillion = row.inputMicroUsdPerMillion, outputPerMillion = row.outputMicroUsdPerMillion
		Set modelAsListed = $Piece(key, "/", 2, *)
		Return 1
	}
	Quit 0
}

/// The UTC day, <code>YYYY-MM-DD</code>.
ClassMethod Day() As %String
{
	Quit $ZDate($Piece($ZTimeStamp, ","), 3)
}

/// The day's budget in micro-USD, from <code>CONTRAST_AI_DAILY_BUDGET_USD</code>; a value that is not a number
/// counts as 0, so nothing is spent on it.
ClassMethod Limit() As %Integer
{
	Set usd = ##class(Contrast.Setup).Setting("CONTRAST_AI_DAILY_BUDGET_USD")
	If (usd = "") || '$IsValidNum(usd) || (usd < 0) Quit 0
	Quit usd * 1000000 \ 1
}

/// The day's total so far in micro-USD, reserved calls included.
ClassMethod Total(day As %String = {..Day()}) As %Integer
{
	Quit +$Get(^Contrast.Count("ai_spend", day))
}

/// Whether the day's total has reached the budget. A budget of 0 is spent at once.
ClassMethod Spent() As %Boolean
{
	Quit ..Total() >= ..Limit()
}

/// Reserves, in one step, the most a call to <var>model</var> of <var>provider</var> with <var>prompt</var> can cost:
/// its input tokens bounded by <method>InputBound</method>, and its largest answer, the room the request gives
/// (<method>Contrast.AI.Adapter.MaxTokens</method>, thinking included). A model priced by the prompt's length is
/// reserved at its long prompt's prices unless the bound shows the prompt cannot be that long. Answers "" when
/// reserved; <code>model_not_priced</code> when the model has no dated price (nothing is reserved);
/// <code>budget_spent</code> when the day's total has reached the budget or the reservation would take it past the
/// budget (the reservation is then taken back at once). <var>reservation</var> is <code>{day, reservedMicroUsd,
/// inputMicroUsdPerMillion, outputMicroUsdPerMillion}</code>, with <code>over</code> for such a model, when reserved,
/// else "".
ClassMethod Reserve(provider As %String, model As %String, prompt As %DynamicObject, Output reservation As %DynamicObject) As %String
{
	Set reservation = ""
	If '..Price(provider, model, .inPrice, .outPrice, , .over) Quit "model_not_priced"
	Set limit = ..Limit(), day = ..Day()
	If ..Total(day) >= limit Quit "budget_spent"
	Set inputTokens = ..InputBound(provider, prompt)
	Set outputTokens = ##class(Contrast.AI.Adapter).MaxTokens(provider, prompt)
	If $IsObject(over) && (inputTokens > over.promptTokens) {
		Set most = ..Cost(inputTokens, outputTokens, over.inputMicroUsdPerMillion, over.outputMicroUsdPerMillion)
	} Else {
		Set most = ..Cost(inputTokens, outputTokens, inPrice, outPrice)
	}
	Set total = $Increment(^Contrast.Count("ai_spend", day), most)
	If total > limit {
		Do $Increment(^Contrast.Count("ai_spend", day), -most)
		Quit "budget_spent"
	}
	Set reservation = {"day": (day)}
	Do reservation.%Set("reservedMicroUsd", most, "number")
	Do reservation.%Set("inputMicroUsdPerMillion", inPrice, "number"), reservation.%Set("outputMicroUsdPerMillion", outPrice, "number")
	If $IsObject(over) Set reservation.over = over
	Quit ""
}

/// The most input tokens <var>prompt</var> can be for <var>provider</var>. For a real provider, its system text and
/// user message counted as one token for each of their UTF-8 bytes, with <parameter>ANTHROPICALLOWANCE</parameter> or
/// <parameter>OPENAIALLOWANCE</parameter>: a tokenizer makes no token of less than a byte, while characters divided by
/// <parameter>CHARSPERTOKEN</parameter> came out below what provider <code>openai</code> counted for the supplied
/// shortage (15,815 against 16,657), and provider <code>anthropic</code>'s pages count about 2.5 characters to a token.
/// For the test double, the characters divided by <parameter>CHARSPERTOKEN</parameter>, rounded up.
ClassMethod InputBound(provider As %String, prompt As %DynamicObject) As %Integer
{
	If '$IsObject(prompt) Quit 0
	If provider = "anthropic" Quit $Length($ZConvert(prompt.system _ prompt.user, "O", "UTF8")) + ..#ANTHROPICALLOWANCE
	If provider = "openai" Quit $Length($ZConvert(prompt.system _ prompt.user, "O", "UTF8")) + ..#OPENAIALLOWANCE
	Set characters = $Length(prompt.system) + $Length(prompt.user)
	Quit (characters + ..#CHARSPERTOKEN - 1) \ ..#CHARSPERTOKEN
}

/// Settles <var>reservation</var> to what the call cost by its reported tokens, as the provider bills them: the
/// output's thinking is in its output tokens, and a request whose input passed the long prompt's
/// <code>promptTokens</code> pays that tier's prices for all of it. Moves the day's total by the cost less the
/// reservation, and returns the cost in micro-USD. Only a call whose input and output tokens both came back as
/// numbers is settled to them; with either missing (a call that timed out, answered nothing readable, or reported one
/// count only) the reservation stands as the cost, since what was billed is not known.
ClassMethod Settle(reservation As %DynamicObject, inputTokens As %Integer, outputTokens As %Integer) As %Integer
{
	If '$IsObject(reservation) Quit 0
	Set reserved = +reservation.reservedMicroUsd
	If '..Counted(inputTokens) || '..Counted(outputTokens) Quit reserved
	Set inPrice = reservation.inputMicroUsdPerMillion, outPrice = reservation.outputMicroUsdPerMillion
	If (reservation.%GetTypeOf("over") = "object") && (+inputTokens > reservation.over.promptTokens) {
		Set inPrice = reservation.over.inputMicroUsdPerMillion, outPrice = reservation.over.outputMicroUsdPerMillion
	}
	Set cost = ..Cost(+inputTokens, +outputTokens, inPrice, outPrice)
	If cost '= reserved Do $Increment(^Contrast.Count("ai_spend", reservation.day), cost - reserved)
	Quit cost
}

/// Whether <var>tokens</var> is a token count: a whole number, 0 or more.
ClassMethod Counted(tokens) As %Boolean [ Private ]
{
	If $IsObject(tokens) || (tokens = "") Quit 0
	Quit (tokens = +tokens) && (tokens >= 0) && (tokens = (tokens \ 1))
}

/// The cost in micro-USD of <var>inputTokens</var> and <var>outputTokens</var> at the prices per million given,
/// rounded up.
ClassMethod Cost(inputTokens As %Integer, outputTokens As %Integer, inputPerMillion As %Integer, outputPerMillion As %Integer) As %Integer
{
	Set product = (inputTokens * inputPerMillion) + (outputTokens * outputPerMillion)
	Quit (product + 999999) \ 1000000
}

}
