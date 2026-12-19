/// <p><b>In short.</b> Runs first-start stage <code>data</code>: loads the supplied files once into empty tables,
/// checks every file and table, and returns that report. The stage runner enters by <method>Run</method> and
/// <method>Verify</method>; <method>Ready</method> is the readiness check <code>data</code> and <method>Report</method>
/// serves the import report route. It never runs the product's loader against a table that holds rows, never loads a
/// third time and never writes the stage's own row.</p>
/// First-start stage <code>data</code>: loads the 17 supplied files exactly once into empty tables, 16 with the product's
/// loader and <code>BOM.csv</code> with <class>Contrast.Import.Bom</class>, then checks every file and table with
/// <class>Contrast.Import.Check</class> and returns that report as the stage's detail.
/// <p>The stage runner in <class>Contrast.Setup</class> calls <method>Run</method> and <method>Verify</method> and writes
/// the stage's row; nothing here writes it. <method>Ready</method> is the readiness check <code>data</code>, and
/// <method>Report</method> gives the stored report to the import report route.</p>
/// <p>The product's loader is never run against a table that holds rows: a second load takes about 18 minutes and still
/// reports success, and its status says nothing useful, so the counts and the report decide.</p>
/// <p>A load that leaves a table without all the rows of its file is kept in our log, the tables are emptied again and
/// the files are loaded once more, never a third time (<method>LoadAll</method>).</p>
Class Contrast.Stage.Data [ Abstract ]
{

/// The dataset folder of the image, used when the module is not registered with IPM.
Parameter IMAGEFOLDER = "/opt/contrast/app/data/dataset/";


/// Stage <code>data</code>'s body. <var>mode</var> is the load mode: <code>1</code> loads the files into empty tables,
/// <code>0</code> loads nothing, <code>bom</code> loads <code>BOM.csv</code> alone; empty means the setting
/// <code>CONTRAST_LOAD_DATA</code>. <var>detail</var> is the check report whenever the checks ran, otherwise one sentence
/// saying why the stage refused or stopped. The status is OK only when the report has no failed error check.
/// <p>The mode it runs with is kept in <code>^Contrast.Import("loadMode")</code>, which <method>Mode</method> reads,
/// because an install passes <code>-Dload</code> to this method as its argument only and the settings are worked out
/// again at every start.</p>
ClassMethod Run(mode As %String = "", Output detail As %String) As %Status
{
	Set detail = "", sc = $$$OK
	Kill ^||Contrast.Import("report")
	Try {
		If mode = "" Set mode = ##class(Contrast.Setup).Setting("CONTRAST_LOAD_DATA")
		If (mode '= "1") && (mode '= "0") && (mode '= "bom") {
			Set detail = ##class(Contrast.Setup).BadSetting("CONTRAST_LOAD_DATA", mode, "is not a load mode", "1, 0 or bom")
			Set sc = $$$ERROR($$$GeneralError, detail)
			Quit
		}
		// The data's checks read the planning date and the shelf life, so a rule setting the plan cannot use stops the
		// stage here, before anything is loaded, with the sentence stage workspace would give.
		Set detail = ##class(Contrast.Stage.Workspace).BadRule()
		If detail '= "" {
			Set sc = ..Refuse(detail)
			Quit
		}
		Set ^Contrast.Import("loadMode") = mode
		// What an earlier run kept of its two loads is not this run's.
		Kill ^Contrast.Import("loads")
		Set folder = ..Folder()
		If '##class(%File).Exists(folder_##class(Contrast.Import.Check).#SUMSFILE) {
			Set detail = "data/dataset/SHA256SUMS is missing, so nothing was loaded: "_##class(Contrast.Setup).PutBack("data/dataset/SHA256SUMS", 1)
			Set sc = ..Refuse(detail)
			Quit
		}
		Set sc = ..Counts(.counts)
		If $$$ISERR(sc) {
			Set detail = ##class(Contrast.Setup).ReadWhy("the row counts of the product's 17 tables could not be read, so nothing was loaded")
			Do ..Unexpected(sc)
			Quit
		}
		Set state = ..State(counts)
		Set reportMode = "existing"
		If mode = "1" {
			If state = "empty" {
				Set sc = ..Present(folder, mode, .detail)
				If $$$ISERR(sc) Quit
				Set sc = ..LoadAll(folder, .detail)
				If $$$ISERR(sc) Quit
				Set reportMode = "loaded"
			} ElseIf state '= "snapshot" {
				// A second load takes 18 minutes and still reports success, so it is never started.
				Set detail = "the product's tables already hold data, so nothing was loaded: "_..KeepOrClean()
				Do ##class(Contrast.Log).Write("warn", "stage_data_refused", "row counts: "_..Listed(counts))
				Set sc = ..Refuse(detail)
				Quit
			}
		} ElseIf mode = "bom" {
			If state = "nobom" {
				Set sc = ..Present(folder, mode, .detail)
				If $$$ISERR(sc) Quit
				Set sc = ..LoadBom(folder, .detail)
				If $$$ISERR(sc) Quit
			} ElseIf state '= "snapshot" {
				// On the package manager's route the mode comes from the install's -Dload, which wins over the environment.
				Set wrong = "loads BOM.csv only next to the 16 other supplied files, which the product's tables do not hold"
				If $Get(^Contrast.Config("route")) = "docker" {
					Set detail = ##class(Contrast.Setup).BadSetting("CONTRAST_LOAD_DATA", "bom", wrong, "1 or 0")
				} Else {
					Set detail = "-Dload=bom "_wrong_": install again with -Dload=1 or -Dload=0"
				}
				Do ##class(Contrast.Log).Write("warn", "stage_data_refused", "row counts: "_..Listed(counts))
				Set sc = ..Refuse(detail)
				Quit
			}
		}
		// The checks read all 17 files, whatever the load mode.
		Set sc = ..Present(folder, mode, .detail, ..ProductEmpty(counts))
		If $$$ISERR(sc) Quit
		Set sc = ##class(Contrast.Import.Check).Build(reportMode, folder, .detail)
		If $$$ISERR(sc) {
			Set detail = ##class(Contrast.Setup).ReadWhy("the checks of the data could not run")
			Do ..Unexpected(sc)
			Quit
		}
		// The runner calls Verify before it stores the detail, so Verify reads this process's report until then.
		Set ^||Contrast.Import("report") = detail
		Set report = {}.%FromJSON(detail)
		If report.errors > 0 {
			Set sc = $$$ERROR($$$GeneralError, "import check report: "_report.errors_" error checks failed: "_..FailedIds(report))
		}
		If (mode = "0") && ..ProductEmpty(counts) Do ##class(Contrast.Log).Write("warn", "stage_data_empty", ..EmptySentence())
	} Catch ex {
		Set sc = ex.AsStatus()
		If detail = "" {
			Set detail = ##class(Contrast.Setup).ReadWhy("stage data stopped on an error")
			Do ..Unexpected(sc)
		}
	}
	Quit sc
}

