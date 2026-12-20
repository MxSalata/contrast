/// <p><b>In short.</b> Installs Contrast and holds its settings: the stage runner behind
/// <code>scripts/first-start.sh</code>, the package manager's entry and the one reader of the settings. Callers enter
/// by <method>Install</method>, <method>AtStart</method>, <method>Wait</method>, <method>Verify</method>,
/// <method>RunStage</method> and <method>Setting</method>. It never returns or stores a secret:
/// <method>Setting</method> throws for one, and the class that uses a secret reads it itself.</p>
/// The install of Contrast and its settings: the stage runner with <code>scripts/first-start.sh</code>, the IPM
/// lifecycle entry <method>Install</method>, <method>AtStart</method>, and the settings.
/// <p><method>Setting</method> is the one reader of the settings: no other class reads the environment or
/// <code>^Contrast.Config("setting", ...)</code> for a setting, and the defaults are written here, once.</p>
Class Contrast.Setup [ Abstract ]
{

/// Returns the value in force of the setting <var>name</var>, written exactly as the settings table writes it
/// (for example <code>"CONTRAST_LOG_LEVEL"</code>).
/// <p>The stored value <code>^Contrast.Config("setting", name)</code> when there is one; else the process
/// environment's value when it is not empty; else the default. Two defaults depend on the route: the Docker route's
/// applies when <code>^Contrast.Config("route")</code> is <code>docker</code>, the IPM route's when there is no such
/// entry. The value is returned as text and is not checked against its enumeration.</p>
/// <p>Throws a status exception naming the setting for a name that is no setting, for a secret (the class that uses a
/// secret reads it itself), and for a setting with no default on the route in use.</p>
ClassMethod Setting(name As %String) As %String
{
	Do ..Known(name, .table)
	If $Data(^Contrast.Config("setting", name), stored) # 2 {
		Quit stored
	}
	Set value = $SYSTEM.Util.GetEnviron(name)
	If value '= "" {
		Quit value
	}
	Quit ..Default(name, .table)
}

/// The store step: works out every setting that is not a secret from the process environment and the route rule of
/// <method>Setting</method>, never from the stored entry, and stores it at <code>^Contrast.Config("setting", name)</code>,
/// so a setting changed in the environment is stored again at the next start. A secret is never stored. When a
/// setting has no value on the route in use, the others are still stored, its entry is removed, and the error names it.
/// <p><var>given</var>, by setting name, holds values that stand in for the environment: the module's parameters of an
/// install on an existing instance.</p>
ClassMethod StoreSettings(ByRef given) As %Status
{
	Set sc = $$$OK
	Do ..Table(.table)
	For i = 1:1:table {
		Set name = table("order", i)
		If $Get(table(name, "secret")) {
			Kill ^Contrast.Config("setting", name)
		} Else {
			Set value = $Select($Data(given(name)) # 2: given(name), 1: $SYSTEM.Util.GetEnviron(name)), known = 1
			If value = "" {
				Try {
					Set value = ..Default(name, .table)
				} Catch ex {
					Set known = 0, sc = $$$ADDSC(sc, ex.AsStatus())
				}
			}
			If known {
				Set ^Contrast.Config("setting", name) = value
			} Else {
				Kill ^Contrast.Config("setting", name)
			}
		}
	}
	Quit sc
}

/// The IPM lifecycle entry, called by the module's <code>Invoke</code> with the folder the module was loaded from and
/// the module's two parameters, <var>load</var> (<code>-Dload</code>) and <var>demo</var> (<code>-Ddemo</code>), empty
/// when the install did not give them. One line per step of <class>Contrast.Stage.Code</class>, in order, stopping at
/// the first error. While the stage runner's mark is set the runner goes on from there.
/// <p>Without the mark (an install on an existing instance) the client SSL configuration is made
/// (<method>ClientSSL</method>), the settings are stored, the rows of stages
/// <code>instance</code>, <code>ipm</code> and <code>code</code> are recorded, and the pending marker is written for
/// the later stages, which never run inside the load: the process <method>Later</method> runs them once the load has
/// committed. Its last line, <parameter>INSTALLED</parameter>, says so and what to run. An error here is one sentence
/// for the person who typed the install, and the load rolls back.</p>
ClassMethod Install(root As %String, load As %String = "", demo As %String = "") As %Status
{
	Set runner = +$Get(^Contrast.Install("runner")), started = ..Now()
	// The folder this install was given, for a sentence that names the command to type on another instance.
	Set ^||Contrast.Install("root") = root
	Set sc = ..Admit(runner, load, root) Quit:$$$ISERR(sc) sc
	Set sc = ..Step("Step1Roles", root) Quit:$$$ISERR(sc) ..Stopped(sc, runner)
	Set sc = ..Step("Step2Workflow", root) Quit:$$$ISERR(sc) ..Stopped(sc, runner)
	Set sc = ..Step("Step3Credential", root) Quit:$$$ISERR(sc) ..Stopped(sc, runner)
	Set sc = ..Step("Step4Attributes", root) Quit:$$$ISERR(sc) ..Stopped(sc, runner)
	Set sc = ..Step("Step5LateCubes", root) Quit:$$$ISERR(sc) ..Stopped(sc, runner)
	Set sc = ..Step("Step6WebApps", root) Quit:$$$ISERR(sc) ..Stopped(sc, runner)
	Set sc = ..Step("Step7Python", root) Quit:$$$ISERR(sc) ..Stopped(sc, runner)
	If runner {
		Quit $$$OK
	}
	// On the Docker route stage instance makes the client SSL configuration; an install on an existing instance
	// makes it here.
	Set sc = ..ClientSSL() Quit:$$$ISERR(sc) ..Stopped(sc, 0)
	Do ..Given(load, demo, .given)
	Set sc = ..StoreSettings(.given) Quit:$$$ISERR(sc) ..Stopped(sc, 0)
	Set sc = ..InstallRows(started) Quit:$$$ISERR(sc) ..Stopped(sc, 0)
	Set sc = ..Pend(root, load, demo) Quit:$$$ISERR(sc) sc
	// The package manager's own lines end the install and say nothing of the stages still to run, so this line does.
	Write !, ..#INSTALLED, !
	Quit sc
}

/// The line an install on an existing instance prints as it ends, above the package manager's own last lines: the
/// stages that run once the install has returned, the one command that waits for them and checks, and the page.
Parameter INSTALLED = "contrast installed; its last three stages run now: do ##class(Contrast.Setup).Verify() waits for them and checks, then open /contrast/index.html at this instance's Management Portal address";

/// The client SSL configuration in %SYS that every request to an outside address uses. The configurations the image
/// comes with accept any certificate, so none of them is used.
Parameter CLIENTSSL = "Contrast.Client.SSL";

/// The certificate authorities <parameter>CLIENTSSL</parameter> trusts: the system's own bundle in the image.
Parameter CAFILE = "/etc/ssl/certs/ca-certificates.crt";

/// Makes <parameter>CLIENTSSL</parameter> in %SYS when it does not exist: a client configuration, enabled, that
/// verifies the server's certificate against <parameter>CAFILE</parameter>. One that exists is left as it is, so a
/// second install changes nothing; whoever uses it checks it before each request
/// (<method>Contrast.Weather.Live.Tls</method>). Stage instance makes the same configuration on the Docker route.
/// Then the verdict on it is kept for the requests to Contrast's API, which may not read %SYS
/// (<method>KeepClientSSL</method>).
ClassMethod ClientSSL() As %Status
{
	Set sc = ..MakeClientSSL()
	If $$$ISERR(sc) Quit $$$ERROR($$$GeneralError, "the client SSL configuration "_..#CLIENTSSL_" could not be made in %SYS: "_..Plain(sc))
	// Back in this namespace, where the verdict is kept.
	Do ..KeepClientSSL()
	Quit sc
}

/// The part of <method>ClientSSL</method> that runs in %SYS: makes the configuration when it does not exist.
ClassMethod MakeClientSSL() As %Status [ Private ]
{
	Set sc = $$$OK, name = ..#CLIENTSSL
	Try {
		New $Namespace
		Set $Namespace = "%SYS"
		If ##class(Security.SSLConfigs).Exists(name) Quit
		Set props("Type") = 0, props("Enabled") = 1, props("VerifyPeer") = 1, props("CAFile") = ..#CAFILE
		Set props("Description") = "Contrast: requests to outside addresses, the server's certificate verified"
		Set sc = ##class(Security.SSLConfigs).Create(name, .props)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Reads <parameter>CLIENTSSL</parameter> in %SYS and keeps the verdict on it where Contrast's API role can read it
/// (<method>Contrast.Weather.Live.Tls</method>): whether it verifies, and its certificate file. A request to Contrast's
/// API reads no system database, so it goes by that verdict; the install, every start and every request the
/// production makes renew it. Returns the verdict; <var>why</var> says what is missing when it does not verify. It
/// never throws, so a start or an install goes on whatever it finds.
ClassMethod KeepClientSSL(Output why As %String) As %Boolean
{
	Set why = ""
	Try {
		Set ok = ##class(Contrast.Weather.Live).Tls(..#CLIENTSSL, .why)
	} Catch {
		Set ok = 0, why = "the verdict on the SSL configuration "_..#CLIENTSSL_" could not be kept"
	}
	Quit ok
}

/// A step's error as <method>Install</method> returns it: as it is for the stage runner, which records it as stage
/// <code>code</code>'s detail; one sentence for the person who typed the install otherwise.
ClassMethod Stopped(sc As %Status, runner As %Boolean) As %Status [ Private ]
{
	Quit:runner sc
	Quit ..Refused(..Plain(sc))
}

/// The refusals an install meets before it changes anything, for an install on an existing instance (not
/// <var>runner</var>): a <var>load</var> that is not a load mode, and a load the instance's data rules out
/// (<method>Conflict</method>), and load mode <code>0</code>, which downloads nothing, when the dataset folder under
/// <var>root</var>, the folder the module was loaded from, lacks a data file its checks read, or a load mode that
/// downloads the files when the instance's user cannot write to that folder, as in a copy another user made
/// (<method>Unplaced</method>): stage <code>data</code> would stop on it once the install had ended as a success, so
/// the install stops here and says so itself. An install that is not refused forgets what an earlier uninstall recorded in
/// <code>^Contrast.Install("uninstall")</code>: an uninstall stopped at its security step and installed over is a
/// fresh install, and its next uninstall runs every step. A refused install keeps it, since it changed nothing.
ClassMethod Admit(runner As %Boolean, load As %String, root As %String = "") As %Status [ Internal ]
{
	If 'runner && (load '= "") && '$ListFind($ListBuild("1", "0", "bom"), load) {
		Quit ..Refused("-Dload="_load_" is not a load mode", "use -Dload=1, -Dload=0 or -Dload=bom")
	}
	If 'runner {
		Set why = ..Conflict(..Asked(load), .todo)
		If why '= "" Quit ..Refused(why, todo, "This install changed nothing and Contrast stays installed as it was")
		Set why = ..Unplaced(..Asked(load), root, .todo, .installed)
		If why '= "" {
			Quit:installed ..Refused(why, todo, "This install changed nothing and Contrast stays installed as it was")
			Quit ..Refused(why, todo)
		}
	}
	Kill ^Contrast.Install("uninstall")
	Quit $$$OK
}

