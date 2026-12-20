/// The checks the module runs before anything of it loads. <method>Check</method> refuses an instance Contrast cannot
/// install on, saying what to change, and it only reads: it creates and changes nothing. <method>Before</method>, which
/// the package manager runs, makes the same checks and then refuses a copy of the repository the install would have to
/// download the contest's data files into when the instance's user cannot write to it (<method>Copy</method>), so such an
/// install stops at once instead of after the package has compiled.
/// <p>The class uses the system's classes alone, because it is compiled before the rest of the module.</p>
Class Contrast.Preflight [ Abstract ]
{

/// The longest line the install prints, as <code>Contrast.Setup</code>'s own parameter of that name.
Parameter LINEMAX = 200;

/// What the package manager runs before anything of the module loads: <method>Check</method>, then
/// <method>Copy</method> on the folder the module is loaded from, <var>root</var>, with the load mode
/// <var>load</var> the install was given.
ClassMethod Before(root As %String = "", load As %String = "") As %Status
{
	Set sc = ..Check()
	Quit:$$$ISERR(sc) sc
	Set detail = ""
	Try {
		Set detail = ..Copy(root, load)
	} Catch {
		Set detail = ""
	}
	Quit:detail="" $$$OK
	Quit $$$ERROR($$$GeneralError, "Contrast was not installed and nothing of this install was kept: " _ detail)
}

/// What stops an install at once from the copy at <var>root</var>: the load mode it asks for (<var>load</var>, else the
/// environment's <code>CONTRAST_LOAD_DATA</code>) downloads the contest's data files, a file that
/// <code>data/dataset/SHA256SUMS</code> lists is not in that folder, and the instance's user cannot write a file there.
/// Returns what is wrong and what to do, in the words stage data would use later; "" otherwise, and whenever it
/// cannot be worked out: on the Docker route, whose image holds the files; where Contrast is installed already, whose
/// own install then judges the copy; and for a mode that downloads nothing.
ClassMethod Copy(root As %String, load As %String = "") As %String
{
	Quit:root="" ""
	Quit:$Get(^Contrast.Config("route"))="docker" ""
	Quit:##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Setup") ""
	Set asked = $Select(load '= "": load, 1: $SYSTEM.Util.GetEnviron("CONTRAST_LOAD_DATA"))
	Quit:(asked'="1")&&(asked'="bom") ""
	Set folder = root _ $Select($Extract(root, *) = "/": "", 1: "/") _ "data/dataset/"
	Quit:'..Missing(folder) ""
	Quit:..Writable(folder) ""
	Quit ..Unwritable(folder)
}

/// Whether a file that <code>SHA256SUMS</code> in <var>folder</var> lists is not in the folder, so the install would
/// download it. 0 when the list itself is missing: the install's own checks then say so.
ClassMethod Missing(folder As %String) As %Boolean
{
	Set missing = 0, list = ##class(%Stream.FileCharacter).%New()
	Quit:'##class(%File).Exists(folder _ "SHA256SUMS") 0
	Do list.LinkToFile(folder _ "SHA256SUMS")
	While 'list.AtEnd {
		Set line = $ZStrip(list.ReadLine(), "<>W")
		Continue:line=""
		Set name = $ZStrip($Piece(line, " ", 2, *), "<>W")
		Set:$Extract(name)="*" name = $Extract(name, 2, *)
		If (name '= "") && '##class(%File).Exists(folder _ name) Set missing = 1 Quit
	}
	Quit missing
}

/// Whether the instance's user can write a file into <var>folder</var>: one small file is written there and deleted.
ClassMethod Writable(folder As %String) As %Boolean
{
	Set test = folder _ ".contrast-write-test-" _ $Job, writable = 0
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

/// What is wrong and what to do when the instance's user cannot write to <var>folder</var>, the copy's dataset folder:
/// the folder, the user by name, and the two ways on, each followed by the install, in stage data's words. When the
/// line would be longer than a stage's line may be, the second way is left out, so the folder is never cut.
ClassMethod Unwritable(folder As %String) As %String
{
	Set user = ..OsUser()
	Set wrong = folder _ " cannot be written by " _ $Select(user '= "": user, 1: "the instance's user")
	Set todo = "give the copy to that user, or unpack it in a folder that user owns, then run the install again"
	If $Length(wrong _ ": " _ todo) > (..#LINEMAX - $Length("contrast stage data skipped 999s ")) Set todo = "give the copy to that user, then run the install again"
	Quit wrong _ "; " _ todo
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

/// The text at the start of a description or comment that marks an object as Contrast's.
Parameter MARKER = "Contrast:";

/// The production Contrast adds its items to.
Parameter PRODUCTION = "SC.Core.BP.SCDefaultProduction";

/// Returns OK when Contrast can install here, or an error saying what to change. In order: the namespace is
/// <code>SC</code>; IPM lists the supply chain product at 1.7.3; the instance is IRIS 2026.1; the installing user holds
/// <code>%All</code>; each of our web applications that already exists is ours; each of our production items that
/// already exists is ours.
/// <p>Without <var>product</var> the version of the supply chain product is the one IPM lists here. A test passes
/// another version string to see the check refuse it.</p>
ClassMethod Check(product As %String) As %Status
{
	Set detail = ""
	Try {
		Set detail = ..Namespace()
		Quit:detail'=""
		Set:'$Data(product) product = ..ProductListed()
		Set detail = ..ProductRefusal(product)
		Quit:detail'=""
		Set detail = ..Version()
		Quit:detail'=""
		Set detail = ..Installer()
		Quit:detail'=""
		Set detail = ..WebApps()
		Quit:detail'=""
		Set detail = ..Items()
	} Catch ex {
		Set detail = "the checks before install stopped: " _ $SYSTEM.Status.GetErrorText(ex.AsStatus())
	}
	Quit:detail="" $$$OK
	Quit $$$ERROR($$$GeneralError, "Contrast cannot install here: " _ detail)
}

/// The namespace must be the supply chain product's.
ClassMethod Namespace() As %String [ Private ]
{
	Quit:$Namespace="SC" ""
	Quit "this install runs in namespace " _ $Namespace _ ", not SC: run zn ""SC"", then the install again"
}

/// The version of the supply chain product isc-supply-chain that IPM lists, or "" when IPM does not list it.
ClassMethod ProductListed() As %String
{
	Set found = ""
	If ##class(%Dictionary.CompiledClass).%ExistsId("%IPM.Storage.Module"), $ClassMethod("%IPM.Storage.Module", "NameExists", "isc-supply-chain", .id) {
		Set module = $ClassMethod("%IPM.Storage.Module", "%OpenId", id)
		Set:$IsObject(module) found = module.VersionString
	}
	Quit found
}

/// IPM must list the supply chain product at a version starting 1.7.3: the refusal for the version
/// <var>found</var>, or "" when it starts 1.7.3. An empty <var>found</var> means IPM does not list the product. It
/// reads nothing, so a test can call it with any version.
ClassMethod ProductRefusal(found As %String) As %String
{
	Quit:$Extract(found, 1, 5)="1.7.3" ""
	Quit "the supply chain product isc-supply-chain is " _ $Select(found = "": "not installed here", 1: found _ " here") _ ", not 1.7.3: install on Supply Chain Orchestrator 1.7.3 (supplychainorchestrator-community:2026.1-1.7.3)"
}

/// The instance must be IRIS 2026.1.
ClassMethod Version() As %String [ Private ]
{
	Quit:$ZVersion["2026.1" ""
	Quit "this instance runs InterSystems IRIS " _ $SYSTEM.Version.GetNumber() _ ", not 2026.1: install on Supply Chain Orchestrator 1.7.3 (supplychainorchestrator-community:2026.1-1.7.3)"
}

/// The installing user creates users, roles and web applications, which needs the role %All.
ClassMethod Installer() As %String [ Private ]
{
	Quit:(","_$Roles_",")[",%All," ""
	Quit "the user " _ $Username _ " does not hold the role %All, which the install needs to make users, roles and web applications: run the install as a user that holds %All"
}

/// Each of our web applications that exists must carry our marker at the start of its description.
ClassMethod WebApps() As %String [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Set out = ""
	For app = "/contrast", "/contrast/api/v1", "/contrast/bi" {
		Continue:'##class(Security.Applications).Exists(app)
		Kill props
		Do ##class(Security.Applications).Get(app, .props)
		If $Extract($Get(props("Description")), 1, $Length(..#MARKER)) '= ..#MARKER {
			Set out = "the web application " _ app _ " exists and is not Contrast's: rename or delete it in the Management Portal (System Administration > Security > Applications > Web Applications)"
			Quit
		}
	}
	Quit out
}

/// Each of the fifteen items Contrast adds to the product's production that exists must carry our marker at the start
/// of its comment. The product's own Queue Issue Analysis is not ours and is not looked at.
ClassMethod Items() As %String [ Private ]
{
	Set out = ""
	Set names = $ListBuild("Contrast.BP.ShortageAnalysis", "Contrast.BP.HumidityAnalysis", "Contrast.BP.PackingProcess", "Contrast.BP.InspectionProcess", "Contrast.SAM.NoAction", "ContrastDecisions", "ContrastPacking", "ContrastInspection", "ContrastInspectors", "Contrast.BS.PackingSender", "Contrast.BS.PickScanner", "Contrast.BO.PickRecorder", "Contrast.BS.HandoffWorker", "Contrast.BS.WeatherService", "Contrast.BS.Housekeeping")
	Set production = ##class(Ens.Config.Production).%OpenId(..#PRODUCTION)
	Quit:'$IsObject(production) ""
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:'$ListFind(names, item.Name)
		If $Extract(item.Comment, 1, $Length(..#MARKER)) '= ..#MARKER {
			Set out = "the production item " _ item.Name _ " exists and is not Contrast's: remove it from " _ ..#PRODUCTION _ " in the Management Portal (Interoperability > Configure > Production)"
			Quit
		}
	}
	Quit out
}

}