/// Stage <code>data</code>'s verify rule, right after <method>Run</method> and at every start of a done stage: the row
/// counts and the two custom attributes, as readiness check <code>data</code> parts (b) and (c) read them. It does not
/// make the report again: with load mode <code>0</code> or <code>bom</code> it reads the report <method>Run</method>
/// returned in this process, or else the stored one. The load mode is the one <method>Judged</method> gives.
ClassMethod Verify(Output detail As %String) As %Status
{
	Set detail = "", sc = $$$OK
	Try {
		If ..Parts(.detail, .figures, .passed) {
			Set detail = passed_" and custom attributes present."
		} Else {
			Set sc = $$$ERROR($$$GeneralError, detail)
		}
	} Catch ex {
		Do ..Unexpected(ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("the check of the data could not run")
		Set sc = $$$ERROR($$$GeneralError, detail)
	}
	Quit sc
}

/// Readiness check <code>data</code>: (a) stage <code>data</code> is done, (b) with load mode <code>1</code> the 17 row
/// counts of the snapshot, with <code>0</code> or <code>bom</code> a stored report with no failed error check (and with
/// <code>bom</code> the 39 BOM rows), (c) the two custom attributes exist. <var>figures</var> holds the 17 row counts by
/// table. <var>detail</var> says what passed in the words of the load mode, and with load mode <code>0</code> on empty
/// product tables how to load them. While the stage is <code>failed</code> it is <code>stage data not done: </code>
/// and the stage's own line, whole, so the page can say what stopped the install and what to do. The load mode is the
/// one <method>Judged</method> gives. It never throws.
ClassMethod Ready(Output detail As %String, Output figures As %DynamicObject) As %Boolean
{
	Set detail = "", figures = {}, ok = 0
	Try {
		Set state = ..StageState(.stored)
		If state '= "done" {
			If $$$ISOK(..Counts(.counts)) Set figures = counts
			Set detail = "stage data not done"
			If (state = "failed") && ..BomMissing(stored) {
				Set detail = detail_": a basket on an open order has no row in the bill of materials: "_..BomInstruction()
			} ElseIf state = "failed" {
				// The stage's own line, whole: what stopped it and what to do, for a reader who has only the page.
				Set line = ..FailedLine()
				Set:line'="" detail = detail_": "_line
			}
			Quit
		}
		If ..Parts(.detail, .figures, .passed) {
			Set detail = $Select(passed = "Snapshot counted": "Snapshot loaded and counted.", 1: passed_"."), ok = 1
			If (..Judged() = "0") && ..ProductEmpty(figures) {
				Set detail = passed_", but "_..EmptySentence()_"."
			}
		}
	} Catch ex {
		Do ..Unexpected(ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("the check of the data could not run"), ok = 0
	}
	Quit ok
}

/// What a failed stage <code>data</code> says of itself, as its progress line words it but never cut: its stored
/// detail, a check report said in a person's words (<method>Contrast.Setup.Said</method>); "" when it kept none.
ClassMethod FailedLine() As %String [ Private ]
{
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If '$IsObject(row) || '$IsObject(row.detail) || (row.detail.Size = 0) Quit ""
	Do row.detail.Rewind()
	Set text = ""
	While 'row.detail.AtEnd { Set text = text_row.detail.Read(32000) }
	Quit ##class(Contrast.Setup).Said("data", text)
}

/// The import check report stored as stage <code>data</code>'s detail, for the import report route.
/// An error when there is no row or the detail is not a report (a stage that refused before its checks ran).
ClassMethod Report(Output report As %DynamicObject) As %Status
{
	Set report = "", sc = $$$OK
	Try {
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		If '$IsObject(row) {
			Set sc = $$$ERROR($$$GeneralError, "stage data has no record")
			Quit
		}
		Set report = ..Parsed(row.detail, .text)
		If '$IsObject(report) {
			Set sc = $$$ERROR($$$GeneralError, "stage data holds no import report"_$Select(text = "": "", 1: ": "_text))
			Quit
		}
	} Catch ex {
		Set sc = ex.AsStatus(), report = ""
	}
	Quit sc
}

/// The contest's data files in <var>folder</var> before the stage reads them. On the Docker route the image's build put
/// them there and checked them, so nothing is done here. On the package manager's route the package does not carry
/// them: with load mode <code>1</code> or <code>bom</code> every file that is missing or differs from
/// <code>SHA256SUMS</code> is downloaded by <method>Fetch</method>; with load mode <code>0</code> nothing is downloaded,
/// and a missing file stops the stage with the folder, named first, and the way to place the files, since the checks
/// read them. When the product's
/// tables are empty (<var>empty</var>), an install with <code>-Dload=1</code> downloads and loads them, so that is the
/// way given; an instance that holds data cannot load them again, so it is given the copy of the repository.
ClassMethod Present(folder As %String, mode As %String, Output detail As %String, empty As %Boolean = 0) As %Status
{
	Set detail = ""
	If $Get(^Contrast.Config("route")) = "docker" Quit $$$OK
	Set differ = ##class(Contrast.Import.Check).Mismatched(folder)
	If differ = "" Quit $$$OK
	If mode = "0" {
		// A file that is there but differs is the checks' to report; only a missing one stops them.
		If differ '[ "(not in the folder)" Quit $$$OK
		Set detail = ..Lacks(folder, empty, .todo)_": "_todo
		Quit ..Refuse(detail)
	}
	Quit ..Fetch(folder, mode, .detail)
}