/// When an install with the load mode <var>asked</var> would end as a success and its stage <code>data</code> then
/// stop at once, the stage not having ended done on this instance: the mode is <code>0</code> (or none, which is 0 on
/// this route) and the dataset folder under <var>root</var> lacks a data file, or the mode is <code>1</code> or
/// <code>bom</code>, a data file is to be downloaded and the instance's user cannot write to that folder. Returns the
/// sentence of <method>Contrast.Stage.Data.Unplaced</method>, or of <method>Contrast.Stage.Data.Unsaved</method>,
/// with the way on in <var>todo</var>; "" otherwise, and whenever it cannot be worked out, since the stage then says it. <var>installed</var> is 1 when an earlier install left its
/// stage records here.
ClassMethod Unplaced(asked As %String, root As %String, Output todo As %String, Output installed As %Boolean) As %String [ Private ]
{
	Set todo = "", installed = 0, why = ""
	Try {
		Set installed = ..TableExists() && (..State("code") '= "")
		Quit:installed&&(..State("data")="done")
		Set folder = $Select(root '= "": root_$Select($Extract(root, *) = "/": "", 1: "/")_"data/dataset/", 1: "")
		If (asked = "") || (asked = "0") {
			Set why = ##class(Contrast.Stage.Data).Unplaced(folder, .todo)
		} ElseIf (asked = "1") || (asked = "bom") {
			Set why = ##class(Contrast.Stage.Data).Unsaved(folder, .todo)
		}
	} Catch {
		Set why = "", todo = ""
	}
	Quit why
}

/// The error of an install that was refused or stopped: <var>why</var> and <var>todo</var> in one sentence that starts
/// with <var>outcome</var>, what became of the install. The package manager prints it.
ClassMethod Refused(why As %String, todo As %String = "run the install again once that is put right", outcome As %String = "Contrast was not installed and nothing of this install was kept") As %Status [ Private ]
{
	Quit $$$ERROR($$$GeneralError, outcome_": "_why_"; "_todo)
}

/// The load mode an install asks for: <var>load</var> when given, else the environment's
/// <code>CONTRAST_LOAD_DATA</code>.
ClassMethod Asked(load As %String) As %String [ Private ]
{
	Quit $Select(load '= "": load, 1: $SYSTEM.Util.GetEnviron("CONTRAST_LOAD_DATA"))
}

/// When the data must not be loaded again with the mode <var>asked</var>: the sentence that names the mode the
/// instance was installed with and <var>asked</var>, with in <var>todo</var> the two ways on: install again with the
/// recorded mode, or install on a fresh instance to have <var>asked</var>; "" otherwise. That is once stages
/// <code>data</code> and <code>workspace</code> are both done, for a mode of <code>1</code> or <code>bom</code> other
/// than the recorded one: the workspace was built from that load, or without data when the recorded mode is
/// <code>0</code>. A mode of <code>0</code> loads nothing, so it is never refused.
ClassMethod Conflict(asked As %String, Output todo As %String) As %String [ Private ]
{
	Set todo = ""
	Quit:(asked'="1")&&(asked'="bom") ""
	Quit:'..TableExists() ""
	Quit:(..State("data")'="done")||(..State("workspace")'="done") ""
	Set recorded = ##class(Contrast.Stage.Data).Mode()
	Set:recorded="" recorded = "0"
	Quit:asked=recorded ""
	Set todo = "to keep this instance's data, install again with -Dload="_recorded_"; to have -Dload="_asked_", install on a fresh instance"
	If recorded = "0" {
		Quit "this instance was installed with -Dload=0, so its workspace was built without the sample data, and data is never loaded into it later"
	}
	Quit "this instance's data was loaded with -Dload="_recorded_" and this install asks for -Dload="_asked_", and the workspace built from that load is never loaded again"
}

/// The module's parameters as values that stand in for the environment when the settings are stored: <var>load</var>
/// for <code>CONTRAST_LOAD_DATA</code> and <var>demo</var> for <code>CONTRAST_DEMO</code>, each only when given.
ClassMethod Given(load As %String, demo As %String, Output given) [ Private ]
{
	Kill given
	Set:load'="" given("CONTRAST_LOAD_DATA") = load
	Set:demo'="" given("CONTRAST_DEMO") = demo
}

/// The rows an install on an existing instance writes inside the load. Stages <code>instance</code> and
/// <code>ipm</code> are <code>done</code>: the install checks passed before anything of ours loaded, and the package
/// manager is the one that runs this install. Stage <code>code</code> is <code>done</code> when its verify passes;
/// if the package manager does not list the module yet, its other checks decide and the stages' process verifies it
/// again after the load. A row already <code>done</code> is left as it is, so a second install changes none of them.
/// A later stage that failed at an earlier install waits again (<method>WaitAgain</method>).
ClassMethod InstallRows(started As %String) As %Status [ Private ]
{
	Set sc = $$$OK
	Try {
		If ..State("instance") '= "done" Do ..Record("instance", "done", "existing instance: the install checks passed", ..Now())
		If ..State("ipm") '= "done" {
			Do ..Record("ipm", "done", "package manager "_$Select(..ManagerVersion() '= "": ..ManagerVersion()_" ", 1: "")_"already installed", ..Now())
		}
		If ..State("code") '= "done" {
			If '..Call("Contrast.Stage.Code", "Verify", .detail) && ($Extract(detail, 1, $Length(##class(Contrast.Stage.Code).#NOTLISTED)) '= ##class(Contrast.Stage.Code).#NOTLISTED) {
				Set sc = $$$ERROR($$$GeneralError, "the application did not pass its checks after loading: "_detail)
				Quit
			}
			Do ..Record("code", "done", "application loaded", started)
		}
		Do ..WaitAgain()
	} Catch ex {
		Set sc = $$$ERROR($$$GeneralError, "the install's stage records could not be written: "_..Text(ex.AsStatus()))
	}
	Quit sc
}

/// For an install over one whose later stage failed: the row of each of stages <code>data</code>,
/// <code>workspace</code> and <code>product_loop</code> that is <code>failed</code> is set <code>pending</code> and
/// loses its detail, since the stages' process runs that stage again after this install. So neither the wait nor
/// readiness gives the earlier attempt's line as this install's, and the wait prints the stage's new line when it
/// ends. Throws when a row cannot be saved.
ClassMethod WaitAgain() [ Internal ]
{
	For stage = "data", "workspace", "product_loop" {
		Continue:..State(stage)'="failed"
		Set row = ..Row(stage), row.state = "pending"
		Do row.detail.Clear()
		$$$ThrowOnError(row.%Save())
	}
}

/// The state of a stage's row, or "" when it has none.
ClassMethod State(stage As %String) As %String [ Private ]
{
	Set row = ..Row(stage)
	Quit $Select($IsObject(row): row.state, 1: "")
}

/// How long the stages' process waits for the load that started it to commit or roll back, in seconds.
Parameter LOADWAIT = 3600;

/// How long an install waits for the stages of an earlier install to end before it refuses, in seconds.
Parameter BUSYWAIT = 10;

/// Writes the pending marker <code>^Contrast.Install("pending")</code> (the root, the two parameters and the time)
/// and starts <method>Later</method>. The marker's lock is taken and released inside the load's transaction, so it is
/// held until the load commits or rolls back, and the process waits for it. When the process cannot be started the
/// marker stays, and <method>ResumePending</method> starts it from <method>Wait</method> or the hand-off worker's
/// start.
ClassMethod Pend(root As %String, load As %String, demo As %String) As %Status [ Private ]
{
	Lock +^Contrast.Install("pending"):..#BUSYWAIT
	If '$Test {
		Quit ..Refused("the data and workspace stages of an earlier install are still running", "wait for them with do ##class(Contrast.Setup).Wait(), then run the install again", "Nothing of this install was kept")
	}
	Set ^Contrast.Install("pending") = $ListBuild(root, load, demo, ..Now())
	Lock -^Contrast.Install("pending")
	Job ##class(Contrast.Setup).Later()::10
	If '$Test {
		Do ##class(Contrast.Log).Write("warn", "stage_pending", "the process for the install's last stages could not be started; run do ##class(Contrast.Setup).Wait() to start them")
	}
	Quit $$$OK
}

/// Whether an install's later stages are pending: the marker is there while its load runs, until its stages'
/// process has run them, and after a restart that came first.
ClassMethod Pending() As %Boolean
{
	Quit ($Data(^Contrast.Install("pending")) # 2) = 1
}

/// The IPM route's restart path. With no pending marker it returns at once. With a marker whose lock is free (no load
/// and no stages' process holds it), it starts <method>Later</method> and returns at once, never running a stage in
/// its caller. Called by <method>Wait</method> and at the hand-off worker's start, outside any transaction; a
/// readiness request never calls it.
/// <p>The process it starts has its caller's rights, and the stages change the instance's security, web
/// applications and production, so it is started only for a caller that holds <code>%All</code>, as the install,
/// the production's own processes and the person who installed do. For any other caller the marker is left as it
/// is.</p>
ClassMethod ResumePending() As %Status
{
	If '..Pending() Quit $$$OK
	If $TLevel > 0 Quit $$$ERROR($$$GeneralError, "the pending install stages are never started inside a transaction")
	If '$ListFind($ListFromString($Roles), "%All") Quit $$$OK
	Lock +^Contrast.Install("pending"):0
	If '$Test Quit $$$OK
	Lock -^Contrast.Install("pending")
	Job ##class(Contrast.Setup).Later()::10
	If '$Test Quit $$$ERROR($$$GeneralError, "the process for the pending install stages could not be started")
	// Until the started process takes the lock, readiness would still say the stages wait to start: give it two
	// seconds, then drop a stored answer that may say so, under the store's own lock (DropReady).
	Set t0 = $ZHorolog
	While ..Pending() && '..Held() && (($ZHorolog - t0) < 2) { Hang 0.1 }
	Do ..DropReady()
	Quit $$$OK
}

/// Drops the stored readiness answer under the store's lock, waiting up to <var>wait</var> seconds for that lock, so
/// an answer another request is working out is stored before the drop, never after it. Returns 1 when it dropped it;
/// 0, with nothing dropped, when another process held the lock all that time. With <var>hold</var> the lock is kept,
/// for a caller that works out the fresh answer under it and then releases it.
ClassMethod DropReady(wait As %Integer = 10, hold As %Boolean = 0) As %Boolean [ Internal ]
{
	Lock +^Contrast.Health("ready"):wait
	Quit:'$Test 0
	Kill ^Contrast.Health("ready")
	Lock:'hold -^Contrast.Health("ready")
	Quit 1
}

/// The readiness answer a start on the Docker route waits for, worked out afresh, as the lines it prints:
/// <code>ok</code> alone when every check passes, otherwise the <code>contrast not ready: </code> line of each failing
/// check as <method>NotReady</method> words them, without its closing line, which names the package manager's command.
/// The stored answer is dropped under the store's lock, which is held until the fresh answer is stored, so an answer
/// another request worked out earlier is stored neither after the drop nor in place of this one. When another request
/// held the lock for <var>wait</var> seconds nothing is dropped, and the one line says so; the start asks again.
ClassMethod StartReadiness(wait As %Integer = 10) As %List [ Internal ]
{
	If '..DropReady(wait, 1) Quit $ListBuild("contrast not ready: another readiness check was still running after "_wait_" seconds: give the instance a minute")
	Set ok = 0, lines = ""
	Try {
		Set answer = ##class(Contrast.Health).Answer(), ok = (answer.state = "ok")
		Set:'ok lines = ..NotReady(answer)
	} Catch ex {
		Do ..LogFault("ready", ex.AsStatus())
		Set lines = $ListBuild("contrast not ready: "_..ReadWhy("the readiness answer could not be worked out"), "")
	}
	Lock -^Contrast.Health("ready")
	Quit:ok $ListBuild("ok")
	Quit $List(lines, 1, $ListLength(lines) - 1)
}

/// Whether another process holds the pending marker's lock: a load still running, or the process of the install's
/// last stages.
ClassMethod Held() As %Boolean [ Private ]
{
	Lock +^Contrast.Install("pending"):0
	If '$Test Quit 1
	Lock -^Contrast.Install("pending")
	Quit 0
}

/// The process of an install's later stages. It takes the marker's lock, so it waits until the load that wrote the
/// marker has committed or rolled back, and holds it while it works, so one run at a time. No marker means the load
/// rolled back (or another process already ran the stages), and it ends. Otherwise it verifies stage
/// <code>code</code> again, runs stages <code>data</code> (the load mode from <code>-Dload</code> when given),
/// <code>workspace</code> and <code>product_loop</code>, stopping at the first that fails, then the steps of every
/// start, and clears the marker whatever they found: a failed stage keeps its row, which readiness reports.
ClassMethod Later() [ Internal ]
{
	Lock +^Contrast.Install("pending"):..#LOADWAIT
	Quit:'$Test
	// Read before anything else is called: after a rollback the classes of a first install are gone.
	If '($Data(^Contrast.Install("pending"), marker) # 2) {
		Lock -^Contrast.Install("pending")
		Quit
	}
	Try {
		Do ..LaterStages($ListGet(marker, 2), $ListGet(marker, 3))
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "stage_pending_error", "the stages after code stopped on an error: "_..Text(ex.AsStatus()))
	}
	Kill ^Contrast.Install("pending")
	Lock -^Contrast.Install("pending")
}

/// The later stages of an install, with the module's parameters <var>load</var> and <var>demo</var>. Stage
/// <code>product_loop</code>, when it is done and its check fails on the build this install loaded, has its body run
/// again; the other done stages are only checked.
ClassMethod LaterStages(load As %String, demo As %String) [ Private ]
{
	Do ..Given(load, demo, .given)
	Do ..Stage("code", .result)
	Quit:result="failed"
	Do ..DataAgain(.result)
	Quit:result="failed"
	For stage = "data", "workspace", "product_loop" {
		// An install has just loaded the build, which may set the production's items otherwise than the build before:
		// a done stage product_loop whose check then fails has its body run again, as a Docker start that loaded a
		// changed build runs it, instead of stopping the install.
		Do ..Stage(stage, .result, , (stage = "product_loop"))
		Quit:result="failed"
	}
	Quit:result="failed"
	Do ..AtStart(.given)
}

