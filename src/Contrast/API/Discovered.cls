/// Contrast's API a second time, as the instance itself discovers it from the route map of
/// <class>Contrast.API.Dispatch</class>, with no description written: <class>Contrast.REST.ApiPage</class> with no
/// description file, under <code>/contrast/api/v1/discovered</code>: <code>GET /discovered/openapi.json</code> and the
/// same page as <class>Contrast.API.Description</class>'s at <code>GET /discovered/docs/</code>.
/// <p>The described page at <code>/contrast/api/v1/docs/</code> stays the main one: its description is written by hand,
/// with every query parameter, body, field and example. Each page links to the other in one line, and this one says
/// which call of the described page it does not list: <code>GET /openapi.json</code>, a route of the page itself.
/// The route table forwards these paths here, so they pass the dispatcher's checks and its request line like every
/// route; a refusal answers in the API's own error form.</p>
Class Contrast.API.Discovered Extends Contrast.REST.ApiPage
{

/// The route map described.
Parameter ROUTEMAP = "Contrast.API.Dispatch";

/// The page's built files, the same as the described page's.
Parameter PAGEFILES = "web/dist/api-docs/";

/// The API's name on this page.
Parameter TITLE = "Contrast API, as the instance discovers it";

/// Sam's question, which lot of an ingredient to ship next, with the part in the path.
Parameter FIRSTCALL = "getPartNextLot";

/// The words above the first call.
Parameter LABEL = "Try this first: enter a part, such as PART004";

/// The read that answers 401 while this browser has no visit of its own in demo mode.
Parameter SESSION = "getWorkspace";

/// The cookie of a visit in demo mode.
Parameter SESSIONCOOKIE = "contrast_visitor";

/// What the cookie is.
Parameter SESSIONNOTE = "Only on the public demo: the cookie names the visitor's own workspace, and opening Contrast in this browser sets it. An install of your own asks for no sign-in.";

/// Why this page lists one call fewer than the described one.
Parameter NOTE = "It lists one call fewer than the described page: GET /openapi.json, which serves the description, is a route of the page itself, and those are left out here.";

/// The key of the page: the parameters above, the link back to Contrast with its colour scheme and mark, as the
/// described page has them, the field of the session's read that says an install asks for no sign-in, and one line
/// naming the described page.
ClassMethod PageKey() As %DynamicObject
{
	Set key = ##super()
	Set key.app = {"name": "Contrast", "address": "/contrast/", "schemeKey": "mantine-color-scheme-value", "mark": "/contrast/favicon.svg"}
	Set key.noSignIn = {"field": "mode", "is": "local", "words": "No sign-in on this install."}
	Set key.also = {"text": "Main view: the described API, with every parameter, field and example", "address": "/contrast/api/v1/docs/"}
	Quit key
}

/// The module's folder, as the described page finds it.
ClassMethod Root() As %String
{
	Quit ##class(Contrast.API.Description).Root()
}

/// Answers a refusal in the API's error form, with its status, correlation id and headers.
ClassMethod Refuse(code As %String, sentence As %String) As %Status
{
	Quit ##class(Contrast.API.Errors).Send(code, , sentence)
}

}
