/// The labelled humidity recording, <code>data/weather/fixture.json</code>: 48 real archived hourly readings for the
/// warehouse's coordinates, re-dated to the days before the Friday snapshot, with the episode and the decision they must
/// give in its <code>expected</code> block.
/// <p>The weather pass reads it over HTTP from the address <code>CONTRAST_WEATHER_REPLAY_URL</code> names, by default the
/// weather container on Contrast's own network, so on the Docker route the readings come from outside the instance.
/// With the setting empty, the default on the package manager's route, the package's own copy is read instead. What
/// was read is checked before anything is stored, and the document is kept with the readings, inside the pass's
/// transaction (<method>Kept</method>): its window and facts are answered from it, so no status request reads the
/// feed. The <code>expected</code> block is read only from the package's own copy (<method>Read</method>), so a
/// changed feed cannot change both the readings and what they must give.</p>
Class Contrast.Weather.Fixture [ Abstract ]
{

/// Seconds a read of the replay feed waits to connect, and then for the answer.
Parameter TIMEOUT = 5;

/// The checksum file beside the recording, one <code>sha256sum</code> line for <code>fixture.json</code>, as the
/// contest's data has its own.
Parameter SUMS = "SHA256SUMS";

/// The recording and its checksum file as a person finds them in the repository, for the sentences.
Parameter SHOWN = "data/weather/fixture.json";

/// The file's path: the module's data folder (the one <code>Contrast.Stage.Data.Folder</code> names for the dataset)
/// followed by <code>weather/fixture.json</code>.
ClassMethod Path() As %String
{
	Set folder = ##class(Contrast.Stage.Data).Folder()
	Quit $Piece(folder, "dataset/", 1, $Length(folder, "dataset/") - 1)_"weather/fixture.json"
}

/// The folder of the package's own copy and its checksum file, with a trailing slash. A test may name another folder
/// for its own process only, in <code>^||Contrast.WeatherFolder</code>, so the start's checks can meet a changed copy
/// without the package's own being touched.
ClassMethod Folder() As %String
{
	If $Get(^||Contrast.WeatherFolder) '= "" Quit ^||Contrast.WeatherFolder
	Set path = ..Path()
	Quit $Extract(path, 1, $Length(path) - $Length("fixture.json"))
}

/// Whether the recording in <var>folder</var> (the package's own, <method>Folder</method>, when empty) matches its line
/// in the checksum file <var>sums</var> (<parameter>SUMS</parameter> in that folder when empty), by the same SHA-256
/// code as the contest's data (<class>Contrast.Import.Check</class> <code>Differ</code>). When not, <var>why</var>
/// says so in a sentence that names the two files of the repository: a missing or unreadable checksum file, or a
/// recording that differs.
ClassMethod Unchanged(Output why As %String, folder As %String = "", sums As %String = "") As %Boolean
{
	Set why = ""
	Set:folder="" folder = ..Folder()
	Set:sums="" sums = folder_..#SUMS
	Try {
		If '##class(%File).Exists(sums) {
			Set why = "data/weather/"_..#SUMS_" is missing"
		} Else {
			Set differ = ##class(Contrast.Import.Check).Differ(folder, sums, ["fixture.json"].%ToJSON())
			If differ '= "" Set why = ..#SHOWN_" does not match data/weather/"_..#SUMS
		}
	} Catch {
		Set why = "data/weather/"_..#SUMS_" could not be read"
	}
	Quit (why = "")
}