/// Stage <code>data</code> once it is <code>done</code>, when an install asks a load mode (<code>1</code> or
/// <code>bom</code>) other than the one it ran with. Before stage <code>workspace</code> is done the stage is run again
/// with the new mode. After it the install itself refuses such a mode before anything changes; if the stages' process
/// still meets one, the data is not loaded again: the stage is recorded <code>failed</code> with the sentence of
/// <method>Conflict</method>, and <var>result</var> is <code>failed</code>. A mode of <code>0</code> loads nothing,
/// so it never asks for this.
ClassMethod DataAgain(Output result As %String) [ Private ]
{
	Set result = ""
	Quit:..State("data")'="done"
	Set asked = ..Setting("CONTRAST_LOAD_DATA")
	Set why = ..Conflict(asked, .todo)
	If why '= "" {
		Set result = "failed"
		Do ..Record("data", "failed", why_"; "_todo, ..Now())
		Quit
	}
	Quit:(asked'="1")&&(asked'="bom")
	Quit:asked=##class(Contrast.Stage.Data).Mode()
	Set row = ..Row("data")
	Set row.state = "pending"
	$$$ThrowOnError(row.%Save())
}

/// Waits for an install's later stages and then for readiness, at most <var>seconds</var>, printing one line per
/// stage as its row ends (<code>contrast stage &lt;stage&gt; &lt;state&gt; &lt;seconds&gt;s &lt;detail&gt;</code>)
/// and then its closing lines: <parameter>READY</parameter>; the stage that stopped the install and what to do; or,
/// when the stages are done and readiness still fails, the lines of <method>NotReady</method>. It first starts the
/// stages an install or a restart left waiting (<method>ResumePending</method>), which a readiness request never does,
/// then asks for readiness as a request does. When the start's last step (<method>AtStart</method>) failed when it last
/// ran and no stages wait, it runs that step again first, with the load mode and demo setting in force.
/// The last command of an install on an existing instance, run by whoever installed: the stages need the
/// <code>%All</code> role, so a user without it, when they still wait to start, is told so at once rather than left
/// waiting; while a process runs them any user waits as usual. A user who may not even read whether they wait is told
/// the same.
ClassMethod Wait(seconds As %Integer = 1200) As %Status
{
	Set t0 = $ZHorolog, printed = "", settled = "", sc = $$$OK
	Try {
		Set refused = ..Pending() && '$ListFind($ListFromString($Roles), "%All") && '..Held()
	} Catch {
		Set refused = 1
	}
	If refused {
		Write "contrast cannot start the install's last stages: they need the %All role, which this user has not; run this command as the user who installed Contrast", !
		Quit $$$ERROR($$$GeneralError, "the install's last stages need the %All role")
	}
	Set resumed = ..ResumePending()
	If $$$ISERR(resumed) {
		Write "contrast cannot wait here: ", ..Plain(resumed), "; run this command again", $Select($TLevel > 0: " outside any transaction", 1: ""), !
		Quit resumed
	}
	// The start's last step failed when it last ran, and no stages wait to run it: it runs again here, as a new start
	// runs it, so that putting right what its line said and running this command again is enough.
	If '..Pending() && ($Get(^Contrast.Config("atStart")) = "failed") && $ListFind($ListFromString($Roles), "%All") {
		Do ..Given(..Setting("CONTRAST_LOAD_DATA"), ..Setting("CONTRAST_DEMO"), .given)
		Do ..AtStart(.given)
	}
	For {
		Set answer = ##class(Contrast.Health).Answer()
		Do ..PrintStages(.printed, .failed)
		Set elapsed = $ZHorolog - t0
		Set:elapsed<0 elapsed = elapsed + 86400
		If '..Pending() {
			If failed '= "" {
				Write "contrast stopped at stage ", failed, ": do what the line above says, then run the install again", !
				Quit
			}
			If answer.state = "ok" {
				Write ..#READY, !
				Quit
			}
			If $ListLength(printed) = $Length(##class(Contrast.Health).#STAGES, ",") {
				Set:settled="" settled = elapsed
				If elapsed - settled >= ..#SETTLE {
					Do ..PrintNotReady(answer)
					Set sc = $$$ERROR($$$GeneralError, "not ready")
					Quit
				}
			}
		}
		If elapsed >= seconds {
			Write "contrast not ready after ", seconds, "s: the install's stages are still running; run this command again to keep waiting", !
			Set sc = $$$ERROR($$$GeneralError, "not ready")
			Quit
		}
		Hang 2
	}
	Quit $Select(failed '= "": $$$ERROR($$$GeneralError, "stopped at stage "_failed), 1: sc)
}

/// How long <method>Wait</method> waits for readiness once every stage is done, in seconds.
Parameter SETTLE = 60;

/// The last line of <method>Wait</method> once Contrast is ready, with the address in the words the README uses.
Parameter READY = "contrast ready: open /contrast/index.html at this instance's Management Portal address";

/// The last line of <method>Wait</method> when the stages are done and readiness still fails.
Parameter STOPPED = "contrast stopped before ready: do what the line above says, then run do ##class(Contrast.Setup).Wait()";

/// The first words of the last line of <method>Verify</method> when every part is in place and ready.
Parameter VERIFIED = "Contrast is installed and ready: ";

/// The first words of the last line of <method>Verify</method> when a part is missing or not ready.
Parameter UNVERIFIED = "Contrast is not ready: ";