/// What is wrong when load mode <code>0</code> finds a data file missing from <var>folder</var>, with the folder first
/// and whole, so a line that must be shortened still names it; <var>todo</var> is the way on, as
/// <method>Present</method> chooses it for product tables that are <var>empty</var> or hold data.
ClassMethod Lacks(folder As %String, empty As %Boolean, Output todo As %String) As %String [ Private ]
{
	Set todo = $Select(empty: "install again with -Dload=1, which downloads and loads them", 1: ..FromCopy())
	Quit folder_" lacks the contest's data files and -Dload=0 downloads none"
}

/// What would stop stage <code>data</code> at once on the package manager's route with load mode <code>0</code>, which
/// downloads nothing: a data file missing from <var>folder</var> (the module's own folder when ""), in the words of
/// <method>Present</method>, with the way on in <var>todo</var>; "" when no file is missing, and on the Docker route,
/// whose image holds the files. The install asks this before it changes anything, so that it stops there with the
/// sentence instead of ending as a success whose data stage then fails.
ClassMethod Unplaced(folder As %String = "", Output todo As %String) As %String
{
	Set todo = ""
	If $Get(^Contrast.Config("route")) = "docker" Quit ""
	Set:folder="" folder = ..Folder()
	If ##class(Contrast.Import.Check).Mismatched(folder) '[ "(not in the folder)" Quit ""
	Quit ..Lacks(folder, $$$ISOK(..Counts(.counts)) && ..ProductEmpty(counts), .todo)
}

/// Downloads the contest's data files that are missing or differ into <var>folder</var>, with the module's own
/// <code>python/contrast_dataset/fetch.py</code> (or <var>fetcher</var>) run by the instance's Python in a process of its
/// own, ended after <var>timeout</var> seconds, so neither a hang nor an exit reaches this process. The folder is tested
/// for writing first: one the instance's user cannot write to stops the stage with <method>Unwritable</method>'s
/// sentence, before any download. On success one log line says where the files went; a failure is the fetcher's own
/// sentence, or the refusal when the fetcher gave none.
ClassMethod Fetch(folder As %String, mode As %String, Output detail As %String, fetcher As %String = "", timeout As %Integer = 600) As %Status
{
	Set detail = ""
	Set refusal = "Contrast cannot load the contest's data: the package does not carry the contest's data files and "_folder_" does not hold them: "_..FromCopy()
	If '..Writable(folder) {
		Set detail = ..Unwritable(folder)
		Quit ..Refuse(detail)
	}
	If fetcher = "" Set fetcher = $Extract(folder, 1, $Length(folder) - $Length("data/dataset/"))_"python/contrast_dataset/fetch.py"
	Set python = $System.Util.BinaryDirectory()_"irispython"
	Set result = {}.%FromJSON(..RunFetcher(python, fetcher, folder, mode, timeout, 0))
	// An outer limit ended the fetcher: it is asked for the line that says so, which it writes in one place.
	If result.code = -1 Set result = {}.%FromJSON(..RunFetcher(python, fetcher, folder, mode, timeout, 1))
	Set line = ""
	Set iter = result.lines.%GetIterator()
	While iter.%GetNext(, .text) {
		If $Extract(text, 1, 25) = "contrast dataset failed: " Set line = $Extract(text, 26, *)
	}
	// Success is an exit 0 with no failure line and every file then matching SHA256SUMS.
	If (+result.code = 0) && (line = "") && (##class(Contrast.Import.Check).Mismatched(folder) = "") {
		Do ##class(Contrast.Log).Write("info", "stage_data_fetched", "the contest's data files downloaded into "_folder)
		Quit $$$OK
	}
	If line = "" {
		Do ##class(Contrast.Log).Write("error", "stage_data_error", $Extract("the fetcher ended with "_result.code_": "_result.lines.%ToJSON(), 1, 500))
		Set detail = refusal
	} Else {
		Set detail = line
	}
	Quit ..Refuse(detail)
}

/// Runs the fetcher; returns JSON with its exit code (-1 when the timeout ended it, -2 when it could not be started)
/// and its last lines. With <var>stopped</var> it only asks for the line of a run stopped after <var>timeout</var>.
ClassMethod RunFetcher(python As %String, fetcher As %String, folder As %String, load As %String, timeout As %Integer, stopped As %Boolean) As %String [ Language = python, Private ]
{
    import json, subprocess
    command = [python, "-I", "-u", fetcher, folder, "--route", "ipm", "--load", load]
    if stopped:
        command += ["--stopped-after", str(timeout)]
    try:
        done = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60 if stopped else timeout)
    except subprocess.TimeoutExpired:
        return json.dumps({"code": -1, "lines": []})
    except OSError as error:
        return json.dumps({"code": -2, "lines": [str(error)]})
    return json.dumps({"code": done.returncode, "lines": done.stdout.decode("utf-8", "replace").splitlines()[-40:]})
}

/// Whether the instance's user can write a file into <var>folder</var>: one small file is written there and deleted.
ClassMethod Writable(folder As %String) As %Boolean [ Private ]
{
	Set test = folder_".contrast-write-test-"_$Job, writable = 0
	Try {
		Open test:("WNS"):1
		If $Test {
			Close test
			Set writable = ##class(%File).Delete(test)
		}
	} Catch {
		Set writable = 0
	}
	Quit writable
}