/// Whether <var>body</var>, a recording read from the feed, matches the package's checksum file, with the same code as
/// <method>Unchanged</method>: the body is written as <code>fixture.json</code> into a folder of its own, compared, and
/// the folder removed. <var>why</var> as <method>Unchanged</method> gives it.
ClassMethod BodyUnchanged(body, Output why As %String) As %Boolean
{
	Set why = "", ok = 0
	Set folder = ##class(%File).NormalizeDirectory(##class(%File).GetDirectory(##class(%File).TempFilename("json"))_"contrast-replay-"_$Job_"-"_$Increment(^||Contrast.ReplayCheck))
	Try {
		If '##class(%File).CreateDirectoryChain(folder) $$$ThrowStatus($$$ERROR($$$GeneralError, "no folder"))
		Set file = ##class(%Stream.FileBinary).%New()
		$$$ThrowOnError(file.LinkToFile(folder_"fixture.json"))
		If $IsObject(body) {
			Do body.Rewind()
			$$$ThrowOnError(file.CopyFrom(body))
			Do body.Rewind()
		} Else {
			$$$ThrowOnError(file.Write(body))
		}
		$$$ThrowOnError(file.%Save())
		Kill file
		Set ok = ..Unchanged(.why, folder, ..Folder()_..#SUMS)
		If 'ok && (why [ "does not match") Set why = "it does not match data/weather/"_..#SUMS
	} Catch {
		Set why = "it could not be compared with data/weather/"_..#SUMS
	}
	Do ##class(%File).RemoveDirectoryTree(folder)
	Quit ok
}

/// The package's own copy, parsed. An error status naming the path when it is missing or is not JSON.
ClassMethod Read(Output file As %DynamicObject) As %Status
{
	Set file = "", path = ..Path(), sc = $$$OK
	Try {
		If '##class(%File).Exists(path) $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity fixture "_path_" is missing"))
		Set stream = ##class(%Stream.FileCharacter).%New()
		Set stream.TranslateTable = "UTF8"
		$$$ThrowOnError(stream.LinkToFile(path))
		Try {
			Set file = ##class(%DynamicAbstractObject).%FromJSON(stream)
		} Catch {
			$$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity fixture "_path_" is not JSON"))
		}
		If '$IsObject(file) || '$IsObject(file.readings) $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity fixture "_path_" has no readings"))
	} Catch ex {
		Set file = "", sc = ex.AsStatus()
	}
	Quit sc
}

/// One read of the recording for a pass. With <code>CONTRAST_WEATHER_REPLAY_URL</code> set, one GET of that address
/// over HTTP or HTTPS (<class>Contrast.Weather.Live</class> <code>Send</code>, the live source's call, an
/// <code>https</code> address verified as the live source's is), never tried twice within the read; with it empty, the
/// package's own copy (<method>Read</method>). The answer is checked (<method>Validate</method>) before its readings
/// are given. <var>document</var> is the recording read and <var>address</var> where it was read ("" for the
/// package's copy). A recording read from the feed must also match the package's checksum file
/// (<method>BodyUnchanged</method>). A failure answers an error status, nothing in <var>readings</var>, <var>message</var> in our own
/// words naming the address, and <var>kind</var>: <code>connection</code>, <code>timeout</code> or <code>http</code>
/// as <code>Send</code> gives it, or <code>content</code> for an answer that is not a recording of hourly humidity.
ClassMethod Fetch(Output readings As %DynamicArray, Output message As %String, Output document As %DynamicObject, Output kind As %String, Output address As %String) As %Status
{
	Set readings = [], message = "", document = "", kind = "", address = ""
	Set sc = $$$OK
	Try {
		Set address = ##class(Contrast.Setup).Setting("CONTRAST_WEATHER_REPLAY_URL")
		If address = "" {
			Set sc = ..Read(.document)
			If $$$ISERR(sc) {
				Set message = "the package's own copy of the humidity recording could not be read ("_$System.Status.GetErrorText(sc)_")", kind = "content"
				Quit
			}
		} Else {
			Set feed = "the replay feed at "_address, scheme = ##class(Contrast.Weather.Live).Scheme(address)
			If (scheme '= "http") && (scheme '= "https") {
				Set message = "the replay address "_address_" is not an http or https address", kind = "http"
				Set sc = $$$ERROR($$$GeneralError, message)
				Quit
			}
			Set sc = ##class(Contrast.Weather.Live).Send(address, ##class(Contrast.Weather.Live).#SSLCONFIG, .body, .message, , feed, ..#TIMEOUT, .kind)
			Quit:$$$ISERR(sc)
			Try {
				Set document = ##class(%DynamicAbstractObject).%FromJSON(body)
			} Catch {
				Set document = ""
			}
			Set sc = ..Validate(document)
			If $$$ISERR(sc) {
				Set message = feed_" answered, but not with a recording of hourly humidity", kind = "content", document = ""
				Quit
			}
			If '..BodyUnchanged(body, .why) {
				Set message = feed_" answered a recording, but "_why, kind = "content", document = ""
				Set sc = $$$ERROR($$$GeneralError, message)
				Quit
			}
		}
		Set sc = ..Readings(document, .readings)
		If $$$ISERR(sc) {
			Set message = $Select(address = "": "the package's own copy", 1: "the replay feed at "_address)_" answered, but not with a recording of hourly humidity", kind = "content", document = ""
		}
	} Catch ex {
		Set message = "the read of the humidity recording stopped on an error of ours", sc = ex.AsStatus(), kind = "content", document = ""
	}
	If $$$ISERR(sc) Set readings = []
	Quit sc
}