/// What is installed and whether each part is ready, one plain line each, for the person who has just installed it:
/// the module and the package manager, Contrast's classes, the contest's 17 data files against their checksums and the
/// rows loaded from each, the first-start stages and every readiness check, the base plan's figures, the page's
/// address, with the web applications and the page's entry file checked as they are now, and the file that keeps the
/// generated passwords of Contrast's users. The classes' line says how many are the package's own and how many are
/// generated from them, since the uninstall counts only the first kind. The last line starts with
/// <parameter>VERIFIED</parameter> and gives the plan's figures, which on the supplied snapshot are the README's, or
/// with <parameter>UNVERIFIED</parameter> and the first part that is missing, and what to do.
/// <p>On the package manager's route, while the install's last stages wait or run, it first waits for them as
/// <method>Wait</method> does (at most <var>seconds</var>), printing its lines. On the Docker route the start has run
/// them, and it reports at once.</p>
/// <p>When every part is in place and ready, the lines of <method>TaskLines</method> follow the last line: what the
/// four contest tasks answer on this data, as a Docker start prints them after its ready line.</p>
/// <p>Returns an error status when a part is missing or not ready. With <var>exit</var> 1, as in
/// <code>iris session IRIS -U SC "##class(Contrast.Setup).Verify(1)"</code> from a shell, such a run also ends the
/// session with exit code 1, so the shell sees the failure; a terminal user calls it without, and keeps the
/// session.</p>
ClassMethod Verify(exit As %Boolean = 0, seconds As %Integer = 1200) As %Status
{
	Set sc = $$$OK
	Try {
		If (..Route() '= "docker") && ..Pending() Do ..Wait(seconds)
		// Worked out afresh: an answer stored while the wait's last stage still ran would show that stage as it was
		// then, not as its own line has just said.
		Do ..DropReady()
		Set answer = ##class(Contrast.Health).Answer()
		Set lines = ..VerifyLines(answer, .failed)
	} Catch ex {
		Set failed = ..ReadWhy("the installed parts could not be read"), lines = $ListBuild(..#UNVERIFIED_failed)
	}
	Set p = 0
	While $ListNext(lines, p, line) { Write line, ! }
	If failed '= "" {
		Set sc = $$$ERROR($$$GeneralError, failed)
		If exit Do $SYSTEM.Process.Terminate($JOB, 1)
	} Else {
		// Ready: what the four contest tasks answer on this data, as a Docker start says after its ready line.
		Set tasks = ..TaskLines(answer), p = 0
		While $ListNext(tasks, p, line) { Write line, ! }
	}
	Quit sc
}

/// The first words of each line of <method>TaskLines</method>, before the task's number.
Parameter TASK = "contrast task ";

/// What the four contest tasks answer on this instance's data, one short line each with its figure, as a list: the
/// lines a Docker start prints after its ready line and <method>Verify</method> after its last line. Each figure is
/// read where the page reads it, for the base workspace:
/// <ol><li>late deliveries by supplier: the share of deliveries late against the promised date, with its two counts,
/// then the supplier most often late with its shares against the date it promised and the date we asked for
/// (<method>MostOftenLate</method>), from the board's supplier figure (<method>Contrast.API.Board.Figures</method>);</li>
/// <li>the next lot to use, for the part of the page's own example of the lot API and one unit shipped on the planning
/// date: the part's name, the lot as the page names it (the first eight characters of its id) and the day it expires
/// (<method>Contrast.Engine.NextLots</method>, shaped by <method>Contrast.API.Board.NextLot</method>);</li>
/// <li>humidity alerts: the damp spell and its hours, as the page's chip says them, for the replay, or for
/// the live source while a spell goes on (<method>Contrast.Weather.Status.Read</method>);</li>
/// <li>the dashboard: the number of KPIs its readiness check counts and its address, once that check passes in
/// <var>answer</var>, the readiness answer (the stored one when none is given), which is when the page links to it.</li></ol>
/// A line whose figure cannot be read, or is not there yet, is left out, never guessed; it never throws.
ClassMethod TaskLines(answer As %DynamicObject = "") As %List
{
	Set lines = "", ws = ##class(Contrast.Stage.Workspace).#WORKSPACE
	Try {
		Set iter = ##class(Contrast.API.Board).Figures(ws).%GetIterator()
		While iter.%GetNext(, .figure) {
			Continue:figure.id'="supplier_on_time"
			Continue:figure.%GetTypeOf("bySupplier")'="object"
			Set late = figure.bySupplier.all.lateCommitted
			Continue:late.%GetTypeOf("tenths")'="number"
			Set line = ..#TASK_"1, late deliveries by supplier: "_..Share(late.tenths)_" late against the promised date ("_$FNumber(late.numerator, ",")_" of "_$FNumber(late.denominator, ",")_" deliveries)"
			// The rows come most often late first, so the first one is named, with its share against both dates.
			Set first = $Select(figure.bySupplier.%GetTypeOf("rows") = "array": figure.bySupplier.rows.%Get(0), 1: "")
			Set most = $Select($IsObject(first): ..MostOftenLate(first, ..#LINEMAX - $Length(line) - 2), 1: "")
			Set lines = lines_$ListBuild(line_$Select(most '= "": "; "_most, 1: ""))
		}
	} Catch {
	}
	Try {
		Set context = ##class(Contrast.Workspace).Context(ws)
		If $IsObject(context) {
			Set part = $Piece($Piece(##class(Contrast.API.Workspace).#LOTAPIEXAMPLE, "part=", 2), "&", 1)
			Set next = ##class(Contrast.API.Board).NextLot(context, ##class(Contrast.Engine).NextLots(ws, context.generation, part, 1, ""))
			If (next.%GetTypeOf("lot") = "object") && (next.lot.lotId '= "") && (next.lot.expiry '= "") {
				Set lines = lines_$ListBuild(..#TASK_"2, next lot to use: for "_next.partName_", lot "_$Extract(next.lot.lotId, 1, 8)_", which expires "_..DayOf(next.lot.expiry))
			}
		}
	} Catch {
	}
	Try {
		If $$$ISOK(##class(Contrast.Weather.Status).Read(ws, .status)) && $IsObject(status) && (status.%GetTypeOf("episode") = "object") {
			Set spell = status.episode, hours = +spell.hours
			// As the page's chip: no spell is said of readings that are missing or stale, the live source has one to show
			// only while it goes on, and the replay always shows its own.
			Set fresh = (status.freshness '= "none") && (status.freshness '= "stale")
			Set now = (status.source = "live") && (spell.state = "active")
			If fresh && (hours > 0) && ((status.source = "fixture") || now) {
				Set line = ..#TASK_"3, humidity alerts: damp spell"_$Select(now: " now", 1: "")_", "_hours_" hour"_$Select(hours = 1: "", 1: "s")
				Set lines = lines_$ListBuild(line_$Select(now: " (live)", 1: " (replay)"))
			}
		}
	} Catch {
	}
	Try {
		Set:'$IsObject(answer) answer = ##class(Contrast.Health).Stored(1)
		If (..Setting("CONTRAST_DEMO") '= "1") && ##class(Contrast.API.Workspace).DashboardAnswers(answer) {
			Set bi = ..CheckOf(answer, "bi"), kpis = 0
			Set:$IsObject(bi)&&(bi.%GetTypeOf("figures")="object") kpis = +bi.figures.kpis
			Set path = ##class(Contrast.Stage.Code).#BIAPP_##class(Contrast.API.Workspace).#DASHBOARDPAGE
			// On the Docker route the page's own address gives the host and the port; on the package manager's only
			// the reader knows them, so the address is said as the closing line says the page's.
			Set page = ##class(Contrast.Shortage).PageAddress("")
			Set address = $Select(..Route() = "docker": $Piece(page, "/contrast/", 1)_path, 1: path_" at this instance's Management Portal address")
			Set:kpis>0 lines = lines_$ListBuild(..#TASK_"4, dashboard: "_kpis_" KPIs, "_address)
		}
	} Catch {
	}
	Quit lines
}

/// A share given in tenths of a percent, as the page writes it: <code>404</code> is <code>40.4%</code>.
ClassMethod Share(tenths As %Integer) As %String [ Private ]
{
	Quit (tenths \ 10)_"."_(tenths # 10)_"%"
}

/// The half of task line 1 that names the supplier most often late, <var>row</var> of the board's supplier figure, with
/// its share late against the date it promised and against the date we asked for, in at most <var>room</var>
/// characters: the words of the board's headline when they fit, else the tile's shorter ones; "" when neither fits or
/// a figure is missing. The figures and the name are never cut.
ClassMethod MostOftenLate(row As %DynamicObject, room As %Integer) As %String
{
	Quit:'$IsObject(row) ""
	Quit:(row.%GetTypeOf("lateCommitted")'="object")||(row.%GetTypeOf("lateRequested")'="object") ""
	Set promised = row.lateCommitted.tenths, asked = row.lateRequested.tenths
	Quit:(promised="")||(asked="")||(row.supplierName="") ""
	Set start = "most often late: "_row.supplierName_", "_..Share(promised)_" after "
	For end = "the date it promised, "_..Share(asked)_" after the date we asked for", "its promise, "_..Share(asked)_" after our date" {
		Quit:$Length(start_end)'>room
	}
	Quit $Select($Length(start_end) '> room: start_end, 1: "")
}

/// The day of a date-time written <code>YYYY-MM-DD</code> first, as a reader writes it: <code>1 Jan 2027</code>.
ClassMethod DayOf(when As %String) As %String [ Private ]
{
	Set day = $ZDate($ZDateH($Extract(when, 1, 10), 3), 2, , 4)
	Quit +$Piece(day, " ", 1)_" "_$Piece(day, " ", 2, 3)
}

/// The lines of <method>Verify</method> for the readiness answer <var>answer</var>, as a list; <var>failed</var> is
/// the first part found missing or not ready, empty when there is none. Each line starts with
/// <code>contrast verify: </code>, and the last is the closing line.
ClassMethod VerifyLines(answer As %DynamicObject, Output failed As %String) As %List [ Internal ]
{
	Set failed = "", lines = "", say = "contrast verify: "
	// The module, as the package manager lists it, and the route that installed it.
	Set version = ..ModuleVersion("contrast"), manager = ..ManagerVersion()
	If version = "" {
		Set:failed="" failed = "the package manager does not list the module contrast in namespace "_$Namespace_": run the install again"
		Set lines = lines_$ListBuild(say_"module contrast: missing: the package manager does not list it in namespace "_$Namespace)
	} Else {
		Set lines = lines_$ListBuild(say_"module contrast "_version_" in namespace "_$Namespace_", "_$Select(..Route() = "docker": "loaded by Contrast's Docker start", 1: "installed by the package manager")_$Select(manager '= "": " (IPM "_manager_")", 1: ""))
	}
	// Contrast's classes: every one defined is compiled. The test classes are not part of the package.
	Set where = "Name %STARTSWITH 'Contrast.' AND NOT Name %STARTSWITH 'Contrast.Test.'"
	Set defined = ..CountOf("SELECT COUNT(*) AS n FROM %Dictionary.ClassDefinition WHERE "_where)
	Set compiled = ..CountOf("SELECT COUNT(*) AS n FROM %Dictionary.CompiledClass WHERE "_where)
	If (defined = 0) || (compiled < defined) {
		Set:failed="" failed = "only "_compiled_" of Contrast's "_defined_" classes are compiled: run the install again"
		Set lines = lines_$ListBuild(say_"classes: "_compiled_" of "_defined_" compiled")
	} Else {
		// The package's own classes, one for each of its files, and the ones its cubes and tables generate from them.
		// The uninstall counts the first kind, less the class that runs it, which the package manager removes after it.
		Set own = ..CountOf("SELECT COUNT(*) AS n FROM %Dictionary.ClassDefinition WHERE "_where_" AND GeneratedBy IS NULL")
		Set lines = lines_$ListBuild(say_"classes: "_compiled_" of "_defined_" compiled"_$Select((own > 0) && (own < defined): ": "_own_" of the package and "_(defined - own)_" generated from them", 1: ""))
	}
	// The contest's data files, one line each: the file against SHA256SUMS, and the rows of its table against the
	// snapshot's. Whether those rows are right for the load mode is the data check's to judge, further down.
	Set folder = ##class(Contrast.Stage.Data).Folder(), files = ##class(Contrast.Import.Check).Files()
	Set data = ..CheckOf(answer, "data"), counts = $Select($IsObject(data) && $IsObject(data.figures): data.figures, 1: {})
	// How many of the files are in the folder, so a folder without them never reads as holding them.
	Set present = 0, iter = files.%GetIterator()
	While iter.%GetNext(, .file) { Set:##class(%File).Exists(folder_file.file) present = present + 1 }
	Set lines = lines_$ListBuild(say_"data files: "_present_" of "_files.%Size()_" present in "_folder)
	Set differ = "", iter = files.%GetIterator()
	While iter.%GetNext(, .file) {
		Try {
			Set wrong = ##class(Contrast.Import.Check).Mismatched(folder, file.file)
		} Catch {
			Set wrong = file.file_" (SHA256SUMS unreadable)"
		}
		Set:wrong'="" differ = differ_$Select(differ = "": "", 1: ", ")_file.file
		Set n = counts.%Get(file.table)
		Set rows = "SC_Data."_file.table_" "_$Select(n = "": "not counted", 1: n_" rows")_$Select(n = file.rows: ", the snapshot's", 1: ", the snapshot has "_file.rows)
		Set lines = lines_$ListBuild(say_"file "_file.file_": "_$Select(wrong = "": "matches SHA256SUMS", 1: "missing or different from SHA256SUMS")_"; "_rows)
	}
	If differ '= "" {
		// A stage data that failed says itself why the files are not there and what to do, so the last line gives its
		// own line: the files' count alone would send the reader back to the install that has just failed.
		Set stopped = ..DataStopped(data)
		Set:failed="" failed = $Select(stopped '= "": stopped, 1: ..FilesFailed(differ, files.%Size(), ..TableExists() && (..State("data") = "done")))
	}
	// The first-start stages and the readiness checks, in their order.
	Set stages = "", iter = answer.stages.%GetIterator()
	While iter.%GetNext(, .stage) {
		Set stages = stages_$Select(stages = "": "", 1: ", ")_stage.stage_" "_stage.state
		If (stage.state '= "done") && (failed = "") Set failed = "stage "_stage.stage_" is "_stage.state_": run do ##class(Contrast.Setup).Wait(), which says what to do"
	}
	Set lines = lines_$ListBuild(say_"stages: "_stages)
	Set iter = answer.checks.%GetIterator()
	While iter.%GetNext(, .check) {
		Set name = ..PlainName(check.id), detail = ..Uncoded(..OneLine(check.detail))
		// A ready data check does not say how many of the data's checks passed; stage data's own line does.
		Set:(check.id="data")&&(check.state="pass")&&(detail'[": ")&&$$$ISOK(##class(Contrast.Stage.Data).Report(.report)) detail = $ZStrip(detail, ">", ".")_"; "_..Brief("data", report.%ToJSON())
		Set lines = lines_$ListBuild(..Fit(say_name_": "_$Select(check.state = "pass": "ready", 1: "not ready")_": ", detail))
		If (check.state '= "pass") && (failed = "") Set failed = name_": "_detail
	}
	// The base plan's figures, and the page.
	Set plan = ..BasePlan()
	If $IsObject(plan) {
		Set figures = plan.openOrders_" open orders, "_plan.readyOrders_" ready to pack, "_(plan.openOrders - plan.readyOrders)_" not ready ("_plan.shortOrders_" short, "_plan.noLastingStockOrders_" whose stock expires too soon), "_plan.releasedOrders_" released"
		Set lines = lines_$ListBuild(say_"plan "_plan.id_" for "_plan.day_": "_figures)
	} Else {
		Set:failed="" failed = "the base workspace has no plan: run do ##class(Contrast.Setup).Wait(), which says what to do"
		Set lines = lines_$ListBuild(say_"plan: missing")
	}
	// The page is checked as it is now, with the install's own check, rather than read from stage code's stored
	// state: its folder or its entry file may have gone since that stage ran.
	Set page = $Replace(##class(Contrast.Shortage).PageAddress(""), "#/shortages/", "")
	Set missing = ##class(Contrast.Stage.Code).WebAppsHold()
	If missing = "" {
		Set lines = lines_$ListBuild(say_"page: "_page)
	} Else {
		Set:failed="" failed = missing
		// The page's line says what is wrong, its folder whole; what to do is the last line's when the page is the
		// first thing found not ready, as on the other lines.
		Set pageWrong = $Piece(missing, ": ", 1, $Length(missing, ": ") - 1)
		Set lines = lines_$ListBuild(..Fit(say_"page: "_page_": not ready: ", $Select(pageWrong '= "": pageWrong, 1: missing)))
	}
	// Where the generated passwords of Contrast's users are kept, by the file's whole path: the dashboard asks for one.
	Set users = ##class(Contrast.Stage.Code).UsersFile()
	If ##class(%File).Exists(users) Set lines = lines_$ListBuild(say_"passwords: contrast_viewer's, for the dashboard, and those of Contrast's other users are in "_users)
	If failed '= "" Quit lines_$ListBuild(..Fit(..#UNVERIFIED, failed))
	Quit lines_$ListBuild(..#VERIFIED_plan.openOrders_" open orders, "_plan.readyOrders_" ready to pack and "_(plan.openOrders - plan.readyOrders)_" not ready on "_plan.day_" (plan "_plan.id_"); open "_page)
}

/// The line of a stage <code>data</code> that failed, whole, as the readiness check <var>check</var> (check
/// <code>data</code>) carries it after the words <code>stage data not done: </code>; "" when the check carries none.
ClassMethod DataStopped(check As %DynamicObject) As %String [ Private ]
{
	If '$IsObject(check) Quit ""
	Set opening = "stage data not done: ", detail = ..Uncoded(..OneLine(check.detail))
	If $Extract(detail, 1, $Length(opening)) '= opening Quit ""
	Quit $ZStrip($Extract(detail, $Length(opening) + 1, *), "<>W")
}

/// The first part <method>VerifyLines</method> names when the contest's data files that <var>differ</var> lists
/// (comma separated, of <var>total</var>) are missing or differ from <code>SHA256SUMS</code>, and what to do, unless
/// stage <code>data</code> failed and says it itself (<method>DataStopped</method>). One file
/// is named by itself; of several, the count and the first, so that the last line keeps within
/// <parameter>LINEMAX</parameter> and never cuts a file's name, and the folder is left to the data files' own line. What
/// to do is in the words of the route in use: on the Docker route the files come with the image, which holds the copies
/// it checked when it was built, so the container is made again from it. On the package manager's route stage data
/// downloads the files that are missing when it runs: while it has not loaded the data (<var>loaded</var> 0), the
/// install again; once it has, an install again finds it done and does not run it, so a fresh instance's install.
ClassMethod FilesFailed(differ As %String, total As %Integer, loaded As %Boolean = 0) As %String [ Internal ]
{
	Set count = $Length(differ, ","), first = $ZStrip($Piece(differ, ",", 1), "<>W")
	Set which = $Select(count = 1: first, 1: count_" of "_total_" files, first "_first)
	If ..Route() = "docker" Quit "the contest's data files are missing or differ from SHA256SUMS ("_which_"): run docker compose up -d --force-recreate --wait"
	Quit "the contest's data files are missing or differ from SHA256SUMS ("_which_"): "_$Select(loaded: "install on a fresh instance with -Dload=1", 1: "run the install again with -Dload=1")
}

/// The readiness check <var>id</var> of <var>answer</var>, or "" when the answer has none.
ClassMethod CheckOf(answer As %DynamicObject, id As %String) As %DynamicObject [ Private ]
{
	Set iter = answer.checks.%GetIterator()
	While iter.%GetNext(, .check) { Quit:check.id=id }
	Quit $Select($IsObject($Get(check)) && (check.id = id): check, 1: "")
}

/// The count one <code>COUNT(*) AS n</code> statement gives; 0 when it fails.
ClassMethod CountOf(sql As %String) As %Integer [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
	Quit $Select((rs.%SQLCODE >= 0) && rs.%Next(): +rs.%Get("n"), 1: 0)
}

/// The base workspace's current plan with its figures and its planning day as a reader writes it
/// (<code>Fri 11 Dec 2026</code>), or "" when there is none.
ClassMethod BasePlan() As %DynamicObject [ Private ]
{
	Set sql = "SELECT p.id, p.planningDate, p.openOrders, p.readyOrders, p.shortOrders, p.noLastingStockOrders, p.releasedOrders FROM Contrast_Data.PlanRun p JOIN Contrast_Data.Workspace w ON w.id = p.workspaceId AND w.currentPlanId = p.id WHERE w.id = ?"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, ##class(Contrast.Stage.Workspace).#WORKSPACE)
	If (rs.%SQLCODE < 0) || 'rs.%Next() Quit ""
	Set plan = {"id": (rs.%Get("id"))}, day = rs.%Get("planningDate")
	For column = "openOrders", "readyOrders", "shortOrders", "noLastingStockOrders", "releasedOrders" {
		Do plan.%Set(column, +rs.%Get(column), "number")
	}
	Do plan.%Set("day", $ZDate(day, 11)_" "_$ZDate(day, 2))
	Quit plan
}

/// Prints the line of each stage whose row has ended and was not printed yet, in order, up to the first one not ended
/// or, while an install's last stages wait or run, not yet checked by that install (<method>Unchecked</method>);
/// <var>printed</var> lists the stages printed, <var>failed</var> is the first failed one.
ClassMethod PrintStages(ByRef printed As %List, Output failed As %String) [ Private ]
{
	Set failed = ""
	Quit:'..TableExists()
	Set stages = ##class(Contrast.Health).#STAGES
	// While an install's last stages wait or run: when that install wrote its marker.
	Set since = $ListGet($Get(^Contrast.Install("pending")), 4)
	For i = 1:1:$Length(stages, ",") {
		Set stage = $Piece(stages, ",", i), row = ..Row(stage)
		Quit:'$IsObject(row)
		Quit:(row.state'="done")&&(row.state'="failed")
		Quit:..Unchecked(stage, row.state, row.endedAt, since)
		If row.state = "failed" Set failed = stage
		If '$ListFind(printed, stage) {
			Set printed = printed_$ListBuild(stage), detail = ""
			Do row.detail.Rewind()
			While 'row.detail.AtEnd { Set detail = detail_row.detail.Read(32000) }
			Try {
				Set took = $System.SQL.Functions.DATEDIFF("s", row.startedAt, row.endedAt)
			} Catch {
				Set took = 0
			}
			Write "contrast stage ", stage, " ", row.state, " ", +took, "s ", ..Brief(stage, detail), !
		}
		Quit:failed'=""
	}
}

/// Whether the line of <var>stage</var> waits for the stages' process of the install that wrote its marker at
/// <var>since</var> ("" when no install's stages wait or run): a stage after <code>code</code> whose row is
/// <code>done</code> and ended before that install began. Its row is from an earlier install, and this install's
/// process checks it again, or runs it again, before the line is true of this install; a row it has written since,
/// done or failed, is printed at once.
ClassMethod Unchecked(stage As %String, state As %String, endedAt As %String, since As %String) As %Boolean [ Internal ]
{
	If (since = "") || (state '= "done") || '$ListFind($ListBuild("data", "workspace", "product_loop"), stage) Quit 0
	Quit since ] endedAt
}

/// Prints the lines of <method>NotReady</method> for <var>answer</var>.
ClassMethod PrintNotReady(answer As %DynamicObject) [ Private ]
{
	Set lines = ..NotReady(answer), p = 0
	While $ListNext(lines, p, line) { Write line, ! }
}

/// The lines that end a wait whose stages are done while readiness still fails, as a list: one
/// <code>contrast not ready: </code> line for each failing check of <var>answer</var>, in plain words and with the one
/// thing to do, then <parameter>STOPPED</parameter>. A check's own sentence is given as it is, without a status code.
/// The few results the
/// readiness answer gives in its own short words are said as <code>&lt;plain name&gt;: &lt;what is wrong&gt;: &lt;what
/// to do&gt;</code>, with the check's plain name (<method>PlainName</method>), never its id: a check this build does
/// not hold reads <code>&lt;plain name&gt;: not in this build</code>.
ClassMethod NotReady(answer As %DynamicObject) As %List [ Internal ]
{
	Set lines = ""
	Set iter = answer.checks.%GetIterator()
	While iter.%GetNext(, .check) {
		Continue:check.state="pass"
		Set name = ..PlainName(check.id), detail = ..Uncoded(..OneLine(check.detail))
		If detail = "not built" {
			Set detail = name_": not in this build"
		} ElseIf detail = "timed out" {
			Set detail = name_": took longer than "_##class(Contrast.Health).#CHECKSECONDS_" seconds to answer: give the instance a minute"
		} ElseIf detail = "The check stopped with an error." {
			Set place = ..WhereToLook("")
			Set detail = name_": stopped with an error"_$Select(place '= "": ": read its name in "_place, 1: ", and the error could not be written down, since "_..Missing("Contrast.Log"))
		} ElseIf detail = "" {
			Set detail = name_": not ready yet: give the instance a minute"
		} ElseIf check.id = "bi" {
			Set detail = name_": "_..Dashboards(detail)
		}
		Set lines = lines_$ListBuild(..Fit("contrast not ready: ", detail))
	}
	Quit lines_$ListBuild(..#STOPPED)
}

/// Check <code>bi</code>'s own sentence <var>detail</var> as the reader of a not-ready line needs it: what is wrong,
/// then the one thing to do. A cube or a KPI that the last stage makes is made again by a start of Contrast on the
/// Docker route and by the install on the package manager's; a pivot or the dashboard comes with the dashboard's
/// class, so its file is put back; a KPI list that does not answer or cube changes still waiting need a minute.
ClassMethod Dashboards(detail As %String) As %String
{
	Set why = $ZStrip(detail, ">", "."), file = "src/Contrast/BI/Dashboard.cls"
	// Only a first word in sentence case loses its capital, so "KPI" stays as it is.
	If $Extract(why, 2) ? 1L Set why = $ZConvert($Extract(why), "L")_$Extract(why, 2, *)
	If (why ? 1"cube ".E1" is not built") || (why = "the count of delivered shipments could not be read") Quit why_": "_..LastStage("builds it")
	If why ? 1"KPI ".E1" is not posted" Quit why_": "_..LastStage("posts it")
	If (why ? 1"pivot ".E1" is missing") || (why ? 1"the dashboard ".E1" is missing") Quit why_": "_..PutBack(file)
	Quit why_": give the instance a minute"
}

/// What has the last stage make a part of the dashboards again, in the words of the route in use: a new start of
/// Contrast on the Docker route, the install on the package manager's. <var>does</var> says what it does to it.
ClassMethod LastStage(does As %String) As %String
{
	If ..Route() = "docker" Quit "start Contrast again, and its last stage "_does
	Quit "run the install again, which "_does
}

/// The longest a line for the reader may be, its prefix included: one line, ending with what the reader can do.
Parameter LINEMAX = 200;

/// <var>prefix</var> and <var>detail</var> as one line of at most <var>max</var> characters
/// (<parameter>LINEMAX</parameter> when ""). A detail is "what is wrong: what to do"; when the line would be longer,
/// what is wrong is cut and marked with "...", so the line still ends with what to do. A remedy of several sentences too
/// long to leave room for the first words keeps as many of its first sentences as do; only a remedy whose first sentence
/// is too long is cut itself. The remedy is what follows the last ": ", since what is wrong may quote an error that
/// holds one, and no remedy does.
ClassMethod Fit(prefix As %String, detail As %String, max As %Integer = "") As %String
{
	Set detail = ..OneLine(detail)
	Set:max="" max = ..#LINEMAX
	Quit:(($Length(prefix) + $Length(detail)) '> max) prefix_detail
	Set parts = $Length(detail, ": ")
	Set wrong = $Piece(detail, ": ", 1, parts - 1), fix = $Piece(detail, ": ", parts)
	Set:parts<2 wrong = detail, fix = ""
	Set room = max - $Length(prefix) - $Length(fix) - 5
	If (fix '= "") && (room < 20) && (fix [ ". ") {
		// Such as the download's line on the package manager's route: the command to run again, then the by-hand route.
		Set first = ""
		For i = 1:1:$Length(fix, ". ") - 1 {
			Set try = $Piece(fix, ". ", 1, i)_"."
			Quit:((max - $Length(prefix) - $Length(try) - 5) < 20)
			Set first = try
		}
		If first '= "" {
			Set fix = first, room = max - $Length(prefix) - $Length(fix) - 5
			Quit:(($Length(prefix) + $Length(wrong) + 2 + $Length(fix)) '> max) prefix_wrong_": "_fix
		}
	}
	If (fix '= "") && (room >= 20) Quit prefix_$ZStrip($Extract(wrong, 1, room), ">W")_"...: "_fix
	Quit $Extract(prefix_detail, 1, max - 3)_"..."
}

/// The plain name of readiness check <var>id</var>, as a reader of the wait's lines knows the part it checks.
ClassMethod PlainName(id As %String) As %String [ Private ]
{
	Quit $Case(id,
		"data": "the contest data",
		"python": "the allocation engine",
		"plan": "the base workspace's plan",
		"bi": "the analytics dashboards",
		"production": "Contrast's items in Supply Chain Orchestrator's production",
		"handoffs": "the hand-offs to Supply Chain Orchestrator",
		"mode": "the settings in force",
		: "one of Contrast's own checks")
}

/// Calls one step method of <class>Contrast.Stage.Code</class>; a step that does not exist is not built.
ClassMethod Step(method As %String, root As %String) As %Status [ Private ]
{
	If '##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Stage.Code||"_method) {
		Quit $$$ERROR($$$GeneralError, ..Missing("Contrast.Stage.Code"))
	}
	Try {
		Set sc = $ClassMethod("Contrast.Stage.Code", method, root)
	} Catch ex {
		Do ..LogFault("stage_code_error", ex.AsStatus())
		Set sc = $$$ERROR($$$GeneralError, ..ReadWhy("an install step stopped on an error"))
	}
	Quit sc
}

/// Called last at every start. Sets the product API credential again, renews the kept verdict on the client SSL
/// configuration (<method>KeepClientSSL</method>), sets the analysis interval, then stores the
/// settings in force, and then marks the newest damp spell for the weather source in use, which reads the stored
/// settings, and sets the dashboard's damp spells to that source, so a later compile of the dashboard's class does not
/// leave them on the fixture (a failure of that is not the start's), and last makes, updates or removes the report's
/// read-only account by its password setting (<method>Contrast.Report.Account.AtStart</method>), and then starts the
/// job that makes the base runs in Supply Chain Orchestrator when <code>CONTRAST_SCO_BASE_RUN</code> is 1
/// (<method>Contrast.SAM.Runs.BaseRunAtStart</method>, which never fails the start); the settings are stored whatever the first two lines found. The outcome is kept as the last
/// start's status in <code>^Contrast.Config("atStart")</code>: <code>ok</code>, or <code>failed</code> with the
/// sentence the returned error carries in <code>^Contrast.Config("atStart", "detail")</code>, and the time in
/// <code>^Contrast.Config("atStart", "at")</code>. On an install on an existing instance it is called by the process
/// of the later stages, and <var>given</var> holds the module's parameters, as <method>StoreSettings</method> takes them.
ClassMethod AtStart(ByRef given) As %Status
{
	Set credential = ##class(Contrast.Stage.Code).Step3Credential("/opt/contrast/app/")
	Do ..KeepClientSSL()
	Set interval = ##class(Contrast.Stage.ProductLoop).StepInterval(.intervalDetail)
	Set sc = ..StoreSettings(.given)
	Set newest = ##class(Contrast.Weather.Episodes).AtStart()
	Do ##class(Contrast.BI.Dashboard).FollowSource(##class(Contrast.Weather.Status).SourceInUse())
	Set report = ##class(Contrast.Report.Account).AtStart()
	Do ##class(Contrast.SAM.Runs).BaseRunAtStart()
	If $$$ISERR(credential) {
		Set sc = $$$ERROR($$$GeneralError, "the product's own API sign-in could not be set at this start")
	} ElseIf $$$ISERR(interval) {
		Set sc = $$$ERROR($$$GeneralError, intervalDetail)
	}
	If $$$ISOK(sc) && $$$ISERR(newest) Set sc = $$$ERROR($$$GeneralError, "the newest damp spell could not be marked for the weather source in use")
	If $$$ISOK(sc) && $$$ISERR(report) Set sc = $$$ERROR($$$GeneralError, ..Plain(report))
	Do ..KeepAtStart(sc)
	Quit sc
}

/// Keeps <method>AtStart</method>'s outcome for the readiness answer. A failure to keep it is not a failure of the
/// start, so nothing is thrown.
ClassMethod KeepAtStart(sc As %Status) [ Private ]
{
	Try {
		Kill ^Contrast.Config("atStart")
		Set ^Contrast.Config("atStart") = $Select($$$ISOK(sc): "ok", 1: "failed")
		If $$$ISERR(sc) Set ^Contrast.Config("atStart", "detail") = ..Text(sc)
		Set ^Contrast.Config("atStart", "at") = ..Now()
	} Catch {
	}
}

/// The stage runner's view of a stage's record: writes <code>contrast-state: </code> and the row's state, empty when
/// the stage has no row or the table does not exist yet, or <code>error</code> and the reason when the row cannot be
/// read.
ClassMethod Recorded(stage As %String)
{
	Set state = ""
	Try {
		If ..TableExists() {
			Set row = ..Row(stage)
			Set:$IsObject(row) state = row.state
		}
	} Catch ex {
		Do ..LogFault("stage_record_error", ex.AsStatus())
		Set state = "error "_..ReadWhy("the record of the install's stages could not be read")
	}
	Write !, "contrast-state: ", state, !
}

/// Writes the stage's row <code>running</code> before its body is called: the attempt goes up by one.
ClassMethod Begin(stage As %String)
{
	Set result = "ok"
	Try {
		Do ..Running(stage)
	} Catch ex {
		Set result = "error "_..Text(ex.AsStatus())
	}
	Write !, "contrast-result: ", result, !
}

/// Writes the row <code>running</code>, as <method>Begin</method> says; throws when it cannot be saved.
ClassMethod Running(stage As %String) [ Private ]
{
	Set row = ..Row(stage, 1)
	Set row.state = "running", row.attempt = row.attempt + 1, row.startedAt = ..Now(), row.endedAt = ""
	Do row.detail.Clear()
	Do ..Versions(row)
	$$$ThrowOnError(row.%Save())
}

/// Writes the stage's row <code>done</code> or <code>failed</code> with the detail its body returned, and one
/// <code>info</code> log line. A row that <method>Begin</method> left <code>running</code> keeps its attempt and start;
/// a body that ran before the table existed passes its <var>startedAt</var>, and the attempt goes up by one; a verify
/// alone passes none. Writes <code>contrast-result: </code> and the state recorded.
ClassMethod End(stage As %String, state As %String, detail As %String = "", startedAt As %String = "", endedAt As %String = "")
{
	Set result = state
	Try {
		Do ..Record(stage, state, detail, startedAt, endedAt)
	} Catch ex {
		Set result = "error "_..Text(ex.AsStatus())
	}
	Write !, "contrast-result: ", result, " ", ..OneLine(detail), !
}

/// The stages after stage <code>code</code>, whose bodies are classes of <class>Contrast.Stage</class>; for stage
/// <code>code</code>, only the check of a row that is <code>done</code>. A done stage whose verify passes is skipped and
/// its row is left as it is; a done stage whose verify fails is marked failed, unless <var>again</var> is 1, when its
/// body is called again as for any other stage; any other stage has its body called again. Writes
/// <code>contrast-result: </code> with <code>done</code>, <code>failed</code> or <code>skipped</code> and the detail.
ClassMethod RunStage(stage As %String, again As %Boolean = 0)
{
	Do ..Stage(stage, .result, .detail, again)
	Write !, "contrast-result: ", result, " ", ..Shown(stage, result, detail), !
}

/// The detail of a stage that is already done and whose check passed, the same for every stage on every route.
Parameter SKIPPED = "already done, checked";

/// The detail a stage's progress line gives for <var>result</var>: <parameter>SKIPPED</parameter> for a stage
/// skipped, else <method>Brief</method>'s.
ClassMethod Shown(stage As %String, result As %String, detail As %String) As %String
{
	Quit:result="skipped" ..#SKIPPED
	Quit ..Brief(stage, detail)
}

/// What <method>RunStage</method> does, with no output: <var>result</var> is <code>done</code>, <code>failed</code>
/// or <code>skipped</code> and <var>detail</var> the stage's detail. With <var>again</var> 1, a done stage whose verify
/// fails has its body called again instead of being marked failed.
ClassMethod Stage(stage As %String, Output result As %String, Output detail As %String, again As %Boolean = 0) [ Private ]
{
	Set result = "", detail = ""
	Try {
		Set class = ..BodyClass(stage)
		If class = "" {
			Set result = "failed", detail = "scripts/first-start.sh asks for a stage "_stage_", which this build does not have: "_..PutBack("scripts/first-start.sh")
			Quit
		}
		Set row = $Select(..TableExists(): ..Row(stage), 1: "")
		If $IsObject(row) && (row.state = "done") {
			Set t0 = $ZHorolog
			If ..Call(class, "Verify", .detail) {
				Set result = "skipped"
				Do ..LogStage(stage, result, $ZHorolog - t0)
				Quit
			}
			If 'again {
				Set result = "failed"
				Do ..Record(stage, result, detail, , , $ZHorolog - t0)
				Quit
			}
			Set detail = ""
		}
		If stage = "code" {
			Set result = "failed", detail = "stage code has not finished on this instance: "_$Select(..Route() = "docker": "start Contrast again, so that it runs", 1: "run the install again")
			Quit
		}
		// In test mode only, the fail point stage_<stage> stops the stages before this one runs, as a stage that
		// failed: the point is removed, so the next install or start runs the stage.
		If (..Setting("CONTRAST_TEST_MODE") = "1") && $Data(^Contrast.TestFailAt("stage_"_stage)) {
			Kill ^Contrast.TestFailAt("stage_"_stage)
			Set result = "failed", detail = "stopped before it ran, at the test fail point stage_"_stage_": the next install or start runs it"
			Do ..Record(stage, result, detail)
			Quit
		}
		Do ..Running(stage)
		Set mode = $Select(stage = "data": ..Setting("CONTRAST_LOAD_DATA"), 1: "")
		Set ok = ..Call(class, "Run", .detail, mode)
		If ok {
			Set ok = ..Call(class, "Verify", .checked)
			Set:'ok detail = checked
		}
		Set result = $Select(ok: "done", 1: "failed")
		Do ..Record(stage, result, detail)
		If (stage = "data") && 'ok Do ..LogChecks(detail)
	} Catch ex {
		Do ..LogFault("stage_"_stage_"_error", ex.AsStatus())
		Set result = "failed", detail = ..ReadWhy("stage "_stage_" stopped on an error")
		Try {
			Do ..Record(stage, "failed", detail)
		} Catch {
		}
	}
}

/// One <code>warn</code> line naming each failed check of stage <code>data</code>'s report with what it expected and
/// found, so the place <method>Brief</method> points to holds them. Nothing when the detail is not a report.
ClassMethod LogChecks(detail As %String) [ Private ]
{
	Try {
		Quit:$Extract($ZStrip(detail, "<W"))'="{"
		Set report = {}.%FromJSON(detail), line = ""
		Quit:'$IsObject(report.checks)
		Set iter = report.checks.%GetIterator()
		While iter.%GetNext(, .check) {
			Continue:check.result="passed"
			Set expected = check.expected, actual = check.actual
			Set:$IsObject(expected) expected = expected.%ToJSON()
			Set:$IsObject(actual) actual = actual.%ToJSON()
			Set line = line_$Select(line = "": "", 1: "; ")_check.id_" expected "_expected_", found "_actual
		}
		Quit:line=""
		Do ##class(Contrast.Log).Write("warn", "stage_data_checks", "failed checks: "_$Extract(line, 1, 1500))
	} Catch {
	}
}

/// After a stage whose body is a script (stage <code>code</code>): a non-zero <var>exitCode</var> is failed with the
/// script's detail; otherwise the stage's verify decides. <var>startedAt</var> is when the script started. Writes the
/// row and <code>contrast-result: </code> as <method>RunStage</method> does.
ClassMethod AfterScript(stage As %String, exitCode As %Integer, detail As %String, startedAt As %String = "")
{
	Set result = "failed"
	Try {
		If +exitCode = 0 {
			If ..Call(..BodyClass(stage), "Verify", .checked) {
				Set result = "done"
			} Else {
				Set detail = checked
			}
		}
		Do ..Record(stage, result, detail, startedAt)
	} Catch ex {
		Do ..LogFault("stage_"_stage_"_error", ex.AsStatus())
		Set result = "failed", detail = ..ReadWhy("stage "_stage_" could not be recorded")
	}
	Write !, "contrast-result: ", result, " ", ..OneLine(detail), !
}

/// For a stage whose verify the runner made itself (stages <code>instance</code> and <code>ipm</code>): the log line of a
/// done stage whose verify passed, which is skipped and whose row is left as it is.
ClassMethod Skipped(stage As %String, seconds As %Integer = 0)
{
	Do ..LogStage(stage, "skipped", seconds)
}

/// Writes a stage's row as <method>End</method> says, and its log line; throws when the row cannot be saved.
/// <var>seconds</var> is the time the log line gives when the row has no start of its own for this step (a verify
/// alone); otherwise it is the time from <var>startedAt</var> to <var>endedAt</var>.
ClassMethod Record(stage As %String, state As %String, detail As %String = "", startedAt As %String = "", endedAt As %String = "", seconds As %Numeric = "") [ Private ]
{
	Set row = ..Row(stage, 1)
	If row.state '= "running" {
		If startedAt '= "" {
			Set row.attempt = row.attempt + 1, row.startedAt = startedAt
		} ElseIf 'row.attempt {
			Set row.attempt = 1
		}
	}
	Set row.state = state, row.endedAt = $Select(endedAt '= "": endedAt, 1: ..Now())
	Do row.detail.Clear()
	Do row.detail.Write($Select(stage = "data": detail, 1: $Extract(detail, 1, 2000)))
	Do ..Versions(row)
	$$$ThrowOnError(row.%Save())
	If seconds = "" {
		Try {
			Set seconds = $System.SQL.Functions.DATEDIFF("s", row.startedAt, row.endedAt)
		} Catch {
			Set seconds = 0
		}
	}
	Do ..LogStage(stage, state, seconds)
}

/// The one log line of a stage: <code>&lt;stage&gt; &lt;state&gt; &lt;seconds&gt;s</code>, level <code>info</code>. It holds
/// no detail, since a detail may carry the text of an error from the product or the compiler, which no log line
/// carries; the detail is in the stage's row and on the progress line.
ClassMethod LogStage(stage As %String, state As %String, seconds As %Numeric) [ Private ]
{
	Try {
		Do ##class(Contrast.Log).Write("info", "stage", stage_" "_state_" "_$Normalize(+seconds, 0)_"s")
	} Catch {
	}
}

/// The row of <var>stage</var>, or empty when it has none; with <var>create</var>, a new unsaved row.
ClassMethod Row(stage As %String, create As %Boolean = 0) As %RegisteredObject [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM Contrast_Data.InstallStage WHERE stage = ?", stage)
	If rs.%SQLCODE < 0 {
		$$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
	}
	If rs.%Next() {
		Quit ##class(Contrast.Data.InstallStage).%OpenId(rs.%Get("ID"), , .sc)
	}
	Quit:'create ""
	Set row = ##class(Contrast.Data.InstallStage).%New()
	Set row.stage = stage, row.state = "pending", row.attempt = 0
	Quit row
}

/// Whether the stage table has been created (by stage <code>code</code>).
ClassMethod TableExists() As %Boolean [ Private ]
{
	Quit ##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Data.InstallStage")
}

/// Sets the row's module and product versions: the module's as the install stored it, else as the package manager
/// lists it; the product's as the package manager lists <code>isc-supply-chain</code>. <code>none</code> when not known.
ClassMethod Versions(row As %RegisteredObject) [ Private ]
{
	Set module = $Get(^Contrast.Config("version"))
	Set:module="" module = ..ModuleVersion("contrast")
	Set product = ..ModuleVersion("isc-supply-chain")
	Set row.moduleVersion = $Select(module '= "": module, 1: "none")
	Set row.productVersion = $Select(product '= "": product, 1: "none")
}

/// The version the package manager lists for module <var>name</var>, empty when it lists none.
ClassMethod ModuleVersion(name As %String) As %String [ Private ]
{
	Set version = ""
	Try {
		If ##class(%Dictionary.CompiledClass).%ExistsId("%IPM.Storage.Module") {
			Set module = ##class(%IPM.Storage.Module).NameOpen(name)
			Set:$IsObject(module) version = module.VersionString
		}
	} Catch {
	}
	Quit version
}

/// The package manager's own version, which it records in <code>%SYS</code>; empty when it cannot be read.
ClassMethod ManagerVersion() As %String [ Private ]
{
	Set version = ""
	Try {
		New $Namespace
		Set $Namespace = "%SYS"
		Set module = ##class(%IPM.Storage.Module).NameOpen("zpm")
		Set:$IsObject(module) version = module.VersionString
	} Catch {
		Set version = ""
	}
	Quit version
}

/// The class of a stage's body and verify.
ClassMethod BodyClass(stage As %String) As %String [ Private ]
{
	Quit $Case(stage, "code": "Contrast.Stage.Code", "data": "Contrast.Stage.Data", "workspace": "Contrast.Stage.Workspace", "product_loop": "Contrast.Stage.ProductLoop", : "")
}

/// Calls <var>class</var>'s <code>Run(mode, .detail)</code> or <code>Verify(.detail)</code>. Returns 1 when it returned
/// an OK status. A method that does not exist is not built. An error with no detail of its own takes the status text.
ClassMethod Call(class As %String, method As %String, Output detail As %String, mode As %String = "") As %Boolean [ Private ]
{
	Set detail = ""
	If (class = "") || '##class(%Dictionary.CompiledMethod).%ExistsId(class_"||"_method) {
		Set detail = ..Missing(class)
		Quit 0
	}
	Try {
		If method = "Run" {
			Set sc = $ClassMethod(class, "Run", mode, .detail)
		} Else {
			Set sc = $ClassMethod(class, method, .detail)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) && ($Get(detail) = "") {
		Set detail = ..Text(sc)
	}
	Quit $$$ISOK(sc)
}

/// The detail as the progress line gives it: one line that, with the line's prefix, keeps within 200 characters
/// (<method>Fit</method>). Stage <code>data</code>'s detail is
/// the whole check report, kept in its row; its line says what the report means to a person. With no failed error
/// check: <code>contest data loaded: 31 of 31 checks passed</code>, or <code>data present: ...</code> when the stage
/// loaded nothing and checked the tables as it found them; after a load that had to be made twice the same line goes
/// on <code>, after a second load (the first filled only 4 of 17 tables)</code>. When the second load left a table
/// short too, the line says what each load filled and gives the start from clean, or the fresh instance, as the one
/// thing to do. Otherwise how many error checks failed (the ones that fail
/// the stage; a check that only differs from the snapshot is not counted), at most three by id, and what to change.
/// The tables hold what was checked, so a later start checks them again and loads nothing: after a load, the supplied
/// files put back and the tables emptied (a start from clean, or a fresh instance); when the stage loaded nothing, a
/// start from clean on the Docker route with load mode 1, which loads the supplied files into empty tables; when the one
/// failed check is IC-26 (a basket on an open order with no row in the bill of materials), the command that loads the
/// supplied bill of materials; else the product's records put right, with where each check's finding is.
ClassMethod Brief(stage As %String, detail As %String) As %String
{
	// Fitted to this stage's own prefix, with its longest state word and up to 999 s, so a short stage name leaves the
	// detail more room.
	Quit ..Fit("", ..Said(stage, detail, 1), ..#LINEMAX - $Length("contrast stage " _ stage _ " skipped 999s "))
}

/// A stage's detail in a person's words, on one line and never cut: <method>Brief</method>'s sentence before it is
/// fitted to the progress line. Readiness gives it whole for a failed stage <code>data</code>, so the page can show
/// it. With <var>fitted</var> a place that would crowd out the count is named without its menu path, as the progress
/// line needs.
ClassMethod Said(stage As %String, detail As %String, fitted As %Boolean = 0) As %String
{
	If (stage = "data") && ($Extract($ZStrip(detail, "<W")) = "{") {
		Try {
			Set report = {}.%FromJSON(detail), (passed, total, failed) = 0, ids = ""
			If $IsObject(report.checks) {
				Set iter = report.checks.%GetIterator()
				While iter.%GetNext(, .check) {
					Set total = total + 1
					If check.result = "passed" {
						Set passed = passed + 1
					} ElseIf (check.result = "failed") && (check.severity = "error") {
						Set failed = failed + 1
						If failed <= 3 Set ids = ids_$Select(ids = "": "", 1: ", ")_check.id
					}
				}
			}
			// When the first load left a table short and the files were loaded again: what each load filled.
			Set again = (report.mode '= "existing") && ..LoadedAgain(.first, .second, .tables)
			If +report.errors = 0 {
				Set detail = $Select(report.mode = "existing": "data present", 1: "contest data loaded")_": "_passed_" of "_total_" checks passed"
				Set:again detail = detail_", after a second load (the first filled only "_first_" of "_tables_" tables)"
			} Else {
				Set:failed>3 ids = ids_" and "_(failed - 3)_" more"
				Set fail = " fail"_$Select(report.mode '= "existing": "s", 1: "")_" "_failed_" of "_total_" checks ("_ids_")"
				Set bom = $Select((failed = 1) && (ids = "IC-26"): ..BomRemedy(), 1: "")
				If again && (second < tables) {
					// Two loads in a row left tables short, so a third is not tried here: the tables are emptied by a start
					// from clean on the Docker route, and nothing of ours empties them on the package manager's.
					Set detail = "the product's loader filled "_first_" of "_tables_" tables, then "_second_" of "_tables_" at a second load: "_$Select(..Route() = "docker": "run docker compose down -v, which removes the data, then docker compose up -d --wait", 1: ..FreshInstance()_" with -Dload=1")
				} ElseIf (report.mode '= "existing") && (..Route() = "docker") {
					// The tables now hold those files, so the folder put back loads only into empty tables.
					Set detail = "data/dataset"_fail_": run docker compose down -v, which removes the data, then docker compose up -d --wait"
				} ElseIf report.mode '= "existing" {
					Set detail = "data/dataset"_fail_": "_..Refetch()
				} ElseIf (..Route() = "docker") && ($Get(^Contrast.Import("loadMode")) = "1") {
					Set detail = "the product's tables held rows, so nothing was loaded, and they"_fail_": run docker compose down -v, which removes the data"
				} ElseIf bom '= "" {
					// The one failure is a basket on an open order with no row in the bill of materials, which the
					// supplied BOM file puts right on its own, so the line names the command that loads it.
					Set detail = "the bill of materials lacks rows for open orders, so 1 of "_total_" checks fails (IC-26): "_bom
				} Else {
					// The count is what a reader needs first: when the line would cut it, the place is named without
					// its menu path.
					Set place = ..WhereToLook(""), room = ..#LINEMAX - $Length("contrast stage " _ stage _ " skipped 999s ")
					Set detail = "the product's tables"_fail_": put those records right; each check's finding is in "_place
					Set:fitted&&($Length(detail)>room) detail = "the product's tables"_fail_": put those records right; each check's finding is in "_$Piece(place, " (")
				}
			}
		} Catch {
		}
	}
	Quit ..OneLine($Extract(detail, 1, 2000))
}

/// Whether stage <code>data</code>'s last run loaded the files twice, as <method>Contrast.Stage.Data.Loads</method>
/// kept it: <var>first</var> and <var>second</var> are how many of the <var>tables</var> each load filled. 0 while
/// that method is not compiled, so the data line never says more than it can read.
ClassMethod LoadedAgain(Output first As %Integer, Output second As %Integer, Output tables As %Integer) As %Boolean [ Private ]
{
	Set (first, second, tables) = "", again = 0
	Try {
		If ##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Stage.Data||Loads") {
			Set again = $ClassMethod("Contrast.Stage.Data", "Loads", .first, .second, .tables)
		}
	} Catch {
		Set again = 0
	}
	Quit again
}

/// What loads the supplied bill of materials on the route in use, as <method>Contrast.Stage.Data.BomInstruction</method>
/// words it; "" while that method is not compiled, so the data line never names a command it cannot give.
ClassMethod BomRemedy() As %String [ Private ]
{
	Set instruction = ""
	Try {
		If ##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Stage.Data||BomInstruction") {
			Set instruction = $ClassMethod("Contrast.Stage.Data", "BomInstruction")
		}
	} Catch {
		Set instruction = ""
	}
	Quit instruction
}

/// <var>before</var> and the place Contrast's log lines are, as <method>Contrast.Log.WhereToLook</method> names it for
/// the route in use; "" while that method is not compiled, so no sentence points to a place it cannot name.
ClassMethod WhereToLook(before As %String) As %String [ Private ]
{
	Set place = ""
	Try {
		If ##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Log||WhereToLook") {
			Set place = $ClassMethod("Contrast.Log", "WhereToLook")
		}
	} Catch {
		Set place = ""
	}
	Quit $Select(place '= "": before_place, 1: "")
}

/// Writes the text of <var>sc</var> as one error line of our log, under <var>event</var>: the reason a failure
/// sentence of <method>ReadWhy</method> points to. It never fails its caller.
ClassMethod LogFault(event As %String, sc As %Status)
{
	Try {
		Do ##class(Contrast.Log).Write("error", event, $Extract(..Plain(sc), 1, 500))
	} Catch {
	}
}

/// The current UTC time as a %TimeStamp.
ClassMethod Now() As %String [ Private ]
{
	Quit $ZDateTime($ZTimeStamp, 3, 1)
}

/// The text of a status, one line.
ClassMethod Text(sc As %Status) As %String [ Private ]
{
	Quit ..OneLine($SYSTEM.Status.GetErrorText(sc))
}

/// The text of a status for a person, one line, without the error number IRIS puts before each message.
ClassMethod Plain(sc As %Status) As %String [ Private ]
{
	Quit ..Uncoded(..Text(sc))
}

/// <var>text</var> without the status codes (<code>ERROR #5001: </code>) an error's text carries, and without
/// leading or trailing spaces.
ClassMethod Uncoded(text As %String) As %String [ Private ]
{
	Set out = ""
	For i = 1:1:$Length(text, "ERROR #") {
		Set part = $Piece(text, "ERROR #", i)
		If i > 1 Set part = $ZStrip($Piece(part, ":", 2, *), "<W")
		Set out = out_part
	}
	Quit $ZStrip(out, "<>W")
}

/// <var>text</var> on one line.
ClassMethod OneLine(text As %String) As %String [ Private ]
{
	Quit $Translate(text, $Char(13, 10, 9), "   ")
}

/// Fills <var>table</var> (see <method>Table</method>) and throws unless <var>name</var> is a setting that is not
/// a secret.
ClassMethod Known(name As %String, Output table) [ Private ]
{
	Do ..Table(.table)
	If (name = "") || '($Data(table(name)) # 2) {
		$$$ThrowStatus($$$ERROR($$$GeneralError, "unknown setting "_name))
	}
	If $Get(table(name, "secret")) {
		$$$ThrowStatus($$$ERROR($$$GeneralError, name_" is a secret and is not read through Setting"))
	}
}

/// The default of the setting <var>name</var> on the route in use, from <var>table</var>; throws when that route
/// has none.
ClassMethod Default(name As %String, ByRef table) As %String [ Private ]
{
	If '$Data(table(name, "ipm")) || (..Route() = "docker") {
		Quit table(name)
	}
	If $Get(table(name, "ipm", "none")) {
		$$$ThrowStatus($$$ERROR($$$GeneralError, name_" has no default on the IPM route: set it in the environment of the IRIS process"))
	}
	Quit table(name, "ipm")
}

/// The route in use: <code>docker</code> when the runner recorded it, else <code>ipm</code>.
ClassMethod Route() As %String [ Private ]
{
	Quit $Select($Get(^Contrast.Config("route")) = "docker": "docker", 1: "ipm")
}

/// The failure sentence of a setting whose value cannot be used: <code>&lt;name&gt;=&lt;value&gt; &lt;wrong&gt;:
/// &lt;what to change&gt;</code>, for example <code>CONTRAST_LOAD_DATA=2 is not a load mode: remove that line from .env,
/// or set it to 1, 0 or bom</code>. Removing the setting comes first, since its default always works; then
/// <var>allowed</var>, the values it takes. Never for a secret, whose value is never written out.
ClassMethod BadSetting(name As %String, value As %String, wrong As %String, allowed As %String) As %String
{
	// A long value is shown by its start, so the sentence keeps to one short line.
	Set value = ..OneLine(value)
	Set:$Length(value)>24 value = $Extract(value, 1, 21)_"..."
	Quit name_"="_value_" "_wrong_": "_..SettingFix(name, allowed)
}

/// What to change for a setting that cannot be used, in the words of the route in use, simplest first: on the
/// Docker route its line of <code>.env</code>, on the IPM route the instance's environment.
ClassMethod SettingFix(name As %String, allowed As %String) As %String
{
	If ..Route() = "docker" Quit "remove that line from .env, or set it to "_allowed
	Quit "remove "_name_" from the instance's environment, or set it there to "_allowed
}

/// The one remedy of a failure that only a start from nothing puts right, with what it removes. On the Docker route
/// it holds <code>docker compose down -v</code>, which the runner's closing line then repeats.
ClassMethod FromClean() As %String
{
	If ..Route() = "docker" Quit "run docker compose down -v, which removes the data"
	Quit "uninstall Contrast with zpm ""uninstall contrast"" (this removes Contrast's data), then install it again"
}

/// The remedy on the package manager's route when this instance cannot be put right in place: an install on a fresh
/// instance, with <method>LoadCommand</method>'s command when <var>load</var> is given. Nothing of Contrast's empties
/// the product's tables or removes a custom attribute, and an install refuses to load data into a workspace that was
/// built already, so a fresh instance is the one that works.
ClassMethod FreshInstance(load As %String = "") As %String
{
	Quit "install Contrast on a fresh Supply Chain Orchestrator 1.7.3 instance"_$Select(load '= "": " with "_..LoadCommand(load), 1: "")
}

/// The package manager's command that installs Contrast from its folder with <code>-Dload=</code><var>load</var>: the
/// folder this install was given, else the one the package manager has registered, else a placeholder for it.
ClassMethod LoadCommand(load As %String) As %String
{
	Set root = $Get(^||Contrast.Install("root"))
	If root = "" {
		Try {
			Set module = ##class(%IPM.Storage.Module).NameOpen("contrast")
			Set:$IsObject(module) root = module.Root
		} Catch {
			Set root = ""
		}
	}
	Set:root="" root = "<Contrast's folder>"
	Quit "zpm ""load "_root_" -Dload="_load_""""
}

/// The remedy for a file of Contrast's that is missing or changed: put it back, and on the Docker route build the
/// image again, since the file is read from the image. With <var>named</var> the sentence has named the file already
/// and says "it".
ClassMethod PutBack(file As %String, named As %Boolean = 0) As %String
{
	// The contest's data files are not in the repository or the release: the build or the install downloads them.
	If (file = "data/dataset") || ((file ? 1"data/dataset/"1.E) && ($ZConvert($Piece(file, ".", *), "L") = "csv")) {
		Quit ..Refetch($Select(file = "data/dataset": "", 1: $Piece(file, "/", *)))
	}
	Set it = $Select(named: "it", 1: file)
	If ..Route() = "docker" Quit "put "_it_" back as the repository has it, then run docker compose build"
	Quit "put "_it_" back as the release has it"
}

/// The remedy for files of the contest's data that are missing or changed, which neither the repository nor the release
/// carries. On the Docker route the image holds the files it checked when it was built, so a container made again from
/// it has them as they were. On the package manager's route an install with <code>-Dload=1</code> downloads a file
/// that is missing, so the file is deleted and Contrast installed on a fresh instance, since an install never loads data
/// into a workspace this one built. <var>files</var> names the files, comma separated; empty means every data file of the folder.
ClassMethod Refetch(files As %String = "") As %String
{
	// One clause with no colon in it, so a progress line that must be cut keeps the whole remedy.
	If ..Route() = "docker" Quit "run docker compose up -d --wait --force-recreate, which puts back the image's copy"
	Set folder = ""
	Try {
		Set folder = $ClassMethod("Contrast.Stage.Data", "Folder")
	} Catch {
		Set folder = ""
	}
	If folder = "" Set folder = "data/dataset/"
	// The install that loads them downloads what is missing; the command is left out so the line keeps its remedy whole.
	Set again = ", then install on a fresh instance with -Dload=1"
	Set files = $ZStrip(files, "<>W")
	If files = "" Quit "delete the .csv files in "_folder_again
	If files '[ "," Quit "delete "_folder_files_again
	Quit "delete "_$Replace(files, ",", ", ")_" from "_folder_again
}

/// The failure sentence of a class of ours that is not compiled, or lacks the method a stage calls: the file it comes
/// from, and to put that back.
ClassMethod Missing(class As %String) As %String
{
	Set file = "src/"_$Translate(class, ".", "/")_".cls"
	Quit file_" is missing or incomplete in this build: "_..PutBack(file, 1)
}

/// The failure sentence of a product API that did not answer, from the detail of a call that could not reach it:
/// <code>... did not answer in &lt;n&gt; s at &lt;address&gt;</code> or <code>... could not connect to
/// &lt;address&gt;</code>; "" for any other detail.
ClassMethod ApiSilent(detail As %String) As %String
{
	If detail [ "did not answer in " Quit "the product's API did not answer in "_$Piece(detail, "did not answer in ", 2, *)_": "_..ApiFix()
	If detail [ "could not connect to " Quit "the product's API could not be reached at "_$Piece(detail, "could not connect to ", 2, *)_": "_..ApiFix()
	Quit ""
}

/// What to change when the product's API does not answer at the address in use, simplest first: on the Docker route
/// the line of <code>.env</code> that sets the address; with none, when the gateway is not running, the port it
/// publishes, which another program may hold so that Docker could not start it; else a restart of the gateway.
ClassMethod ApiFix() As %String
{
	If ..Route() '= "docker" Quit "set CONTRAST_PRODUCT_API_BASE in the instance's environment to its web server's address and /api/SC"
	If $SYSTEM.Util.GetEnviron("CONTRAST_PRODUCT_API_BASE") '= "" Quit "remove CONTRAST_PRODUCT_API_BASE from .env, or set it to the product's address"
	// Docker's network names only running containers, so a gateway whose name does not resolve is not running: most
	// often Docker could not start it, its port held by another program.
	If $SYSTEM.INetInfo.HostNameToAddr("gateway") '= "" Quit "start the gateway again with docker compose restart gateway"
	Set port = $SYSTEM.Util.GetEnviron("CONTRAST_WEB_PORT")
	Quit "free port "_$Select(port = "": 8080, 1: port)_", or set CONTRAST_WEB_PORT in .env to a free port"
}

/// The failure sentence of an error nobody composed a sentence for: <var>what</var> failed, and the one place
/// (<method>Contrast.Log.WhereToLook</method>) where the error line that says why is read. The caller writes that line.
/// While <class>Contrast.Log</class> is not compiled no line can be written, so the sentence points nowhere and names
/// that class's file instead.
ClassMethod ReadWhy(what As %String) As %String
{
	Set place = ..WhereToLook("")
	If place = "" Quit what_", and the reason could not be written down, since "_..Missing("Contrast.Log")
	Quit what_": read why in "_place
}

/// Every setting with its default, in the order of the settings table. <var>table(name)</var> is the default (the
/// Docker route's where it depends on the route); <var>table(name, "ipm")</var> the IPM route's, with
/// <var>table(name, "ipm", "none")</var> set when that route has none; <var>table(name, "secret")</var> marks a
/// secret, which has no default here. <var>table("order", n)</var> lists the names in that order.
ClassMethod Table(Output table) [ Private ]
{
	Kill table
	Set list = $ListBuild(
		$ListBuild("CONTRAST_IMAGE", "containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3"),
		$ListBuild("CONTRAST_GATEWAY_IMAGE", "containers.intersystems.com/intersystems/webgateway:2026.1"),
		$ListBuild("CONTRAST_WEATHER_IMAGE", "nginx:1.30.8@sha256:755983e0e0e568e4c86297cc91485d7a6f9fb73e42d8a19cdba3eac9e8b8cfc9"),
		$ListBuild("CONTRAST_WEB_PORT", "8080"),
		$ListBuild("CONTRAST_BIND_ADDRESS", "127.0.0.1"),
		$ListBuild("CONTRAST_ADMIN_PASSWORD", "", "secret"),
		$ListBuild("CONTRAST_DEMO", "0"),
		$ListBuild("CONTRAST_LOAD_DATA", "1", "ipm", "0"),
		$ListBuild("CONTRAST_SCENARIOS", "friday"),
		$ListBuild("CONTRAST_PLANNING_DATE", "2026-12-11"),
		$ListBuild("CONTRAST_SHELF_LIFE_DAYS", "21"),
		$ListBuild("CONTRAST_SHELF_LIFE_LAST_DAY", "too_soon"),
		$ListBuild("CONTRAST_PRIORITY_RULE", "committed_placed_id"),
		$ListBuild("CONTRAST_OVERDUE_BASIS", "past_committed"),
		$ListBuild("CONTRAST_TIME_ZONE", "America/New_York"),
		$ListBuild("CONTRAST_LOCATION_ID", "LOC-WARE-001"),
		$ListBuild("CONTRAST_START_ORDER", "ee05a91c-f442-4a86-847b-0d0cd7c277d9"),
		$ListBuild("CONTRAST_AI_MODE", "live"),
		$ListBuild("CONTRAST_AI_PROVIDER", ""),
		$ListBuild("CONTRAST_AI_MODEL", ""),
		$ListBuild("CONTRAST_AI_BASE_URL", ""),
		$ListBuild("CONTRAST_AI_KEY", "", "secret"),
		$ListBuild("CONTRAST_AI_TIMEOUT_SECONDS", "20"),
		$ListBuild("CONTRAST_AI_DAILY_BUDGET_USD", "5"),
		$ListBuild("CONTRAST_WEATHER_SOURCE", "fixture"),
		$ListBuild("CONTRAST_WEATHER_REPLAY_URL", "http://weather/fixture.json", "ipm", ""),
		$ListBuild("CONTRAST_HUMIDITY_THRESHOLD_PCT", "80"),
		$ListBuild("CONTRAST_HUMIDITY_MIN_HOURS", "3"),
		$ListBuild("CONTRAST_WEATHER_STALE_MINUTES", "180"),
		$ListBuild("CONTRAST_ANALYSIS_INTERVAL_SECONDS", "2"),
		$ListBuild("CONTRAST_PREVIEW_TTL_SECONDS", "900"),
		$ListBuild("CONTRAST_LOCK_WAIT_SECONDS", "5"),
		$ListBuild("CONTRAST_HANDOFF_MAX_ATTEMPTS", "8"),
		$ListBuild("CONTRAST_VISITOR_TTL_HOURS", "24"),
		$ListBuild("CONTRAST_PURGE_AFTER_HOURS", "1"),
		$ListBuild("CONTRAST_MAX_VISITORS", "200"),
		$ListBuild("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR", "10"),
		$ListBuild("CONTRAST_NEW_VISITORS_PER_HOUR", "120"),
		$ListBuild("CONTRAST_MAX_ISSUES_PER_WORKSPACE", "6"),
		$ListBuild("CONTRAST_MAX_OPEN_VISITOR_ISSUES", "40"),
		$ListBuild("CONTRAST_MAX_VISITOR_ISSUES_PER_DAY", "300"),
		$ListBuild("CONTRAST_MAX_ANALYSES_PER_WORKSPACE", "12"),
		$ListBuild("CONTRAST_MAX_ANALYSES_AHEAD", "0"),
		$ListBuild("CONTRAST_MAX_EVENTS_PER_GENERATION", "100"),
		$ListBuild("CONTRAST_MAX_RELEASES_PER_GENERATION", "10"),
		$ListBuild("CONTRAST_MAX_VISITOR_TASKS_PER_DAY", "500"),
		$ListBuild("CONTRAST_MAX_RESETS_PER_HOUR", "20"),
		$ListBuild("CONTRAST_DB_LIMIT_MB", "8192"),
		$ListBuild("CONTRAST_RATE_LIMIT_PER_MINUTE", "120"),
		$ListBuild("CONTRAST_MAX_BODY_BYTES", "65536"),
		$ListBuild("CONTRAST_PLAN_KEEP", "3"),
		$ListBuild("CONTRAST_WEATHER_KEEP_DAYS", "30"),
		$ListBuild("CONTRAST_PRODUCT_API_BASE", "http://gateway/api/SC", "ipm", "http://127.0.0.1:52773/api/SC"),
		$ListBuild("CONTRAST_LOG_LEVEL", "info"),
		$ListBuild("CONTRAST_TEST_MODE", "0"),
		$ListBuild("CONTRAST_ISSUE_ROUTE", "kpi"),
		$ListBuild("CONTRAST_HUMIDITY_ROUTE", "kpi"),
		$ListBuild("CONTRAST_VISITOR_ISSUES", "product"),
		$ListBuild("CONTRAST_RESERVATION_MIRROR", "1"),
		$ListBuild("CONTRAST_PACKING_ROUTE", "workflow"),
		$ListBuild("CONTRAST_MAX_PACKS_AHEAD", "3"),
		$ListBuild("CONTRAST_SCO_RUNS", "auto"),
		$ListBuild("CONTRAST_MAX_SCO_RUNS_PER_GENERATION", "5"),
		$ListBuild("CONTRAST_MAX_ACTIVE_SCO_RUNS", "4"),
		$ListBuild("CONTRAST_SCO_RUN_TIMEOUT_SECONDS", "60"),
		$ListBuild("CONTRAST_SCO_POOL", "4"),
		$ListBuild("CONTRAST_SCO_POLL_SECONDS", "2"),
		$ListBuild("CONTRAST_SCO_BASE_RUN", "0"),
		$ListBuild("CONTRAST_SCO_SINGLE_PART", "0"),
		$ListBuild("CONTRAST_REPORT_PASSWORD", "", "secret"))
	Set p = 0
	While $ListNext(list, p, row) {
		Set name = $List(row, 1), table(name) = $List(row, 2), table = $Get(table) + 1, table("order", table) = name
		If $ListGet(row, 3) = "secret" {
			Set table(name, "secret") = 1
		} ElseIf $ListGet(row, 3) = "ipm" {
			Set table(name, "ipm") = $ListGet(row, 4)
			If $ListGet(row, 5) = "none" {
				Set table(name, "ipm", "none") = 1
			}
		}
	}
}

}
