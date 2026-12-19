/// Instance tests of three refusals and guards a first start goes through: stage code's step 1 refusing a user that
/// has one of our names and someone else's comment, the product-version check of <class>Contrast.Preflight</class>,
/// and the modes of the kept admin password and its folder. They run on an instance after a first start in which the
/// admin password was generated; the one that changes the instance puts it back.
Class Contrast.Test.Install Extends %UnitTest.TestCase
{

/// The file in which a first start keeps the admin password it generated.
Parameter ADMINFILE = "/durable/contrast/admin-password.txt";

/// Step 1 refuses a user with one of our names whose comment does not carry the marker, before it creates or changes
/// anything: the user, the roles, the other users, the install values, the credential and the passwords' file stay as
/// they were. The comment is put back.
Method TestUserNotOurs()
{
	Set user = "contrast_viewer", foreign = "A user of someone else's"
	Set before = ..UserComment(user)
	Do $$$AssertTrue(##class(Contrast.Stage.Code).Marked(before), user _ " carries the marker")
	Do $$$AssertStatusOK(..SetUserComment(user, foreign), user _ " given another owner's comment")
	Set state = ..Fingerprint()
	// The comment is put back whether the step returns or throws, so later starts on this instance are not refused.
	Try {
		Set sc = ##class(Contrast.Stage.Code).Step1Roles(##class(Contrast.Stage.Code).#ROOT)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Set after = ..UserComment(user), changed = ..Fingerprint()
	Do $$$AssertStatusOK(..SetUserComment(user, before), user _ "'s comment put back")
	Do $$$AssertStatusNotOK(sc, "Step1Roles refuses " _ user _ " without the marker")
	Do $$$AssertEquals($SYSTEM.Status.GetErrorText(sc), "ERROR #5001: the user contrast_viewer exists and is not Contrast's: rename or delete it in the Management Portal (System Administration > Security > Users)", "the detail names the user")
	Do $$$AssertEquals(after, foreign, "the user's comment was not changed")
	Do $$$AssertEquals(changed, state, "nothing else changed")
	Do $$$AssertEquals(..UserComment(user), before, "the marker is back")
}

/// The checks before install accept the supply chain product at 1.7.3 and at a build of 1.7.3, and refuse any other
/// version, or none, with the sentence a first start prints. The check itself reads the version IPM lists here,
/// passes on it, and refuses a stand-in version with the line a first start stops on.
Method TestProductVersion()
{
	Set stop = "ERROR #5001: Contrast cannot install here: "
	Set refusal = "the supply chain product isc-supply-chain is "
	Set fix = ", not 1.7.3: install on Supply Chain Orchestrator 1.7.3 (supplychainorchestrator-community:2026.1-1.7.3)"
	Do $$$AssertEquals(##class(Contrast.Preflight).ProductRefusal("1.7.2"), refusal _ "1.7.2 here" _ fix, "1.7.2 is refused")
	Do $$$AssertEquals(##class(Contrast.Preflight).ProductRefusal("1.8.0"), refusal _ "1.8.0 here" _ fix, "1.8.0 is refused")
	Do $$$AssertEquals(##class(Contrast.Preflight).ProductRefusal("1.7"), refusal _ "1.7 here" _ fix, "1.7 is refused")
	Do $$$AssertEquals(##class(Contrast.Preflight).ProductRefusal(""), refusal _ "not installed here" _ fix, "no product is refused")
	Do $$$AssertEquals(##class(Contrast.Preflight).ProductRefusal("1.7.3"), "", "1.7.3 is accepted")
	Do $$$AssertEquals(##class(Contrast.Preflight).ProductRefusal("1.7.3-build.12"), "", "a build of 1.7.3 is accepted")
	Set listed = ""
	If ##class(%IPM.Storage.Module).NameExists("isc-supply-chain", .id) {
		Set module = ##class(%IPM.Storage.Module).%OpenId(id)
		Set:$IsObject(module) listed = module.VersionString
	}
	Do $$$AssertEquals(##class(Contrast.Preflight).ProductRefusal(listed), "", "the version IPM lists here is accepted: " _ listed)
	Do $$$AssertEquals(##class(Contrast.Preflight).ProductListed(), listed, "the check reads the version IPM lists")
	Do $$$AssertStatusOK(##class(Contrast.Preflight).Check(), "the check passes on the version IPM lists")
	For version = "1.7.2", "1.8.0", "" {
		Set sc = ##class(Contrast.Preflight).Check(version)
		Do $$$AssertStatusNotOK(sc, "the check refuses version [" _ version _ "]")
		Do $$$AssertEquals($SYSTEM.Status.GetErrorText(sc), stop _ refusal _ $Select(version = "": "not installed", 1: version) _ " here" _ fix, "the line a first start stops on for [" _ version _ "]")
	}
	Do $$$AssertStatusOK(##class(Contrast.Preflight).Check("1.7.3-build.12"), "the check passes a build of 1.7.3")
}

/// The admin password a first start generated is kept in a file readable by the instance's owner alone, in a folder
/// only that owner may open. An instance started with CONTRAST_ADMIN_PASSWORD set generated no password and keeps no
/// file, so there the test is skipped and says why.
Method TestAdminPasswordFile()
{
	If $SYSTEM.Util.GetEnviron("CONTRAST_ADMIN_PASSWORD") '= "" {
		Do $$$AssertSkipped("CONTRAST_ADMIN_PASSWORD is set on this instance, so no admin password was generated and no file is kept")
		Quit
	}
	Set file = ..#ADMINFILE, folder = ##class(%File).GetDirectory(file)
	Do $$$AssertTrue(##class(%File).Exists(file), file _ " exists")
	Do $$$AssertEquals(..Mode(file), "600", file _ " is readable by its owner alone")
	Do $$$AssertEquals(..Mode(folder), "700", folder _ " is open to its owner alone")
}

/// A digest of what step 1 writes: the description and resources of our roles, the roles, comment, state and
/// password of our users, the install values, the credential, and the passwords' file.
ClassMethod Fingerprint() As %String [ Private ]
{
	Set out = "", key = ""
	For {
		Set key = $Order(^Contrast.Config(key), 1, value)
		Quit:key=""
		Set out = out _ "|" _ key _ "=" _ $Get(value)
	}
	Set credential = ##class(Ens.Config.Credentials).%OpenId(##class(Contrast.Stage.Code).#CREDENTIAL)
	Set:$IsObject(credential) out = out _ "|credential=" _ credential.Username _ ":" _ credential.Password
	Set stream = ##class(%Stream.FileCharacter).%New()
	If $$$ISOK(stream.LinkToFile(##class(Contrast.Stage.Code).UsersFile())) {
		Set out = out _ "|users=" _ stream.Read(100000)
	}
	Kill stream
	Do ##class(Contrast.Stage.Code).RoleTable(.roles, .users)
	New $Namespace
	Set $Namespace = "%SYS"
	Set name = ""
	For {
		Set name = $Order(roles(name))
		Quit:name=""
		Kill props
		Do ##class(Security.Roles).Get(name, .props)
		Set out = out _ "|role " _ name _ "=" _ $Get(props("Resources")) _ "|" _ $Get(props("Description"))
	}
	For {
		Set name = $Order(users(name))
		Quit:name=""
		Kill props
		Do ##class(Security.Users).Get(name, .props)
		Set out = out _ "|user " _ name _ "=" _ $Get(props("Roles")) _ "|" _ $Get(props("Comment")) _ "|" _ $Get(props("Enabled")) _ "|" _ $Get(props("ChangePassword"))
		// The stored hash and salt: setting a password again, even the same one, gives a new salt.
		Set user = ##class(Security.Users).%OpenId($ZConvert(name, "L"))
		Set:$IsObject(user) out = out _ "|" _ user.Password _ "|" _ user.Salt
	}
	Quit $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($SYSTEM.Encryption.SHAHash(256, out)), "L")
}

/// The permission bits of a file or folder, as three octal digits.
ClassMethod Mode(path As %String) As %String [ Private ]
{
	Set out = ##class(%File).TempFilename("txt")
	Do $ZF(-100, "/STDOUT=""" _ out _ """", "stat", "-c", "%a", path)
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(out)
	Set mode = $ZStrip(stream.ReadLine(), "<>W")
	Kill stream
	Do ##class(%File).Delete(out)
	Quit mode
}

ClassMethod UserComment(user As %String) As %String [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	Do ##class(Security.Users).Get(user, .props)
	Quit $Get(props("Comment"))
}

ClassMethod SetUserComment(user As %String, text As %String) As %Status [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	Set props("Comment") = text
	Quit ##class(Security.Users).Modify(user, .props)
}

/// The worklist's own user, made at first start: contrast_worklist, enabled, carrying the marker, holding the role
/// Contrast_WorklistRole alone, whose one resource is %Ens_Portal:U, the least the product's worklist page signs in with;
/// and its password kept in the file of generated passwords.
Method TestWorklistUser()
{
	Set role = ##class(Contrast.Stage.Code).#WORKLISTROLE
	Do $$$AssertTrue(##class(Contrast.Stage.Code).WorklistPassword() '= "", "the password is kept with the others")
	Do $$$AssertTrue(..Security("Users", "contrast_worklist", .user), "the user is there")
	Do $$$AssertEquals($Get(user("Roles")), role, "it holds the worklist's role alone")
	Do $$$AssertEquals($Get(user("Enabled")), 1, "it is enabled")
	Do $$$AssertTrue(##class(Contrast.Stage.Code).Marked($Get(user("Comment"))), "it carries the marker")
	Do $$$AssertTrue(..Security("Roles", role, .props), "the role is there")
	Do $$$AssertEquals($Get(props("Resources")), "%Ens_Portal:U", "the role holds %Ens_Portal:U and nothing else")
	Do $$$AssertEquals($Get(props("GrantedRoles")), "", "and no other role")
	Do $$$AssertTrue(##class(Contrast.Stage.Code).Marked($Get(props("Description"))), "the role carries the marker")
}

/// Whether the user or role <var>name</var> exists (<var>kind</var> Users or Roles), with its properties read in %SYS.
ClassMethod Security(kind As %String, name As %String, Output props) As %Boolean [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	If '$ClassMethod("Security."_kind, "Exists", name) Quit 0
	Do $ClassMethod("Security."_kind, "Get", name, .props)
	Quit 1
}

}