/// What would stop stage <code>data</code> at once on the package manager's route with a load mode that downloads the
/// contest's data files: a file is missing from <var>folder</var> (the module's own folder when "") or differs from
/// <code>SHA256SUMS</code>, and the instance's user cannot write to the folder. Returns what is wrong, in the words of
/// <method>Unwritable</method>, with the way on in <var>todo</var>; "" when nothing is to be downloaded or the folder
/// can be written, and on the Docker route, whose image holds the files. The install asks this before it changes
/// anything, so that it stops there with the sentence instead of ending as a success whose data stage then fails.
ClassMethod Unsaved(folder As %String = "", Output todo As %String) As %String
{
	Set todo = ""
	If $Get(^Contrast.Config("route")) = "docker" Quit ""
	Set:folder="" folder = ..Folder()
	If ##class(Contrast.Import.Check).Mismatched(folder) = "" Quit ""
	If ..Writable(folder) Quit ""
	Do ..Unwritable(folder, .wrong, .todo)
	Quit wrong
}

/// What places the contest's data files for an install from the package manager when it cannot download them: the
/// repository's fetcher, run in a copy of the repository, and an install from that copy. The fetcher is told that it
/// is run by hand, so a failure of its own repeats this command and names no command of the Docker route.
ClassMethod FromCopy() As %String [ Private ]
{
	Quit "in a copy of the repository run python3 -I python/contrast_dataset/fetch.py data/dataset --route hand and install from that copy again"
}

