/// An API's own description and the page that renders it, served by the instance itself: a REST class that any REST
/// application of the instance can mount, as the dispatch class of a web application of its own or by forwarding a
/// prefix of its own route map to it (<code>&lt;Map Prefix="/api-page" Forward="..."/&gt;</code>). A host gives it
/// four things, as the parameters of a subclass:
/// <ul><li><parameter>DESCRIPTION</parameter>, the description's file: OpenAPI as JSON or YAML;</li>
/// <li><parameter>PAGEFILES</parameter>, the folder of the page's built files;</li>
/// <li><parameter>TITLE</parameter>, the API's name, said only in the sentence answered while the folder has no page;</li>
/// <li><parameter>POLICY</parameter>, the content security policy of every answer: by default, this origin only.</li></ul>
/// <p>The routes it serves run under the host application's own authorisation: the web application's authentication
/// and roles, and the checks the host runs before it forwards a request here. The class adds no check of who asks.
/// A relative path is taken from <method>Root</method>, which a subclass may override.</p>
/// <p>It answers <code>GET openapi.json</code> with the description as JSON: a JSON file as its own bytes, once it
/// parses, with no Python step; a YAML file read with the YAML module of the instance's embedded Python. Nothing is
/// fetched. <code>GET docs/</code> answers the page's <code>index.html</code>; <code>GET docs/&lt;file&gt;</code> and
/// <code>GET docs/&lt;folder&gt;/&lt;file&gt;</code> the page's other files, plain names only, only those of the types
/// in <method>ContentType</method> and only inside the page's folder. Every answer carries <parameter>POLICY</parameter>,
/// so a browser loads the page's scripts, styles, images and fonts, and sends its requests, to this instance's own
/// origin only.</p>
/// <p>With no <parameter>DESCRIPTION</parameter>, a host names instead <parameter>ROUTEMAP</parameter>, its own dispatch
/// class, and <code>GET openapi.json</code> answers what the instance itself discovers from that class's route map
/// (<class>%REST.API</class>): each route's method, path, path parameters and comments, and nothing a route map does not
/// hold, such as query parameters or the shapes of answers. It shows the routes of that class's route map, with the
/// prefixes it forwards to other classes; never those it sends to this class, never another application's: the class
/// is named in code, never by a request. The first call, its label and the read that tells whether the browser has a
/// session come from parameters too. The description is kept per class and made again when a class it comes from is
/// compiled.</p>
Class Contrast.REST.ApiPage Extends %CSP.REST
{

/// The description's file: OpenAPI as YAML (<code>.yaml</code>, <code>.yml</code>) or JSON (<code>.json</code>).
Parameter DESCRIPTION As STRING;

/// The folder of the page's built files: its <code>index.html</code> and what that loads.
Parameter PAGEFILES As STRING;

/// With no <parameter>DESCRIPTION</parameter>: the dispatch class whose route map the instance itself describes, as
/// it describes the web application of this namespace that dispatches to that class. It is set in code only, never
/// taken from a request, so a visitor sees the routes of that class's route map, with the prefixes it forwards to other
/// classes; never those it sends to this class, never another application's.
Parameter ROUTEMAP As STRING;

/// With no <parameter>DESCRIPTION</parameter>: the operation id (the handler method's name) of the call the page opens
/// on; with none, the first call of the list.
Parameter FIRSTCALL As STRING;

/// With no <parameter>DESCRIPTION</parameter>: the words the page writes above its first call.
Parameter LABEL As STRING;

/// With no <parameter>DESCRIPTION</parameter>: the operation id of a read that answers <code>401</code> while the
/// browser holds no session, which the page asks on load to say so beside Send.
Parameter SESSION As STRING;

/// With no <parameter>DESCRIPTION</parameter>: the cookie that carries the browser's session, when the host has one;
/// every call is then described as sent with it, or with none.
Parameter SESSIONCOOKIE As STRING;

/// With no <parameter>DESCRIPTION</parameter>: what the session cookie is, said under the page's sign-in line.
Parameter SESSIONNOTE As STRING;

/// With no <parameter>DESCRIPTION</parameter>: one more sentence for the page's first lines, after the one that says
/// where the description comes from, such as which call of a described page this one does not list.
Parameter NOTE As STRING;

/// The API's name, used only in the one sentence a request for the page gets while the page is not installed.
Parameter TITLE As STRING = "This API";

/// The content security policy of every answer: nothing from another origin, no plug-in, no frame around the page.
Parameter POLICY As STRING = "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; font-src 'self'; connect-src 'self'; object-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'";

Parameter HandleCorsRequest = 0;

Parameter UseSession = 0;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
<Route Url="/openapi.json" Method="GET" Call="getOpenApi"/>
<Route Url="/docs" Method="GET" Call="getPageAddress"/>
<Route Url="/docs/" Method="GET" Call="getPage"/>
<Route Url="/docs/:file" Method="GET" Call="getPageFile"/>
<Route Url="/docs/:folder/:file" Method="GET" Call="getPageAsset"/>
</Routes>
}

