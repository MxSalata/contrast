/// Instance tests of the API's own description and page: <class>Contrast.API.Description</class> under
/// <code>/contrast/api/v1</code>, and <class>Contrast.REST.ApiPage</class> mounted by a second web application that a test
/// makes and removes, and by the small application <class>Contrast.Test.ApiHost.Dispatch</class> at the same time as
/// Contrast. Every request goes through the gateway.
Class Contrast.Test.ApiPage Extends %UnitTest.TestCase
{

/// The second web application of <method>TestMountedByAnotherApplication</method>, removed afterwards.
Parameter MOUNT = "/api/contrast-apipage-test";

/// The class that application dispatches to, compiled by the test and removed afterwards.
Parameter MOUNTCLASS = "Contrast.Test.ApiPageMount";

/// The web application of <method>TestSecondHost</method>, made for <class>Contrast.Test.ApiHost.Dispatch</class> and
/// removed afterwards.
Parameter HOST = "/api/contrast-apihost-test";

/// The web application of <method>TestDiscovered</method> and <method>TestDiscoveredKept</method>, made for
/// <class>Contrast.Test.ApiHost.Bare</class> and removed afterwards.
Parameter BARE = "/api/contrast-apihost-bare-test";

/// <code>GET /openapi.json</code> answers the installed description as JSON, equal to the YAML file parsed apart from
/// the class; with its tag, 304 for the tag sent back alone or in a list, 200 with the whole description for an older
/// tag, and the content security policy.
Method TestDescriptionAsJson()
{
	Set file = ##class(Contrast.API.Description).Path(##class(Contrast.API.Description).%GetParameter("DESCRIPTION"))
	If '$$$AssertTrue(##class(%File).Exists(file), "the description is installed at "_file) Quit
	Set status = ..Http(..Api("/openapi.json"), , .headers, .bytes)
	If '$$$AssertEquals(status, 200, "the description answers 200") Quit
	Do $$$AssertEquals($Piece($Get(headers("CONTENT-TYPE")), ";"), "application/json", "as JSON")
	Set text = $ZConvert(bytes, "I", "UTF8")
	Do $$$AssertEquals(..JsonCanonical(text), ..YamlCanonical(file), "the JSON equals the YAML parsed")
	Set document = {}.%FromJSON(text)
	Do $$$AssertEquals(document.info.title, "Contrast API", "the description's title")
	Set paths = 0, iter = document.paths.%GetIterator()
	While iter.%GetNext(.path) { Set paths = paths + 1 }
	Do $$$AssertEquals(paths, ..PathLines(file), "every path of the file is in the JSON ("_paths_")")
	Do $$$AssertEquals(document.paths.%Get("/openapi.json").get.operationId, "getOpenApi", "the description describes its own route")
	Do $$$AssertEquals($Get(headers("CONTENT-SECURITY-POLICY")), ##class(Contrast.API.Description).#POLICY, "the content security policy: this origin only")
	Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "no-cache", "asked again at each use")
	Set tag = $Get(headers("ETAG"))
	Do $$$AssertTrue($Match(tag, """[0-9a-f]{16}"""), "a tag of the bytes: "_tag)
	Set status = ..Http(..Api("/openapi.json"), tag, , .bytes)
	Do $$$AssertEquals(status_" "_$Length(bytes), "304 0", "the tag sent back answers 304 with no body")
	Set status = ..Http(..Api("/openapi.json"), """x"", "_tag, , .bytes)
	Do $$$AssertEquals(status_" "_$Length(bytes), "304 0", "a list of tags holding the tag answers 304 with no body")
	Set status = ..Http(..Api("/openapi.json"), """0000000000000000""", .headers, .bytes)
	Do $$$AssertEquals(status, 200, "a tag of an older description answers 200")
	Do $$$AssertEquals(..JsonCanonical($ZConvert(bytes, "I", "UTF8")), ..YamlCanonical(file), "with the whole description")
	Do $$$AssertEquals($Get(headers("ETAG")), tag, "and the current tag")
}

/// The page's address: <code>/docs</code> sends to <code>/docs/</code>; while the page is not installed,
/// <code>/docs/</code> answers one plain sentence naming the description's address, and a file of the page answers
/// 404 in the API's error form.
Method TestPagePath()
{
	Set status = ..Http(..Api("/docs"), , .headers)
	Do $$$AssertEquals(status_" "_$Get(headers("LOCATION")), "302 docs/", "the address without its closing slash sends to it")
	Set index = ##class(Contrast.API.Description).PageFile("", "index.html")
	Set status = ..Http(..Api("/docs/"), , .headers, .bytes)
	Do $$$AssertEquals(status, 200, "the page's path answers 200")
	Do $$$AssertEquals($Get(headers("CONTENT-SECURITY-POLICY")), ##class(Contrast.API.Description).#POLICY, "with the content security policy")
	If ##class(%File).Exists(index) {
		Do $$$AssertEquals($Piece($Get(headers("CONTENT-TYPE")), ";"), "text/html", "the page is installed: its index.html")
		Do $$$AssertEquals(bytes, ##class(Contrast.REST.ApiPage).Bytes(index), "byte for byte")
	} Else {
		Do $$$AssertEquals($Piece($Get(headers("CONTENT-TYPE")), ";"), "text/plain", "the page is not installed: a plain sentence")
		Do $$$AssertEquals($ZConvert(bytes, "I", "UTF8"), "Contrast API: the page that renders this API's description is not installed on this instance yet; the description itself is at /contrast/api/v1/openapi.json.", "the sentence names the description's address")
	}
	Set status = ..Http(..Api("/docs/no-such-file.js"), , , .bytes)
	Set body = ..Json(bytes)
	Do $$$AssertEquals(status_" "_body.code_" "_body.message, "404 not_found This page has no such file.", "a file the page does not have, in the API's error form")
}

/// <class>Contrast.REST.ApiPage</class> mounted by a web application of its own, with its three parameters pointing at
/// a description and a page made for the test: the description as JSON, the page and its asset byte for byte, the
/// asset's tag (304 for it in a list, 200 for an older one), a file longer than the longest string sent whole, and every
/// path outside the page's folder or the class's routes refused. The application, its class and the files are removed.
Method TestMountedByAnotherApplication()
{
	// The temporary name is made as a file: the folder takes the name with a suffix, and the file is removed.
	Set name = ##class(%File).TempFilename("apipage")
	Do ##class(%File).Delete(name)
	Set dir = name_"-dir/", page = dir_"page/", assets = page_"assets/"
	Try {
		If '$$$AssertTrue(##class(%File).CreateDirectoryChain(assets), "the test's folders are made") Quit
		Do ..WriteFile(dir_"api.yaml", "openapi: 3.1.0"_$Char(10)_"info: {title: Mount test, version: ""1""}"_$Char(10)_"paths:"_$Char(10)_"  /things:"_$Char(10)_"    get: {operationId: listThings, summary: Every thing on 2026-12-11., x-day: 2026-12-11, responses: {""200"": {description: Caf"_$Char(233)_".}}}"_$Char(10))
		Do ..WriteFile(page_"index.html", "<!doctype html><title>Mount test</title><script type=""module"" src=""assets/app-1a2b.js""></script>"_$Char(10))
		Do ..WriteFile(assets_"app-1a2b.js", "document.title = ""Caf"_$Char(233)_""";"_$Char(10))
		Do ..WriteFile(dir_"outside.txt", "outside the page"_$Char(10))
		Do ..WriteFile(page_"run.exe", "not a type the page serves"_$Char(10))
		Do ..WriteFile(page_".hidden.js", "a hidden file of the page's folder"_$Char(10))
		Set sc = ..MakeMountClass(dir_"api.yaml", page)
		If '$$$AssertStatusOK(sc, "the class the second application dispatches to compiles") Quit
		Set sc = ..MakeApplication()
		If '$$$AssertStatusOK(sc, "the second web application is made at "_..#MOUNT) Quit

		Set status = ..Http(..#MOUNT_"/openapi.json", , .headers, .bytes)
		Do $$$AssertEquals(status, 200, "the mounted description answers 200")
		Do $$$AssertEquals(..JsonCanonical($ZConvert(bytes, "I", "UTF8")), ..YamlCanonical(dir_"api.yaml"), "the JSON equals the YAML parsed, the unquoted date as text")
		Do $$$AssertEquals($Get(headers("CONTENT-SECURITY-POLICY")), ##class(Contrast.REST.ApiPage).#POLICY, "with the content security policy")
		Set status = ..Http(..#MOUNT_"/docs/", , .headers, .bytes)
		Do $$$AssertEquals(status_" "_$Piece($Get(headers("CONTENT-TYPE")), ";"), "200 text/html", "the page's index.html")
		Do $$$AssertEquals(bytes, ##class(Contrast.REST.ApiPage).Bytes(page_"index.html"), "byte for byte")
		Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "no-cache", "the page is asked for again at each load")
		Set status = ..Http(..#MOUNT_"/docs/assets/app-1a2b.js", , .headers, .bytes)
		Do $$$AssertEquals(status_" "_$Get(headers("CONTENT-TYPE")), "200 text/javascript; charset=utf-8", "the page's script")
		Do $$$AssertEquals(bytes, ##class(Contrast.REST.ApiPage).Bytes(assets_"app-1a2b.js"), "byte for byte, its UTF-8 kept")
		Set tag = $Get(headers("ETAG"))
		// The gateway compresses scripts and adds -gzip to their tag; the browser sends the tag back as it was given.
		Set own = ##class(Contrast.REST.ApiPage).Tag(bytes)
		Do $$$AssertEquals($Select(tag [ "-": $Piece(tag, "-", 1)_"""", 1: tag), own, "the script's tag is the tag of its bytes: "_tag)
		Set status = ..Http(..#MOUNT_"/docs/assets/app-1a2b.js", "W/""x"", "_tag, , .bytes)
		Do $$$AssertEquals(status_" "_$Length(bytes), "304 0", "a list of tags holding the script's tag as the gateway gave it answers 304 with no body: "_status)
		Set status = ..Http(..#MOUNT_"/docs/assets/app-1a2b.js", own, , .bytes)
		Do $$$AssertEquals(status_" "_$Length(bytes), "304 0", "the script's own tag answers 304 with no body: "_status)
		Set status = ..Http(..#MOUNT_"/docs/assets/app-1a2b.js", """0000000000000000""", , .bytes)
		Do $$$AssertEquals(status_" "_(bytes = ##class(Contrast.REST.ApiPage).Bytes(assets_"app-1a2b.js")), "200 1", "a tag of an older script answers 200 with the whole script")

		// A built file longer than the longest string is sent whole, its tag made from its bytes in chunks.
		Set size = ..WriteLarge(assets_"vendor-9f8e.js", 4200000)
		Set status = ..HttpDigest(..#MOUNT_"/docs/assets/vendor-9f8e.js", .headers, .digest, .length)
		Set file = ##class(%Stream.FileBinary).%New()
		Do file.LinkToFile(assets_"vendor-9f8e.js")
		Do $$$AssertEquals(status_" "_length, "200 "_size, "a file of "_size_" bytes answers 200 with every byte")
		Do $$$AssertEquals(digest, $System.Encryption.SHAHashStream(256, file), "the same bytes as the file")
		Do $$$AssertEquals($Get(headers("ETAG")), ##class(Contrast.REST.ApiPage).StreamTag(file), "its tag is the tag of its bytes")
		Set status = ..Http(..#MOUNT_"/docs", , .headers)
		Do $$$AssertEquals(status_" "_$Get(headers("LOCATION")), "302 docs/", "the page's address without its closing slash")

		// Outside the page's folder, outside the class's routes, or not a type the page serves: refused.
		For path = "/docs/outside.txt", "/docs/..%2Foutside.txt", "/docs/assets/..%2F..%2Foutside.txt", "/docs/.hidden.js", "/docs/run.exe", "/docs/assets/x/app-1a2b.js", "/outside.txt", "/nothing" {
			Set status = ..Http(..#MOUNT_path, , , .bytes)
			Do $$$AssertEquals(status, 404, path_" is refused")
			Do $$$AssertTrue(bytes '[ "outside the page", path_" gives nothing of the file outside the page")
			Do $$$AssertTrue(bytes '[ "a hidden file", path_" gives nothing of the hidden file")
		}
		Do $$$AssertEquals($ClassMethod(..#MOUNTCLASS, "PageFile", "..", "outside.txt"), "", "a folder name that leads outside is refused")
		Do $$$AssertEquals($ClassMethod(..#MOUNTCLASS, "PageFile", "", "../outside.txt"), "", "a file name that leads outside is refused")
		Do $$$AssertEquals($ClassMethod(..#MOUNTCLASS, "PageFile", "", ".hidden.js"), "", "a dot file that is in the page's folder is refused")
		Do $$$AssertEquals($ClassMethod(..#MOUNTCLASS, "PageFile", "", "assets/app-1a2b.js"), "", "a name with a slash is refused, though the file it names is inside")
		Do $$$AssertEquals($ClassMethod(..#MOUNTCLASS, "PageFile", "assets", "../index.html"), "", "a folder step that stays inside the page's folder is refused")
		Do $$$AssertEquals($ClassMethod(..#MOUNTCLASS, "PageFile", "assets", "app-1a2b.js"), assets_"app-1a2b.js", "a file inside is found")
	} Catch ex {
		Do $$$AssertFailure("the mounted cases raised "_ex.DisplayString())
	}
	Do ..RemoveApplication()
	Do $System.OBJ.Delete(..#MOUNTCLASS, "-d")
	Do ##class(%File).RemoveDirectoryTree(dir)
	Do $$$AssertTrue('..ApplicationExists(), "the second web application is removed")
	Do $$$AssertTrue('##class(%Dictionary.ClassDefinition).%ExistsId(..#MOUNTCLASS), "its class is removed")
	Do $$$AssertTrue('##class(%File).DirectoryExists(dir), "the test's files are removed")
}

/// The class mounted twice on one instance: by Contrast's API at <code>/contrast/api/v1</code>, and by the small
/// application <class>Contrast.Test.ApiHost.Dispatch</class> at <parameter>HOST</parameter><code>/reference</code>, with
/// its own description given as JSON, its own page folder and its own title. The host's description is sent as the
/// file's own bytes, its indentation kept, and the YAML step never runs for it; each mount's description, page address
/// and page sentence are its own and name nothing of the other; the host's own check refuses its forwarded routes as it
/// refuses its own route. The host's application and files are removed.
Method TestSecondHost()
{
	Set count = ##class(Contrast.Test.ApiHost.Page).%GetParameter("YAMLCOUNT")
	Set root = ##class(Contrast.Test.ApiHost.Page).Root(), file = root_"description.json"
	Set allow = "X-Host-Allow: 1", host = ..#HOST, reference = ..#HOST_"/reference"
	Kill @count
	Try {
		Do ##class(%File).RemoveDirectoryTree(root)
		If '$$$AssertTrue(##class(%File).CreateDirectoryChain(root), "the host's folder is made at "_root) Quit
		Set xdata = ##class(%Dictionary.CompiledXData).%OpenId("Contrast.Test.ApiHost.Page||Lockers")
		If '$$$AssertTrue($IsObject(xdata), "the host's description is compiled") Quit
		Set text = ""
		While 'xdata.Data.AtEnd { Set text = text_xdata.Data.Read(32000) }
		Do ..WriteFile(file, text)
		Set described = ##class(Contrast.REST.ApiPage).Bytes(file)
		Do $$$AssertTrue(described [ ($Char(10)_"  ""info"": {"), "the host's description is written indented, as a person writes it")
		Set sc = ..MakeApplication(host, "Contrast.Test.ApiHost.Dispatch")
		If '$$$AssertStatusOK(sc, "the host's web application is made at "_host) Quit

		// The host's own check: without its header, its own route and the page's routes are refused alike.
		For path = "/lockers", "/reference/openapi.json", "/reference/docs/" {
			Set status = ..Http(host_path, , , .bytes)
			Do $$$AssertEquals(status_" "_..Json(bytes).refusedBy, "403 host", host_path_" without the host's header is refused by the host")
		}
		Set status = ..Http(host_"/lockers", , , .bytes, allow)
		Do $$$AssertEquals(status_" "_..Json(bytes).%Get(0).id, "200 L1", "the host's own route answers with its header")

		// The host's description: the file's own bytes, with no YAML step.
		Set status = ..Http(reference_"/openapi.json", , .headers, .bytes, allow)
		Do $$$AssertEquals(status_" "_$Piece($Get(headers("CONTENT-TYPE")), ";"), "200 application/json", "the host's description answers as JSON")
		Set answered = bytes
		Do $$$AssertEquals(bytes, described, "byte for byte the file given as JSON, its indentation kept")
		Do $$$AssertEquals(+$Get(@count), 0, "the YAML step did not run for the description given as JSON")
		Set hostTag = $Get(headers("ETAG"))
		Do $$$AssertEquals(hostTag, ##class(Contrast.REST.ApiPage).Tag(described), "its tag is the tag of the file's bytes")
		Do $$$AssertEquals($Get(headers("CONTENT-SECURITY-POLICY")), ##class(Contrast.REST.ApiPage).#POLICY, "with the content security policy")
		Set status = ..Http(reference_"/openapi.json", hostTag, , .bytes, allow)
		Do $$$AssertEquals(status_" "_$Length(bytes), "304 0", "its tag sent back answers 304 with no body")
		Set document = ..Json(answered)
		Do $$$AssertEquals(document.info.title_" "_document.info."x-api-page".firstCall, "Lockers API listLockers", "the host's own title and first call")

		// Contrast's description at its own address, at the same time: its own, with nothing of the host's.
		Set status = ..Http(..Api("/openapi.json"), , .headers, .bytes)
		Set contrast = $ZConvert(bytes, "I", "UTF8")
		Do $$$AssertEquals(status_" "_..Json(bytes).info.title, "200 Contrast API", "Contrast's description is its own")
		Do $$$AssertTrue((contrast '[ "Lockers") && (contrast '[ "contrast-apihost-test"), "Contrast's description holds nothing of the host's")
		Do $$$AssertTrue((answered '[ "Contrast") && (answered '[ "/contrast/"), "the host's description holds nothing of Contrast's")
		Do $$$AssertNotEquals($Get(headers("ETAG")), hostTag, "the two descriptions carry their own tags")

		// The page's address under each mount, while the host has no page: each sentence names its own title and address.
		Set status = ..Http(reference_"/docs", , .headers, , allow)
		Do $$$AssertEquals(status_" "_$Get(headers("LOCATION")), "302 docs/", "the host's page address without its closing slash sends to it")
		Set status = ..Http(reference_"/docs/", , .headers, .bytes, allow)
		Do $$$AssertEquals(status_" "_$Piece($Get(headers("CONTENT-TYPE")), ";"), "200 text/plain", "the host's page is not installed: a plain sentence")
		Do $$$AssertEquals($ZConvert(bytes, "I", "UTF8"), "Lockers API: the page that renders this API's description is not installed on this instance yet; the description itself is at "_reference_"/openapi.json.", "the host's sentence names its own title and address")
		Do ..ContrastPage("while the host has no page")
		Set status = ..Http(reference_"/docs/no-such-file.js", , , .bytes, allow)
		Do $$$AssertEquals(status_" "_..Json(bytes).code, "404 not_found", "a file the host's page does not have, in the class's own error form")

		// The host's page once it is installed: its own file, and Contrast's page unchanged.
		Do ##class(%File).CreateDirectoryChain(root_"page/")
		Do ..WriteFile(root_"page/index.html", "<!doctype html><title>Lockers API</title><p>Lockers</p>"_$Char(10))
		Set status = ..Http(reference_"/docs/", , .headers, .bytes, allow)
		Do $$$AssertEquals(status_" "_$Piece($Get(headers("CONTENT-TYPE")), ";"), "200 text/html", "the host's page once installed")
		Do $$$AssertEquals(bytes, ##class(Contrast.REST.ApiPage).Bytes(root_"page/index.html"), "byte for byte its own index.html")
		Do ..ContrastPage("once the host has a page")
		Set status = ..Http(reference_"/docs/", , , .bytes)
		Do $$$AssertEquals(status_" "_..Json(bytes).refusedBy, "403 host", "the host's page without the host's header is refused by the host")
		Do $$$AssertEquals(+$Get(@count), 0, "the YAML step never ran for the host")
	} Catch ex {
		Do $$$AssertFailure("the second host's cases raised "_ex.DisplayString())
	}
	Do ..RemoveApplication(host)
	Do ##class(%File).RemoveDirectoryTree(root)
	Kill @count
	Do $$$AssertTrue('..ApplicationExists(host), "the host's web application is removed")
	Do $$$AssertTrue('##class(%File).DirectoryExists(root), "the host's files are removed")
}

/// The second host's dispatch class with no description, <class>Contrast.Test.ApiHost.Bare</class>, made a web
/// application at <parameter>BARE</parameter> while the host of <method>TestSecondHost</method> is one too: its page's
/// <code>/reference/openapi.json</code> answers the routes the instance discovers from that class's route map and no
/// others (its three own routes, with their methods, path parameters and the comments before them; not the page's own
/// routes, forwarded or routed to its class; nothing of the other host, of Contrast or of any other application), with
/// the first call and label of its class's parameters, its own address as the server and, as its version, "compiled"
/// and the time its route map was compiled. A request that names another application gets the same answer. The
/// applications are removed.
Method TestDiscovered()
{
	Set bare = ..#BARE, reference = ..#BARE_"/reference", allow = "X-Host-Allow: 1"
	Try {
		Set sc = ..MakeApplication(bare, "Contrast.Test.ApiHost.Bare")
		If '$$$AssertStatusOK(sc, "the bare host's web application is made at "_bare) Quit
		Set sc = ..MakeApplication(..#HOST, "Contrast.Test.ApiHost.Dispatch")
		If '$$$AssertStatusOK(sc, "the described host's web application is made at "_..#HOST) Quit
		Set status = ..Http(bare_"/bins/A1", , , .bytes)
		Do $$$AssertEquals(status_" "_..Json(bytes).packs, "200 12", "the bare host's own route answers")

		Set status = ..Http(reference_"/openapi.json", , .headers, .bytes)
		If '$$$AssertEquals(status_" "_$Piece($Get(headers("CONTENT-TYPE")), ";"), "200 application/json", "the discovered description answers as JSON") Quit
		Set text = $ZConvert(bytes, "I", "UTF8"), document = ..Json(bytes)
		Do $$$AssertEquals(..Operations(document), "get /bins listBins,get /bins/{binId} getBin,post /bins/{binId}/count countBin", "its routes, and no others")
		Set bin = document.paths.%Get("/bins/{binId}").get
		Do $$$AssertEquals(bin.summary, "One bin and how many packs it holds.", "the comment before the route is its summary")
		Do $$$AssertEquals(bin.parameters.%ToJSON(), [{"name": "binId", "in": "path", "schema": {"type": "string"}, "required": true}].%ToJSON(), "its path parameter")
		Do $$$AssertEquals(document.servers.%ToJSON(), [{"url": (bare)}].%ToJSON(), "the server is the application's own address")
		Do $$$AssertEquals(document.info.title_" "_document.info."x-api-page".firstCall_" "_document.info."x-api-page".label, "Bins API getBin Look up a bin", "the title, first call and label of its class's parameters")
		Set compiled = ##class(%Dictionary.CompiledClass).%OpenId("Contrast.Test.ApiHost.Bare", 0).TimeChanged
		Do $$$AssertEquals(document.info.version, "compiled "_$ZDateTime(compiled, 3, 1), "its version says when the route map was compiled, as that")
		Do $$$AssertTrue('document.%IsDefined("security") && 'document.%IsDefined("components"), "no session is described for a host that names no session cookie")
		Do $$$AssertTrue(document.info.description [ "Query parameters, request bodies and the fields of answers are not in a route map", "the description says what a route map does not hold")
		Do $$$AssertEquals(document.info.summary, "This API as IRIS derives it from the route map of Contrast.Test.ApiHost.Bare alone: each call's method, path and the comment beside its route, with nothing written by hand.", "its first line says where the description comes from, and no more for a host that adds no note")
		Do $$$AssertEquals(bin.responses."200".description_" | "_bin.responses.default.description, "The call's answer. A route map does not say what it holds. | Any other answer, an error included.", "each answer is said in a plain sentence, never as the instance's own label")
		Do $$$AssertTrue((text '[ "(Expected Result)") && (text '[ "(Unexpected Error)"), "and the instance's labels are nowhere in it")
		For other = "/reference", "/manual", "/docs", "openapi.json", "lockers", "Lockers", "/contrast/", "contrast-apihost-test", "/api/atelier", "/api/mgmnt" {
			Do $$$AssertTrue(text '[ other, "the description holds nothing of "_other)
		}
		Do $$$AssertEquals($Get(headers("CONTENT-SECURITY-POLICY")), ##class(Contrast.REST.ApiPage).#POLICY, "with the content security policy")
		Set tag = $Get(headers("ETAG"))
		Do $$$AssertEquals(tag, ##class(Contrast.REST.ApiPage).Tag(bytes), "its tag is the tag of its bytes")
		Set status = ..Http(reference_"/openapi.json", tag, , .again)
		Do $$$AssertEquals(status_" "_$Length(again), "304 0", "its tag sent back answers 304 with no body")

		// Nothing a request carries chooses what is described.
		For asked = "?app=/api/atelier", "?application=%2Fcontrast%2Fapi%2Fv1", "?routeMap=Contrast.API.Dispatch" {
			Set status = ..Http(reference_"/openapi.json"_asked, , , .named, "X-Application: /api/atelier")
			Do $$$AssertEquals(status_" "_(named = bytes), "200 1", asked_" answers the same description")
		}
		// The page's own address: its sentence while it has no page, naming its own description.
		Set status = ..Http(reference_"/docs/", , , .page)
		Do $$$AssertEquals(status_" "_$ZConvert(page, "I", "UTF8"), "200 Bins API: the page that renders this API's description is not installed on this instance yet; the description itself is at "_reference_"/openapi.json.", "the page's address answers its own sentence")
		// The described host at the same time: with its file missing it answers that, and never discovers instead.
		Set status = ..Http(..#HOST_"/reference/openapi.json", , , .described, allow)
		Do $$$AssertEquals(status_" "_..Json(described).message, "404 The API description is not installed on this instance.", "a page given a description file never discovers one")
	} Catch ex {
		Do $$$AssertFailure("the discovered cases raised "_ex.DisplayString())
	}
	Do ..RemoveApplication(bare)
	Do ..RemoveApplication(..#HOST)
	Kill ^IRIS.Temp.ApiPage("Contrast.Test.ApiHost.BarePage")
	Do $$$AssertTrue('..ApplicationExists(bare) && '..ApplicationExists(..#HOST), "the two web applications are removed")
}

/// The cost of the discovered description and its kept copy. Ten reads each made afresh and ten reads of the kept
/// copy, through the gateway, of Contrast's own (<code>/contrast/api/v1/discovered/openapi.json</code>) and of the bare
/// host's, with each median logged. On the bare host: the description is made once and then served from its kept copy,
/// the same bytes; compiling the host's dispatch class again, or the page's class, drops the kept copy, and the next
/// read makes it again from the route map as compiled.
Method TestDiscoveredKept()
{
	Set bare = ..#BARE, count = ##class(Contrast.Test.ApiHost.BarePage).%GetParameter("MADECOUNT")
	Try {
		For place = "contrast", "bare" {
			If place = "bare" {
				Set sc = ..MakeApplication(bare, "Contrast.Test.ApiHost.Bare")
				If '$$$AssertStatusOK(sc, "the bare host's web application is made at "_bare) Quit
			}
			Set path = $Select(place = "contrast": ..Api("/discovered/openapi.json"), 1: bare_"/reference/openapi.json")
			Set page = $Select(place = "contrast": "Contrast.API.Discovered", 1: "Contrast.Test.ApiHost.BarePage")
			Kill fresh, kept
			For i = 1:1:10 {
				Kill ^IRIS.Temp.ApiPage(page)
				Set started = $ZHorolog, status = ..Http(path, , , .bytes), fresh(i) = $ZHorolog - started
				Do $$$AssertEquals(status, 200, place_": read "_i_" made afresh answers 200")
			}
			For i = 1:1:10 {
				Set started = $ZHorolog, status = ..Http(path, , , .bytes), kept(i) = $ZHorolog - started
				Do $$$AssertEquals(status, 200, place_": read "_i_" of the kept copy answers 200")
			}
			Do $$$LogMessage(place_": one read made afresh, median of ten "_..Median(.fresh)_" s; one read of the kept copy, median of ten "_..Median(.kept)_" s")
		}
		If '..ApplicationExists(bare) Quit

		// The kept copy: made once, served again as the same bytes, dropped when a class it is made from is compiled.
		Kill ^IRIS.Temp.ApiPage("Contrast.Test.ApiHost.BarePage"), @count
		Set path = bare_"/reference/openapi.json"
		Set status = ..Http(path, , , .first)
		Do $$$AssertEquals(status_" "_+$Get(@count), "200 1", "the first read makes the description")
		Set status = ..Http(path, , , .second)
		Do $$$AssertEquals(status_" "_+$Get(@count)_" "_(second = first), "200 1 1", "the second read is the kept copy, the same bytes")
		For class = "Contrast.Test.ApiHost.Bare", "Contrast.Test.ApiHost.BarePage" {
			Set made = +$Get(@count)
			// The compile time is kept to the second's fraction; a second apart, two compiles never share it.
			Hang 1.1
			Do $$$AssertStatusOK($System.OBJ.Compile(class, "ck-d"), class_" is compiled again")
			Set status = ..Http(path, , , .after)
			Do $$$AssertEquals(status_" "_(+$Get(@count) - made), "200 1", "compiling "_class_" again drops the kept copy: the next read makes it again")
			Do $$$AssertEquals(..Operations(..Json(after)), ..Operations(..Json(first)), "from the same route map")
			Set status = ..Http(path, , , .after)
			Do $$$AssertEquals(+$Get(@count) - made, 1, "and keeps the new copy")
		}
	} Catch ex {
		Do $$$AssertFailure("the cost and kept copy cases raised "_ex.DisplayString())
	}
	Do ..RemoveApplication(bare)
	Kill ^IRIS.Temp.ApiPage("Contrast.Test.ApiHost.BarePage"), @count
	Do $$$AssertTrue('..ApplicationExists(bare), "the bare host's web application is removed")
}

/// Contrast's API as the instance discovers it, at <code>/contrast/api/v1/discovered/</code>: its description lists
/// every route of the route table that is not the two pages' own, with the next lot of one part by its path, the
/// first call, the session read and the visitor's cookie; each call's summary is the described API's summary of the
/// same call, the next lot by query adding which call to use from this page; each page's key names the other page in
/// one line; the page's address answers the same page as the described one; and nothing of another application is in
/// it.
Method TestContrastDiscovered()
{
	Set status = ..Http(..Api("/discovered/openapi.json"), , .headers, .bytes)
	If '$$$AssertEquals(status_" "_$Piece($Get(headers("CONTENT-TYPE")), ";"), "200 application/json", "the discovered description answers as JSON") Quit
	Set text = $ZConvert(bytes, "I", "UTF8"), document = ..Json(bytes)
	Set routes = ##class(Contrast.Test.API).%GetParameter("ROUTES"), want = ""
	For i = 1:1:$Length(routes, ",") {
		Set route = $Piece(routes, ",", i), class = $Piece($Piece(route, " ", 3), ":", 1)
		If (class = "Contrast.API.Description") || (class = "Contrast.API.Discovered") Continue
		Set want($ZConvert($Piece(route, " ", 1), "L")_" "_##class(Contrast.REST.ApiPage).SwaggerPath($Piece(route, " ", 2))) = ""
	}
	Set list = "", one = "" For { Set one = $Order(want(one)) Quit:one=""  Set list = list_$ListBuild(one) }
	Do $$$AssertEquals(..Operations(document, 0), $ListToString(list), "every route of the table but the two pages' own ("_$ListLength(list)_")")
	Set next = document.paths.%Get("/parts/{partId}/next-lot").get
	Do $$$AssertEquals(next.operationId_" "_next.parameters.%Get(0).name_" "_next.parameters.%Get(0).in, "getPartNextLot partId path", "the next lot of one part, the part in its path")
	// Each call's summary is the comment before its route: the described API's summary of the same call, word for word.
	Set status = ..Http(..Api("/openapi.json"), , , .handBytes), hand = ..Json(handBytes)
	If '$$$AssertEquals(status, 200, "the described API answers") Quit
	Set worded = 0, paths = document.paths.%GetIterator()
	While paths.%GetNext(.path, .item) {
		Set ops = item.%GetIterator()
		While ops.%GetNext(.method, .op) {
			Set handItem = hand.paths.%Get(path), written = ""
			If $IsObject(handItem) && $IsObject(handItem.%Get(method)) Set written = handItem.%Get(method).summary
			Set worded = worded + ((op.summary '= "") && (written '= ""))
			If op.operationId = "getNextLot" {
				Do $$$AssertEquals($Extract(op.summary, 1, $Length(written) + 1), written_" ", "the summary of "_method_" "_path_" starts with the described one")
				Do $$$AssertTrue((op.summary [ "?part=") && (op.summary [ "GET /parts/{partId}/next-lot"), "and says it needs its query and which call to use from this page")
			} Else {
				Do $$$AssertEquals(op.summary, written, "the summary of "_method_" "_path_" is the described one")
			}
		}
	}
	Do $$$AssertEquals(worded, $ListLength(list), "every call has a summary")
	Set key = document.info."x-api-page"
	Do $$$AssertEquals(key.firstCall_" "_key.session, "getPartNextLot getWorkspace", "the first call and the session read")
	Do $$$AssertTrue(..HasOperation(document, key.firstCall) && ..HasOperation(document, key.session), "both are calls of the description")
	Do $$$AssertEquals(document.components.securitySchemes.session.name_" "_document.security.%ToJSON(), "contrast_visitor [{""session"":[]},{}]", "each call goes with the visitor's cookie, or none")
	Do $$$AssertEquals(document.servers.%ToJSON(), [{"url": "/contrast/api/v1"}].%ToJSON(), "the server is the API's address")
	Do $$$AssertTrue(document.info.version ? 1"compiled "4N1"-"2N1"-"2N1" "2N1":"2N1":"2N, "its version is the time the route map was compiled, said as that: "_document.info.version)
	Do $$$AssertEquals(key.also.address, "/contrast/api/v1/docs/", "its line names the described page")
	Do $$$AssertEquals(key.also.text, "Main view: the described API, with every parameter, field and example", "and calls it the main view")
	Do $$$AssertEquals(key.noSignIn.%ToJSON(), {"field": "mode", "is": "local", "words": "No sign-in on this install."}.%ToJSON(), "the session read's field that says an install asks for no sign-in")
	Set status = ..Http(..Api("/openapi.json"), , , .described)
	Set written = ..Json(described)
	Do $$$AssertEquals(status_" "_written.info."x-api-page".also.address, "200 /contrast/api/v1/discovered/docs/", "the described page's line names this one")
	Do $$$AssertEquals(written.info."x-api-page".also.text, "Second view: this API as IRIS derives it from the route map alone (community idea DPI-I-767)", "and says what this view is")
	Do $$$AssertEquals(written.info."x-api-page".noSignIn.%ToJSON(), key.noSignIn.%ToJSON(), "both pages read the same field for the sign-in")
	// The one call the described page lists and this one does not is named in this page's first lines.
	Set mine = $ListFromString(..Operations(document, 0)), theirs = $ListFromString(..Operations(written, 0)), lacking = ""
	For i = 1:1:$ListLength(theirs) { If '$ListFind(mine, $List(theirs, i)) Set lacking = lacking_$ListBuild($List(theirs, i)) }
	Do $$$AssertEquals($ListToString(lacking)_" | "_($ListLength(theirs) - $ListLength(mine)), "get /openapi.json | 1", "the described page lists one call more, the description's own")
	Do $$$AssertTrue(document.info.summary [ "It lists one call fewer than the described page: GET /openapi.json, which serves the description, is a route of the page itself, and those are left out here.", "and this page says which call it leaves out and why")
	Do $$$AssertTrue((text '[ "(Expected Result)") && (text '[ "(Unexpected Error)"), "the instance's labels for answers are nowhere in it")
	For other = "/api/atelier", "/api/mgmnt", "/api/SC/", "contrast-apihost", "/discovered/", """/docs", "getPageAsset" {
		Do $$$AssertTrue(text '[ other, "the description holds nothing of "_other)
	}
	Set tag = $Get(headers("ETAG"))
	Set status = ..Http(..Api("/discovered/openapi.json"), tag, , .again)
	Do $$$AssertEquals(status_" "_$Length(again), "304 0", "its tag sent back answers 304 with no body")

	Set status = ..Http(..Api("/discovered/docs"), , .headers)
	Do $$$AssertEquals(status_" "_$Get(headers("LOCATION")), "302 docs/", "the page's address without its closing slash sends to it")
	Set index = ##class(Contrast.API.Discovered).PageFile("", "index.html")
	Set status = ..Http(..Api("/discovered/docs/"), , .headers, .page)
	If ##class(%File).Exists(index) {
		Do $$$AssertEquals(status_" "_(page = ##class(Contrast.REST.ApiPage).Bytes(##class(Contrast.API.Description).PageFile("", "index.html"))), "200 1", "the same page as the described one")
	} Else {
		Do $$$AssertEquals(status_" "_$ZConvert(page, "I", "UTF8"), "200 Contrast API, as the instance discovers it: the page that renders this API's description is not installed on this instance yet; the description itself is at /contrast/api/v1/discovered/openapi.json.", "the page's sentence names its own description")
	}
	Set status = ..Http(..Api("/discovered/docs/no-such-file.js"), , , .bytes)
	Do $$$AssertEquals(status_" "_..Json(bytes).code, "404 not_found", "a file the page does not have, in the API's error form")
}

/// The operations of description <var>document</var>, one "method path" each, in order, with each operation id
/// after them unless <var>ids</var> is 0, comma separated.
ClassMethod Operations(document As %DynamicObject, ids As %Boolean = 1) As %String
{
	Kill found
	If '$IsObject(document) || '$IsObject(document.paths) Quit ""
	Set paths = document.paths.%GetIterator()
	While paths.%GetNext(.path, .item) {
		Set ops = item.%GetIterator()
		While ops.%GetNext(.method, .op) {
			Set found(method_" "_path) = $Select(ids: " "_op.operationId, 1: "")
		}
	}
	Set list = "", one = ""
	For { Set one = $Order(found(one)) Quit:one=""  Set list = list_$ListBuild(one_found(one)) }
	Quit $ListToString(list)
}

/// Whether description <var>document</var> has an operation with id <var>id</var>.
ClassMethod HasOperation(document As %DynamicObject, id As %String) As %Boolean
{
	Quit ..Operations(document) [ (" "_id)
}

/// The median of the values of <var>values</var>, in seconds to the millisecond.
ClassMethod Median(ByRef values) As %String
{
	Kill sorted
	Set i = "" For { Set i = $Order(values(i)) Quit:i=""  Set sorted(values(i), i) = "" }
	Set n = 0, v = "", list = ""
	For { Set v = $Order(sorted(v)) Quit:v=""  Set j = "" For { Set j = $Order(sorted(v, j)) Quit:j=""  Set list = list_$ListBuild(v) } }
	Set n = $ListLength(list)
	If n = 0 Quit ""
	Set middle = $Select(n # 2: $List(list, n + 1 \ 2), 1: ($List(list, n \ 2) + $List(list, n \ 2 + 1)) / 2)
	Quit $FNumber(middle, "", 3)
}

/// Contrast's own page path answers as it does with no other mount: its index.html when the page is installed, else
/// its own sentence. <var>when</var> names the moment in each assertion.
Method ContrastPage(when As %String)
{
	Set index = ##class(Contrast.API.Description).PageFile("", "index.html")
	Set status = ..Http(..Api("/docs/"), , .headers, .bytes)
	If ##class(%File).Exists(index) {
		Do $$$AssertEquals(status_" "_(bytes = ##class(Contrast.REST.ApiPage).Bytes(index)), "200 1", "Contrast's page is its own index.html "_when)
	} Else {
		Do $$$AssertEquals(status_" "_$ZConvert(bytes, "I", "UTF8"), "200 Contrast API: the page that renders this API's description is not installed on this instance yet; the description itself is at /contrast/api/v1/openapi.json.", "Contrast's page sentence is its own "_when)
	}
}

/// Compiles <parameter>MOUNTCLASS</parameter>: <class>Contrast.REST.ApiPage</class> with the test's description and page.
ClassMethod MakeMountClass(description As %String, page As %String) As %Status
{
	Set class = ##class(%Dictionary.ClassDefinition).%New(..#MOUNTCLASS)
	Set class.Super = "Contrast.REST.ApiPage", class.ProcedureBlock = 1
	For pair = $ListBuild("DESCRIPTION", description), $ListBuild("PAGEFILES", page), $ListBuild("TITLE", "Mount test") {
		Set parameter = ##class(%Dictionary.ParameterDefinition).%New()
		Set parameter.Name = $List(pair, 1), parameter.Default = $List(pair, 2)
		Do class.Parameters.Insert(parameter)
	}
	Set sc = class.%Save()
	If $$$ISERR(sc) Quit sc
	Quit $System.OBJ.Compile(..#MOUNTCLASS, "ck-d")
}

/// Makes web application <var>name</var> (by default the second one) dispatching to <var>class</var>, unauthenticated
/// with the API's service role, as Contrast's own API is.
ClassMethod MakeApplication(name As %String = {..#MOUNT}, class As %String = {..#MOUNTCLASS}) As %Status
{
	New $Namespace
	Set namespace = $Namespace
	Set $Namespace = "%SYS"
	If ##class(Security.Applications).Exists(name) Do ##class(Security.Applications).Delete(name)
	Set props("NameSpace") = namespace, props("Enabled") = 1, props("DispatchClass") = class
	Set props("AutheEnabled") = 64, props("MatchRoles") = ":Contrast_ServiceRole", props("Recurse") = 1
	Set props("CSPZENEnabled") = 1, props("ServeFiles") = 0, props("Path") = "", props("Description") = "Removed by the test that made it"
	Quit ##class(Security.Applications).Create(name, .props)
}

/// Removes web application <var>name</var> (by default the second one).
ClassMethod RemoveApplication(name As %String = {..#MOUNT})
{
	New $Namespace
	Set $Namespace = "%SYS"
	If ##class(Security.Applications).Exists(name) Do ##class(Security.Applications).Delete(name)
}

/// Whether web application <var>name</var> (by default the second one) exists.
ClassMethod ApplicationExists(name As %String = {..#MOUNT}) As %Boolean
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit ##class(Security.Applications).Exists(name)
}

/// Writes <var>text</var> to file <var>path</var> as UTF-8.
ClassMethod WriteFile(path As %String, text As %String)
{
	Set stream = ##class(%Stream.FileBinary).%New()
	$$$ThrowOnError(stream.LinkToFile(path))
	Do stream.Write($ZConvert(text, "O", "UTF8"))
	$$$ThrowOnError(stream.%Save())
}

/// Writes a script of at least <var>size</var> bytes to file <var>path</var>, line by line, and returns its length.
ClassMethod WriteLarge(path As %String, size As %Integer) As %Integer
{
	Set stream = ##class(%Stream.FileBinary).%New()
	$$$ThrowOnError(stream.LinkToFile(path))
	Set line = "var x = ""0123456789abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz"";"_$Char(10)
	For i = 1:1:(size \ $Length(line)) + 1 {
		Do stream.Write($Translate(line, "x", $Char(97 + (i # 26))))
	}
	$$$ThrowOnError(stream.%Save())
	Quit stream.Size
}

/// The lines of the YAML file <var>path</var> that open a path: two spaces, then "/".
ClassMethod PathLines(path As %String) As %Integer
{
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(path)
	Set count = 0
	While 'stream.AtEnd {
		If $Extract(stream.ReadLine(), 1, 3) = "  /" Set count = count + 1
	}
	Quit count
}

/// The address under the API of <var>path</var>.
ClassMethod Api(path As %String) As %String
{
	Quit "/"_$Piece(##class(Contrast.Test.Health).Base(), "/", 4, *)_path
}

/// The YAML file <var>path</var> parsed by the YAML module's pure Python loader, as JSON with sorted keys; a date
/// written without quotes as <code>YYYY-MM-DD</code>.
ClassMethod YamlCanonical(path As %String) As %String [ Language = python ]
{
	import json, yaml
	with open(path, encoding="utf-8") as handle:
		document = yaml.load(handle, Loader=yaml.SafeLoader)
	return json.dumps(document, sort_keys=True, default=lambda value: value.isoformat())
}

/// The JSON text <var>text</var> as JSON with sorted keys.
ClassMethod JsonCanonical(text As %String) As %String [ Language = python ]
{
	import json
	return json.dumps(json.loads(text), sort_keys=True)
}

/// GET of <var>path</var> through the gateway, with <var>tag</var> as If-None-Match when given, and the header
/// <var>extra</var> ("Name: value") when given. Returns the status, the headers by upper-case name and the body's bytes
/// as sent.
ClassMethod Http(path As %String, tag As %String = "", Output headers, Output bytes As %String, extra As %String = "") As %Integer
{
	Kill headers
	Set bytes = ""
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece($Piece(base, "/", 3), ":", 1)
	If $Piece($Piece(base, "/", 3), ":", 2) '= "" Set request.Port = $Piece($Piece(base, "/", 3), ":", 2)
	Set request.Timeout = 30, request.ReadRawMode = 1, request.FollowRedirect = 0
	If tag '= "" Do request.SetHeader("If-None-Match", tag)
	If extra '= "" Do request.SetHeader($Piece(extra, ":", 1), $ZStrip($Piece(extra, ":", 2, *), "<>W"))
	Set sc = request.Get(path)
	If $$$ISERR(sc) Quit 0
	Set response = request.HttpResponse
	Set name = "" For { Set name = response.GetNextHeader(name) Quit:name=""  Set headers($ZConvert(name, "U")) = response.GetHeader(name) }
	If $IsObject(response.Data) {
		While 'response.Data.AtEnd { Set bytes = bytes_response.Data.Read(32000) }
	} Else {
		Set bytes = response.Data
	}
	Quit response.StatusCode
}

/// GET of <var>path</var> through the gateway, its body read as a stream: returns the status, the headers by upper-case
/// name, the SHA-256 of the body's bytes and their count.
ClassMethod HttpDigest(path As %String, Output headers, Output digest As %String, Output length As %Integer) As %Integer
{
	Kill headers
	Set digest = "", length = 0
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece($Piece(base, "/", 3), ":", 1)
	If $Piece($Piece(base, "/", 3), ":", 2) '= "" Set request.Port = $Piece($Piece(base, "/", 3), ":", 2)
	Set request.Timeout = 60, request.ReadRawMode = 1, request.FollowRedirect = 0
	Set sc = request.Get(path)
	If $$$ISERR(sc) Quit 0
	Set response = request.HttpResponse
	Set name = "" For { Set name = response.GetNextHeader(name) Quit:name=""  Set headers($ZConvert(name, "U")) = response.GetHeader(name) }
	If $IsObject(response.Data) {
		Set length = response.Data.Size
		Do response.Data.Rewind()
		Set digest = $System.Encryption.SHAHashStream(256, response.Data)
	} Else {
		Set length = $Length(response.Data), digest = $System.Encryption.SHAHash(256, response.Data)
	}
	Quit response.StatusCode
}

/// The JSON object the bytes hold, or an empty object.
ClassMethod Json(bytes As %String) As %DynamicObject
{
	Try {
		Set body = {}.%FromJSON($ZConvert(bytes, "I", "UTF8"))
	} Catch {
		Set body = {}
	}
	Quit body
}

}