/// Whether <var>document</var> is a recording of hourly humidity, checked before any of it is stored: a JSON object
/// with <code>provider</code>, <code>recordedWindowUtc</code> and <code>shownAsUtc</code>, and a list
/// <code>readings</code> that is not empty, each reading at a whole UTC hour (<code>observedAt</code>), no hour
/// twice, with <code>relativeHumidityPct</code> a whole number from 0 to 100. An error status saying the first thing
/// that is not.
ClassMethod Validate(document) As %Status
{
	If '$IsObject(document) || (document.%ClassName(1) '= "%Library.DynamicObject") Quit $$$ERROR($$$GeneralError, "the recording is not a JSON object")
	Set why = ""
	For name = "provider", "recordedWindowUtc", "shownAsUtc" {
		Set type = document.%GetTypeOf(name), want = $Select(name = "provider": "string", 1: "object")
		If type '= want {
			Set why = "the recording's "_name_" is "_$Select((type = "unassigned") || (type = "null"): "missing", 1: "not "_$Select(want = "string": "text", 1: "an object"))
			Quit
		}
	}
	If why '= "" Quit $$$ERROR($$$GeneralError, why)
	If document.%GetTypeOf("readings") '= "array" Quit $$$ERROR($$$GeneralError, "the recording has no list of readings")
	If document.readings.%Size() = 0 Quit $$$ERROR($$$GeneralError, "the recording has no readings")
	Set why = "", iter = document.readings.%GetIterator()
	While iter.%GetNext(.i, .reading) {
		If '$IsObject(reading) || (reading.%ClassName(1) '= "%Library.DynamicObject") {
			Set why = "reading "_(i + 1)_" is not an object"
			Quit
		}
		Set at = $Select(reading.%GetTypeOf("observedAt") = "string": ##class(Contrast.Weather.Readings).FromInstant(reading.observedAt), 1: "")
		If at = "" {
			Set why = "reading "_(i + 1)_" has no whole UTC hour"
			Quit
		}
		If $Data(seen(at)) {
			Set why = "reading "_(i + 1)_" repeats the hour "_at
			Quit
		}
		Set seen(at) = ""
		Set value = reading.relativeHumidityPct
		If (reading.%GetTypeOf("relativeHumidityPct") '= "number") || (value '= (value \ 1)) || (value < 0) || (value > 100) {
			Set why = "reading "_(i + 1)_" has no whole humidity from 0 to 100"
			Quit
		}
	}
	If why '= "" Quit $$$ERROR($$$GeneralError, why)
	Quit $$$OK
}