/// <code>GET openapi.json</code>: the description as JSON (a JSON file sent as it is, with no Python step; a YAML file
/// through <method>YamlAsJson</method>), <code>no-cache</code>, with an entity tag of its bytes and
/// <code>304</code> with no body when <code>If-None-Match</code> holds it. <code>404</code> when the file is not there;
/// <code>500</code> when it cannot be read as YAML or JSON.
ClassMethod getOpenApi() As %Status
{
	Do ..Common()
	If ..#DESCRIPTION = "" Quit ..SendDiscovered()
	Set file = ..Path(..#DESCRIPTION)
	If (file = "") || '##class(%File).Exists(file) || ##class(%File).DirectoryExists(file) Quit ..Refuse("not_found", "The API description is not installed on this instance.")
	Set json = "", type = $ZConvert($Piece(file, ".", *), "L")
	Try {
		If (type = "yaml") || (type = "yml") {
			Set json = ..YamlAsJson(file)
		} ElseIf type = "json" {
			Set json = $ZConvert(..Bytes(file), "I", "UTF8")
			Set parsed = ##class(%DynamicAbstractObject).%FromJSON(json)
			If '$IsObject(parsed) Set json = ""
		}
	} Catch ex {
		Set json = ""
	}
	If json = "" Quit ..Refuse("server_error", "The API description could not be read on this instance.")
	Set tag = ..Tag($ZConvert(json, "O", "UTF8"))
	Do ..Put("Cache-Control", "no-cache")
	Do ..Put("ETag", tag)
	Set %response.ContentType = "application/json", %response.CharSet = "utf-8"
	If ..Matches(tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Write json
	Quit $$$OK
}

/// The answer of <code>GET openapi.json</code> when no description's file is named: the description of
/// <method>Discovered</method>, <code>no-cache</code>, with an entity tag of its bytes and <code>304</code> with no body
/// when <code>If-None-Match</code> holds it; <code>404</code> when the instance cannot describe the route map.
ClassMethod SendDiscovered() As %Status
{
	Set json = ..DiscoveredJson()
	If json = "" Quit ..Refuse("not_found", "The instance could not describe the routes of this API.")
	Set tag = ..Tag($ZConvert(json, "O", "UTF8"))
	Do ..Put("Cache-Control", "no-cache")
	Do ..Put("ETag", tag)
	Set %response.ContentType = "application/json", %response.CharSet = "utf-8"
	If ..Matches(tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Write json
	Quit $$$OK
}

/// <method>Discovered</method> as JSON text, or "" when the instance cannot describe the route map. The text is kept
/// per class in the instance's temporary database (<code>^IRIS.Temp.ApiPage</code>, gone at a restart), with the
/// compile times of the classes it is made from (<method>Stamp</method>), and made again only when
/// one of them, or the web application it describes, has changed.
ClassMethod DiscoveredJson() As %String
{
	Set app = ..Application(), stamp = ..Stamp()
	If (app = "") || (stamp = "") Quit ""
	Set kept = $Get(^IRIS.Temp.ApiPage(..%ClassName(1)))
	If ($ListGet(kept, 1) = app) && ($ListGet(kept, 2) = stamp) Quit $ListGet(kept, 3)
	Set described = ..Discovered(app)
	If '$IsObject(described) Quit ""
	Set json = described.%ToJSON()
	// A copy that cannot be kept is made again at the next read; the answer is the same.
	Try {
		Set ^IRIS.Temp.ApiPage(..%ClassName(1)) = $ListBuild(app, stamp, json)
	} Catch {
	}
	Quit json
}

/// The web application of this namespace whose dispatch class is <parameter>ROUTEMAP</parameter>, as the instance
/// lists its REST applications (<class>%REST.API</class>); the first by name when several are, "" when none is.
ClassMethod Application() As %String
{
	Set routeMap = ..#ROUTEMAP, found = ""
	If routeMap = "" Quit ""
	Try {
		Set sc = ##class(%REST.API).GetWebRESTApps($Namespace, .apps)
		If $$$ISOK(sc) {
			For i = 1:1:apps.Count() {
				Set one = apps.GetAt(i)
				If (one.dispatchClass = routeMap) && ((found = "") || (found ] one.name)) Set found = one.name
			}
		}
	} Catch {
		Set found = ""
	}
	Quit found
}

/// The compile times of the classes a discovered description is made from: this class, <parameter>ROUTEMAP</parameter>
/// and each class its route map forwards a prefix to. "" when <parameter>ROUTEMAP</parameter> is not compiled.
ClassMethod Stamp() As %String
{
	Set routeMap = ..#ROUTEMAP
	If (routeMap = "") || '##class(%Dictionary.CompiledClass).%ExistsId(routeMap) Quit ""
	Do ..RouteMap(routeMap, , .forwards)
	Set stamp = $ListBuild(..Compiled(..%ClassName(1)), ..Compiled(routeMap)), class = ""
	For {
		Set class = $Order(forwards(class))
		Quit:class=""
		Set stamp = stamp_$ListBuild(..Compiled(class))
	}
	Quit stamp
}

/// The class <var>class</var> and the time it was last compiled, or the name alone when it is not compiled.
ClassMethod Compiled(class As %String) As %String
{
	Set compiled = ##class(%Dictionary.CompiledClass).%OpenId(class, 0)
	Quit class_" "_$Select($IsObject(compiled): compiled.TimeChanged, 1: "")
}

/// The routes of web application <var>app</var> as the instance itself describes them from its dispatch class's route
/// map (<class>%REST.API</class>, OpenAPI 2.0), written as OpenAPI 3.1 for the page: the application's address as the
/// server; as the version, the instance's own when it gives one, otherwise "compiled" and the time the route map was
/// compiled; each route with its method, its operation id, its path parameters, the comment written before it in the
/// route map as its summary, and the comment of its method where the instance finds one; the routes the route map
/// sends to this class or to any other class of the page (<method>RouteMap</method>) left out. The instance labels
/// every route's answers "(Expected Result)" and "(Unexpected Error)", which say nothing of the call, so each is
/// written as one plain sentence (<method>AnswerWords</method>). The key the page reads
/// (<method>PageKey</method>) and, with <parameter>SESSIONCOOKIE</parameter>, the session's cookie as each call's
/// sign-in, or none. "" when the instance cannot describe it.
ClassMethod Discovered(app As %String) As %DynamicObject
{
	Set swagger = ""
	Try {
		Set sc = ##class(%REST.API).GetWebRESTApplication("", app, .swagger)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) || '$IsObject(swagger) || '$IsObject(swagger.paths) Quit ""
	Do ..RouteMap(..#ROUTEMAP, .own)
	Set routeMap = ..#ROUTEMAP
	Set title = $Select(..#TITLE = "This API": app, 1: ..#TITLE)
	// A route map has no release version; the time it was compiled is said as that, never as a version number.
	Set version = $Select(swagger.info.version '= "": swagger.info.version, 1: "compiled "_$ZDateTime($Piece(..Compiled(routeMap), " ", 2), 3, 1))
	Set info = {"title": (title), "version": (version)}
	Set info.summary = "This API as IRIS derives it from the route map of "_routeMap_" alone: each call's method, path and the comment beside its route, with nothing written by hand."_$Select(..#NOTE = "": "", 1: " "_..#NOTE)
	Set info.description = "Each call's method, path, path parameters and the comment written beside its route are read by the instance from the route map itself. Query parameters, request bodies and the fields of answers are not in a route map, so they are not described here."
	Set key = ..PageKey()
	If $IsObject(key) && key.%Size() Do info.%Set("x-api-page", key)
	Set out = {"openapi": "3.1.0", "info": (info), "servers": [{"url": (swagger.basePath)}], "paths": {}}
	If ..#SESSIONCOOKIE '= "" {
		Set scheme = {"type": "apiKey", "in": "cookie", "name": (..#SESSIONCOOKIE)}
		If ..#SESSIONNOTE '= "" Set scheme.description = ..#SESSIONNOTE
		Set out.components = {"securitySchemes": {"session": (scheme)}}
		Set out.security = [{"session": []}, {}]
	}
	Set paths = swagger.paths.%GetIterator()
	While paths.%GetNext(.path, .item) {
		If ..IsOwn(path, "", .own) Continue
		Set ops = item.%GetIterator(), kept = {}
		While ops.%GetNext(.method, .op) {
			If ..IsOwn(path, method, .own) Continue
			Set one = {"operationId": (op.operationId), "responses": {}}
			If op.summary '= "" Set one.summary = $ZStrip(op.summary, "<>W")
			If op.description '= "" Set one.description = $ZStrip(op.description, "<>W")
			Set params = [], body = 0
			If $IsObject(op.parameters) {
				Set each = op.parameters.%GetIterator()
				While each.%GetNext(, .p) {
					If p.in = "body" { Set body = 1 Continue }
					Set param = {"name": (p.name), "in": (p.in), "schema": {"type": ($Select(p.type '= "": p.type, 1: "string"))}}
					Do param.%Set("required", ''p.required, "boolean")
					Do params.%Push(param)
				}
			}
			If params.%Size() Set one.parameters = params
			If body Set one.requestBody = {"content": {"application/json": {"schema": {}}}}
			If $IsObject(op.responses) {
				Set answers = op.responses.%GetIterator()
				While answers.%GetNext(.code, .answer) {
					Do one.responses.%Set(code, {"description": (..AnswerWords(answer.description))})
				}
			}
			Do kept.%Set(method, one)
		}
		If kept.%Size() Do out.paths.%Set(path, kept)
	}
	Quit out
}

/// The words of an answer of a discovered call: the instance's own labels for the answers of every route, which a
/// reader cannot use, as one plain sentence each; any other text as it is.
ClassMethod AnswerWords(label As %String) As %String
{
	Quit $Case(label,
		"(Expected Result)": "The call's answer. A route map does not say what it holds.",
		"(Unexpected Error)": "Any other answer, an error included.",
		: label)
}

/// The key the page reads (<code>x-api-page</code>) of a discovered description: <parameter>FIRSTCALL</parameter>,
/// <parameter>LABEL</parameter> and <parameter>SESSION</parameter>, those that are set. A subclass may add to it, such as
/// the application's link back (<code>app</code>) or a line naming another page (<code>also</code>).
ClassMethod PageKey() As %DynamicObject
{
	Set key = {}
	If ..#FIRSTCALL '= "" Set key.firstCall = ..#FIRSTCALL
	If ..#LABEL '= "" Set key.label = ..#LABEL
	If ..#SESSION '= "" Set key.session = ..#SESSION
	Quit key
}

/// Reads the route map of dispatch class <var>class</var>: <var>own</var> holds the routes it sends to a class of the
/// page (this class or any subclass of it), as <code>own("route", method, path)</code>, and the prefixes it forwards
/// to one, as <code>own("prefix", path)</code>, each path written as the instance's description writes it
/// (<code>/docs/{file}</code>); <var>forwards</var> holds every class it forwards a prefix to.
ClassMethod RouteMap(class As %String, Output own, Output forwards)
{
	Kill own, forwards
	Set xdata = ##class(%Dictionary.CompiledXData).%OpenId(class_"||UrlMap")
	If '$IsObject(xdata) Quit
	Set sc = ##class(%XML.TextReader).ParseStream(xdata.Data, .reader)
	If $$$ISERR(sc) Quit
	Set page = "Contrast.REST.ApiPage"
	While reader.Read() {
		If reader.NodeType '= "element" Continue
		If reader.LocalName = "Route" {
			Set url = "", method = "", call = ""
			If reader.MoveToAttributeName("Url") Set url = reader.Value
			If reader.MoveToAttributeName("Method") Set method = $ZConvert(reader.Value, "L")
			If reader.MoveToAttributeName("Call") Set call = reader.Value
			Set target = $Select(call [ ":": $Piece(call, ":", 1), 1: class)
			If ..IsPage(target, page) Set own("route", method, ..SwaggerPath(url)) = ""
		} ElseIf reader.LocalName = "Map" {
			Set prefix = "", forward = ""
			If reader.MoveToAttributeName("Prefix") Set prefix = reader.Value
			If reader.MoveToAttributeName("Forward") Set forward = reader.Value
			If forward = "" Continue
			Set forwards(forward) = ""
			If ..IsPage(forward, page) Set own("prefix", ..SwaggerPath(prefix)) = ""
		}
	}
}

/// Whether discovered path <var>path</var> (and, when given, its method <var>method</var>) is one the route map sends
/// to a class of the page, as <method>RouteMap</method> read it into <var>own</var>: the route itself, or any path
/// under a prefix forwarded to one.
ClassMethod IsOwn(path As %String, method As %String, ByRef own) As %Boolean
{
	If (method '= "") && $Data(own("route", method, path)) Quit 1
	Set prefix = "", found = 0
	For {
		Set prefix = $Order(own("prefix", prefix))
		Quit:prefix=""
		If (path = prefix) || ($Extract(path, 1, $Length(prefix) + 1) = (prefix_"/")) Set found = 1 Quit
	}
	Quit found
}

/// Whether class <var>class</var> is <var>page</var>, the class of the page, or a subclass of it.
ClassMethod IsPage(class As %String, page As %String) As %Boolean [ Private ]
{
	If class = page Quit 1
	If '##class(%Dictionary.CompiledClass).%ExistsId(class) Quit 0
	Quit ''$ClassMethod(class, "%Extends", page)
}

/// A route map's address as the instance's description writes it: each <code>:name</code> part as
/// <code>{name}</code>.
ClassMethod SwaggerPath(url As %String) As %String
{
	Set out = ""
	For i = 1:1:$Length(url, "/") {
		Set part = $Piece(url, "/", i)
		If $Extract(part) = ":" Set part = "{"_$Extract(part, 2, *)_"}"
		Set out = out_$Select(i = 1: "", 1: "/")_part
	}
	Quit out
}

/// <code>GET docs</code>: the page's address with its closing slash, so the page's relative addresses resolve inside
/// it.
ClassMethod getPageAddress() As %Status
{
	Do ..Common()
	Set path = $Piece(%request.URL, "?", 1)
	Set %response.Status = "302 Found"
	Do ..Put("Location", $Piece(path, "/", *)_"/")
	Quit $$$OK
}

/// <code>GET docs/</code>: the page's <code>index.html</code>, or, while the page's folder holds none, one plain
/// sentence that says so and where the description is.
ClassMethod getPage() As %Status
{
	Do ..Common()
	Set file = ..PageFile("", "index.html")
	If (file '= "") && ##class(%File).Exists(file) Quit ..Send(file)
	Set path = $Piece(%request.URL, "?", 1)
	Set base = $Select($Extract(path, *-5, *) = "/docs/": $Extract(path, 1, *-6), 1: "")
	Do ..Put("Cache-Control", "no-cache")
	Set %response.ContentType = "text/plain", %response.CharSet = "utf-8"
	Write ..#TITLE_": the page that renders this API's description is not installed on this instance yet; the description itself is at "_base_"/openapi.json."
	Quit $$$OK
}

/// <code>GET docs/&lt;file&gt;</code>: a file of the page's folder.
ClassMethod getPageFile(file As %String) As %Status
{
	Do ..Common()
	Set path = ..PageFile("", file)
	If (path = "") || '##class(%File).Exists(path) Quit ..Refuse("not_found", "This page has no such file.")
	Quit ..Send(path)
}

/// <code>GET docs/&lt;folder&gt;/&lt;file&gt;</code>: a file of a folder inside the page's folder, such as its
/// <code>assets</code>.
ClassMethod getPageAsset(folder As %String, file As %String) As %Status
{
	Do ..Common()
	Set path = ..PageFile(folder, file)
	If (path = "") || '##class(%File).Exists(path) Quit ..Refuse("not_found", "This page has no such file.")
	Quit ..Send(path)
}

/// The full name of file <var>file</var> in folder <var>folder</var> ("" for the page's own folder) of the page's
/// folder, or "" when the request may not have it: a name that is not plain (anything but letters, digits, ".",
/// "_" and "-", or a name starting with "."), a type <method>ContentType</method> does not serve, a page folder that
/// is not set, or a name that leads outside the page's folder.
ClassMethod PageFile(folder As %String, file As %String) As %String
{
	Set plain = "[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}"
	If '$Match(file, plain) || ((folder '= "") && '$Match(folder, plain)) Quit ""
	If ..ContentType(file) = "" Quit ""
	Set root = ..Path(..#PAGEFILES)
	If root = "" Quit ""
	Set root = ##class(%File).NormalizeFilename(root)
	If root = "" Quit ""
	If "/\"'[$Extract(root, *) Set root = root_"/"
	Set path = ##class(%File).NormalizeFilename(root_$Select(folder = "": "", 1: folder_"/")_file)
	If $Extract(path, 1, $Length(root)) '= root Quit ""
	If ##class(%File).DirectoryExists(path) Quit ""
	Quit path
}

/// The type a page's file is sent as, by its extension, or "" for a type that is not served.
ClassMethod ContentType(file As %String) As %String
{
	Set extension = $ZConvert($Piece(file, ".", *), "L")
	If $Length(file, ".") < 2 Quit ""
	Quit $Case(extension, "html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8", "mjs": "text/javascript; charset=utf-8", "css": "text/css; charset=utf-8", "json": "application/json; charset=utf-8", "map": "application/json; charset=utf-8", "txt": "text/plain; charset=utf-8", "svg": "image/svg+xml", "png": "image/png", "ico": "image/x-icon", "woff2": "font/woff2", :"")
}

/// The full name of <var>path</var>: as it is when it is absolute, otherwise taken from <method>Root</method>. ""
/// when <var>path</var> is empty.
ClassMethod Path(path As %String) As %String
{
	If path = "" Quit ""
	If ($Extract(path) = "/") || ($Extract(path, 2) = ":") Quit path
	Set root = ..Root()
	If root = "" Quit ""
	If "/\"'[$Extract(root, *) Set root = root_"/"
	Quit root_path
}

/// The folder relative paths are taken from: by default the instance's installation folder. A subclass whose files
/// sit elsewhere, such as in a package's own folder, overrides it.
ClassMethod Root() As %String
{
	Quit $System.Util.InstallDirectory()
}

/// Answers a refusal: <var>code</var> (<code>not_found</code> or <code>server_error</code>) with its HTTP status and
/// <var>sentence</var>, as <code>{"code", "message"}</code>. A subclass mounted inside an application with an error
/// form of its own overrides it to answer in that form.
ClassMethod Refuse(code As %String, sentence As %String) As %Status
{
	Set %response.Status = $Case(code, "not_found": "404 Not Found", : "500 Internal Server Error")
	Set %response.ContentType = "application/json", %response.CharSet = "utf-8"
	Do ..Put("Cache-Control", "no-store")
	Write {"code": (code), "message": (sentence)}.%ToJSON()
	Quit $$$OK
}

/// Sends the page's file <var>path</var> as it is on disk, byte for byte, with the type of its extension. The page's
/// <code>index.html</code> is asked for again at each load (<code>no-cache</code>); a file whose name carries a build
/// hash, as a built page's assets do, may be kept by the browser. The file is hashed and sent from its stream in
/// chunks, so a file longer than the longest string the instance holds is sent whole.
ClassMethod Send(path As %String) As %Status
{
	Set stream = ##class(%Stream.FileBinary).%New()
	$$$ThrowOnError(stream.LinkToFile(path))
	Set name = $Piece(##class(%File).NormalizeFilename(path), "/", *)
	Set tag = ..StreamTag(stream)
	Do ..Put("Cache-Control", $Select(name = "index.html": "no-cache", 1: "public, max-age=3600"))
	Do ..Put("ETag", tag)
	Set %response.ContentType = ..ContentType(path), %response.CharSet = ""
	Set %response.NoCharSetConvert = 1
	If ..Matches(tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Do stream.Rewind()
	Quit stream.OutputToDevice()
}

/// The quoted entity tag of the bytes of <var>stream</var>, read in chunks: the same tag <method>Tag</method> gives
/// the same bytes held in one string.
ClassMethod StreamTag(stream As %Stream.Object) As %String
{
	Do stream.Rewind()
	Set digest = $System.Encryption.SHAHashStream(256, stream, .sc)
	$$$ThrowOnError(sc)
	Set hex = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD(digest), "L")
	Quit """"_$Extract(hex, 1, 16)_""""
}

/// The bytes of file <var>path</var>, in one string: for a file shorter than the longest string.
ClassMethod Bytes(path As %String) As %String
{
	Set stream = ##class(%Stream.FileBinary).%New()
	$$$ThrowOnError(stream.LinkToFile(path))
	Set bytes = ""
	While 'stream.AtEnd {
		Set bytes = bytes_stream.Read(32000)
	}
	Quit bytes
}

/// The headers of every answer of this class: the content security policy, and no guessing of a type.
ClassMethod Common()
{
	Do ..Put("Content-Security-Policy", ..#POLICY)
	Do ..Put("X-Content-Type-Options", "nosniff")
}

/// A quoted entity tag of <var>bytes</var>: the first 16 hexadecimal characters of their SHA-256.
ClassMethod Tag(bytes As %String) As %String
{
	Set hex = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, bytes)), "L")
	Quit """"_$Extract(hex, 1, 16)_""""
}

/// Whether the request's <code>If-None-Match</code> names <var>tag</var>, or is <code>*</code>. A web server in front
/// of the instance that compresses an answer adds <code>-gzip</code> or <code>-br</code> to its tag, and the browser
/// sends that tag back, so a tag with either ending names the same bytes.
ClassMethod Matches(tag As %String) As %Boolean
{
	Set header = $Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH"))
	If header = "" Quit 0
	If $ZStrip(header, "<>W") = "*" Quit 1
	Set found = 0
	For i = 1:1:$Length(header, ",") {
		Set one = $ZStrip($Piece(header, ",", i), "<>W")
		If $Extract(one, 1, 2) = "W/" Set one = $Extract(one, 3, *)
		For ending = "-gzip""", "-br""" {
			If $Extract(one, *-$Length(ending)+1, *) = ending Set one = $Extract(one, 1, *-$Length(ending))_""""
		}
		If one = tag Set found = 1 Quit
	}
	Quit found
}

/// Sets a response header, replacing any value it had.
ClassMethod Put(name As %String, value As %String)
{
	Do %response.DeleteHeader(name)
	Do %response.SetHeader(name, value)
}

/// The YAML file <var>path</var> as JSON text, read with the YAML module of the instance's embedded Python. A date
/// the YAML writes without quotes is written as <code>YYYY-MM-DD</code>. The text is kept in the process for the
/// file's size and modification time, so a description read again is not parsed again until the file changes.
ClassMethod YamlAsJson(path As %String) As %String [ Language = python ]
{
	import datetime, json, os, sys, types
	import yaml
	cache = sys.modules.get("_api_page_cache")
	if cache is None:
		cache = types.ModuleType("_api_page_cache")
		cache.entries = {}
		sys.modules["_api_page_cache"] = cache
	status = os.stat(path)
	key = (path, status.st_mtime_ns, status.st_size)
	text = cache.entries.get(key)
	if text is None:
		loader = getattr(yaml, "CSafeLoader", yaml.SafeLoader)
		with open(path, encoding="utf-8") as handle:
			document = yaml.load(handle, Loader=loader)

		def plain(value):
			if isinstance(value, (datetime.date, datetime.datetime)):
				return value.isoformat()
			raise TypeError("a value JSON cannot hold: " + type(value).__name__)

		text = json.dumps(document, ensure_ascii=False, separators=(",", ":"), default=plain)
		cache.entries = {k: v for k, v in cache.entries.items() if k[0] != path}
		cache.entries[key] = text
	return text
}

}