/// What is wrong and what to do when the contest's data files must be downloaded into <var>folder</var> and the
/// instance's user cannot write to it, as in a copy of the repository that another user made (a copy put into a
/// container with docker cp belongs to root): the folder, the user by name (<method>OsUser</method>), and the two
/// ways on, each followed by the install. The same install run again by itself changes nothing, so no remedy here is
/// that alone. When the sentence would be longer than the stage's line may be, the second way is left out, so the
/// line is whole and the folder is never cut. <var>wrong</var> and <var>todo</var> are its two halves, what is wrong
/// and what to do.
ClassMethod Unwritable(folder As %String, Output wrong As %String, Output todo As %String) As %String
{
	Set user = ..OsUser()
	Set wrong = folder_" cannot be written by "_$Select(user '= "": user, 1: "the instance's user")
	Set todo = "give the copy to that user, or unpack it in a folder that user owns, then run the install again"
	If $Length(wrong_": "_todo) > (##class(Contrast.Setup).#LINEMAX - $Length("contrast stage data skipped 999s ")) Set todo = "give the copy to that user, then run the install again"
	Quit wrong_": "_todo
}

/// The name of the operating system's user this process writes files as, which is the instance's own; "uid N" when
/// that user has no name, and "" where it cannot be asked.
ClassMethod OsUser() As %String [ Language = python ]
{
    import os
    try:
        import pwd
        uid = os.geteuid()
    except (ImportError, AttributeError):
        return ""
    try:
        return pwd.getpwuid(uid).pw_name
    except KeyError:
        return "uid " + str(uid)
}

/// The dataset folder, with its trailing slash: the folder of module <code>contrast</code> that IPM records when the
/// module is registered (an install from a folder or a registry), otherwise the image's folder.
ClassMethod Folder() As %String
{
	Set root = ""
	Try {
		If ##class(%Dictionary.CompiledClass).%ExistsId("%IPM.Storage.Module") {
			Set module = $ClassMethod("%IPM.Storage.Module", "NameOpen", "contrast")
			If $IsObject(module) Set root = module.Root
		}
	} Catch {
		Set root = ""
	}
	If root = "" Quit ..#IMAGEFOLDER
	If $Extract(root, *) '= "/" Set root = root_"/"
	Quit root_"data/dataset/"
}

/// The row counts of the 17 target tables, by table name, in the files' order. The lots Contrast added to the product
/// for its own receipts (<method>Contrast.Handoff.ReceiptMirror.NotOurs</method>) are not counted.
ClassMethod Counts(Output counts As %DynamicObject) As %Status
{
	Set counts = {}, sc = $$$OK
	Try {
		Set iter = ##class(Contrast.Import.Check).Files().%GetIterator()
		While iter.%GetNext(, .file) {
			// The lots Contrast added for its own receipts are not the supplied files' rows.
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM SC_Data."_file.table_$Select(file.table = "ProductInventory": " WHERE "_##class(Contrast.Handoff.ReceiptMirror).NotOurs(), 1: ""))
			If rs.%SQLCODE < 0 {
				Set sc = $$$ERROR($$$GeneralError, "counting SC_Data."_file.table_": SQLCODE "_rs.%SQLCODE)
				Quit
			}
			Do rs.%Next()
			Do counts.%Set(file.table, +rs.%GetData(1), "number")
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Loads the 17 files into empty tables: the checksums first, then the BOM file read, then one load
/// (<method>LoadOnce</method>): the product's loader for the other 16 and the BOM loader. Nothing is loaded when a
/// checksum differs or the BOM file is refused.
/// <p>About once in 140 first starts the product's loader fills only some of its tables and still ends without an
/// error. So the tables are counted after the load. When one holds fewer rows than its file, what the loader said and
/// the <code>%SQL_Diag</code> results of that load are kept in our log (<method>Keep</method>), the tables are emptied
/// again (<method>EmptyAgain</method>) and the files are loaded once more, never a third time. How many tables each of
/// the two loads filled, and how many there are, is kept in <code>^Contrast.Import("loads")</code>, so the stage's line
/// says that it loaded again and what the second load gave (<method>Loads</method>). A second load that leaves a table
/// short is not an error here: the checks that follow fail on it, and the stage's line says what to do.</p>
ClassMethod LoadAll(folder As %String, Output detail As %String) As %Status [ Private ]
{
	Set detail = ""
	Set differ = ##class(Contrast.Import.Check).Mismatched(folder)
	If differ '= "" {
		Set detail = ..Differ(differ)
		Quit ..Refuse(detail)
	}
	Set sc = ##class(Contrast.Import.Bom).Parse(folder_"BOM.csv", .parsed)
	If $$$ISERR(sc) {
		Set detail = ..BomRefused(sc)
		Quit ..Refuse(detail)
	}
	Set sc = ..LoadOnce(folder, 1, .detail, .filled, .total)
	If $$$ISERR(sc) || (filled = total) Quit sc
	Set sc = ..EmptyAgain(.detail)
	If $$$ISERR(sc) Quit sc
	Set sc = ..LoadOnce(folder, 2, .detail, .again, .total)
	If $$$ISOK(sc) {
		Set ^Contrast.Import("loads") = $ListBuild(filled, again, total)
		Do ##class(Contrast.Log).Write("warn", "stage_data_load", "the first load filled "_filled_" of "_total_" tables, so the tables were emptied and the files loaded again: the second load filled "_again_" of "_total)
	}
	Quit sc
}

/// One load of the files in <var>folder</var>, the first (<var>n</var> 1) or the second (2): the product's loader for
/// 16 files, then the BOM loader, then the count. <var>filled</var> is how many of the <var>total</var> tables then
/// hold every row of their file. The loader's status and messages are not trusted: the counts decide. Its messages are
/// written to a file of their own, so they do not crowd the start's output; when a table is short they are kept in our
/// log with the load's <code>%SQL_Diag</code> results (<method>Keep</method>), and the file is deleted either way.
ClassMethod LoadOnce(folder As %String, n As %Integer, Output detail As %String, Output filled As %Integer, Output total As %Integer) As %Status [ Private ]
{
	Set detail = "", filled = 0, total = ##class(Contrast.Import.Check).Files().%Size()
	Set mark = ..DiagMark()
	Set io = $IO, said = ##class(%File).TempFilename("txt")
	Open said:"WNS":1
	Set opened = $Test
	Try {
		If opened Use said
		Do ##class(SC.Core.Util.DataLoader).LoadData(folder)
	} Catch ex {
		Set failure = ex
	}
	Use io
	If opened Close said
	// The tests' made failure: the loader has run, and its tables are left without their rows.
	If '$Data(failure) && ..LoadLost() Do ..Lose()
	If $Data(failure) {
		Do ..Unexpected(failure.AsStatus())
		Do ..Keep(n, said, mark)
		Do ##class(%File).Delete(said)
		Set detail = "the product's loader stopped on an error, so its tables may hold part of the files: "_##class(Contrast.Setup).FromClean()
		Quit $$$ERROR($$$GeneralError, detail)
	}
	// The insert can still refuse a value the parse accepted. The 16 tables then hold the files and the BOM is empty
	// again, which is the state a BOM-only load starts from.
	Set sc = ##class(Contrast.Import.Bom).Load(folder_"BOM.csv", .rows)
	If $$$ISERR(sc) {
		Do ##class(%File).Delete(said)
		Set detail = "the 16 other tables are loaded, but "_$Piece(..Sentence(sc), ": refusing to load", 1)_", so SC_Data.BOM is empty: "_..BomAgain()
		Quit ..Refuse(detail)
	}
	Set sc = ..Counts(.counts)
	If $$$ISERR(sc) {
		Do ..Unexpected(sc)
		Do ##class(%File).Delete(said)
		Set detail = ##class(Contrast.Setup).ReadWhy("the row counts of the product's 17 tables could not be read after the load")
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set filled = ..Filled(counts)
	If filled < total Do ..Keep(n, said, mark, counts)
	Do ##class(%File).Delete(said)
	Quit $$$OK
}

/// In test mode only, the fail point <code>data_load</code> makes a load leave the product's 16 tables empty, as the
/// rare first start does: the product's loader runs, so what it says and its <code>%SQL_Diag</code> results are its
/// own, and its tables are then emptied (<method>Lose</method>). The point counts down by one each time, so a value
/// of 1 leaves the first load empty and 2 both loads. Returns 1 when this load is to be left empty.
ClassMethod LoadLost() As %Boolean [ Private ]
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Quit 0
	Set left = +$Get(^Contrast.TestFailAt("data_load"))
	If left < 1 Quit 0
	If left = 1 {
		Kill ^Contrast.TestFailAt("data_load")
	} Else {
		Set ^Contrast.TestFailAt("data_load") = left - 1
	}
	Quit 1
}

/// Empties the 16 tables the product's loader fills, the last file's first, for the fail point of
/// <method>LoadLost</method>.
ClassMethod Lose() [ Private ]
{
	Set files = ##class(Contrast.Import.Check).Files()
	For i = files.%Size() - 1:-1:0 {
		Set table = files.%Get(i).table
		Continue:table="BOM"
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE %NOCHECK FROM SC_Data."_table)
	}
}

/// How many of the 17 tables hold every row of their file, from the counts by table.
ClassMethod Filled(counts As %DynamicObject) As %Integer [ Private ]
{
	Set filled = 0
	Set iter = ##class(Contrast.Import.Check).Files().%GetIterator()
	While iter.%GetNext(, .file) {
		If counts.%Get(file.table) = file.rows Set filled = filled + 1
	}
	Quit filled
}

/// Empties the 17 tables after a first load that left one short, the last file's table first, so the second load
/// starts from empty tables as the first did and the product's loader meets no row it loaded before. Every row in
/// them is the first load's: the stage loads into empty tables only. A table that cannot be emptied stops the stage
/// with the one remedy left, and its reason is an error line of our log.
ClassMethod EmptyAgain(Output detail As %String) As %Status [ Private ]
{
	Set detail = "", files = ##class(Contrast.Import.Check).Files()
	For i = files.%Size() - 1:-1:0 {
		Set table = files.%Get(i).table
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "DELETE %NOCHECK FROM SC_Data."_table)
		If rs.%SQLCODE < 0 {
			Do ##class(Contrast.Log).Write("error", "stage_data_error", "SC_Data."_table_" could not be emptied before the second load: SQLCODE "_rs.%SQLCODE)
			Set detail = "the product's loader left tables without their rows, and SC_Data."_table_" could not be emptied for a second load: "_##class(Contrast.Setup).FromClean()
			Quit
		}
	}
	Quit $Select(detail = "": $$$OK, 1: $$$ERROR($$$GeneralError, detail))
}

/// The id of the newest <code>%SQL_Diag</code> result, which every statement of the product's loader adds to, so the
/// results of one load are the ones after it; 0 when there is none, "" when it cannot be read.
ClassMethod DiagMark() As %String [ Private ]
{
	Set mark = ""
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS newest FROM %SQL_Diag.Result")
		If (rs.%SQLCODE >= 0) && rs.%Next() Set mark = +rs.%Get("newest")
	} Catch {
		Set mark = ""
	}
	Quit mark
}

/// Keeps what is known of a load that left a table short, as warning lines of our log under the event
/// <code>stage_data_load</code>, each starting with which load it was: the tables that are short, with their rows
/// (when <var>counts</var> is given); what the product's loader said, from the file <var>said</var>; and the
/// <code>%SQL_Diag</code> results written since <var>mark</var>, one line each: its status, its SQLCODE, its counts of
/// input records and errors, the file and the table its statement names, the number of its messages, and the first two
/// that are more than progress, or the last one when all are progress. These are the product's own words, and this is the one place they go to our log: nothing else records why a
/// load filled only some tables. A log line holds 500 characters, so what the loader said is spread over at most ten
/// lines and at most twenty results are kept; what is left out is counted. It never fails its caller.
ClassMethod Keep(n As %Integer, said As %String, mark As %String, counts As %DynamicObject = "") [ Private ]
{
	Try {
		Set which = $Select(n = 1: "first", 1: "second")_" load: "
		If $IsObject(counts) {
			Set short = "", total = 0
			Set iter = ##class(Contrast.Import.Check).Files().%GetIterator()
			While iter.%GetNext(, .file) {
				Set total = total + 1
				If counts.%Get(file.table) '= file.rows Set short = short_$Select(short = "": "", 1: ", ")_file.table_" "_counts.%Get(file.table)_" of "_file.rows
			}
			Do ..Kept(which_..Filled(counts)_" of "_total_" tables hold the rows of their file; short: "_short)
		}
		Set text = "", stream = ##class(%Stream.FileCharacter).%New()
		If ##class(%File).Exists(said) && $$$ISOK(stream.LinkToFile(said)) {
			While 'stream.AtEnd && ($Length(text) < 6000) {
				Set line = $ZStrip(..Flat(stream.ReadLine(2000)), "<>W")
				Set:line'="" text = text_$Select(text = "": "", 1: " | ")_line
			}
		}
		Kill stream
		If text = "" {
			Do ..Kept(which_"the product's loader said nothing")
		} Else {
			For i = 1:1:10 {
				Set part = $Extract(text, ((i - 1) * 420) + 1, i * 420)
				Quit:part=""
				Do ..Kept(which_"the product's loader said ("_i_"): "_part)
			}
			If $Length(text) > 4200 Do ..Kept(which_"the product's loader said more: "_($Length(text) - 4200)_" characters are not kept")
		}
		If mark = "" {
			Do ..Kept(which_"the %SQL_Diag results could not be told from earlier ones, so none is kept")
			Quit
		}
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID, status, sqlcode, inputRecordCount, errorCount, statement FROM %SQL_Diag.Result WHERE ID > ? ORDER BY ID", mark)
		If rs.%SQLCODE < 0 {
			Do ..Kept(which_"the %SQL_Diag results could not be read: SQLCODE "_rs.%SQLCODE)
			Quit
		}
		Set results = 0
		While rs.%Next() {
			Set results = results + 1
			Continue:results>20
			Set id = rs.%Get("ID")
			// The statement names its file and its table before the list of its columns.
			Set line = which_"%SQL_Diag result "_id_": status "_rs.%Get("status")_", SQLCODE "_+rs.%Get("sqlcode")_", "_+rs.%Get("inputRecordCount")_" input records, "_+rs.%Get("errorCount")_" errors, "_$Extract(..Flat($Piece(rs.%Get("statement"), " (", 1)), 1, 150)
			Set count = 0, wrong = 0, first = "", last = ""
			Set ms = ##class(%SQL.Statement).%ExecDirect(, "SELECT actor, %EXTERNAL(severity) AS severity, sqlcode, message FROM %SQL_Diag.Message WHERE diagResult = ? ORDER BY ID", id)
			If ms.%SQLCODE >= 0 {
				While ms.%Next() {
					Set count = count + 1, severity = $ZStrip($ZConvert(ms.%Get("severity"), "L"), "<>W")
					Set last = ms.%Get("actor")_": "_$Extract(..Flat(ms.%Get("message")), 1, 110)
					// A message that is more than progress: an SQL error, or a severity above the two the loader gives a load
					// that went well.
					If (ms.%Get("sqlcode") < 0) || '$ListFind($ListBuild("", "0", "completed", "info"), severity) {
						Set wrong = wrong + 1
						Set:wrong<=2 first = first_$Select(first = "": "", 1: " | ")_severity_" "_last
					}
				}
			}
			Do ..Kept(line_"; "_count_" messages"_$Select(wrong > 0: ", "_wrong_" not of progress, first: "_first, last '= "": ", the last: "_last, 1: ""))
		}
		If results = 0 Do ..Kept(which_"it wrote no %SQL_Diag result")
		If results > 20 Do ..Kept(which_(results - 20)_" more %SQL_Diag results are not kept")
	} Catch {
	}
}

