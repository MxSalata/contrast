/// Instance tests of the checks the package manager runs before anything of the module loads.
/// <method>TestUnwritableCopy</method> runs on an instance where Contrast is not installed: the product's image with the
/// package manager and the module's folder only (the harness's fixture <code>plain-empty</code>, whose folder is
/// <parameter>MODULE</parameter>); the install is the README's own line, <code>zpm "load &lt;folder&gt; -Dload=1"</code>,
/// from a copy of that folder made for the test and taken away after it. <method>TestCopyWords</method> runs where
/// Contrast is installed.
Class Contrast.Test.Preflight Extends %UnitTest.TestCase
{

/// The module's folder the fixture holds, owned by the instance's user.
Parameter MODULE = "/home/irisowner/contrast/";

/// The longest an install refused by the checks before the package loads may take, in seconds.
Parameter LIMIT = 2;

/// A copy the instance's user cannot write to, whose dataset folder lacks the contest's data files, is refused at
/// once: within <parameter>LIMIT</parameter> seconds, with the line the install guide gives (the folder, the user and
/// what to do), before the package loads, so no class but the checks' own and no global of Contrast's is left, and the
/// package manager does not list the module.
Method TestUnwritableCopy()
{
	If '$$$AssertNotTrue(##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Setup"), "Contrast is not installed here") Quit
	If '$$$AssertTrue(##class(%File).Exists(..#MODULE _ "module.xml"), "the module's folder is at " _ ..#MODULE) Quit
	Set copy = "/tmp/contrast-unwritable-" _ $Job _ "/", folder = copy _ "data/dataset/"
	Set sc = ..Shell("rm -rf " _ copy _ " && cp -r " _ ..#MODULE _ " " _ copy _ " && rm -f " _ folder _ "*.csv && chmod 555 " _ folder)
	If '$$$AssertStatusOK(sc, "the copy is made, its dataset folder read only and without data files") Quit
	Try {
		Set t0 = $ZHorolog
		Set out = ..Load(copy _ " -Dload=1")
		Set seconds = $ZHorolog - t0
		Set user = ##class(%SYS.Python).Import("getpass").getuser()
		Do $$$LogMessage("the install took " _ $FNumber(seconds, "", 1) _ " s")
		For i = 1:1:$Length(out, $Char(10)) { Set said = $ZStrip($Piece(out, $Char(10), i), "<>WC") Do:said'="" $$$LogMessage("it printed: " _ said) }
		Do $$$AssertTrue(seconds < ..#LIMIT, "refused within " _ ..#LIMIT _ " s (" _ $FNumber(seconds, "", 1) _ " s)")
		// The guide's line, with the second way on left out when the folder makes it longer than a stage's line may be,
		// as stage data says it.
		Set wrong = folder _ " cannot be written by " _ user, todo = "give the copy to that user, or unpack it in a folder that user owns, then run the install again"
		Set:($Length(wrong _ ": " _ todo) > (200 - $Length("contrast stage data skipped 999s "))) todo = "give the copy to that user, then run the install again"
		Set line = "Contrast was not installed and nothing of this install was kept: " _ wrong _ "; " _ todo
		Do $$$AssertTrue(out [ line, "with the guide's line: " _ line)
		Do $$$AssertTrue(out [ "Initialize FAILURE", "in the package manager's first phase")
		Do $$$AssertNotTrue(out [ "Compile START", "before the package compiles")
		Set classes = ..Classes()
		Do $$$AssertTrue((classes = "") || (classes = "Contrast.Preflight"), "no class of Contrast's, but at most the checks' own (" _ classes _ ")")
		Do $$$AssertEquals(..Globals(), "", "no global of Contrast's")
		Do $$$AssertNotTrue(##class(%IPM.Storage.Module).NameExists("contrast"), "the package manager does not list the module")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	Do ..Shell("chmod 755 " _ folder _ " && rm -rf " _ copy)
}

/// On an instance where Contrast is installed: the early refusal's words are stage data's own for the same folder, a
/// short folder keeping both ways on and a long one only the first; a dataset folder lacks a file when SHA256SUMS lists
/// one it does not hold, and never when there is no list; and where Contrast is installed already, its own install
/// judges the copy, so the early check says nothing.
Method TestCopyWords()
{
	For folder = "/tmp/contrast/data/dataset/", "/home/irisowner/" _ $Translate($Justify("", 60), " ", "a") _ "/data/dataset/" {
		Set words = ##class(Contrast.Preflight).Unwritable(folder)
		Do ##class(Contrast.Stage.Data).Unwritable(folder, .wrong, .todo)
		Do $$$AssertEquals(words, wrong _ "; " _ todo, "the words are stage data's for " _ folder)
		Do $$$AssertTrue($Length("Contrast was not installed and nothing of this install was kept: " _ words) '> 300, "the line is whole")
	}
	Do $$$AssertEquals(##class(Contrast.Preflight).#LINEMAX, ##class(Contrast.Setup).#LINEMAX, "the line width is the install's")

	Set folder = "/tmp/contrast-preflight-" _ $Job _ "/"
	Do ..Shell("mkdir -p " _ folder)
	Do $$$AssertNotTrue(##class(Contrast.Preflight).Missing(folder), "no SHA256SUMS: nothing is said to be missing")
	Set list = ##class(%Stream.FileCharacter).%New()
	Do list.LinkToFile(folder _ "SHA256SUMS")
	Do list.WriteLine($Translate($Justify("", 64), " ", "0") _ "  one.csv"), list.WriteLine($Translate($Justify("", 64), " ", "1") _ " *two.csv"), list.%Save()
	Do $$$AssertTrue(##class(Contrast.Preflight).Missing(folder), "both listed files absent: missing")
	Do ..Shell("touch " _ folder _ "one.csv")
	Do $$$AssertTrue(##class(Contrast.Preflight).Missing(folder), "one listed file absent: missing")
	Do ..Shell("touch " _ folder _ "two.csv")
	Do $$$AssertNotTrue(##class(Contrast.Preflight).Missing(folder), "every listed file there: nothing missing")
	Do $$$AssertTrue(##class(Contrast.Preflight).Writable(folder), "a folder the instance's user owns is writable")
	Do ..Shell("rm -rf " _ folder)

	Do $$$AssertTrue(##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Setup"), "Contrast is installed here")
	Do $$$AssertEquals(##class(Contrast.Preflight).Copy("/nowhere/", "1"), "", "so the early check leaves the copy to the install's own")
	Do $$$AssertStatusOK(##class(Contrast.Preflight).Before("/nowhere/", "1"), "and the checks before the load pass")
}

/// Contrast's classes, the test classes aside, as a comma-separated list in name order.
ClassMethod Classes() As %String
{
	Set out = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Name FROM %Dictionary.ClassDefinition WHERE Name %STARTSWITH 'Contrast.' AND NOT Name %STARTSWITH 'Contrast.Test.' ORDER BY Name")
	While rs.%Next() { Set out = out _ $ListBuild(rs.Name) }
	Quit $ListToString(out)
}

/// The globals of this namespace whose names start <code>Contrast</code>, as a comma-separated list.
ClassMethod Globals() As %String
{
	Set out = "", name = "^Contras"
	For {
		Set name = $Order(^$GLOBAL(name))
		Quit:(name = "")||($Extract(name, 1, 9) '= "^Contrast")
		Set out = out _ $ListBuild(name)
	}
	Quit $ListToString(out)
}

/// Runs <code>zpm "load <var>what</var>"</code> in this namespace and returns what it printed.
ClassMethod Load(what As %String) As %String
{
	Set file = ##class(%File).TempFilename("txt"), io = $IO
	Open file:("WNS"):5
	Use file
	Try {
		Do ##class(%IPM.Main).Shell("load " _ what)
	} Catch ex {
		Write !, "raised ", ex.DisplayString(), !
	}
	Use io
	Close file
	Set out = "", stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(file)
	While 'stream.AtEnd { Set out = out _ stream.Read(32000) }
	Do ##class(%File).Delete(file)
	Quit out
}

/// Runs a shell command as the instance's user; an error status when it exits other than 0.
ClassMethod Shell(command As %String) As %Status
{
	Set code = $ZF(-100, "", "sh", "-c", command)
	Quit $Select(code = 0: $$$OK, 1: $$$ERROR($$$GeneralError, "exit " _ code _ ": " _ command))
}

}
