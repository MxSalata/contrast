/// The page's files on an install into an existing instance, where the instance's own web server stands in front of
/// <code>/contrast</code>: <code>GET /contrast/</code> leads to the page's <code>index.html</code>, and every file of
/// the module's <code>web/dist/</code> is sent as it is on disk, as <class>Contrast.REST.ApiPage</class> sends the
/// API page's files.
/// <p>A web application that serves files by itself answers its bare address with an empty 404, and one that names a
/// class sends that class every request, so on that route the application names this class, which answers both. On
/// the Docker route the gateway sends the bare address to <code>index.html</code> itself, and the application serves
/// its files as before, without this class (<method>Contrast.Stage.Code.AppProperties</method>).</p>
Class Contrast.Stage.PageFiles Extends Contrast.REST.ApiPage
{

/// The page's built files, the folder <code>/contrast</code> serves.
Parameter PAGEFILES = "web/dist/";

/// The page's address by its file's name, under the application's own name.
Parameter HOME = "/contrast/index.html";

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
<Route Url="/" Method="GET" Call="getHome"/>
<Route Url="/:file" Method="GET" Call="getFile"/>
<Route Url="/:folder/:file" Method="GET" Call="getInFolder"/>
<Route Url="/:folder/:inner/:file" Method="GET" Call="getInInner"/>
</Routes>
}

/// <code>GET /contrast/</code>: the page, by its file's name, so the page's relative addresses resolve as they do when
/// it is opened by that name.
ClassMethod getHome() As %Status
{
	Set %response.Status = "302 Found"
	Do ..Put("Location", ..#HOME)
	Do ..Put("Cache-Control", "no-cache")
	Quit $$$OK
}

/// <code>GET /contrast/&lt;file&gt;</code>: a file of the page's folder.
ClassMethod getFile(file As %String) As %Status
{
	Quit ..SendNamed("", file)
}

/// <code>GET /contrast/&lt;folder&gt;/&lt;file&gt;</code>: a file of a folder inside it, such as its
/// <code>assets</code>.
ClassMethod getInFolder(folder As %String, file As %String) As %Status
{
	Quit ..SendNamed(folder, file)
}

/// <code>GET /contrast/&lt;folder&gt;/&lt;inner&gt;/&lt;file&gt;</code>: a file two folders deep, such as the API
/// page's own <code>assets</code>.
ClassMethod getInInner(folder As %String, inner As %String, file As %String) As %Status
{
	Quit ..SendNamed(folder_"/"_inner, file)
}

/// Sends the file <var>file</var> of <var>folder</var>, or the refusal when the request may not have it or it is not
/// there. The page carries its own content security policy in its <code>index.html</code>, so none is added here.
ClassMethod SendNamed(folder As %String, file As %String) As %Status [ Private ]
{
	Do ..Put("X-Content-Type-Options", "nosniff")
	Set path = ..PageFile(folder, file)
	If (path = "") || '##class(%File).Exists(path) Quit ..Refuse("not_found", "Contrast's page has no such file. The page is at "_..#HOME)
	Quit ..Send(path)
}

/// The full name of file <var>file</var> in <var>folder</var> of the page's folder: "" for the page's own folder, a
/// folder's name, or two names joined by "/". "" when the request may not have it: a name that is not plain (anything
/// but letters, digits, ".", "_" and "-", or a name starting with "."), a type <method>ContentType</method> does not
/// serve, or a name that leads outside the page's folder.
ClassMethod PageFile(folder As %String, file As %String) As %String
{
	Set plain = "[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}"
	If '$Match(file, plain) || ($Length(folder, "/") > 2) Quit ""
	Set named = 1
	If folder '= "" {
		For i = 1:1:$Length(folder, "/") { Set:'$Match($Piece(folder, "/", i), plain) named = 0 }
	}
	If 'named || (..ContentType(file) = "") Quit ""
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

/// The type a file of the page is sent as: the API page's types, and those of the pictures and the sample file the
/// page's folder also holds.
ClassMethod ContentType(file As %String) As %String
{
	Set type = ##super(file)
	If (type '= "") || ($Length(file, ".") < 2) Quit type
	Quit $Case($ZConvert($Piece(file, ".", *), "L"), "jpg": "image/jpeg", "jpeg": "image/jpeg", "webp": "image/webp", "gif": "image/gif", "csv": "text/csv; charset=utf-8", "webmanifest": "application/manifest+json", :"")
}

/// The module's folder: the one the install put the engine's <code>python/</code> folder in, which it records in
/// <code>^Contrast.Config("pythonPath")</code>; "" when it has recorded none.
ClassMethod Root() As %String
{
	Set python = $Get(^Contrast.Config("pythonPath"))
	Quit $Select($Extract(python, *-6, *) = "python/": $Extract(python, 1, *-7), 1: "")
}

/// Answers a refusal in one plain sentence, since a person's browser reads it: <code>404</code> for a file that is not
/// there, with where the page is.
ClassMethod Refuse(code As %String, sentence As %String) As %Status
{
	Set %response.Status = $Case(code, "not_found": "404 Not Found", : "500 Internal Server Error")
	Set %response.ContentType = "text/plain", %response.CharSet = "utf-8"
	Do ..Put("Cache-Control", "no-store")
	Write sentence
	Quit $$$OK
}

}
