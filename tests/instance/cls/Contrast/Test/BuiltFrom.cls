/// Instance tests of what an installation says it was built from: <method>Contrast.Health.Build</method> on files as
/// the image's build writes them, and the <code>build</code> field of both health answers. Runs on any instance of our
/// image; the commit itself is read where the image is built (<code>scripts/first-start.sh --built-from</code>, run by the Dockerfile),
/// since only the build knows which commit it was given.
Class Contrast.Test.BuiltFrom Extends %UnitTest.TestCase
{

/// A full commit id for the files these tests write.
Parameter COMMIT = "442ce0cb25a9a43fecf58c593fad82a0086a7901";

/// With the build arguments, or a checkout, the file names the commit and the tag: both are carried as they are, and
/// the sentence gives the tag and the commit's first 12 digits. A commit alone, or a tag alone, says so.
Method TestRecorded()
{
	Set build = ..BuildOf("{""commit"": """_..#COMMIT_""", ""tag"": ""v1.0.0""}")
	Do $$$AssertEquals(##class(Contrast.Test.Health).Keys(build), "commit,tag,summary", "the build's fields, in order")
	Do $$$AssertEquals(build.commit, ..#COMMIT, "the commit as recorded")
	Do $$$AssertEquals(build.tag, "v1.0.0", "the tag as recorded")
	Do $$$AssertEquals(build.summary, "Built from tag v1.0.0, commit 442ce0cb25a9.")

	Set build = ..BuildOf("{""commit"": """_..#COMMIT_""", ""tag"": null}")
	Do $$$AssertEquals(build.%GetTypeOf("tag"), "null", "no tag: null")
	Do $$$AssertEquals(build.summary, "Built from commit 442ce0cb25a9.")

	Set build = ..BuildOf("{""commit"": null, ""tag"": ""v1.0.0""}")
	Do $$$AssertEquals(build.%GetTypeOf("commit"), "null", "no commit: null")
	Do $$$AssertEquals(build.summary, "Built from tag v1.0.0, commit not recorded.")

	// A short id given as a build argument is kept as given, and capitals are written small.
	Set build = ..BuildOf("{""commit"": ""442CE0CB"", ""tag"": null}")
	Do $$$AssertEquals(build.commit, "442ce0cb", "a short id, written small")
	Do $$$AssertEquals(build.summary, "Built from commit 442ce0cb.")
}

/// A build that recorded no commit (a copy with no .git folder and no build arguments), an install with no image (no
/// file), and a file that cannot be read all say the same, with both values null: never an invented value.
Method TestNotRecorded()
{
	Set sentence = "Built from a copy that names no commit or tag."
	For text = "{""commit"": null, ""tag"": null}", "", "not json", "[]", "{""commit"": 7, ""tag"": true}" {
		Set build = ..BuildOf(text)
		Do $$$AssertEquals(build.%GetTypeOf("commit"), "null", "commit null for "_text)
		Do $$$AssertEquals(build.%GetTypeOf("tag"), "null", "tag null for "_text)
		Do $$$AssertEquals(build.summary, sentence, "the sentence for "_text)
	}
	Set missing = ##class(%File).TempFilename("json")
	Do ##class(%File).Delete(missing)
	Set build = ##class(Contrast.Health).Build(missing)
	Do $$$AssertEquals(build.%GetTypeOf("commit")_" "_build.%GetTypeOf("tag"), "null null", "no file: both null")
	Do $$$AssertEquals(build.summary, sentence, "no file: the sentence")
}

/// A value that is not a commit id or a tag's name is never shown: it is read as not recorded.
Method TestRefused()
{
	For commit = "not-a-commit", "442ce0", "442ce0cb25a9 ", "g42ce0cb25a9", $Translate($Justify("", 65), " ", "a") {
		Set build = ..BuildOf({"commit": (commit), "tag": null}.%ToJSON())
		Do $$$AssertEquals(build.%GetTypeOf("commit"), "null", "refused commit ["_commit_"]")
	}
	For tag = "v1.0.0""", "-v1", "../v1", "v1 0", "<b>v1</b>", $Translate($Justify("", 101), " ", "v") {
		Set build = ..BuildOf({"commit": (..#COMMIT), "tag": (tag)}.%ToJSON())
		Do $$$AssertEquals(build.%GetTypeOf("tag"), "null", "refused tag ["_tag_"]")
		Do $$$AssertEquals(build.summary, "Built from commit 442ce0cb25a9.", "the commit alone for tag ["_tag_"]")
	}
}

/// The file this image's build wrote holds exactly <code>commit</code> and <code>tag</code>, each a string or null,
/// and <method>Contrast.Health.Build</method> reads it unchanged.
Method TestImageFile()
{
	Set file = ##class(Contrast.Health).#BUILTFROM
	Do $$$AssertTrue(##class(%File).Exists(file), "the image holds "_file)
	If '##class(%File).Exists(file) Quit
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do $$$AssertStatusOK(stream.LinkToFile(file))
	Set text = stream.Read(10000), written = ""
	Try { Set written = {}.%FromJSON(text) } Catch {}
	Do $$$AssertTrue($IsObject(written), "the file is JSON: "_text)
	If '$IsObject(written) Quit
	Do $$$AssertEquals(##class(Contrast.Test.Health).Keys(written), "commit,tag", "the file's fields, in order")
	Set build = ##class(Contrast.Health).Build()
	For key = "commit", "tag" {
		Do $$$AssertTrue($ListFind($ListBuild("string", "null"), written.%GetTypeOf(key)), key_" is a string or null")
		Do $$$AssertEquals(build.%GetTypeOf(key), written.%GetTypeOf(key), key_" read with its type")
		If written.%GetTypeOf(key) = "string" Do $$$AssertEquals(build.%Get(key), written.%Get(key), key_" read unchanged")
	}
	Do $$$AssertEquals(build.summary, ##class(Contrast.Health).BuildSentence(build.commit, build.tag), "the sentence")
}

/// Both health answers carry the build exactly as <method>Contrast.Health.Build</method> gives it.
Method TestAnswers()
{
	Set want = ##class(Contrast.Health).Build().%ToJSON()
	For path = "/health/live", "/health/ready" {
		If '..Get(path, .body) Continue
		Do $$$AssertEquals(body.%GetTypeOf("build"), "object", path_" carries build")
		If body.%GetTypeOf("build") = "object" Do $$$AssertEquals(body.build.%ToJSON(), want, path_": build as the image recorded it")
	}
}

/// <method>Contrast.Health.Build</method> on a file holding <var>text</var>, written for the call and removed after it.
ClassMethod BuildOf(text As %String) As %DynamicObject
{
	Set file = ##class(%File).TempFilename("json")
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.Filename = file
	Do stream.Write(text)
	Do stream.%Save()
	Kill stream
	Set build = ##class(Contrast.Health).Build(file)
	Do ##class(%File).Delete(file)
	Quit build
}

/// Calls <code>GET</code> on <var>path</var> through the gateway, as <class>Contrast.Test.Health</class> does. Returns 1
/// with the body parsed as JSON, or 0 after a failed assertion.
Method Get(path As %String, Output body As %DynamicObject) As %Boolean
{
	Set body = ""
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Timeout = 30
	Set sc = request.Get(##class(Contrast.Test.Health).Base()_path)
	Do $$$AssertStatusOK(sc, "GET "_path_" through the gateway")
	If $$$ISERR(sc) Quit 0
	Set data = request.HttpResponse.Data, text = ""
	If $IsObject(data) { Do data.Rewind() Set text = data.Read(1000000) } Else { Set text = data }
	Try { Set body = {}.%FromJSON(text) } Catch { Set body = "" }
	Do $$$AssertTrue($IsObject(body), "GET "_path_" answers JSON: "_$Extract(text, 1, 200))
	Quit $IsObject(body)
}

}