/// Keeps <var>document</var>, read from <var>address</var> ("" for the package's copy) by the pass of
/// <var>readAt</var>, in <code>^Contrast.Weather("replay")</code>: <code>$ListBuild(JSON, address, readAt)</code>.
/// Called by the pass inside its transaction, beside the readings it stores, so a pass rolled back leaves the document
/// kept before it.
ClassMethod Keep(document As %DynamicObject, address As %String, readAt As %TimeStamp)
{
	Set ^Contrast.Weather("replay") = $ListBuild(document.%ToJSON(), address, readAt)
}

/// The recording kept with the readings now stored (<method>Keep</method>): 1 with <var>file</var> the document,
/// <var>address</var> where it was read ("" for the package's copy) and <var>readAt</var> the UTC time of the pass
/// that read it; 0 with all three "" when none is kept, as on a volume from before the replay was read over HTTP,
/// until the next pass. Reads only.
ClassMethod Kept(Output file As %DynamicObject, Output address As %String, Output readAt As %TimeStamp) As %Boolean
{
	Set file = "", address = "", readAt = ""
	Set kept = $Get(^Contrast.Weather("replay"))
	If (kept = "") || '$ListValid(kept) Quit 0
	Try {
		Set file = ##class(%DynamicAbstractObject).%FromJSON($ListGet(kept, 1))
	} Catch {
		Set file = ""
	}
	If '$IsObject(file) Quit 0
	Set address = $ListGet(kept, 2), readAt = $ListGet(kept, 3)
	Quit 1
}

/// The file's readings as <code>Readings.Store</code> takes them: <code>[{observedAt, relativeHumidityPct}]</code>,
/// <code>observedAt</code> the re-dated UTC hour as a time stamp. An error status for a reading whose hour is not
/// one.
ClassMethod Readings(file As %DynamicObject, Output readings As %DynamicArray) As %Status
{
	Set readings = [], bad = 0
	Set iter = file.readings.%GetIterator()
	While iter.%GetNext(.i, .reading) {
		Set at = ##class(Contrast.Weather.Readings).FromInstant(reading.observedAt)
		If at = "" {
			Set bad = i + 1
			Quit
		}
		Do readings.%Push({"observedAt": (at), "relativeHumidityPct": (reading.relativeHumidityPct)})
	}
	If bad {
		Set readings = []
		Quit $$$ERROR($$$GeneralError, "reading "_bad_" of the humidity fixture has no whole UTC hour")
	}
	Quit $$$OK
}

/// The weather status's (<code>GET /contrast/api/v1/weather/status</code>) <code>fixtureWindow</code>:
/// <code>{recordedFirst, recordedLast, shownFirst, shownLast}</code>, from the recording's <code>recordedWindowUtc</code>
/// and <code>shownAsUtc</code>.
ClassMethod Window(file As %DynamicObject) As %DynamicObject
{
	Quit {"recordedFirst": (file.recordedWindowUtc.first), "recordedLast": (file.recordedWindowUtc.last), "shownFirst": (file.shownAsUtc.first), "shownLast": (file.shownAsUtc.last)}
}

/// The weather status's (<code>GET /contrast/api/v1/weather/status</code>) <code>sourceFacts</code> for the replay:
/// <code>recordedBy</code> the file's <code>provider</code> up to its bracket, <code>measure</code> the word after "hourly " inside the bracket, <code>modelled</code> true when the
/// file gives the grid cell the archive answered for, <code>fetchedOn</code> as the file has it, and <code>credit</code>
/// the credit its licence asks for (null when the file gives none).
ClassMethod Facts(file As %DynamicObject) As %DynamicObject
{
	Set provider = file.provider
	Set recordedBy = $ZStrip($Piece(provider, " ("), "<>W")
	Set measure = $Piece($Piece($Piece(provider, "hourly ", 2), ","), ")")
	Set facts = {"recordedBy": (recordedBy), "measure": ($ZStrip(measure, "<>W"))}
	Do facts.%Set("modelled", $IsObject(file.gridCoordinates), "boolean")
	If file.fetchedOn = "" {
		Do facts.%Set("fetchedOn", "", "null")
	} Else {
		Do facts.%Set("fetchedOn", file.fetchedOn)
	}
	If (file.%GetTypeOf("credit") '= "string") || (file.credit = "") {
		Do facts.%Set("credit", "", "null")
	} Else {
		Do facts.%Set("credit", file.credit)
	}
	Quit facts
}

