/// Contrast's own API description and the page that renders it, served by <class>Contrast.REST.ApiPage</class> under
/// <code>/contrast/api/v1</code>: <code>GET /openapi.json</code> (the description, made from the installed
/// <code>docs/api/openapi.yaml</code>), <code>GET /docs/</code> with the page's files from the module's
/// <code>web/dist/api-docs/</code>, and <code>GET /</code>, the API's own address, which says where those two are.
/// <p>The route table of <class>Contrast.API.Dispatch</class> forwards those paths here, so they pass the dispatcher's
/// checks and its request line like every route; a refusal answers in the API's own error form.</p>
Class Contrast.API.Description Extends Contrast.REST.ApiPage
{

/// The description as the module installs it.
Parameter DESCRIPTION = "docs/api/openapi.yaml";

/// The page's built files, part of the module's built front end.
Parameter PAGEFILES = "web/dist/api-docs/";

/// The API's name.
Parameter TITLE = "Contrast API";

/// The module's folder: the one the install put the engine's <code>python/</code> folder in, which it records in
/// <code>^Contrast.Config("pythonPath")</code>; else the folder the package manager has for the module; else "".
ClassMethod Root() As %String
{
	Set python = $Get(^Contrast.Config("pythonPath"))
	If $Extract(python, *-6, *) = "python/" Quit $Extract(python, 1, *-7)
	Set root = ""
	Try {
		Set module = ##class(%IPM.Storage.Module).NameOpen("contrast")
		If $IsObject(module) Set root = module.Root
	} Catch {
		Set root = ""
	}
	Quit root
}

/// <code>GET /</code>, the API's own address: where its page and its description are, each as an address on this
/// server, and the version of Contrast installed. It reads no table and needs no workspace.
ClassMethod getIndex() As %Status
{
	Do ..Common()
	Set base = $Piece(%request.URL, "?", 1)
	If $Extract(base, *) '= "/" Set base = base_"/"
	Set body = {}
	Do body.%Set("docs", base_"docs/", "string")
	Do body.%Set("openapi", base_"openapi.json", "string")
	Do body.%Set("version", $Get(^Contrast.Config("version")), "string")
	Do ..Put("Cache-Control", "no-cache")
	Set %response.ContentType = "application/json", %response.CharSet = "utf-8"
	Write body.%ToJSON()
	Quit $$$OK
}

/// Answers a refusal in the API's error form, with its status, correlation id and headers.
ClassMethod Refuse(code As %String, sentence As %String) As %Status
{
	Quit ##class(Contrast.API.Errors).Send(code, , sentence)
}

}