/// One warning line of our log about a load, under the event <code>stage_data_load</code>.
ClassMethod Kept(line As %String) [ Private ]
{
	Do ##class(Contrast.Log).Write("warn", "stage_data_load", line)
}

/// <var>text</var> on one line: each line end and tab a space.
ClassMethod Flat(text As %String) As %String [ Private ]
{
	Quit $Translate(text, $Char(13, 10, 9), "   ")
}

/// What stage <code>data</code>'s last run kept of its two loads, when the first left a table short and the files
/// were loaded again: <var>first</var> and <var>second</var> are how many of the <var>total</var> tables each load
/// filled. Returns 0, and leaves the three empty, when that run loaded once or loaded nothing.
ClassMethod Loads(Output first As %Integer, Output second As %Integer, Output total As %Integer) As %Boolean
{
	Set (first, second, total) = ""
	Set kept = $Get(^Contrast.Import("loads"))
	If kept = "" Quit 0
	Set first = +$ListGet(kept, 1), second = +$ListGet(kept, 2), total = +$ListGet(kept, 3)
	Quit 1
}

/// Loads <code>BOM.csv</code> alone, after its checksum.
ClassMethod LoadBom(folder As %String, Output detail As %String) As %Status [ Private ]
{
	Set detail = ""
	Set differ = ##class(Contrast.Import.Check).Mismatched(folder, "BOM.csv")
	If differ '= "" {
		Set detail = ..Differ(differ)
		Quit ..Refuse(detail)
	}
	Set sc = ##class(Contrast.Import.Bom).Load(folder_"BOM.csv", .rows)
	If $$$ISERR(sc) {
		Set detail = ..BomRefused(sc)
		Do ##class(Contrast.Log).Write("warn", "stage_data_refused", detail)
	}
	Quit sc
}