/// The first start's comparison, without a pass: the stored episodes of source <code>fixture</code> against
/// <code>expected.exposureEpisodes</code> (id, first and last hour, hours, peak, state, in that order), then the
/// humidity decision issues of the base workspace's current generation for the expected episode against
/// <code>expected.decision.issues</code>, each with the letters of <code>expected.decision.options</code>. The block is
/// read from the package's own copy, never from the feed. Returns 1 when
/// they agree; otherwise 0, with <var>field</var> the first that differs (<code>exposureEpisodes[0].hours</code>,
/// <code>exposureEpisodes.count</code>, <code>decision.issues</code>, <code>decision.options</code>).
/// With humidity settings other than <code>expected.with</code> the comparison is not made: <var>checked</var> 0 and
/// the answer 1. Throws when the file cannot be read.
ClassMethod Match(Output field As %String, Output checked As %Boolean) As %Boolean
{
	Set field = "", checked = 0
	$$$ThrowOnError(..Read(.file))
	Set with = file.expected.with
	If (+##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_THRESHOLD_PCT") '= with."CONTRAST_HUMIDITY_THRESHOLD_PCT") || (+##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_MIN_HOURS") '= with."CONTRAST_HUMIDITY_MIN_HOURS") {
		Quit 1
	}
	Set checked = 1
	Set expected = file.expected.exposureEpisodes
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, firstHourAt, lastHourAt, hours, peakPct, state FROM Contrast_Data.ExposureEpisode WHERE source = 'fixture' AND thresholdPct = ? AND minHours = ? ORDER BY firstHourAt", with."CONTRAST_HUMIDITY_THRESHOLD_PCT", with."CONTRAST_HUMIDITY_MIN_HOURS")
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the fixture's episodes were not read: SQLCODE "_rs.%SQLCODE))
	Set n = 0
	While rs.%Next() {
		If n >= expected.%Size() {
			Set field = "exposureEpisodes.count"
			Quit
		}
		Set want = expected.%Get(n)
		For name = "id", "firstHourAt", "lastHourAt", "hours", "peakPct", "state" {
			Set have = rs.%Get(name)
			If (name = "firstHourAt") || (name = "lastHourAt") Set have = ##class(Contrast.Weather.Readings).Instant(have)
			If have '= want.%Get(name) {
				Set field = "exposureEpisodes["_n_"]."_name
				Quit
			}
		}
		Quit:field'=""
		Set n = n + 1
	}
	If (field = "") && (n < expected.%Size()) Set field = "exposureEpisodes.count"
	If field '= "" Quit 0
	// The options are stored as letters: inspect is A and dismiss is B.
	Set issues = 0, letters = ""
	For i = 0:1:file.expected.decision.options.%Size() - 1 {
		Set option = file.expected.decision.options.%Get(i)
		Set letters = letters_$Select(letters = "": "", 1: ",")_$Case(option, "inspect": "A", "dismiss": "B", : "?")
	}
	If expected.%Size() > 0 {
		Set episodeId = expected.%Get(0).id
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT d.legalOptions FROM Contrast_Data.DecisionIssue d JOIN Contrast_Data.Workspace w ON w.id = d.workspaceId AND w.generation = d.generation WHERE d.workspaceId = 'base' AND d.subjectKind = 'humidity' AND d.episodeId = ?", episodeId)
		If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity decision issues were not read: SQLCODE "_rs.%SQLCODE))
		While rs.%Next() {
			Set issues = issues + 1
			If rs.legalOptions '= letters Set field = "decision.options"
		}
	}
	If issues '= file.expected.decision.issues Set field = "decision.issues"
	Quit (field = "")
}

}
