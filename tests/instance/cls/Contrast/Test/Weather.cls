/// <p><b>In short.</b> Proves the weather core: the replay of the recording, the damp spells derived from the readings,
/// the one lock of a pass, the production item and its test hook, the stand-in for the live service and the humidity
/// status. <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table names. It
/// never types a figure in, and none of its tests calls the start's reset of <code>isNewest</code>.</p>
/// Instance tests of the weather core: the replay of the fixture, the damp spells derived from the readings, the one
/// lock of a pass, the production item and its test hook, the stub that stands in for the live service, and the
/// humidity status that the header's chip and the panel read.
/// <p>They run with <code>CONTRAST_TEST_MODE</code> 1 on an instance after its first start, and read every figure from
/// the fixture file and the dataset, never typing one in. Each test that changes the source or the stub restores the
/// setting, clears the stub's rows and leaves the replay as it found it. None calls the start's reset of
/// <code>isNewest</code>.</p>
Class Contrast.Test.Weather Extends %UnitTest.TestCase
{

/// The settings the tests change and put back.
Parameter SETTINGS = "CONTRAST_WEATHER_SOURCE,CONTRAST_WEATHER_REPLAY_URL,CONTRAST_TEST_MODE,CONTRAST_HUMIDITY_THRESHOLD_PCT,CONTRAST_WEATHER_STALE_MINUTES";

/// The replay: one pass leaves 48 fixture rows, written by one replay, the highest of them 86 at 11:00 on 11 Dec, the
/// eleven hours from 03:00 at the threshold or above and the hour before below it; one episode, exactly as the file's
/// <code>expected</code> block has it, active and the newest; one <code>exposure_opened</code> audit and no
/// <code>exposure_ended</code>. A second pass writes no row and no audit.
Method TestFixtureReplay()
{
	If '..InTestMode() Quit
	Do $$$AssertEquals(##class(Contrast.Weather.Status).SourceInUse(), "fixture", "the source in use is the replay, the default")
	If '..File(.file) Quit
	Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass runs")
	Set readings = file.readings, n = readings.%Size()
	Do $$$AssertEquals(n, 48, "the file holds 48 readings")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.WeatherObservation WHERE source = 'fixture'"), n, "one fixture row per reading of the file")
	Do $$$AssertEquals(..Value("SELECT COUNT(DISTINCT fetchedAt) FROM Contrast_Data.WeatherObservation WHERE source = 'fixture'"), 1, "the 48 rows were written by one replay")
	Set top = 0, topAt = ""
	For i = 0:1:n - 1 {
		Set r = readings.%Get(i), at = ##class(Contrast.Weather.Readings).FromInstant(r.observedAt)
		Do $$$AssertEquals(##class(Contrast.Weather.Readings).At("fixture", at), r.relativeHumidityPct, "the row of "_at_" holds the file's value")
		If r.relativeHumidityPct > top Set top = r.relativeHumidityPct, topAt = at
	}
	Do $$$AssertEquals(topAt, "2026-12-11 11:00:00", "the highest reading is at 11:00 on 11 Dec")
	Do $$$AssertEquals(..Value("SELECT relativeHumidityPct FROM Contrast_Data.WeatherObservation WHERE source = 'fixture' AND observedAt = '2026-12-11 11:00:00'"), 86, "it holds 86")
	Do $$$AssertEquals(..Value("SELECT MAX(relativeHumidityPct) FROM Contrast_Data.WeatherObservation WHERE source = 'fixture'"), 86, "86 is the highest row")
	Set want = file.expected.exposureEpisodes.%Get(0), threshold = file.expected.with."CONTRAST_HUMIDITY_THRESHOLD_PCT"
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.WeatherObservation WHERE source = 'fixture' AND observedAt >= ? AND observedAt <= ? AND relativeHumidityPct >= ?", ..Stamp(want.firstHourAt), ..Stamp(want.lastHourAt), threshold), want.hours, "every hour of the spell is at the threshold or above")
	Set before = ##class(Contrast.Weather.Readings).Stamp(##class(Contrast.Weather.Readings).Hour(..Stamp(want.firstHourAt)) - 1)
	Do $$$AssertTrue(##class(Contrast.Weather.Readings).At("fixture", before) < threshold, "the hour before the spell is below the threshold")
	Do $$$AssertEquals(file.expected.exposureEpisodes.%Size(), 1, "the file expects one episode")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.ExposureEpisode WHERE source = 'fixture'"), 1, "one fixture episode")
	Set row = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(want.id)
	If '$$$AssertTrue($IsObject(row), "the episode "_want.id_" exists") Quit
	Do $$$AssertEquals(row.source, "fixture", "its source")
	Do $$$AssertEquals(##class(Contrast.Weather.Readings).Instant(row.firstHourAt), want.firstHourAt, "its first hour")
	Do $$$AssertEquals(##class(Contrast.Weather.Readings).Instant(row.lastHourAt), want.lastHourAt, "its last hour")
	Do $$$AssertEquals(row.hours, want.hours, "its hours")
	Do $$$AssertEquals(row.peakPct, want.peakPct, "its peak")
	Do $$$AssertEquals(row.state, want.state, "its state")
	Do $$$AssertEquals(row.thresholdPct, threshold, "the threshold in force when it opened")
	Do $$$AssertEquals(row.minHours, file.expected.with."CONTRAST_HUMIDITY_MIN_HOURS", "the minimum hours in force when it opened")
	Do $$$AssertEquals(row.endedAt, "", "it has not ended")
	Do $$$AssertEquals(row.isNewest, 1, "it is the newest episode of the source in use")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.ExposureEpisode WHERE isNewest = 1"), 1, "no other row is the newest")
	Do $$$AssertEquals(..Audits("exposure_opened", want.id), 1, "one exposure_opened audit for it")
	Do $$$AssertEquals(..Audits("exposure_ended", want.id), 0, "no exposure_ended audit for it")
	Do $$$AssertEquals(..Value("SELECT actor FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type = 'exposure_opened' AND objectId = ?", want.id), "system", "the audit's actor")
	If $$$AssertTrue(##class(Contrast.Weather.Fixture).Kept(.kept, .address), "the pass kept the recording it read") {
		Do $$$AssertEquals(kept.%ToJSON(), file.%ToJSON(), "the recording read is the package's copy, so the feed serves the repository's recording")
		Do $$$AssertEquals(address, ##class(Contrast.Setup).Setting("CONTRAST_WEATHER_REPLAY_URL"), "it was read from the address the setting names")
	}
	Set digest = ..Digest()
	Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a second pass runs")
	Do $$$AssertEquals(..Digest(), digest, "the second pass wrote no reading, episode or audit")
}

/// The replay read over HTTP: one pass with the default setting reads the weather container's address, fails nothing
/// and keeps the recording with that address and the pass's time. With the setting empty, as with IPM, the package's
/// own copy is read and kept with no address.
Method TestReplayOverHttp()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Try {
		Set before = ##class(Contrast.Weather.Readings).Now()
		If $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "a pass is made with the default setting") {
			Do $$$AssertEquals(detail.%GetTypeOf("fetch"), "unassigned", "its read did not fail")
		}
		Do $$$AssertEquals(##class(Contrast.Weather.Status).FetchFailure(), "", "no failure is kept")
		If $$$AssertTrue(##class(Contrast.Weather.Fixture).Kept(.kept, .address, .readAt), "the recording is kept") {
			Do $$$AssertEquals(address, "http://weather/fixture.json", "read from the weather container's address")
			Do $$$AssertTrue('(before ]] readAt), "at this pass ("_readAt_", the pass began after "_before_")")
			Do $$$AssertEquals(kept.%ToJSON(), file.%ToJSON(), "the package's recording")
		}
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.sourceFacts.readFrom, "http://weather/fixture.json", "it says the readings were read from the feed")
			Do $$$AssertEquals(s.sourceFacts.readAt, ##class(Contrast.Weather.Readings).Instant(readAt), "and when")
		}
		Do ..Put("CONTRAST_WEATHER_REPLAY_URL", "")
		Set digest = ..Digest()
		If $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "a pass is made with the setting empty") {
			Do $$$AssertEquals(detail.%GetTypeOf("fetch"), "unassigned", "its read did not fail")
		}
		If $$$AssertTrue(##class(Contrast.Weather.Fixture).Kept(.kept, .address), "the recording is kept") {
			Do $$$AssertEquals(address, "", "read from the package's own copy: no address")
			Do $$$AssertEquals(kept.%ToJSON(), file.%ToJSON(), "the package's recording")
		}
		Do $$$AssertEquals(..Digest(), digest, "the same readings, so nothing new was written")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.sourceFacts.%GetTypeOf("readFrom"), "null", "it says the package's own copy was read: no address")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Restore(saved)
	Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "a pass from the feed again")
}

/// A feed that does not answer: with the setting naming a port of the weather container where nothing listens, the
/// test hook's pass is made, its read fails as <code>connection</code> with the address in its message, no row or
/// episode is added and the recording kept before stays as it was; the status gives the failure while the replay is
/// in use. With the setting put back, the next pass reads the feed and the failure is gone.
Method TestReplayDown()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Try {
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass from the feed first")
		Set kept = $Get(^Contrast.Weather("replay")), digest = ..Digest()
		Set address = "http://weather:9/fixture.json"
		Do ..Put("CONTRAST_WEATHER_REPLAY_URL", address)
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "the test hook's pass is made, and is not an error")
		Do $$$AssertEquals(##class(Contrast.Weather.Status).FetchFailure(.at, .kind), "the replay feed at "_address_" did not answer", "its read failed, naming the address")
		Do $$$AssertEquals(kind, "connection", "kind connection")
		Do $$$AssertTrue(at '= "", "with the time of its pass")
		Do $$$AssertEquals($ListGet(^Contrast.Weather("fetchFailed"), 3), "fixture", "kept for the replay")
		Do $$$AssertEquals(..Digest(), digest, "no reading, episode or audit was written")
		Do $$$AssertEquals($Get(^Contrast.Weather("replay")), kept, "the recording kept before is unchanged")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.fetchFailure.message_" | "_s.fetchFailure.kind, "the replay feed at "_address_" did not answer | connection", "it gives the failure and its kind")
			Do $$$AssertEquals(s.episode.exposureEpisodeId, file.expected.exposureEpisodes.%Get(0).id, "beside the readings of the last read that worked")
			Do $$$AssertEquals(s.sourceFacts.readFrom, "http://weather/fixture.json", "which says where they were read")
		}
		Do $$$AssertTrue(##class(Contrast.BS.WeatherService).Due(), "a pass is due at the next call, a minute later")
		Do ..Restore(saved)
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "with the setting put back, a pass is made")
		Do $$$AssertEquals(##class(Contrast.Weather.Status).FetchFailure()_"|"_$Data(^Contrast.Weather("fetchFailed")), "|0", "and the failure is gone")
		Do $$$AssertNotTrue(##class(Contrast.BS.WeatherService).Due(), "the next pass is due ten minutes later")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Restore(saved)
	Kill ^Contrast.Weather("fetchFailed")
}

/// A volume from before the replay was read over HTTP has readings but no recording kept: the status still answers,
/// with <code>expected</code>, <code>fixtureWindow</code> and <code>sourceFacts</code> null, and the next pass keeps
/// the recording again.
Method TestNoRecordingKept()
{
	If '..InTestMode() Quit
	Set kept = $Get(^Contrast.Weather("replay")), lock = ##class(Contrast.Weather.Service).#LOCK
	Lock +@lock:##class(Contrast.Weather.Service).#WAITSECONDS
	If '$$$AssertTrue($Test, "the test holds the pass lock") Quit
	Try {
		Kill ^Contrast.Weather("replay")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Fixture).Kept(), "no recording is kept")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.%GetTypeOf("expected")_" "_s.%GetTypeOf("fixtureWindow")_" "_s.%GetTypeOf("sourceFacts"), "null null null", "expected, the window and the facts are null")
			Do $$$AssertEquals(s.freshness, "replay", "the readings stored are still shown as the replay")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Lock -@lock
	Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "the next pass is made")
	Do $$$AssertTrue(##class(Contrast.Weather.Fixture).Kept(), "and keeps the recording again")
	If '##class(Contrast.Weather.Fixture).Kept() Set:kept'="" ^Contrast.Weather("replay") = kept
}

/// A feed that never answers: an address that is not routed (10.255.255.1) fails as <code>timeout</code>, after the
/// request's 5 s and the 1 s try that tells it from a refused feed, so in under 7 s, and stores nothing.
Method TestReplayStalls()
{
	If '..InTestMode() Quit
	Set saved = ..Save()
	Try {
		Set address = "http://10.255.255.1/fixture.json", digest = ..Digest()
		Do ..Put("CONTRAST_WEATHER_REPLAY_URL", address)
		Set started = $ZHorolog
		Set sc = ##class(Contrast.Weather.Service).Pass(5, "", .detail)
		Set took = $ZHorolog - started
		If $$$AssertStatusOK(sc, "the pass is made") {
			Do $$$AssertEquals(detail.fetch_" | "_detail.kind_" | "_detail.message, "failed | timeout | the replay feed at "_address_" did not answer within 5 seconds", "its read failed as timeout, naming the address")
		}
		Do $$$AssertTrue(took < 7, "in under 7 s (it took "_$FNumber(took, "", 1)_" s)")
		Do $$$AssertEquals(..Digest(), digest, "nothing was written")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Restore(saved)
	Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "a pass from the feed again")
	Kill ^Contrast.Weather("fetchFailed")
}

/// A feed that answers wrongly: an address the weather container does not serve fails as <code>http</code> with the
/// code; an address that answers 200 with JSON that is not a recording (the instance's own liveness route) fails as
/// <code>content</code>; an address that is neither http nor https fails before any request. None stores anything.
Method TestReplayAnswersWrongly()
{
	If '..InTestMode() Quit
	Set saved = ..Save()
	Try {
		Set digest = ..Digest()
		Set cases = $ListBuild(
			$ListBuild("http://weather/none.json", "http", "the replay feed at http://weather/none.json answered 404"),
			$ListBuild("http://gateway/contrast/api/v1/health/live", "content", "the replay feed at http://gateway/contrast/api/v1/health/live answered, but not with a recording of hourly humidity"),
			$ListBuild("ftp://weather/fixture.json", "http", "the replay address ftp://weather/fixture.json is not an http or https address"))
		Set p = 0
		While $ListNext(cases, p, case) {
			Do ..Put("CONTRAST_WEATHER_REPLAY_URL", $List(case, 1))
			If $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), $List(case, 1)_": the pass is made") {
				Do $$$AssertEquals(detail.fetch_" | "_detail.kind_" | "_detail.message, "failed | "_$List(case, 2)_" | "_$List(case, 3), $List(case, 1)_": failed as "_$List(case, 2))
			}
		}
		Do $$$AssertEquals(..Digest(), digest, "nothing was written")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Restore(saved)
	Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "a pass from the feed again")
	Kill ^Contrast.Weather("fetchFailed")
}

/// The first start's step (g) when the feed is not read: it tries three times within 30 s and stops, in under 35 s,
/// with one sentence naming the address and then, after its last ": ", what to do for that kind of failure: the
/// weather container's own address that does not answer is a container that is not running, and anything else a
/// setting to check. A feed that does not answer takes three reads of about 5 s and the two waits between them; one that
/// answers 404 takes only the waits. Nothing is stored.
Method TestStepWeatherStops()
{
	If '..InTestMode() Quit
	Set saved = ..Save()
	Try {
		Set digest = ..Digest()
		Set setting = "check CONTRAST_WEATHER_REPLAY_URL in .env, or remove that line to use the weather container"
		// address, the sentence, the least seconds the step takes
		Set cases = $ListBuild(
			$ListBuild("http://weather:9/fixture.json", "the replay feed at http://weather:9/fixture.json did not answer: "_setting, 25),
			$ListBuild("http://10.255.255.1/fixture.json", "the replay feed at http://10.255.255.1/fixture.json did not answer within 5 seconds: "_setting, 25),
			$ListBuild("http://weather/none.json", "the replay feed at http://weather/none.json answered 404: "_setting, 10))
		Set p = 0
		While $ListNext(cases, p, case) {
			Set address = $List(case, 1)
			Do ..Put("CONTRAST_WEATHER_REPLAY_URL", address)
			Set started = $ZHorolog, detail = ""
			Set sc = ##class(Contrast.Stage.ProductLoop).StepWeather(.detail)
			Set took = $ZHorolog - started
			Do $$$AssertStatusNotOK(sc, address_": the step stops")
			Do $$$AssertEquals(detail, $List(case, 2), address_": with the sentence")
			Do $$$AssertTrue((took >= ($List(case, 3) - 1)) && (took < 35), address_": after its three tries, in under 35 s (it took "_$FNumber(took, "", 1)_" s)")
		}
		Do ..Put("CONTRAST_WEATHER_REPLAY_URL", "http://weather/fixture.json")
		Do ..Put("CONTRAST_WEATHER_SOURCE", "fixture")
		Do $$$AssertEquals(##class(Contrast.Stage.ProductLoop).ReplayNotRead("the replay feed at http://weather/fixture.json did not answer", "connection"), "the replay feed at http://weather/fixture.json did not answer: check that the weather container runs (docker compose ps)", "the weather container's own address that did not answer: the container is not running")
		Do $$$AssertEquals(##class(Contrast.Stage.ProductLoop).ReplayNotRead("the replay feed at http://weather/fixture.json did not answer within 5 seconds", "timeout"), "the replay feed at http://weather/fixture.json did not answer within 5 seconds: check that the weather container runs (docker compose ps)", "nor when it did not answer in time")
		Do $$$AssertEquals(..Digest(), digest, "nothing was written")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Restore(saved)
	Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "a pass from the feed again")
	Kill ^Contrast.Weather("fetchFailed")
}

/// After the start the weather item is called every 60 s and makes a pass only when one is due: when the last read
/// failed, or when the last pass is ten minutes old; so a feed put right is read within a minute, and a working feed
/// is read every ten minutes.
Method TestPassDue()
{
	If '..InTestMode() Quit
	Do ##class(Contrast.Stage.ProductLoop).ItemTable(.items)
	Set interval = ""
	For n = 1:1:$Get(items) {
		If $List(items(n), 1) = "Contrast.BS.WeatherService" Set interval = $List($List($List(items(n), 5), 1), 3)
	}
	Do $$$AssertEquals(interval, 60, "the item is called every 60 s")
	Do $$$AssertEquals($Parameter("Contrast.BS.WeatherService", "EVERYSECONDS"), 600, "and passes every ten minutes while reads work")
	Set reported = $Get(^Contrast.Weather("reportedAt")), failed = $Get(^Contrast.Weather("fetchFailed")), hadFailed = $Data(^Contrast.Weather("fetchFailed"))
	Try {
		Kill ^Contrast.Weather("fetchFailed")
		Set ^Contrast.Weather("reportedAt") = ##class(Contrast.Weather.Readings).Now()
		Do $$$AssertNotTrue(##class(Contrast.BS.WeatherService).Due(), "a pass just made: none due")
		Set ^Contrast.Weather("reportedAt") = ..MinutesAgo(9)
		Do $$$AssertNotTrue(##class(Contrast.BS.WeatherService).Due(), "nine minutes ago: none due")
		Set ^Contrast.Weather("reportedAt") = ..MinutesAgo(10)
		Do $$$AssertTrue(##class(Contrast.BS.WeatherService).Due(), "ten minutes ago: due")
		Set ^Contrast.Weather("reportedAt") = ##class(Contrast.Weather.Readings).Now()
		Set ^Contrast.Weather("fetchFailed") = $ListBuild(##class(Contrast.Weather.Readings).Now(), "a failed read planted by the test", "fixture", "connection")
		Do $$$AssertTrue(##class(Contrast.BS.WeatherService).Due(), "a pass just made whose read failed: due")
		Kill ^Contrast.Weather("reportedAt"), ^Contrast.Weather("fetchFailed")
		Do $$$AssertTrue(##class(Contrast.BS.WeatherService).Due(), "no pass yet: due")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Set ^Contrast.Weather("reportedAt") = reported
	If hadFailed { Set ^Contrast.Weather("fetchFailed") = failed } Else { Kill ^Contrast.Weather("fetchFailed") }
}

/// The recording is checked against its checksum file by the same SHA-256 code as the contest's data: the package's
/// copy matches; a copy with one reading changed, or a folder with no checksum file, does not, each with its sentence;
/// a recording read from the feed is compared the same way, and one with a reading changed fails the read as
/// <code>content</code>. The start's sentences name the file and say to put it back. Then the places that call the
/// check: a pass that reads a feed serving the repository's bytes keeps them, and one whose feed serves them with one
/// reading changed fails as <code>content</code> and writes nothing; step (g) and the stage's own check, pointed at a
/// copy with one reading changed and at a folder with no checksum file, each stop with the sentence before any read,
/// and the stage's check passes on the package's own copy.
Method TestRecordingChecksum()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Do $$$AssertTrue(##class(Contrast.Weather.Fixture).Unchanged(.why), "the package's copy matches data/weather/SHA256SUMS ("_why_")")
	Set folder = ##class(%File).NormalizeDirectory(##class(%File).GetDirectory(##class(%File).TempFilename("json"))_"contrast-sums-"_$Job)
	Do ##class(%File).CreateDirectoryChain(folder)
	Try {
		Set source = ##class(%Stream.FileBinary).%New()
		$$$ThrowOnError(source.LinkToFile(##class(Contrast.Weather.Fixture).Path()))
		Set text = source.Read(10000000)
		Set changed = $Replace(text, """relativeHumidityPct"": 71", """relativeHumidityPct"": 72", 1, 1)
		Do $$$AssertTrue(changed '= text, "setup: one reading is changed in a copy")
		Set copy = ##class(%Stream.FileBinary).%New()
		$$$ThrowOnError(copy.LinkToFile(folder_"fixture.json"))
		Do copy.Write(changed)
		$$$ThrowOnError(copy.%Save())
		Kill copy
		Set sums = ##class(Contrast.Weather.Fixture).Folder()_"SHA256SUMS"
		Do $$$AssertNotTrue(##class(Contrast.Weather.Fixture).Unchanged(.why, folder, sums), "the changed copy does not match")
		Do $$$AssertEquals(why, "data/weather/fixture.json does not match data/weather/SHA256SUMS", "with its sentence")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Fixture).Unchanged(.why, folder), "a folder with no checksum file does not match")
		Do $$$AssertEquals(why, "data/weather/SHA256SUMS is missing", "with its sentence")
		Do $$$AssertTrue(##class(Contrast.Weather.Fixture).BodyUnchanged(text, .why), "the recording as served matches ("_why_")")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Fixture).BodyUnchanged(changed, .why), "a recording read with one reading changed does not")
		Do $$$AssertEquals(why, "it does not match data/weather/SHA256SUMS", "with its words")
		Do $$$AssertEquals(##class(Contrast.Stage.ProductLoop).RecordingChanged("data/weather/fixture.json does not match data/weather/SHA256SUMS"), "data/weather/fixture.json does not match data/weather/SHA256SUMS: put it back as the repository has it, then run docker compose build", "the start's sentence names the file and says to put it back")
		Set message = "the replay feed at http://weather/fixture.json answered a recording, but it does not match data/weather/SHA256SUMS"
		Do $$$AssertEquals(##class(Contrast.Stage.ProductLoop).ReplayNotRead(message, "content"), message_": put data/weather/fixture.json back as the repository has it, then run docker compose build", "a recording read that does not match: put back and build")
		// A pass reads the feed over HTTP and compares what it read: a server on the loopback serves the recording as the
		// repository has it, then with the reading changed.
		Set served = folder_"served/"
		Do ##class(%File).CreateDirectoryChain(served)
		For case = "same", "changed" {
			Set out = ##class(%Stream.FileBinary).%New()
			$$$ThrowOnError(out.LinkToFile(served_"fixture.json"))
			Do out.Write($Select(case = "same": text, 1: changed))
			$$$ThrowOnError(out.%Save())
			Kill out
			If '$$$AssertTrue(..Server(served, "feed-"_case, .port), case_": the feed is up: "_$Get(^IRIS.Temp.ContrastTestTls("feed-"_case, "error"))) Continue
			Set address = "http://127.0.0.1:"_port_"/fixture.json"
			Do ..Put("CONTRAST_WEATHER_REPLAY_URL", address)
			Set kept = $Get(^Contrast.Weather("replay")), digest = ..Digest()
			Set sc = ##class(Contrast.Weather.Service).Pass(5, "", .detail)
			Do ..Listened("feed-"_case, .seen)
			Do $$$AssertEquals(seen("requests"), 1, case_": the pass read the feed once")
			If '$$$AssertStatusOK(sc, case_": the pass is made") Continue
			If case = "same" {
				Do $$$AssertEquals(detail.%GetTypeOf("fetch"), "unassigned", "the repository's bytes: the read did not fail")
				Do $$$AssertTrue(##class(Contrast.Weather.Fixture).Kept(, .from) && (from = address), "and the recording is kept as read from that feed")
			} Else {
				Do $$$AssertEquals(detail.fetch_" | "_detail.kind_" | "_detail.message, "failed | content | the replay feed at "_address_" answered a recording, but it does not match data/weather/SHA256SUMS", "one reading changed: the read fails as content, naming the feed and the checksum file")
				Do $$$AssertEquals(..Digest(), digest, "no reading, episode or audit was written")
				Do $$$AssertEquals($Get(^Contrast.Weather("replay")), kept, "the recording kept before is unchanged")
			}
		}
		Do ..Restore(saved)
		// The start's checks read the package's folder, here pointed for this process at the changed copy beside the
		// repository's checksum file, then at the recording as the repository has it with no checksum file.
		Do $$$AssertTrue(##class(%File).CopyFile(sums, folder_"SHA256SUMS"), "setup: the checksum file is copied beside the changed copy")
		Set reported = $Get(^Contrast.Weather("reportedAt")), digest = ..Digest()
		For case = "changed", "missing" {
			If case = "missing" {
				Do ##class(%File).Delete(folder_"SHA256SUMS")
				Set out = ##class(%Stream.FileBinary).%New()
				$$$ThrowOnError(out.LinkToFile(folder_"fixture.json"))
				Do out.Write(text)
				$$$ThrowOnError(out.%Save())
				Kill out
			}
			Set want = ##class(Contrast.Stage.ProductLoop).RecordingChanged($Select(case = "changed": "data/weather/fixture.json does not match data/weather/SHA256SUMS", 1: "data/weather/SHA256SUMS is missing"))
			Set ^||Contrast.WeatherFolder = folder
			Set step = ##class(Contrast.Stage.ProductLoop).StepWeather(.stepDetail)
			Set verify = ##class(Contrast.Stage.ProductLoop).VerifyWeather(.verifyDetail)
			Kill ^||Contrast.WeatherFolder
			Do $$$AssertStatusNotOK(step, case_": step (g) stops")
			Do $$$AssertEquals(stepDetail, want, case_": with the sentence")
			Do $$$AssertStatusNotOK(verify, case_": the stage's own check fails")
			Do $$$AssertEquals(verifyDetail, want, case_": with the same sentence")
		}
		Do $$$AssertEquals($Get(^Contrast.Weather("reportedAt")), reported, "neither made a pass")
		Do $$$AssertEquals(..Digest(), digest, "nor wrote anything")
		Do $$$AssertStatusOK(##class(Contrast.Stage.ProductLoop).VerifyWeather(.verifyDetail), "with the package's own copy the stage's check passes ("_verifyDetail_")")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Kill ^||Contrast.WeatherFolder
	Do ..Restore(saved)
	Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "a pass from the feed again")
	Kill ^Contrast.Weather("fetchFailed"), ^IRIS.Temp.ContrastTestTls
	Do $$$AssertTrue(##class(%File).RemoveDirectoryTree(folder), "the copy is removed")
}

/// What is read is checked before anything is stored: a recording with no readings, an hour twice, a half hour, a
/// humidity of 101 or of 80.5, a reading with no hour, or with no provider or window, is refused; the package's own
/// recording passes.
Method TestReplayBadValues()
{
	If '..File(.file) Quit
	Do $$$AssertStatusOK(##class(Contrast.Weather.Fixture).Validate(file), "the package's recording passes")
	Set cases = $ListBuild("no readings", "an hour twice", "a half hour", "101 per cent", "a fraction", "no hour", "no provider", "no window", "not an object")
	Set p = 0
	While $ListNext(cases, p, case) {
		Set doc = ##class(%DynamicAbstractObject).%FromJSON(file.%ToJSON())
		If case = "no readings" Set doc.readings = []
		If case = "an hour twice" Do doc.readings.%Get(1).%Set("observedAt", doc.readings.%Get(0).observedAt)
		If case = "a half hour" Do doc.readings.%Get(3).%Set("observedAt", $Replace(doc.readings.%Get(3).observedAt, ":00:00", ":30:00"))
		If case = "101 per cent" Do doc.readings.%Get(5).%Set("relativeHumidityPct", 101, "number")
		If case = "a fraction" Do doc.readings.%Get(5).%Set("relativeHumidityPct", 80.5, "number")
		If case = "no hour" Do doc.readings.%Get(7).%Remove("observedAt")
		If case = "no provider" Do doc.%Remove("provider")
		If case = "no window" Do doc.%Remove("shownAsUtc")
		If case = "not an object" Set doc = [1, 2]
		Do $$$AssertStatusNotOK(##class(Contrast.Weather.Fixture).Validate(doc), case_": refused")
	}
}

/// The test hook, the stub's control and its clean-up with test mode 0: each is refused as <code>not_found</code>
/// with the hooks' message, and nothing is read or written.
Method TestRunRefused()
{
	Set saved = ..Save()
	Try {
		Do ..Put("CONTRAST_TEST_MODE", "0")
		Set digest = ..Digest(), reported = $Get(^Contrast.Weather("reportedAt"))
		Do ..AssertRefused(##class(Contrast.BS.WeatherService).TestRun(), "TestRun")
		Do ..AssertRefused(##class(Contrast.Weather.Stub).Set("dry", 0), "Stub.Set")
		Do ..AssertRefused(##class(Contrast.Weather.Stub).Clear(), "Stub.Clear")
		Do $$$AssertEquals(##class(Contrast.Weather.Stub).Kind(), "", "the stub reads as not set")
		Do $$$AssertEquals(..Digest(), digest, "nothing was written")
		Do $$$AssertEquals($Get(^Contrast.Weather("reportedAt")), reported, "no pass was made")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Restore(saved)
	Do $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "test mode is 1 again")
}

/// The status of the replay, for the base workspace and for a visitor's: every figure from the fixture file and the
/// dataset, the window's 48 readings in order, the episode with the hour of its peak, the file's <code>expected</code>
/// block and window, the label, the place and the source's facts; the humidity decision as the base workspace's rows
/// hold it. The header's field is the same answer once the service has reported. The <code>expected</code> block is the
/// package's copy's even when the recording kept from the feed gives another.
Method TestStatusFixture()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass runs")
	If '$$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") Quit
	Set want = file.expected.exposureEpisodes.%Get(0), last = file.readings.%Get(file.readings.%Size() - 1)
	Do $$$AssertEquals(s.source, "fixture", "source")
	Do $$$AssertEquals(s.freshness, "replay", "freshness")
	Do $$$AssertEquals(s.threshold, file.expected.with."CONTRAST_HUMIDITY_THRESHOLD_PCT", "threshold")
	Do $$$AssertEquals(s.minHours, file.expected.with."CONTRAST_HUMIDITY_MIN_HOURS", "minHours")
	Do $$$AssertEquals(s.label, "replay_labelled_fixture", "label")
	Do $$$AssertEquals(s.latestReading.observedAt, last.observedAt, "the latest reading is the file's last")
	Do $$$AssertEquals(s.latestReading.relativeHumidity, last.relativeHumidityPct, "its humidity")
	Do $$$AssertEquals(s.readings.%Size(), file.readings.%Size(), "the window holds the file's readings")
	Set same = 1
	For i = 0:1:file.readings.%Size() - 1 {
		Set a = s.readings.%Get(i), b = file.readings.%Get(i)
		If '$IsObject(a) || (a.observedAt '= b.observedAt) || (a.relativeHumidity '= b.relativeHumidityPct) Set same = 0
	}
	Do $$$AssertTrue(same, "the window's readings are the file's, oldest first")
	Do $$$AssertEquals(s.episode.exposureEpisodeId, want.id, "episode id")
	Do $$$AssertEquals(s.episode.state, want.state, "episode state")
	Do $$$AssertEquals(s.episode.startedAt, want.firstHourAt, "episode start")
	Do $$$AssertEquals(s.episode.%GetTypeOf("endedAt"), "null", "episode end is null")
	Do $$$AssertEquals(s.episode.hours, want.hours, "episode hours")
	Do $$$AssertEquals(s.episode.peak, want.peakPct, "episode peak")
	// The instants of the file sort as text, so the first reading at the peak inside the spell is found in order.
	Set peakAt = ""
	For i = 0:1:file.readings.%Size() - 1 {
		Set r = file.readings.%Get(i)
		Continue:(r.observedAt']]want.firstHourAt)&&(r.observedAt'=want.firstHourAt)
		Continue:r.observedAt]]want.lastHourAt
		If (peakAt = "") && (r.relativeHumidityPct = want.peakPct) Set peakAt = r.observedAt
	}
	Do $$$AssertEquals(s.episode.peakAt, peakAt, "the peak's hour is the file's first reading at the peak")
	Do $$$AssertEquals(s.episodesInWindow, file.expected.exposureEpisodes.%Size(), "episodes in the window")
	Do $$$AssertEquals(s.expected.%ToJSON(), file.expected.%ToJSON(), "expected is the file's block, unchanged")
	Do $$$AssertEquals(s.fixtureWindow.recordedFirst, file.recordedWindowUtc.first, "recorded from")
	Do $$$AssertEquals(s.fixtureWindow.recordedLast, file.recordedWindowUtc.last, "recorded to")
	Do $$$AssertEquals(s.fixtureWindow.shownFirst, file.shownAsUtc.first, "shown from")
	Do $$$AssertEquals(s.fixtureWindow.shownLast, file.shownAsUtc.last, "shown to")
	Do $$$AssertEquals(s.sourceFacts.recordedBy, $Piece(file.provider, " ("), "recorded by")
	Do $$$AssertTrue(file.provider [ ("hourly "_s.sourceFacts.measure), "the measure is the file's: "_s.sourceFacts.measure)
	Do $$$AssertEquals(s.sourceFacts.modelled, 1, "modelled, since the file gives the grid cell")
	Do $$$AssertEquals(s.sourceFacts.fetchedOn, file.fetchedOn, "fetched on")
	Do $$$AssertEquals(s.sourceFacts.credit, file.credit, "the credit the recording's licence asks for")
	Do $$$AssertEquals(s.sourceFacts.readFrom, ##class(Contrast.Setup).Setting("CONTRAST_WEATHER_REPLAY_URL"), "read from the feed the setting names")
	Do $$$AssertTrue(##class(Contrast.Weather.Fixture).Kept(, , .readAt) && (s.sourceFacts.readAt = ##class(Contrast.Weather.Readings).Instant(readAt)), "at the pass that kept the recording ("_s.sourceFacts.readAt_")")
	Do $$$AssertEquals(s.%GetTypeOf("fetchFailure"), "null", "no failed read")
	Do ..AssertLocation(s.location)
	Do ..AssertDecision(s, "base", want.id)
	If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("v-0000000000000000-friday", .v), "the status is read for a visitor's workspace") {
		Do $$$AssertEquals(v.episode.exposureEpisodeId, want.id, "a visitor sees the same episode")
		Do ..AssertDecision(v, "v-0000000000000000-friday", want.id)
	}
	Do $$$AssertTrue($Get(^Contrast.Weather("reportedAt")) '= "", "the service has reported")
	Set h = ##class(Contrast.Weather.Status).Header("base")
	Do $$$AssertEquals($Select($IsObject(h): h.%ToJSON(), 1: ""), s.%ToJSON(), "the header's field is the status")
	// expected is read only from the package's own copy: a kept recording whose block differs does not change it.
	Set kept = $Get(^Contrast.Weather("replay")), lock = ##class(Contrast.Weather.Service).#LOCK
	Lock +@lock:##class(Contrast.Weather.Service).#WAITSECONDS
	If '$$$AssertTrue($Test, "the test holds the pass lock") Quit
	Try {
		Set other = ##class(%DynamicAbstractObject).%FromJSON(file.%ToJSON())
		Do other.expected.exposureEpisodes.%Get(0).%Set("hours", want.hours + 1, "number")
		Do other.expected.%Set("label", "kept, not the copy")
		Do ##class(Contrast.Weather.Fixture).Keep(other, $ListGet(kept, 2), $ListGet(kept, 3))
		Do $$$AssertTrue(##class(Contrast.Weather.Fixture).Kept(.k) && (k.expected.%ToJSON() '= file.expected.%ToJSON()), "setup: the kept recording's expected block differs from the copy's")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .t), "the status is read") {
			Do $$$AssertEquals(t.expected.%ToJSON(), file.expected.%ToJSON(), "expected is still the package's copy's block")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Set ^Contrast.Weather("replay") = kept
	Lock -@lock
}

/// A fresh live source, through the stub: a damp stub read 30 minutes ago opens a live episode of its last five
/// hours in one pass, with its audit, and the status shows only the live source: fresh, its own 48 rows, the
/// episode, the live service's facts, and no expected block, window or label of the fixture. A dry stub then shows
/// no episode. Afterwards the replay's episode is the newest again.
Method TestStatusLiveFresh()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Try {
		Do ..Put("CONTRAST_WEATHER_SOURCE", "live")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("damp", 30), "the stub is set: damp, 30 minutes old")
		Do $$$AssertEquals(##class(Contrast.Weather.Stub).Kind(), "damp", "the stub reads as set")
		Set digest = ..Digest("fixture"), newest = ##class(Contrast.Weather.Stub).NewestHour()
		Set id = ##class(Contrast.Weather.Episodes).Id("live", newest - 4), audits = ..Audits("exposure_opened", id)
		If $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "a pass runs") {
			Do $$$AssertEquals(detail.source, "live", "the pass read the live source")
			Do $$$AssertEquals(detail.added, 48, "it stored the stub's 48 readings")
			Do $$$AssertEquals(detail.opened.%Size(), 1, "it opened one episode")
		}
		Do $$$AssertEquals(detail.opened.%Get(0), id, "the episode begins five hours before the newest reading")
		Set row = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(id)
		If $$$AssertTrue($IsObject(row), "the live episode exists") {
			Do $$$AssertEquals(row.hours, 5, "5 hours")
			Do $$$AssertEquals(row.peakPct, 85, "peak 85")
			Do $$$AssertEquals(row.state, "active", "active")
			Do $$$AssertEquals(row.isNewest, 1, "the newest episode of the source in use")
		}
		Do $$$AssertEquals(..Value("SELECT isNewest FROM Contrast_Data.ExposureEpisode WHERE id = ?", file.expected.exposureEpisodes.%Get(0).id), 0, "the replay's episode is no longer the newest")
		Do $$$AssertEquals(..Audits("exposure_opened", id), audits + 1, "its exposure_opened audit")
		Do $$$AssertEquals(..Digest("fixture"), digest, "nothing of the fixture's rows changed")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.source, "live", "source")
			Do $$$AssertEquals(s.freshness, "fresh", "freshness")
			Do $$$AssertEquals(s.latestReading.observedAt, ##class(Contrast.Weather.Readings).Instant(##class(Contrast.Weather.Readings).Stamp(newest)), "the latest reading is the stub's newest")
			Do $$$AssertEquals(s.latestReading.relativeHumidity, 85, "its humidity")
			Do $$$AssertEquals(s.readings.%Size(), 48, "48 readings in the window")
			Do ..AssertLiveWindow(s.readings, newest)
			Do $$$AssertEquals(s.episode.exposureEpisodeId, id, "the episode shown is the live one")
			Do $$$AssertEquals(s.episode.hours, 5, "its hours")
			Do $$$AssertEquals(s.episode.peak, 85, "its peak")
			Do $$$AssertEquals(s.episode.peakAt, ##class(Contrast.Weather.Readings).Instant(##class(Contrast.Weather.Readings).Stamp(newest - 4)), "its peak's hour is its first")
			Do $$$AssertEquals(s.episodesInWindow, 1, "one episode in the window")
			Do $$$AssertEquals(s.%GetTypeOf("expected"), "null", "no expected block")
			Do $$$AssertEquals(s.%GetTypeOf("fixtureWindow"), "null", "no fixture window")
			Do $$$AssertEquals(s.%GetTypeOf("label"), "null", "no replay label")
			Do $$$AssertEquals(s.%GetTypeOf("humidityDecision"), "null", "no humidity decision for the live episode")
			Do $$$AssertEquals(s.sourceFacts.recordedBy, ##class(Contrast.Weather.Live).#PROVIDER, "recorded by the live service")
			Do $$$AssertEquals(s.sourceFacts.%GetTypeOf("fetchedOn"), "null", "no fetch day for live readings")
			Do $$$AssertEquals(s.sourceFacts.credit, ##class(Contrast.Weather.Live).#CREDIT, "the live service's credit")
			Do ..AssertLocation(s.location)
		}
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Clear(), "the stub's rows are cleared")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("dry", 30), "the stub is set: dry")
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass runs")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.freshness, "fresh", "a dry feed is fresh")
			Do $$$AssertEquals(s.latestReading.relativeHumidity, 60, "its latest humidity")
			Do $$$AssertEquals(s.%GetTypeOf("episode"), "null", "no episode")
			Do $$$AssertEquals(s.episodesInWindow, 0, "no episode in the window")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..PutBack(saved, file)
}

/// The limit of <code>CONTRAST_WEATHER_STALE_MINUTES</code>, on each side: a live reading a minute younger than it
/// is <code>fresh</code> and one a minute older is <code>stale</code>. Through the stub, a damp feed whose newest
/// reading is past the limit by under an hour shows as <code>stale</code>, with its own latest reading and episode, and
/// a feed read 90 minutes inside the limit then shows as <code>fresh</code>.
Method TestStatusLiveStale()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Try {
		Set limit = +##class(Contrast.Setup).Setting("CONTRAST_WEATHER_STALE_MINUTES")
		Do $$$AssertEquals(##class(Contrast.Weather.Status).Freshness("live", ..MinutesAgo(limit - 1)), "fresh", "a reading a minute inside the limit is fresh")
		Do $$$AssertEquals(##class(Contrast.Weather.Status).Freshness("live", ..MinutesAgo(limit + 1)), "stale", "a reading a minute past the limit is stale")
		Set age = limit + 1
		Do ..Put("CONTRAST_WEATHER_SOURCE", "live")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("damp", age), "the stub is set: damp, "_age_" minutes old")
		Set newest = ##class(Contrast.Weather.Stub).NewestHour()
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass runs")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.source, "live", "source")
			Do $$$AssertEquals(s.freshness, "stale", "freshness, past the limit by under an hour")
			Do $$$AssertEquals(s.latestReading.observedAt, ##class(Contrast.Weather.Readings).Instant(##class(Contrast.Weather.Readings).Stamp(newest)), "the latest reading is the stub's newest")
			Do $$$AssertEquals(s.episode.exposureEpisodeId, ##class(Contrast.Weather.Episodes).Id("live", newest - 4), "the live episode")
			Do $$$AssertEquals(s.episode.state, "active", "still active: no newer reading")
			Do ..AssertLiveWindow(s.readings, newest)
			Do $$$AssertEquals(s.%GetTypeOf("expected"), "null", "no expected block")
		}
		Set age = limit - 90
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("damp", age), "the stub is set: damp, "_age_" minutes old")
		Set newest = ##class(Contrast.Weather.Stub).NewestHour()
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass runs")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.freshness, "fresh", "freshness, 90 minutes inside the limit")
			Do $$$AssertEquals(s.latestReading.observedAt, ##class(Contrast.Weather.Readings).Instant(##class(Contrast.Weather.Readings).Stamp(newest)), "the latest reading is the newer feed's")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..PutBack(saved, file)
}

/// The failing stub: a pass is made and stores nothing, never falling back to the fixture, and the status shows no
/// readings and nothing of the fixture. So that a fallback cannot hide behind rows that already exist, the pass runs
/// with the fixture's rows taken out (under the pass lock, so no other pass sees that) and they are put back as they
/// were. The stub refuses another kind, a negative age and a time that is not a time stamp.
Method TestStatusLiveFails()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save(), lock = ##class(Contrast.Weather.Service).#LOCK, held = 0, kept = 0
	Try {
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(##class(Contrast.Weather.Stub).Set("wet", 0)), "bad_request", "another kind is refused")
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(##class(Contrast.Weather.Stub).Set("dry", -1)), "bad_request", "a negative age is refused")
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(##class(Contrast.Weather.Stub).Set("dry", 0, "yesterday")), "bad_request", "a time that is not a time stamp is refused")
		Do ..Put("CONTRAST_WEATHER_SOURCE", "live")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("fail", 0), "the stub is set: fail")
		Set digest = ..Digest()
		Set wait = ##class(Contrast.Weather.Service).#WAITSECONDS
		Lock +@lock:wait
		Set got = $Test
		If '$$$AssertTrue(got, "the test holds the pass lock") Quit
		Set held = 1
		Do ..KeepFixtureRows(.rows)
		Set kept = 1
		Do $$$AssertEquals(rows, file.readings.%Size(), "the fixture's rows are taken out for the pass")
		Set failure = ""
		If $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "the pass is made") {
			Set failure = detail.message
			Do $$$AssertEquals(detail.source, "live", "the pass read the live source")
			Do $$$AssertEquals(detail.fetch, "failed", "it says the fetch failed")
			Do $$$AssertEquals(detail.added, 0, "it stored nothing")
			Do $$$AssertEquals(detail.opened.%Size() + detail.ended.%Size(), 0, "it opened and ended no episode")
		}
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.WeatherObservation WHERE source = 'fixture'"), 0, "no fixture reading was read in its place")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.WeatherObservation WHERE source = 'live'"), 0, "no live reading is stored")
		Do ..PutFixtureRows(.rows)
		Set kept = 0
		Lock -@lock
		Set held = 0
		Do $$$AssertEquals(..Digest(), digest, "no reading, episode or audit was written, and the fixture's rows are back as they were")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.source, "live", "source")
			Do $$$AssertEquals(s.freshness, "none", "freshness: no readings")
			Do $$$AssertEquals(s.%GetTypeOf("latestReading"), "null", "no latest reading")
			Do $$$AssertEquals(s.readings.%Size(), 0, "no readings")
			Do $$$AssertEquals(s.%GetTypeOf("episode"), "null", "no episode")
			Do $$$AssertEquals(s.episodesInWindow, 0, "no episode in the window")
			Do $$$AssertEquals(s.%GetTypeOf("humidityIssue"), "null", "no humidity issue")
			Do $$$AssertEquals(s.%GetTypeOf("humidityDecision"), "null", "no humidity decision")
			Do $$$AssertEquals(s.%GetTypeOf("expected"), "null", "no expected block")
			Do $$$AssertEquals(s.%GetTypeOf("fixtureWindow"), "null", "no fixture window")
			Do $$$AssertEquals(s.%GetTypeOf("label"), "null", "no replay label")
			Do $$$AssertEquals(s.sourceFacts.recordedBy, ##class(Contrast.Weather.Live).#PROVIDER, "the source named is the live service")
			Do $$$AssertEquals(s.sourceFacts.%GetTypeOf("readFrom")_" "_s.sourceFacts.%GetTypeOf("readAt"), "null null", "nothing was read, so no address or time")
			Do $$$AssertEquals(s.fetchFailure.message_" | "_s.fetchFailure.kind, failure_" | connection", "the failure with its kind")
		}
		Do $$$AssertTrue(failure '= "", "setup: the failed fetch has a message")
		Do $$$AssertEquals(##class(Contrast.Weather.Status).FetchFailure(.at), failure, "the status keeps the failed fetch's message")
		Do $$$AssertTrue(at '= "", "with the time of its pass ("_at_")")
		Do ..Put("CONTRAST_WEATHER_SOURCE", "fixture")
		Do $$$AssertEquals(##class(Contrast.Weather.Status).FetchFailure(), "", "but gives none while the replay is in use")
		Do ..Put("CONTRAST_WEATHER_SOURCE", "live")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("dry", 0), "the stub is set: dry")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .ok), "a pass whose fetch works is made")
		Do $$$AssertEquals(##class(Contrast.Weather.Status).FetchFailure()_" "_$Data(^Contrast.Weather("fetchFailed")), " 0", "and the kept message is gone")
		Set ^Contrast.Weather("fetchFailed") = $ListBuild(##class(Contrast.Weather.Readings).Now(), "a failure kept from before")
		Do $$$AssertEquals(##class(Contrast.Weather.Status).Freshness("live", ##class(Contrast.Weather.Readings).Newest("live")), "fresh", "setup: the newest live reading is fresh")
		Do $$$AssertEquals(##class(Contrast.Weather.Status).FetchFailure(.at)_"|"_at, "|", "a kept failure is not given while the newest live reading is fresh")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Kill ^Contrast.Weather("fetchFailed")
	If kept Do ..PutFixtureRows(.rows)
	If held Lock -@lock
	Do ..PutBack(saved, file)
}

/// An episode through its states with the live stub: opened by a damp feed, extended by an hour more of it, then
/// ended by a dry hour, with <code>exposure_ended</code> audited once; an ended episode does not change again. The
/// three feeds count back from one time, so the test gives the same hours across a full hour.
Method TestEpisodeEnds()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Try {
		Do ..Put("CONTRAST_WEATHER_SOURCE", "live")
		Set now = ##class(Contrast.Weather.Readings).Now()
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("damp", 120, now), "damp, two hours old")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .d1), "the first pass runs")
		Set id = d1.opened.%Get(0)
		Set row = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(id)
		If '$$$AssertTrue($IsObject(row), "an episode opened: "_id) Quit
		Set hours = row.hours, firstAt = row.firstHourAt, audits = ..Audits("exposure_ended", id)
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("damp", 60, now), "damp, one hour old")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .d2), "the second pass runs")
		Do $$$AssertEquals(d2.opened.%Size(), 0, "no new episode")
		Do row.%Reload()
		Do $$$AssertEquals(row.hours, hours + 1, "one hour more")
		Do $$$AssertEquals(row.firstHourAt, firstAt, "the same first hour")
		Do $$$AssertEquals(row.state, "active", "still active")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("dry", 0, now), "dry, now")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .d3), "the third pass runs")
		Do $$$AssertEquals(d3.ended.%Size(), 1, "one episode ended")
		Do $$$AssertEquals(d3.ended.%Get(0), id, "the same episode")
		Do row.%Reload()
		Do $$$AssertEquals(row.state, "ended", "ended")
		Do $$$AssertTrue(row.endedAt '= "", "its end is recorded")
		Do $$$AssertEquals(row.hours, hours + 1, "its hours are kept")
		Do $$$AssertEquals(..Audits("exposure_ended", id), audits + 1, "one exposure_ended audit")
		Set digest = ..Digest()
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .d4), "a fourth pass runs")
		Do $$$AssertEquals(..Digest(), digest, "it wrote nothing")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.episode.state, "ended", "the status shows it ended")
			Do $$$AssertTrue(s.episode.endedAt '= "", "with its end")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..PutBack(saved, file)
}

/// A missing hour ends a damp spell: a feed with two damp runs of the minimum length and one hour not answered between
/// them gives two episodes in one pass, the older one ended at once with both its audits and the newer one active and
/// the newest, never one long spell across the gap.
Method TestEpisodeGap()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Try {
		Set run = +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_MIN_HOURS")
		Do ..Put("CONTRAST_WEATHER_SOURCE", "live")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("gap", 30), "the stub is set: two damp runs with a missing hour")
		Set newest = ##class(Contrast.Weather.Stub).NewestHour()
		Set older = ##class(Contrast.Weather.Episodes).Id("live", newest - (2 * run)), newer = ##class(Contrast.Weather.Episodes).Id("live", newest - run + 1)
		Set openedOlder = ..Audits("exposure_opened", older), endedOlder = ..Audits("exposure_ended", older)
		Set openedNewer = ..Audits("exposure_opened", newer), endedNewer = ..Audits("exposure_ended", newer)
		If $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "a pass runs") {
			Do $$$AssertEquals(detail.added, ##class(Contrast.Weather.Stub).#HOURS - 1, "it stored every hour the stub answered, one fewer than a full feed")
			Set both = [], first = []
			Do both.%Push(older), both.%Push(newer), first.%Push(older)
			Do $$$AssertEquals(detail.opened.%ToJSON(), both.%ToJSON(), "it opened two episodes, oldest first")
			Do $$$AssertEquals(detail.ended.%ToJSON(), first.%ToJSON(), "and ended the older one")
		}
		Do $$$AssertEquals(##class(Contrast.Weather.Readings).At("live", ##class(Contrast.Weather.Readings).Stamp(newest - run)), "", "the hour between the runs has no reading")
		Set row = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(older)
		If $$$AssertTrue($IsObject(row), "the older episode exists") {
			Do $$$AssertEquals(row.state, "ended", "it ended at the missing hour")
			Do $$$AssertTrue(row.endedAt '= "", "its end is recorded")
			Do $$$AssertEquals(row.hours, run, "its hours stop before the gap")
			Do $$$AssertEquals(##class(Contrast.Weather.Readings).Hour(row.lastHourAt), newest - run - 1, "its last hour is the one before the gap")
			Do $$$AssertEquals(row.isNewest, 0, "it is not the newest")
		}
		Set row = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(newer)
		If $$$AssertTrue($IsObject(row), "the newer episode exists") {
			Do $$$AssertEquals(row.state, "active", "it is active")
			Do $$$AssertEquals(row.hours, run, "its hours start after the gap")
			Do $$$AssertEquals(row.isNewest, 1, "it is the newest")
		}
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.ExposureEpisode WHERE source = 'live'"), 2, "two live episodes, not one across the gap")
		Do $$$AssertEquals(..Audits("exposure_opened", older), openedOlder + 1, "the older one's exposure_opened")
		Do $$$AssertEquals(..Audits("exposure_ended", older), endedOlder + 1, "the older one's exposure_ended")
		Do $$$AssertEquals(..Audits("exposure_opened", newer), openedNewer + 1, "the newer one's exposure_opened")
		Do $$$AssertEquals(..Audits("exposure_ended", newer), endedNewer, "no exposure_ended for the newer one")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.episode.exposureEpisodeId, newer, "the status shows the newer episode")
			Do $$$AssertEquals(s.episodesInWindow, 2, "two episodes in the window")
		}
		// The missing hour arrives late and damp: the two runs become one that begins at the older, ended episode, so
		// the newer one no longer begins a run and ends in the next pass.
		Set gapAt = ##class(Contrast.Weather.Readings).Stamp(newest - run)
		Do $$$AssertStatusOK(##class(Contrast.Weather.Readings).Store("live", [{"observedAt": (gapAt), "relativeHumidityPct": 85}], ##class(Contrast.Weather.Readings).Now(), .added), "the missing hour is stored late")
		If $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "a pass runs after the late hour") {
			Set last = []
			Do last.%Push(newer)
			Do $$$AssertEquals(detail.ended.%ToJSON(), last.%ToJSON(), "it ended the newer episode")
		}
		Set row = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(newer)
		If $$$AssertTrue($IsObject(row), "the newer episode still exists") {
			Do $$$AssertEquals(row.state, "ended", "it is ended, not left active for good")
			Do $$$AssertTrue(row.endedAt '= "", "its end is recorded")
			Do $$$AssertEquals(row.hours, run, "its hours are kept")
		}
		Do $$$AssertEquals(..Audits("exposure_ended", newer), endedNewer + 1, "the newer one's exposure_ended")
		Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.ExposureEpisode WHERE id = ?", older), "ended", "the older one stays ended")
		&sql(DELETE FROM Contrast_Data.WeatherObservation WHERE source = 'live' AND observedAt = :gapAt)
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..PutBack(saved, file)
}

/// A damp spell keeps the rule it began under. A pass at the file's threshold, one at a threshold one higher, and one
/// back at the file's: the replay's episode is never reshaped or ended by the other threshold's runs, the newest
/// episode is chosen among those of the threshold in force, and back at the file's threshold the episode, the status
/// and the comparison with the file are as they were.
Method TestSettingChanged()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Set threshold = file.expected.with."CONTRAST_HUMIDITY_THRESHOLD_PCT", higher = threshold + 1
	Try {
		Set want = file.expected.exposureEpisodes.%Get(0), id = want.id
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass at the file's threshold")
		Set before = ..EpisodeRow(id)
		Do $$$AssertEquals($List(before, 3)_" "_$List(before, 5), want.hours_" "_want.state, "the replay's episode as the file expects")
		Do ..Put("CONTRAST_HUMIDITY_THRESHOLD_PCT", higher)
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass at a threshold one higher")
		Do $$$AssertEquals(..EpisodeRow(id), before, "the episode opened at the file's threshold is untouched")
		Set other = ##class(Contrast.Weather.Episodes).Newest("fixture")
		Do $$$AssertTrue((other '= "") && (other '= id), "the newest episode is another one: "_other)
		Do $$$AssertEquals(..Value("SELECT thresholdPct FROM Contrast_Data.ExposureEpisode WHERE id = ?", other), higher, "opened under the threshold in force")
		Do $$$AssertEquals(..Value("SELECT isNewest FROM Contrast_Data.ExposureEpisode WHERE id = ?", other), 1, "and marked the newest")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.episode.exposureEpisodeId, other, "the status shows the episode of the threshold in force")
		}
		Do ..Put("CONTRAST_HUMIDITY_THRESHOLD_PCT", threshold)
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass back at the file's threshold")
		Do $$$AssertEquals(..EpisodeRow(id), before, "the replay's episode is as it was")
		Do $$$AssertEquals(##class(Contrast.Weather.Episodes).Newest("fixture"), id, "it is the newest again")
		Do $$$AssertEquals(..Value("SELECT isNewest FROM Contrast_Data.ExposureEpisode WHERE id = ?", id), 1, "and marked so")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.episode.exposureEpisodeId_" "_s.episode.hours_" "_s.episode.state, id_" "_want.hours_" "_want.state, "the status shows the replay's spell")
			Do $$$AssertEquals(s.episodesInWindow, 1, "one episode in the window")
		}
		Set matched = ##class(Contrast.Weather.Fixture).Match(.field, .checked)
		Do $$$AssertEquals(checked, 1, "compared with the file")
		Do $$$AssertTrue($Extract(field, 1, 16) '= "exposureEpisodes", "the file's episodes match: "_matched_" "_field)
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	&sql(DELETE FROM Contrast_Data.ExposureEpisode WHERE source = 'fixture' AND thresholdPct = :higher)
	Do $$$AssertTrue(SQLCODE >= 0, "the higher threshold's episodes are removed")
	Do ..Restore(saved)
}

/// The live source never reaches the service from a test: in test mode without the stub the fetch is refused and
/// stores nothing. A connection is used only through a client SSL configuration that is enabled, verifies the server's
/// certificate and has a certificate file that can be read; the install's own one passes.
Method TestLiveGuards()
{
	If '..InTestMode() Quit
	Do $$$AssertEquals(##class(Contrast.Weather.Stub).Kind(), "", "the stub is not set")
	Set sc = ##class(Contrast.Weather.Live).Fetch(.readings, .message)
	Do $$$AssertStatusNotOK(sc, "in test mode without the stub the fetch is refused")
	Do $$$AssertEquals(message, "in test mode the live source answers only through the stub", "with its reason")
	Do $$$AssertEquals(readings.%Size(), 0, "and no reading")
	Do $$$AssertNotTrue(##class(Contrast.Weather.Live).Tls("ContrastNoSuchConfig", .why), "a configuration that does not exist is refused")
	Do $$$AssertEquals(why, "the SSL configuration ContrastNoSuchConfig does not exist", "with its reason")
	Set ours = ##class(Contrast.Weather.Live).#SSLCONFIG
	Do $$$AssertTrue(##class(Contrast.Weather.Live).Tls(ours, .why), "the install's configuration "_ours_" passes: "_why)
	// A configuration is made only with a certificate file that holds certificates, so the two files that later go
	// missing or empty start as copies of the system's bundle.
	Set bundle = "/etc/ssl/certs/ca-certificates.crt", gone = ##class(%File).TempFilename("pem"), emptied = ##class(%File).TempFilename("pem")
	Do $$$AssertTrue(##class(%File).CopyFile(bundle, gone) && ##class(%File).CopyFile(bundle, emptied), "two copies of the bundle")
	// name, verifies, enabled, certificate file, what happens to the file once the configuration is made, the reason a
	// refusal gives ("" when the configuration passes)
	Set cases = $ListBuild(
		$ListBuild("ContrastTestNoVerify", 0, 1, "", "", "does not verify the server's certificate"),
		$ListBuild("ContrastTestDisabled", 1, 0, bundle, "", "is not enabled"),
		$ListBuild("ContrastTestFileGone", 1, 1, gone, "delete", "cannot be read"),
		$ListBuild("ContrastTestFileEmpty", 1, 1, emptied, "empty", "cannot be read"),
		$ListBuild("ContrastTestVerify", 1, 1, bundle, "", ""))
	Set p = 0
	While $ListNext(cases, p, case) {
		Set name = $List(case, 1), file = $List(case, 4), after = $List(case, 5), want = $List(case, 6)
		If '$$$AssertStatusOK(..MakeSsl(name, $List(case, 2), $List(case, 3), file), "configuration "_name_" is made") Continue
		If after = "delete" Do $$$AssertTrue(##class(%File).Delete(file), "its certificate file is removed")
		If after = "empty" {
			Set handle = ##class(%File).%New(file)
			Do $$$AssertStatusOK(handle.Open("WN"), "its certificate file is emptied")
			Do handle.Close()
			Kill handle
		}
		Set ok = ##class(Contrast.Weather.Live).Tls(name, .why)
		If want = "" {
			Do $$$AssertTrue(ok, name_" is used: "_why)
		} Else {
			Do $$$AssertNotTrue(ok, name_" is refused")
			Do $$$AssertTrue($Extract(why, * - $Length(want) + 1, *) = want, name_"'s reason: "_why)
			Do $$$AssertTrue(why [ name, "the reason names the configuration")
		}
	}
	Set p = 0
	While $ListNext(cases, p, case) {
		Do $$$AssertStatusOK(..DropSsl($List(case, 1)), "configuration "_$List(case, 1)_" is removed")
	}
	Do ##class(%File).Delete(emptied)
}

/// A request whose secure connection is refused is the weather service's own refusal, in plain words naming the
/// server: an untrusted certificate or a failed handshake (6085), a certificate that does not name the server (6156),
/// no configuration (6159). Any other error is not a refusal.
Method TestRefusal()
{
	Set config = ##class(Contrast.Weather.Live).#SSLCONFIG, server = "api.open-meteo.com"
	Set why = ##class(Contrast.Weather.Live).Refusal($SYSTEM.Status.Error(6085, config, "SSL_connect() certificate verify failed"), config, server)
	Do $$$AssertEquals(why, "the secure connection to api.open-meteo.com did not verify with Contrast.Client.SSL (its certificate is not trusted, or the handshake failed)", "6085")
	Set why = ##class(Contrast.Weather.Live).Refusal($SYSTEM.Status.Error(6156, server, "elsewhere.example"), config, server)
	Do $$$AssertEquals(why, "the certificate of api.open-meteo.com does not name it", "6156")
	Set why = ##class(Contrast.Weather.Live).Refusal($SYSTEM.Status.Error(6159), config, server)
	Do $$$AssertEquals(why, "no SSL configuration was given for api.open-meteo.com", "6159")
	Set why = ##class(Contrast.Weather.Live).Refusal($$$ERROR($$$GeneralError, "timed out"), config, server)
	Do $$$AssertEquals(why, "", "another error is not a refusal")
}

/// Each refusal on a real secure connection, made by the live source's own request against a listener on this
/// instance's loopback whose certificate a test authority issued for <code>localhost</code>. With the install's
/// configuration that certificate is not trusted; with a configuration that trusts the authority, the address
/// <code>127.0.0.1</code> is not a name the certificate gives. Each is the weather service's refusal after exactly one
/// connection, and no request reaches the listener: an untrusted certificate ends the handshake before anything is
/// sent, and a wrong name is found when the request's first word (<code>GET</code>) flushes the handshake, before any
/// of the address, the query or the headers. Nothing falls back to a connection that is not verified. The same
/// configuration under the certificate's own name is answered, so the listener itself works. A configuration that is
/// refused opens no connection at all.
Method TestRefusedConnections()
{
	Set folder = ##class(%File).NormalizeDirectory(##class(%File).GetDirectory(##class(%File).TempFilename("pem"))_"contrast-tls-"_$Job)
	Set trusts = "ContrastTestTrustsListener", ours = ##class(Contrast.Weather.Live).#SSLCONFIG
	Set error = ..Certificates(folder)
	If $$$AssertEquals(error, "", "a test authority and a certificate for localhost are made") {
		If $$$AssertStatusOK(..MakeSsl(trusts, 1, 1, folder_"ca.crt"), "a configuration that trusts the test authority") {
			Set refused = "the weather service's connection was refused: "
			// name, host, configuration, the message ("" when answered), connections, whole requests that reached the
			// listener, what the secure connection carried (the start of it when answered)
			Set cases = $ListBuild(
				$ListBuild("untrusted", "localhost", ours, refused_"the secure connection to localhost did not verify with "_ours_" (its certificate is not trusted, or the handshake failed)", 1, 0, ""),
				$ListBuild("wrong-name", "127.0.0.1", trusts, refused_"the certificate of 127.0.0.1 does not name it", 1, 0, "GET "),
				$ListBuild("right-name", "localhost", trusts, "", 1, 1, "GET /v1/forecast?hourly=relative_humidity_2m HTTP/1.1"),
				$ListBuild("not-used", "localhost", "ContrastNoSuchConfig", "the weather service's connection would not be verified: the SSL configuration ContrastNoSuchConfig does not exist", 0, 0, ""))
			Set p = 0
			While $ListNext(cases, p, case) {
				Set name = $List(case, 1), want = $List(case, 4)
				If '$$$AssertTrue(..Listener(folder, name, .port), name_": the listener is up: "_$Get(^IRIS.Temp.ContrastTestTls(name, "error"))) Continue
				Set sc = ##class(Contrast.Weather.Live).Send("https://"_$List(case, 2)_":"_port_"/v1/forecast?hourly=relative_humidity_2m", $List(case, 3), .body, .message, .request)
				Do ..Listened(name, .seen)
				If want = "" {
					If $$$AssertStatusOK(sc, name_": answered") {
						Do $$$AssertStatusOK(##class(Contrast.Weather.Live).Parse(body, .readings), name_": its answer is read")
					}
				} Else {
					Do $$$AssertStatusNotOK(sc, name_": refused")
					Do $$$AssertEquals(message, want, name_": with its reason")
				}
				Do $$$AssertEquals(seen("accepts"), $List(case, 5), name_": connections the listener accepted")
				Do $$$AssertEquals(seen("requests"), $List(case, 6), name_": whole requests that reached it")
				Set carried = $List(case, 7), received = seen("received")
				If want = "" Set received = $Extract(received, 1, $Length(carried))
				Do $$$AssertEquals(received, carried, name_": what the connection carried")
				If name = "not-used" Do $$$AssertEquals(request, "", name_": no request was made")
				If name = "wrong-name" Do $$$AssertEquals(request.SSLCheckServerIdentity, 1, name_": the host name was checked")
			}
		}
	}
	If ##class(Contrast.Test.Client).Read(trusts) Do $$$AssertStatusOK(..DropSsl(trusts), "the configuration that trusts the test authority is removed")
	Kill ^IRIS.Temp.ContrastTestTls
	Do $$$AssertTrue(##class(%File).RemoveDirectoryTree(folder), "the test authority's files are removed")
}

/// Makes a test certificate authority and a certificate it issues for <code>localhost</code>, with their keys, in
/// <var>folder</var> (<code>ca.crt</code>, <code>server.crt</code>, <code>server.key</code>). "" when made, else
/// what failed.
ClassMethod Certificates(folder As %String) As %String [ Language = python ]
{
	import os, subprocess
	try:
		os.makedirs(folder, exist_ok=True)
		with open(os.path.join(folder, "names.ext"), "w") as out:
			out.write("subjectAltName=DNS:localhost\n")
		steps = [
			["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", "ca.key", "-out", "ca.crt", "-days", "1", "-subj", "/CN=Contrast test authority"],
			["req", "-newkey", "rsa:2048", "-nodes", "-keyout", "server.key", "-out", "server.csr", "-subj", "/CN=localhost"],
			["x509", "-req", "-in", "server.csr", "-CA", "ca.crt", "-CAkey", "ca.key", "-CAcreateserial", "-out", "server.crt", "-days", "1", "-extfile", "names.ext"]]
		for step in steps:
			done = subprocess.run(["openssl"] + step, cwd=folder, capture_output=True, text=True, timeout=60)
			if done.returncode != 0:
				return "openssl " + " ".join(step[:2]) + ": " + done.stderr.strip()[-300:]
	except Exception as error:
		return str(error)[:300]
	return ""
}

/// Starts the listener <var>name</var> in a job and waits until it listens; <var>port</var> is its port.
ClassMethod Listener(folder As %String, name As %String, Output port As %Integer) As %Boolean
{
	Kill ^IRIS.Temp.ContrastTestTls(name)
	Set port = ""
	Job ##class(Contrast.Test.Weather).Listen(folder, name)::10
	If '$Test Quit 0
	For i = 1:1:100 {
		Set port = $Get(^IRIS.Temp.ContrastTestTls(name, "port"))
		Quit:port'=""
		Quit:$Data(^IRIS.Temp.ContrastTestTls(name, "ended"))
		Hang 0.2
	}
	Quit port '= ""
}

/// Stops the listener <var>name</var> and waits for it to end: <var>seen</var> holds the connections it accepted, the
/// handshakes that completed, the whole requests that reached it and what the last secure connection carried.
ClassMethod Listened(name As %String, Output seen)
{
	Kill seen
	Set ^IRIS.Temp.ContrastTestTls(name, "stop") = 1
	For i = 1:1:100 {
		Quit:$Data(^IRIS.Temp.ContrastTestTls(name, "ended"))
		Hang 0.2
	}
	For count = "accepts", "handshakes", "requests" {
		Set seen(count) = $Get(^IRIS.Temp.ContrastTestTls(name, count), -1)
	}
	Set seen("received") = $Get(^IRIS.Temp.ContrastTestTls(name, "received"))
}

/// Runs in a job: a TLS listener on the loopback with the certificate in <var>folder</var>, on a port the system picks.
/// It accepts connections until it is told to stop (or a minute has passed), answers each whole request with an empty
/// hourly forecast, and keeps under <var>name</var> what it counted and the bytes the last secure connection carried.
ClassMethod Listen(folder As %String, name As %String) [ Language = python ]
{
	import os, socket, ssl, time, iris
	box = iris.gref("^IRIS.Temp.ContrastTestTls")
	seen = {"accepts": 0, "handshakes": 0, "requests": 0}
	try:
		context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
		context.load_cert_chain(os.path.join(folder, "server.crt"), os.path.join(folder, "server.key"))
		listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
		listener.bind(("127.0.0.1", 0))
		listener.listen(4)
		listener.settimeout(0.2)
		box.set([name, "port"], listener.getsockname()[1])
	except Exception as error:
		box.set([name, "error"], str(error)[:300])
		box.set([name, "ended"], 1)
		return
	ends = time.time() + 60
	while box.data([name, "stop"]) == 0 and time.time() < ends:
		try:
			connection, _ = listener.accept()
		except socket.timeout:
			continue
		seen["accepts"] += 1
		connection.settimeout(5)
		try:
			secure = context.wrap_socket(connection, server_side=True)
		except (ssl.SSLError, OSError):
			connection.close()
			continue
		seen["handshakes"] += 1
		data = b""
		try:
			while b"\r\n\r\n" not in data:
				chunk = secure.recv(4096)
				if not chunk:
					break
				data += chunk
		except (ssl.SSLError, OSError):
			pass
		box.set([name, "received"], data[:300].decode("latin-1"))
		if data.startswith(b"GET /") and b"\r\n\r\n" in data:
			seen["requests"] += 1
			body = b'{"hourly": {"time": [], "relative_humidity_2m": []}}'
			try:
				secure.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " + str(len(body)).encode() + b"\r\nConnection: close\r\n\r\n" + body)
			except (ssl.SSLError, OSError):
				pass
		try:
			secure.close()
		except OSError:
			pass
	listener.close()
	for count in seen:
		box.set([name, count], seen[count])
	box.set([name, "ended"], 1)
}

/// Starts the plain HTTP feed <var>name</var> in a job and waits until it listens; <var>port</var> is its port.
ClassMethod Server(folder As %String, name As %String, Output port As %Integer) As %Boolean
{
	Kill ^IRIS.Temp.ContrastTestTls(name)
	Set port = ""
	Job ##class(Contrast.Test.Weather).Serve(folder, name)::10
	If '$Test Quit 0
	For i = 1:1:100 {
		Set port = $Get(^IRIS.Temp.ContrastTestTls(name, "port"))
		Quit:port'=""
		Quit:$Data(^IRIS.Temp.ContrastTestTls(name, "ended"))
		Hang 0.2
	}
	Quit port '= ""
}

/// Runs in a job: a plain HTTP server on the loopback, on a port the system picks, that answers every whole GET with
/// the bytes of <code>fixture.json</code> in <var>folder</var>, until it is told to stop (or a minute has passed); it
/// keeps under <var>name</var> what it counted, as <method>Listen</method> does, for <method>Listened</method>.
ClassMethod Serve(folder As %String, name As %String) [ Language = python ]
{
	import os, socket, time, iris
	box = iris.gref("^IRIS.Temp.ContrastTestTls")
	seen = {"accepts": 0, "handshakes": 0, "requests": 0}
	try:
		with open(os.path.join(folder, "fixture.json"), "rb") as source:
			body = source.read()
		listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
		listener.bind(("127.0.0.1", 0))
		listener.listen(4)
		listener.settimeout(0.2)
		box.set([name, "port"], listener.getsockname()[1])
	except Exception as error:
		box.set([name, "error"], str(error)[:300])
		box.set([name, "ended"], 1)
		return
	ends = time.time() + 60
	while box.data([name, "stop"]) == 0 and time.time() < ends:
		try:
			connection, _ = listener.accept()
		except socket.timeout:
			continue
		seen["accepts"] += 1
		connection.settimeout(5)
		data = b""
		try:
			while b"\r\n\r\n" not in data:
				chunk = connection.recv(4096)
				if not chunk:
					break
				data += chunk
			if data.startswith(b"GET /") and b"\r\n\r\n" in data:
				seen["requests"] += 1
				connection.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " + str(len(body)).encode() + b"\r\nConnection: close\r\n\r\n" + body)
		except OSError:
			pass
		box.set([name, "received"], data[:300].decode("latin-1"))
		try:
			connection.close()
		except OSError:
			pass
	listener.close()
	for count in seen:
		box.set([name, count], seen[count])
	box.set([name, "ended"], 1)
}

/// What the page reads is never sent half known: <code>humidityIssue</code> only with its uid and status, and
/// <code>chosen</code> only with its option, time and where it was chosen (the comment may be null).
Method TestStatusShapes()
{
	Do $$$AssertEquals(##class(Contrast.Weather.Status).Issue("", "Open"), "", "no issue without its uid")
	Do $$$AssertEquals(##class(Contrast.Weather.Status).Issue("ISS-1", ""), "", "no issue until its status is known")
	Do $$$AssertEquals(##class(Contrast.Weather.Status).Issue("ISS-1", "Open").%ToJSON(), {"uid": "ISS-1", "status": "Open"}.%ToJSON(), "both known")
	Set at = "2026-12-11 12:00:00"
	Do $$$AssertEquals(##class(Contrast.Weather.Status).Chosen("", "", at, "panel"), "", "no choice without its option")
	Do $$$AssertEquals(##class(Contrast.Weather.Status).Chosen("inspect", "", "", "panel"), "", "no choice without its time")
	Do $$$AssertEquals(##class(Contrast.Weather.Status).Chosen("inspect", "", at, ""), "", "no choice without where it was made")
	Set chosen = ##class(Contrast.Weather.Status).Chosen("inspect", "", at, "panel")
	If $$$AssertTrue($IsObject(chosen), "all three known") {
		Do $$$AssertEquals(chosen.optionId, "inspect", "its option")
		Do $$$AssertEquals(chosen.%GetTypeOf("comment"), "null", "no comment is null")
		Do $$$AssertEquals(chosen.decidedAt, ##class(Contrast.Weather.Readings).Instant(at), "its time")
		Do $$$AssertEquals(chosen.choiceSource, "panel", "where it was made")
	}
}

/// The source <code>off</code>: a pass reads nothing and writes no row, and the status shows no readings, no episode
/// and no source facts.
Method TestOff()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Try {
		Do ..Put("CONTRAST_WEATHER_SOURCE", "off")
		Set digest = ..Digest()
		If $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .detail), "the pass is made") {
			Do $$$AssertEquals(detail.source, "off", "source off")
			Do $$$AssertEquals(detail.added, 0, "nothing read")
		}
		Do $$$AssertEquals(..Digest(), digest, "nothing was written")
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read") {
			Do $$$AssertEquals(s.freshness, "none", "freshness none")
			Do $$$AssertEquals(s.%GetTypeOf("latestReading"), "null", "no latest reading")
			Do $$$AssertEquals(s.readings.%Size(), 0, "no readings")
			Do $$$AssertEquals(s.%GetTypeOf("episode"), "null", "no episode")
			Do $$$AssertEquals(s.%GetTypeOf("sourceFacts"), "null", "no source facts")
			Do $$$AssertEquals(s.%GetTypeOf("expected"), "null", "no expected block")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..PutBack(saved, file)
}

/// One lock for a whole pass, taken alike by every caller: while another process holds it, a pass that does not wait
/// is refused as busy and writes nothing, the production item's call answers OK and does nothing, and the test hook
/// waits for it and then makes its pass.
Method TestPassLock()
{
	If '..InTestMode() Quit
	Set digest = ..Digest(), reported = $Get(^Contrast.Weather("reportedAt"))
	If '$$$AssertStatusOK(..HoldLock(4), "another process holds the pass lock") Quit
	Set sc = ##class(Contrast.Weather.Service).Pass(0, "", .detail)
	Do $$$AssertTrue($$$ISERR(sc) && ($System.Status.GetErrorText(sc) [ "weather pass busy"), "a pass that does not wait is busy: "_$System.Status.GetErrorText(sc))
	Do $$$AssertEquals(..Digest(), digest, "the busy pass wrote nothing")
	Do $$$AssertEquals($Get(^Contrast.Weather("reportedAt")), reported, "nor reported")
	Set sc = ##class(Ens.Director).CreateBusinessService("Contrast.BS.WeatherService", .service)
	If $$$AssertStatusOK(sc, "the production item can be called in this process") {
		Do $$$AssertStatusOK(service.ProcessInput(##class(Ens.StringContainer).%New(), .output), "the item's call answers OK while a pass runs")
		Kill service
	}
	Do $$$AssertEquals($Get(^Contrast.Weather("reportedAt")), reported, "and made no pass")
	Set started = $ZHorolog
	Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "the test hook waits for the lock and makes its pass")
	Do $$$AssertTrue(($ZHorolog - started) >= 1, "it waited for the other pass")
	Do $$$AssertTrue($Get(^Contrast.Weather("reportedAt")) '= reported, "and reported")
}

/// The production item does nothing while the triggers are off, and makes one pass once they are on.
Method TestIdleWhileTriggersOff()
{
	If '..InTestMode() Quit
	Set triggers = $Get(^Contrast.Config("triggers"))
	Try {
		Set sc = ##class(Ens.Director).CreateBusinessService("Contrast.BS.WeatherService", .service)
		If '$$$AssertStatusOK(sc, "the production item can be called in this process") Quit
		Set ^Contrast.Config("triggers") = 0
		Kill ^Contrast.Weather("reportedAt")
		Set digest = ..Digest()
		Do $$$AssertStatusOK(service.ProcessInput(##class(Ens.StringContainer).%New(), .output), "a call with the triggers off answers OK")
		Do $$$AssertEquals($Get(^Contrast.Weather("reportedAt")), "", "no pass was made")
		Do $$$AssertEquals(..Digest(), digest, "nothing was written")
		Do $$$AssertEquals(##class(Contrast.Weather.Status).Header("base"), "", "the header's field is empty until the service reports")
		Set ^Contrast.Config("triggers") = 1
		Do $$$AssertStatusOK(service.ProcessInput(##class(Ens.StringContainer).%New(), .output), "a call with the triggers on answers OK")
		Do $$$AssertTrue($Get(^Contrast.Weather("reportedAt")) '= "", "one pass was made")
		Do $$$AssertTrue($IsObject(##class(Contrast.Weather.Status).Header("base")), "the header's field is the status")
		Kill service
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Set ^Contrast.Config("triggers") = triggers
	If $Get(^Contrast.Weather("reportedAt")) = "" Do ##class(Contrast.BS.WeatherService).TestRun()
}

/// The live source's request: the warehouse's coordinates read from the product's Location record as the dataset
/// gives them, an address that carries those two and nothing else of ours, a request over a secure connection with the
/// install's client SSL configuration that checks the service's host name, and an answer read into whole hours up to
/// now, leaving out the hours to come and the hours with no value. No request is sent.
Method TestLiveRequest()
{
	If '..InTestMode() Quit
	Set coordinates = $Piece(..Csv("locations.csv", ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")), ",", 10, 11)
	Set lat = $ZStrip($Translate($Piece(coordinates, ","), """"), "<>W"), lon = $ZStrip($Translate($Piece(coordinates, ",", 2), """"), "<>W")
	If $$$AssertStatusOK(##class(Contrast.Weather.Live).Coordinates(.latitude, .longitude), "the coordinates are read") {
		Do $$$AssertEquals(+latitude, +lat, "latitude as the dataset gives it")
		Do $$$AssertEquals(+longitude, +lon, "longitude as the dataset gives it")
		Set address = ##class(Contrast.Weather.Live).Address(latitude, longitude)
		Do $$$AssertEquals($Piece(address, "?"), ##class(Contrast.Weather.Live).#ADDRESS, "the service's address")
		Set query = $Piece(address, "?", 2), ours = ""
		For i = 1:1:$Length(query, "&") {
			Set pair = $Piece(query, "&", i), name = $Piece(pair, "=")
			If (name = "latitude") || (name = "longitude") Set ours = ours_$Piece(pair, "=", 2)_" "
		}
		Do $$$AssertEquals(ours, latitude_" "_longitude_" ", "the coordinates are its only values of ours")
		Do $$$AssertEquals(address, ##class(Contrast.Weather.Live).#ADDRESS_"?latitude="_latitude_"&longitude="_longitude_"&hourly=relative_humidity_2m&past_days=2&forecast_days=1&timezone=UTC", "the address as proposed")
	}
	Do $$$AssertEquals(##class(Contrast.Weather.Live).#SSLCONFIG, "Contrast.Client.SSL", "the install's client SSL configuration")
	Do $$$AssertEquals(##class(Contrast.Weather.Live).#SSLCONFIG, ##class(Contrast.Setup).#CLIENTSSL, "the one the install makes")
	Set request = ##class(Contrast.Weather.Live).Request(##class(Contrast.Weather.Live).Address(1, 2), ##class(Contrast.Weather.Live).#SSLCONFIG)
	Do $$$AssertEquals(request.Server, "api.open-meteo.com", "the request goes to the service's host")
	Do $$$AssertEquals(request.Port, 443, "on the secure default port")
	Do $$$AssertEquals(request.Https, 1, "over a secure connection")
	Do $$$AssertEquals(request.SSLConfiguration, "Contrast.Client.SSL", "with the install's client SSL configuration")
	Do $$$AssertEquals(request.SSLCheckServerIdentity, 1, "checking the service's host name against its certificate")
	Do $$$AssertEquals(request.Timeout, ##class(Contrast.Weather.Live).#TIMEOUT, "waiting no longer than the service's timeout")
	Set request = ##class(Contrast.Weather.Live).Request("https://localhost:8443/v1/forecast", "ContrastNoSuchConfig")
	Do $$$AssertEquals(request.Server_" "_request.Port_" "_request.SSLConfiguration, "localhost 8443 ContrastNoSuchConfig", "an address's port and the configuration given are used")
	Set now =##class(Contrast.Weather.Readings).Hour(##class(Contrast.Weather.Readings).Now())
	Set times = [], values = []
	For h = now - 2:1:now + 2 {
		Do times.%Push($Extract($Translate(##class(Contrast.Weather.Readings).Stamp(h), " ", "T"), 1, 16))
	}
	Do values.%Push(70), values.%Push(""), values.%Push(81), values.%Push(90), values.%Push(91)
	Do values.%Set(1, "", "null")
	Set body = ##class(%Stream.TmpCharacter).%New()
	Do body.Write({"hourly": {"time": (times), "relative_humidity_2m": (values)}}.%ToJSON())
	If $$$AssertStatusOK(##class(Contrast.Weather.Live).Parse(body, .readings), "an answer is read") {
		Do $$$AssertEquals(readings.%Size(), 2, "two hours: the null and the hours to come are left out")
		Do $$$AssertEquals(readings.%Get(0).observedAt, ##class(Contrast.Weather.Readings).Stamp(now - 2), "the first hour")
		Do $$$AssertEquals(readings.%Get(1).observedAt, ##class(Contrast.Weather.Readings).Stamp(now), "the current hour")
		Do $$$AssertEquals(readings.%Get(1).relativeHumidityPct, 81, "its value")
	}
	Set body = ##class(%Stream.TmpCharacter).%New()
	Do body.Write("<html>not json</html>")
	Do $$$AssertStatusNotOK(##class(Contrast.Weather.Live).Parse(body, .readings), "a body that is not the service's answer is refused")
}

/// The request by the address's scheme: an <code>http</code> address goes over a plain connection with no SSL
/// configuration and no host-name check, to port 80 or the port it names; an <code>https</code> address as before.
/// Opening the connection and waiting for the answer are both bounded by the timeout given, or the service's. One GET
/// of the weather container's address answers its recording; one of a port where nothing listens fails as
/// <code>connection</code> with the server named as given, and one of an address it does not serve as
/// <code>http</code> with the code.
Method TestPlainRequest()
{
	If '..InTestMode() Quit
	Set request = ##class(Contrast.Weather.Live).Request("http://weather/fixture.json", ##class(Contrast.Weather.Live).#SSLCONFIG, 5)
	Do $$$AssertEquals(request.Server_" "_request.Port_" "_request.Https, "weather 80 0", "a plain request to the address's host on port 80")
	Do $$$AssertEquals(request.SSLConfiguration, "", "with no SSL configuration")
	Do $$$AssertEquals(request.SSLCheckServerIdentity, 0, "and no host-name check")
	Do $$$AssertEquals(request.Timeout_" "_request.OpenTimeout, "5 5", "opening and answering are bounded by the timeout given")
	Set request = ##class(Contrast.Weather.Live).Request("HTTP://weather:8080/fixture.json", "")
	Do $$$AssertEquals(request.Port_" "_request.Https, "8080 0", "the scheme in capitals and a port named")
	Do $$$AssertEquals(request.Timeout_" "_request.OpenTimeout, ##class(Contrast.Weather.Live).#TIMEOUT_" "_##class(Contrast.Weather.Live).#TIMEOUT, "the service's timeout when none is given")
	Set request = ##class(Contrast.Weather.Live).Request(##class(Contrast.Weather.Live).Address(1, 2), ##class(Contrast.Weather.Live).#SSLCONFIG)
	Do $$$AssertEquals(request.Https_" "_request.SSLCheckServerIdentity_" "_request.SSLConfiguration, "1 1 "_##class(Contrast.Weather.Live).#SSLCONFIG, "the live address stays secure and checked")
	Do $$$AssertEquals(##class(Contrast.Weather.Live).Scheme(##class(Contrast.Weather.Live).Address(1, 2)), "https", "the live address is https")
	Set feed = "http://weather/fixture.json", who = "the replay feed at "_feed
	Set sc = ##class(Contrast.Weather.Live).Send(feed, "", .body, .message, , who, 5, .kind)
	If $$$AssertStatusOK(sc, "the weather container answers its recording ("_message_")") {
		Set text = $Select($IsObject(body): body.Read(1000000), 1: body)
		Set file = ##class(%DynamicAbstractObject).%FromJSON(text)
		If $$$AssertStatusOK(##class(Contrast.Weather.Fixture).Read(.copy), "the package's copy is read") {
			Do $$$AssertEquals(file.%ToJSON(), copy.%ToJSON(), "the answer is the package's recording")
		}
		Do $$$AssertEquals(kind, "", "no kind when it works")
	}
	Set sc = ##class(Contrast.Weather.Live).Send("http://weather:9/fixture.json", "", .body, .message, , "the replay feed at http://weather:9/fixture.json", 5, .kind)
	Do $$$AssertStatusNotOK(sc, "a port where nothing listens fails")
	Do $$$AssertEquals(kind_" | "_message, "connection | the replay feed at http://weather:9/fixture.json did not answer", "as connection, naming the address")
	Set sc = ##class(Contrast.Weather.Live).Send("http://weather/none.json", "", .body, .message, , "the replay feed at http://weather/none.json", 5, .kind)
	Do $$$AssertStatusNotOK(sc, "an address it does not serve fails")
	Do $$$AssertEquals(kind_" | "_message, "http | the replay feed at http://weather/none.json answered 404", "as http, with the code")
}

/// The setting that says where the replay is read: on the Docker route its default is the weather container's
/// address on Contrast's own network, stored by the start like every setting; on the package manager's route it has
/// none, so the package's own copy is read.
Method TestReplaySetting()
{
	If '..InTestMode() Quit
	Set name = "CONTRAST_WEATHER_REPLAY_URL"
	Do $$$AssertEquals($Get(^Contrast.Config("route")), "docker", "this instance was started by the Docker route")
	Do $$$AssertEquals($SYSTEM.Util.GetEnviron(name), "", "the environment leaves it to the default")
	Do $$$AssertEquals($Get(^Contrast.Config("setting", name)), "http://weather/fixture.json", "the start stored the Docker route's default")
	Do $$$AssertEquals(##class(Contrast.Setup).Setting(name), "http://weather/fixture.json", "and it is read")
	Set saved = ..Save(), route = $Get(^Contrast.Config("route"))
	Try {
		Kill ^Contrast.Config("setting", name)
		Set ^Contrast.Config("route") = "ipm"
		Do $$$AssertEquals(##class(Contrast.Setup).Setting(name), "", "on the package manager's route its default is empty")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Set ^Contrast.Config("route") = route
	Do ..Restore(saved)
	Do $$$AssertEquals(##class(Contrast.Setup).Setting(name), "http://weather/fixture.json", "put back")
}

/// The humidity figure of the strip: inside a publication's transaction and under the workspace lock it writes the
/// hours of the source's newest episode, the source and its freshness on the humidity row of the current plan, and
/// nothing else; outside a transaction it is refused. The test rolls its write back.
Method TestFigure()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass runs")
	Set planId = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
	Do $$$AssertStatusNotOK(##class(Contrast.Weather.Status).WriteFigure("base", planId), "refused outside a transaction")
	Set others = ..Value("SELECT LIST(figureId||':'||NVL(value,'')||':'||NVL(source,'')||':'||NVL(freshness,'')) FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId <> 'humidity'")
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the base workspace's lock") Quit
	Try {
		TStart
		If $$$AssertStatusOK(##class(Contrast.Weather.Status).WriteFigure("base", planId), "the figure is written") {
			Do $$$AssertEquals(..Value("SELECT value FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'humidity'"), file.expected.exposureEpisodes.%Get(0).hours, "value: the episode's hours")
			Do $$$AssertEquals(..Value("SELECT source FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'humidity'"), "fixture", "source")
			Do $$$AssertEquals(..Value("SELECT freshness FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'humidity'"), "replay", "freshness")
			Do $$$AssertEquals(..Value("SELECT LIST(figureId||':'||NVL(value,'')||':'||NVL(source,'')||':'||NVL(freshness,'')) FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId <> 'humidity'"), others, "the other figures are unchanged")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock("base")
}

/// The board's humidity figure follows a weather pass: a pass that opens a damp spell, and one that makes it an hour
/// longer, each write the base workspace's humidity tile of its current plan, and the tile then reads as the
/// header's chip does: the hours of the newest episode, the source and the freshness. When the live reading then grows
/// stale while the fetches fail, the pass whose fetch failed writes the tile stale, as the chip reads it. Afterwards
/// the tile reads the replay again.
Method TestFigureAfterPass()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Try {
		Do ..Put("CONTRAST_WEATHER_SOURCE", "live")
		Set now = ##class(Contrast.Weather.Readings).Now()
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("damp", 120, now), "damp, two hours old")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .d1), "the first pass runs")
		Do $$$AssertEquals(d1.opened.%Size(), 1, "it opens a damp spell")
		Do $$$AssertEquals(..Tile("source"), "live", "the tile is written from the live source")
		Do ..AssertTileIsChip("after the pass that opened the spell")
		Set hours = ..Tile("value")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("damp", 60, now), "damp, one hour old")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .d2), "the second pass runs")
		Do $$$AssertEquals(..Tile("value"), hours + 1, "the tile follows the spell an hour longer")
		Do ..AssertTileIsChip("after the pass that made it longer")
		Do $$$AssertEquals(..Tile("freshness"), "fresh", "setup: the tile reads fresh")
		Do ..Put("CONTRAST_WEATHER_STALE_MINUTES", 30)
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("fail", 0), "the stub is set: fail")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(5, "", .d3), "a pass whose fetch fails runs")
		Do $$$AssertEquals(d3.fetch_" "_d3.added, "failed 0", "setup: its fetch failed and stored nothing")
		Do $$$AssertEquals(..Tile("freshness"), "stale", "the tile turns stale with the chip, the reading being past the limit")
		Do ..AssertTileIsChip("after the failed fetch")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..PutBack(saved, file)
	Do $$$AssertEquals(..Tile("source")_" "_..Tile("value"), "fixture "_file.expected.exposureEpisodes.%Get(0).hours, "afterwards the tile reads the replay again")
}

/// The first start's comparison with the file: with the defaults the replay's episode matches
/// <code>expected.exposureEpisodes</code> and the humidity decision issues are counted against
/// <code>expected.decision</code>; with another threshold the comparison is recorded, not checked.
Method TestMatch()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Set saved = ..Save()
	Try {
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass runs")
		Set issues = ..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue d JOIN Contrast_Data.Workspace w ON w.id = d.workspaceId AND w.generation = d.generation WHERE d.workspaceId = 'base' AND d.subjectKind = 'humidity' AND d.episodeId = ?", file.expected.exposureEpisodes.%Get(0).id)
		Set matched = ##class(Contrast.Weather.Fixture).Match(.field, .checked)
		Do $$$AssertEquals(checked, 1, "checked with the defaults")
		If issues = file.expected.decision.issues {
			Do $$$AssertEquals(matched_" "_field, "1 ", "the episode and the decision issues match")
		} Else {
			Do $$$AssertEquals(matched_" "_field, "0 decision.issues", "the episode matches; the decision issues ("_issues_") are named as differing")
		}
		Do ..Put("CONTRAST_HUMIDITY_THRESHOLD_PCT", file.expected.with."CONTRAST_HUMIDITY_THRESHOLD_PCT" + 1)
		Set matched = ##class(Contrast.Weather.Fixture).Match(.field, .checked)
		Do $$$AssertEquals(matched_" "_checked_" "_field, "1 0 ", "another threshold: recorded, not checked")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Restore(saved)
}

/// The start's rule for <code>isNewest</code> when the source is unchanged: nothing is written.
Method TestAtStartUnchanged()
{
	If '..InTestMode() Quit
	Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass runs")
	Do $$$AssertEquals($Get(^Contrast.Weather("isNewestSource")), "fixture", "isNewest was last set for the replay")
	Set digest = ..Digest(), dirty = $Get(^Contrast.CubeDirty)
	Do $$$AssertStatusOK(##class(Contrast.Weather.Episodes).AtStart(), "the start's rule runs")
	Do $$$AssertEquals(..Digest(), digest, "nothing was written")
	Do $$$AssertEquals($Get(^Contrast.CubeDirty), dirty, "the cube is not marked")
}

/// The start's rule for <code>isNewest</code> when the rows were last marked for another source: it moves the mark
/// to the newest episode of the source in use, on that row alone, marks the cube and records the source. The test
/// stands in for an instance whose source was <code>live</code> before this start.
Method TestAtStartSwitched()
{
	If '..InTestMode() Quit
	If '..File(.file) Quit
	Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass runs")
	Set id = file.expected.exposureEpisodes.%Get(0).id
	Try {
		&sql(UPDATE Contrast_Data.ExposureEpisode SET isNewest = 0 WHERE isNewest = 1)
		Set ^Contrast.Weather("isNewestSource") = "live"
		Set before = ##class(Contrast.Weather.Readings).Now()
		Do $$$AssertStatusOK(##class(Contrast.Weather.Episodes).AtStart(), "the start's rule runs")
		Do $$$AssertEquals(..Value("SELECT isNewest FROM Contrast_Data.ExposureEpisode WHERE id = ?", id), 1, "the replay's episode is the newest")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.ExposureEpisode WHERE isNewest = 1"), 1, "and the only one")
		Do $$$AssertEquals($Get(^Contrast.Weather("isNewestSource")), "fixture", "the source is recorded")
		Do $$$AssertTrue('(before ]] $Get(^Contrast.CubeDirty)), "the cube is marked now ("_$Get(^Contrast.CubeDirty)_")")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	If $Get(^Contrast.Weather("isNewestSource")) '= "fixture" {
		Set ^Contrast.Weather("isNewestSource") = "live"
		Do ##class(Contrast.Weather.Episodes).AtStart()
	}
}

// Helpers

Method InTestMode() As %Boolean
{
	Quit $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "this test runs with CONTRAST_TEST_MODE 1")
}

/// The fixture file, parsed.
Method File(Output file As %DynamicObject) As %Boolean
{
	Quit $$$AssertStatusOK(##class(Contrast.Weather.Fixture).Read(.file), "the fixture file is read from "_##class(Contrast.Weather.Fixture).Path())
}

/// Restores the settings, clears the stub's rows, checks that the replay's episode is the newest again, and writes
/// the board's humidity figure again from it, as a pass of the stub may have written it from the stub's spell.
Method PutBack(saved As %List, file As %DynamicObject)
{
	Do ..Restore(saved)
	Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Clear(), "the stub's rows are cleared")
	Do $$$AssertEquals(##class(Contrast.Weather.Stub).Kind(), "", "the stub is no longer set")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.WeatherObservation WHERE source = 'live'"), 0, "no live reading is left")
	Do $$$AssertEquals(..Value("SELECT isNewest FROM Contrast_Data.ExposureEpisode WHERE id = ?", file.expected.exposureEpisodes.%Get(0).id), 1, "the replay's episode is the newest again")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.ExposureEpisode WHERE isNewest = 1"), 1, "and the only one")
	Do $$$AssertStatusOK(..BaseFigure(), "the board's humidity figure is written again from the source in use")
}

/// Writes the base workspace's humidity figure of its current plan, as the last stage does: under the base
/// workspace's lock and in a transaction of its own.
ClassMethod BaseFigure() As %Status
{
	If '##class(Contrast.Workspace).Lock("base") Quit $$$ERROR($$$GeneralError, "the base workspace's lock was not granted")
	Set sc = $$$OK
	Try {
		Set planId = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
		TStart
		$$$ThrowOnError(##class(Contrast.Weather.Status).WriteFigure("base", planId))
		TCommit
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit sc
}

/// The column <var>column</var> of the base workspace's humidity figure of its current plan, the board's tile.
ClassMethod Tile(column As %String) As %String
{
	Quit ..Value("SELECT b."_column_" FROM Contrast_Data.BoardFigure b JOIN Contrast_Data.Workspace w ON w.id = b.workspaceId AND w.currentPlanId = b.planId WHERE b.workspaceId = 'base' AND b.figureId = 'humidity'")
}

/// Asserts that the board's humidity tile reads as the header's chip: the hours of the newest episode (none when
/// there is none), the source and the freshness of the status the chip shows.
Method AssertTileIsChip(when As %String)
{
	Quit:'$$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .s), "the status is read "_when)
	Set chip = $Select(s.%GetTypeOf("episode") = "null": "", 1: s.episode.hours)_" "_s.source_" "_s.freshness
	Set tile = ..Tile("value")_" "_..Tile("source")_" "_..Tile("freshness")
	Do $$$AssertEquals(tile, chip, "the tile reads as the chip "_when)
}

/// Checks the place against the dataset's row for the warehouse.
Method AssertLocation(location As %DynamicObject)
{
	Set locationId = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID"), row = ..Csv("locations.csv", locationId)
	Do $$$AssertEquals(location.locationId, locationId, "the location's id")
	Do $$$AssertEquals(location.name, $Piece(row, ",", 2), "its name as the dataset gives it")
	Do $$$AssertEquals(location.city, $Piece(row, ",", 6), "its city")
	Do $$$AssertEquals(location.state, $Piece(row, ",", 7), "its state")
}

/// Checks the humidity decision and issue of a status against the base workspace's rows of its current generation.
Method AssertDecision(s As %DynamicObject, workspaceId As %String, episodeId As %String)
{
	Set id = ..Value("SELECT TOP 1 d.id FROM Contrast_Data.DecisionIssue d JOIN Contrast_Data.Workspace w ON w.id = d.workspaceId AND w.generation = d.generation WHERE d.workspaceId = 'base' AND d.subjectKind = 'humidity' AND d.episodeId = ? ORDER BY d.raisedAt DESC", episodeId)
	If id = "" {
		Do $$$AssertEquals(s.%GetTypeOf("humidityDecision"), "null", "no humidity decision issue exists, so none is shown")
		Do $$$AssertEquals(s.%GetTypeOf("humidityIssue"), "null", "and no humidity issue")
		Quit
	}
	Do $$$AssertEquals(s.humidityDecision.decisionIssueId, id, "the humidity decision issue")
	Do $$$AssertEquals(s.humidityDecision.state, ..Value("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", id), "its state")
	Do $$$AssertEquals(s.humidityDecision.route, ..Value("SELECT route FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", id), "its route")
	Do $$$AssertEquals(s.humidityDecision.options.%ToJSON(), "[{""optionId"":""inspect"",""letter"":""A""},{""optionId"":""dismiss"",""letter"":""B""}]", "its two options")
	Set readOnly = (workspaceId '= "base") || (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	Do $$$AssertEquals(s.humidityDecision.readOnly, readOnly, "read only outside base and on the demo")
}

/// Checks that a status's window is the live source's own rows: the 48 hours up to <var>newest</var> (an hour
/// number), oldest first, each value the one stored for that hour under <code>live</code>.
Method AssertLiveWindow(readings As %DynamicArray, newest As %Integer)
{
	Set hours = ##class(Contrast.Weather.Stub).#HOURS, same = (readings.%Size() = hours)
	For i = 0:1:readings.%Size() - 1 {
		Set r = readings.%Get(i), at = ##class(Contrast.Weather.Readings).Stamp(newest - hours + 1 + i)
		If (r.observedAt '= ##class(Contrast.Weather.Readings).Instant(at)) || (r.relativeHumidity '= ##class(Contrast.Weather.Readings).At("live", at)) Set same = 0
	}
	Do $$$AssertTrue(same, "the window is the live source's own "_hours_" hours up to its newest, each with its stored value")
}

/// A UTC time stamp <var>minutes</var> before now.
ClassMethod MinutesAgo(minutes As %Integer) As %TimeStamp
{
	Set h = $ZDateTimeH(##class(Contrast.Weather.Readings).Now(), 3, 1)
	Set seconds = ($Piece(h, ",") * 86400) + $Piece(h, ",", 2) - (minutes * 60)
	Quit $ZDateTime((seconds \ 86400)_","_(seconds # 86400), 3, 1, 0)
}

/// Takes the fixture's rows out of the table, keeping each in <var>rows</var> (<code>rows</code> the count,
/// <code>rows(n) = $ListBuild(observedAt, locationId, relativeHumidityPct, fetchedAt)</code>).
ClassMethod KeepFixtureRows(Output rows)
{
	Set rows = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT observedAt, locationId, relativeHumidityPct, fetchedAt FROM Contrast_Data.WeatherObservation WHERE source = 'fixture' ORDER BY observedAt")
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the fixture's rows were not read: SQLCODE "_rs.%SQLCODE))
	While rs.%Next() {
		Set rows($Increment(rows)) = $ListBuild(rs.observedAt, rs.locationId, rs.relativeHumidityPct, rs.fetchedAt)
	}
	&sql(DELETE FROM Contrast_Data.WeatherObservation WHERE source = 'fixture')
	If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the fixture's rows were not taken out: SQLCODE "_SQLCODE))
}

/// Puts back the rows <method>KeepFixtureRows</method> kept, each hour that has no fixture row, with its own values.
ClassMethod PutFixtureRows(ByRef rows)
{
	For n = 1:1:$Get(rows) {
		Set at = $List(rows(n), 1), locationId = $List(rows(n), 2), pct = $List(rows(n), 3), fetchedAt = $List(rows(n), 4)
		Continue:##class(Contrast.Data.WeatherObservation).KeyIdxExists("fixture", at)
		&sql(INSERT INTO Contrast_Data.WeatherObservation (source, observedAt, locationId, relativeHumidityPct, fetchedAt) VALUES ('fixture', :at, :locationId, :pct, :fetchedAt))
		If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "a fixture row was not put back: SQLCODE "_SQLCODE))
	}
}

/// A digest of the weather tables, the exposure audits and <code>isNewest</code>, so a test can tell that nothing was
/// written. With <var>source</var>, of that source's readings and episodes only, leaving out <code>isNewest</code>,
/// which another source's episode moves by design.
ClassMethod Digest(source As %String = "") As %String
{
	Set text = ""
	If source = "" {
		Set queries = $ListBuild("SELECT source, observedAt, relativeHumidityPct, fetchedAt FROM Contrast_Data.WeatherObservation", "SELECT id, state, firstHourAt, lastHourAt, hours, peakPct, isNewest, endedAt FROM Contrast_Data.ExposureEpisode", "SELECT id, type, objectId FROM Contrast_Data.AuditEvent WHERE type IN ('exposure_opened', 'exposure_ended')")
	} Else {
		Set queries = $ListBuild("SELECT source, observedAt, relativeHumidityPct, fetchedAt FROM Contrast_Data.WeatherObservation WHERE source = ?", "SELECT id, state, firstHourAt, lastHourAt, hours, peakPct, endedAt FROM Contrast_Data.ExposureEpisode WHERE source = ?")
	}
	For q = 1:1:$ListLength(queries) {
		Set sql = $List(queries, q)
		Set rs = $Select(source = "": ##class(%SQL.Statement).%ExecDirect(, sql_" ORDER BY 1, 2"), 1: ##class(%SQL.Statement).%ExecDirect(, sql_" ORDER BY 1, 2", source))
		If rs.%SQLCODE < 0 Quit
		Set columns = rs.%GetMetadata().columns.Count()
		While rs.%Next() {
			For c = 1:1:columns {
				Set text = text_rs.%GetData(c)_"|"
			}
			Set text = $System.Encryption.SHA1Hash(text)
		}
	}
	Quit ##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHA1Hash(text))
}

/// The number of audits of <var>type</var> in the base workspace for the episode <var>id</var>. A live episode's id
/// comes back when a test runs again within the hour, after the stub's rows were cleared, so tests of live episodes
/// count the audits a pass adds.
ClassMethod Audits(type As %String, id As %String) As %Integer
{
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type = ? AND objectId = ?", type, id)
}

/// The dataset's CSV row whose first field is <var>key</var>, as text.
ClassMethod Csv(name As %String, key As %String) As %String
{
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(##class(Contrast.Stage.Data).Folder()_name)
	While 'stream.AtEnd {
		Set line = $ZStrip(stream.ReadLine(), ">C")
		If $Piece(line, ",") = key Quit
		Set line = ""
	}
	Quit $Get(line)
}

/// Another process holds the pass lock for <var>seconds</var>; returns once it holds it.
ClassMethod HoldLock(seconds As %Integer) As %Status
{
	Do $System.Event.Clear($Job)
	Job ##class(Contrast.Test.Weather).Holder(seconds, $Job)::10
	If '$Test Quit $$$ERROR($$$GeneralError, "the process that holds the lock did not start")
	Set signal = $System.Event.WaitMsg("", 15)
	If ($ListGet(signal, 1) '= 1) || ($ListGet(signal, 2) '= "held") Quit $$$ERROR($$$GeneralError, "the process did not get the lock")
	Quit $$$OK
}

/// The process <method>HoldLock</method> starts.
ClassMethod Holder(seconds As %Integer, caller As %Integer)
{
	Set lock = ##class(Contrast.Weather.Service).#LOCK
	Lock +@lock:10
	If '$Test {
		Do $System.Event.Signal(caller, "busy")
		Quit
	}
	Do $System.Event.Signal(caller, "held")
	Hang seconds
	Lock -@lock
}

/// A time stamp from an instant of the file.
ClassMethod Stamp(instant As %String) As %String
{
	Quit ##class(Contrast.Weather.Readings).FromInstant(instant)
}

/// Makes the client SSL configuration <var>name</var> in %SYS: verifying the server's certificate or not, enabled or
/// not, with the certificate file <var>caFile</var> ("" for none).
ClassMethod MakeSsl(name As %String, verify As %Boolean, enabled As %Boolean = 1, caFile As %String = "") As %Status
{
	New $Namespace
	Set $Namespace = "%SYS"
	If ##class(Security.SSLConfigs).Exists(name) Do ##class(Security.SSLConfigs).Delete(name)
	Set props("Type") = 0, props("VerifyPeer") = ''verify, props("Enabled") = ''enabled, props("Description") = "test"
	If caFile '= "" Set props("CAFile") = caFile
	Quit ##class(Security.SSLConfigs).Create(name, .props)
}

/// Removes the SSL configuration <var>name</var> from %SYS.
ClassMethod DropSsl(name As %String) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit ##class(Security.SSLConfigs).Delete(name)
}

/// An episode's first and last hour, hours, peak and state.
ClassMethod EpisodeRow(id As %String) As %List
{
	Set row = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(id)
	Quit $Select($IsObject(row): $ListBuild(row.firstHourAt, row.lastHourAt, row.hours, row.peakPct, row.state), 1: $ListBuild("", "", "", "", ""))
}

/// The first column of the first row of a query, or "".
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Quit "SQLCODE "_rs.%SQLCODE
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

Method AssertRefused(sc As %Status, hook As %String)
{
	Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
	Do $$$AssertEquals(code, "not_found", hook_" with test mode 0 is not_found")
	Do $$$AssertEquals(message, "test hooks are off (CONTRAST_TEST_MODE is not 1)", hook_" with test mode 0: the hooks' message")
}

ClassMethod Save() As %List
{
	Set out = ""
	For i = 1:1:$Length(..#SETTINGS, ",") {
		Set name = $Piece(..#SETTINGS, ",", i)
		Set out = out_$ListBuild($ListBuild(name, $Data(^Contrast.Config("setting", name)) # 2, $Get(^Contrast.Config("setting", name))))
	}
	Quit out
}

ClassMethod Restore(saved As %List)
{
	For i = 1:1:$ListLength(saved) {
		Set entry = $List(saved, i), name = $List(entry, 1)
		If $List(entry, 2) {
			Set ^Contrast.Config("setting", name) = $List(entry, 3)
		} Else {
			Kill ^Contrast.Config("setting", name)
		}
	}
}

ClassMethod Put(name As %String, value As %String)
{
	Set ^Contrast.Config("setting", name) = value
}

}