/// The state of the 17 tables: <code>empty</code> (every one at 0 rows), <code>snapshot</code> (every one at its data
/// rows), <code>nobom</code> (the 16 the product loads at their data rows, <code>BOM</code> empty), or <code>other</code>.
ClassMethod State(counts As %DynamicObject) As %String [ Private ]
{
	Set empty = 1, snapshot = 1, nobom = 1
	Set iter = ##class(Contrast.Import.Check).Files().%GetIterator()
	While iter.%GetNext(, .file) {
		Set n = counts.%Get(file.table)
		If n '= 0 Set empty = 0
		If n '= file.rows Set snapshot = 0
		If file.table = "BOM" {
			If n '= 0 Set nobom = 0
		} ElseIf n '= file.rows {
			Set nobom = 0
		}
	}
	Quit $Select(empty: "empty", snapshot: "snapshot", nobom: "nobom", 1: "other")
}

/// Parts (b) and (c) of readiness check <code>data</code>. <var>detail</var> names the first part that fails;
/// <var>passed</var> says what part (b) checked, in the words of the load mode, when both pass.
ClassMethod Parts(Output detail As %String, Output figures As %DynamicObject, Output passed As %String) As %Boolean [ Private ]
{
	Set detail = "", figures = {}, passed = ""
	Set sc = ..Counts(.figures)
	If $$$ISERR(sc) {
		Do ..Unexpected(sc)
		Set detail = ##class(Contrast.Setup).ReadWhy("the row counts of the product's 17 tables could not be read")
		Quit 0
	}
	Set mode = ..Judged()
	If mode = "1" {
		Set differ = "", more = 0
		Set iter = ##class(Contrast.Import.Check).Files().%GetIterator()
		While iter.%GetNext(, .file) {
			Set n = figures.%Get(file.table)
			Continue:n=file.rows
			If differ = "" {
				Set differ = "SC_Data."_file.table_" holds "_n_" rows, not "_file.rows
			} Else {
				Set more = more + 1
			}
		}
		If differ '= "" {
			Set detail = "the product's tables no longer hold the supplied files ("_differ_$Select(more: ", and "_more_" more tables differ", 1: "")_"): "_##class(Contrast.Setup).FromClean()
			Quit 0
		}
		Set passed = "Snapshot counted"
	} Else {
		If $Get(^||Contrast.Import("report")) '= "" {
			Set report = {}.%FromJSON(^||Contrast.Import("report"))
		} ElseIf $$$ISERR(..Report(.report)) {
			Set detail = "stage data kept no record of its checks: "_##class(Contrast.Setup).FromClean()
			Quit 0
		}
		If report.errors '= 0 {
			Set detail = "the product's tables fail "_report.errors_" checks ("_..FailedIds(report)_"): put those records right; each check's finding is in "_##class(Contrast.Log).WhereToLook()
			Quit 0
		}
		If (mode = "bom") && (figures.BOM '= 39) {
			Set detail = "SC_Data.BOM holds "_figures.BOM_" rows, not the 39 of data/dataset/BOM.csv: "_##class(Contrast.Setup).FromClean()
			Quit 0
		}
		Set passed = "Import report has no failed error check"_$Select(mode = "bom": ", BOM holds 39 rows", 1: "")
	}
	Set exists = ##class(Contrast.Import.Check).Attributes(.attributeDetail)
	If 'exists {
		Do ##class(Contrast.Log).Write("warn", "stage_data_attributes", $Extract(attributeDetail, 1, 500))
		Set detail = ##class(Contrast.Setup).ApiSilent(attributeDetail), passed = ""
		Set:detail="" detail = "the product's custom attributes contrastDecisionRequired and contrastHumidityAlert are not as the install made them: "_..Again()
		Quit 0
	}
	Quit 1
}

/// The load mode stage <code>data</code> last ran with (<code>1</code>, <code>0</code> or <code>bom</code>), or ""
/// when it has not run on this instance.
ClassMethod Mode() As %String
{
	Quit $Get(^Contrast.Import("loadMode"))
}

/// The load mode <method>Verify</method> and <method>Ready</method> judge by: the setting
/// <code>CONTRAST_LOAD_DATA</code>, except that a setting of <code>0</code> gives way to <code>1</code> or
/// <code>bom</code> when the stage last ran with it. Without a module parameter the IPM route's setting is
/// <code>0</code> at every start, and loading nothing never undoes what an earlier start loaded, so what was loaded
/// stays checked.
ClassMethod Judged() As %String [ Private ]
{
	Set mode = ##class(Contrast.Setup).Setting("CONTRAST_LOAD_DATA")
	If mode = "0" {
		Set ran = ..Mode()
		If (ran = "1") || (ran = "bom") Set mode = ran
	}
	Quit mode
}

/// Whether the 16 tables the product's loader fills are all empty, from the 17 counts by table.
ClassMethod ProductEmpty(counts As %DynamicObject) As %Boolean [ Private ]
{
	If '$IsObject(counts) Quit 0
	Set empty = 1
	Set iter = ##class(Contrast.Import.Check).Files().%GetIterator()
	While iter.%GetNext(, .file) {
		If (file.table '= "BOM") && (+counts.%Get(file.table) '= 0) Set empty = 0
	}
	Quit empty
}

/// The sentence an error status of ours carries, without the status code in front of it.
ClassMethod Sentence(sc As %Status) As %String [ Private ]
{
	Set text = $System.Status.GetErrorText(sc)
	If $Extract(text, 1, 7) = "ERROR #" Set text = $Piece(text, ": ", 2, *)
	Quit text
}

/// An error nobody composed a sentence for: its own text goes to one error line of our log, never to a detail.
ClassMethod Unexpected(sc As %Status) [ Private ]
{
	Do ##class(Contrast.Log).Write("error", "stage_data_error", $Extract($System.Status.GetErrorText(sc), 1, 500))
}

/// The state of stage <code>data</code>'s row, empty when it has none; <var>report</var> its detail parsed as a report,
/// or "" when the detail is not one.
ClassMethod StageState(Output report As %DynamicObject) As %String [ Private ]
{
	Set report = ""
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If '$IsObject(row) Quit ""
	Set report = ..Parsed(row.detail)
	Quit row.state
}

/// <var>detail</var>, a stage row's detail stream, parsed as a report; "" when it is empty or not a JSON object.
/// <var>text</var> is then its first 500 characters.
ClassMethod Parsed(detail As %Stream.Object, Output text As %String) As %DynamicObject [ Private ]
{
	Set text = ""
	If '$IsObject(detail) || (detail.Size = 0) Quit ""
	Do detail.Rewind()
	Set text = detail.Read(500)
	If $Extract(text) '= "{" Quit ""
	Do detail.Rewind()
	Quit {}.%FromJSON(detail)
}

/// Whether a stored report says IC-26 failed: a basket on an open order has no BOM row.
ClassMethod BomMissing(report As %DynamicObject) As %Boolean [ Private ]
{
	If '$IsObject(report) Quit 0
	Set missing = 0
	Set iter = report.checks.%GetIterator()
	While iter.%GetNext(, .check) {
		If (check.id = "IC-26") && (check.result = "failed") Set missing = 1
	}
	Quit missing
}

/// The ids of the failed error checks of <var>report</var>, comma separated.
ClassMethod FailedIds(report As %DynamicObject) As %String [ Private ]
{
	Set ids = ""
	Set iter = report.checks.%GetIterator()
	While iter.%GetNext(, .check) {
		If (check.severity = "error") && (check.result = "failed") Set ids = ids_$Select(ids = "": "", 1: ", ")_check.id
	}
	Quit ids
}

/// The 17 counts as one list: "Location 17, Carrier 3, ...".
ClassMethod Listed(counts As %DynamicObject) As %String [ Private ]
{
	Set text = ""
	Set iter = ##class(Contrast.Import.Check).Files().%GetIterator()
	While iter.%GetNext(, .file) {
		Set text = text_$Select(text = "": "", 1: ", ")_file.table_" "_counts.%Get(file.table)
	}
	Quit text
}

/// What loads the BOM into an instance whose other tables were loaded from the kit, on the route in use: the setting
/// on the Docker route; on the package manager's route an install again with <code>-Dload=bom</code>, which it accepts
/// while stage <code>data</code> is not done.
ClassMethod BomInstruction() As %String
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "set CONTRAST_LOAD_DATA=bom in .env, and the next start loads it"
	Quit "load it with "_##class(Contrast.Setup).LoadCommand("bom")
}

/// What a person reads when load mode <code>0</code> finds the product's tables empty: the board will be empty too,
/// and what loads the supplied files. On the Docker route a start from clean with the default load mode; on the package
/// manager's route a fresh instance, since an install refuses to load data into the workspace this one built already.
ClassMethod EmptySentence() As %String
{
	If $Get(^Contrast.Config("route")) = "docker" {
		Quit "CONTRAST_LOAD_DATA=0 loads nothing and the product's tables are empty, so the board will be too: remove that line from .env, then "_##class(Contrast.Setup).FromClean()
	}
	Quit "this install loaded no data and the product's tables are empty, so the board will be too: "_##class(Contrast.Setup).FreshInstance("1")
}

/// The refusal of files whose SHA-256 differs from <code>SHA256SUMS</code>: <var>differ</var> names them.
ClassMethod Differ(differ As %String) As %String [ Private ]
{
	Set names = ""
	For i = 1:1:$Length(differ, ", ") Set names = names_$Select(names = "": "", 1: ",")_$Piece($Piece(differ, ", ", i), " (")
	Quit "data/dataset/SHA256SUMS does not match "_differ_", so nothing was loaded: "_##class(Contrast.Setup).Refetch(names)
}

/// The refusal of a <code>BOM.csv</code> that the BOM loader does not take: what is wrong with it, that nothing was
/// loaded, and to put the file back.
ClassMethod BomRefused(sc As %Status) As %String [ Private ]
{
	Set why = $Piece(..Sentence(sc), ": refusing to load", 1)
	Quit why_", so nothing was loaded: "_##class(Contrast.Setup).Refetch("BOM.csv")
}

/// What loads the BOM once its file is right, on the route in use: the other tables keep what they hold. On the Docker
/// route the image's own checked copy is put back by a container made again; on the package manager's route the
/// install downloads the file again once it is deleted.
ClassMethod BomAgain() As %String [ Private ]
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "set CONTRAST_LOAD_DATA=bom in .env, then "_##class(Contrast.Setup).Refetch("BOM.csv")
	Quit "delete "_..Folder()_"BOM.csv, then "_..BomInstruction()_", which downloads it again"
}

/// The two ways on when the product's tables already hold data: use that data as it is, or start from nothing.
ClassMethod KeepOrClean() As %String [ Private ]
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "set CONTRAST_LOAD_DATA=0 in .env to use it, or "_##class(Contrast.Setup).FromClean()
	Quit "install with -Dload=0 to use it, or install on a fresh instance"
}

/// What puts the custom attributes back: the install's steps make them again.
ClassMethod Again() As %String [ Private ]
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "start Contrast again, and the install makes them again"
	Quit "run the install again, which makes them again"
}

/// A refusal: one warning line in our log, and the error status that carries <var>detail</var>.
ClassMethod Refuse(detail As %String) As %Status [ Private ]
{
	Do ##class(Contrast.Log).Write("warn", "stage_data_refused", detail)
	Quit $$$ERROR($$$GeneralError, detail)
}

}
