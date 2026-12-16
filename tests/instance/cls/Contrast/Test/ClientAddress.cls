/// The client address a visitor's new workspaces are counted under: on a local install the peer address, with any
/// forwarding header left unread; on the public demo the one address the edge wrote in X-Forwarded-For; an IPv4 address
/// whole and an IPv6 address by its first 64 bits; and the empty string whenever the demo's header is missing, is not
/// exactly one valid address or is a loopback or unspecified one. Each case is made with a request object of its own,
/// so no HTTP is needed, and each runs in both modes whatever the mode of the running start.
Class Contrast.Test.ClientAddress Extends %UnitTest.TestCase
{

/// A local install reads the peer address and never the header, even when one is sent.
Method TestLocalIgnoresHeader()
{
	Do $$$AssertEquals(..Of(0, "192.0.2.10", "198.51.100.7"), "192.0.2.10", "IPv4 peer, a header present")
	Do $$$AssertEquals(..Of(0, "192.0.2.10", "not-an-address"), "192.0.2.10", "IPv4 peer, a header that is no address")
	Do $$$AssertEquals(..Of(0, "2001:DB8:0:7:0:0:0:1", "198.51.100.7"), "2001:db8:0:7::/64", "IPv6 peer by its first 64 bits in canonical form, a header present")
	Do $$$AssertEquals(..Of(0, "192.0.2.10", ""), "192.0.2.10", "no header")
	Do $$$AssertEquals(..Of(0, "", "198.51.100.7"), "", "no peer address: the header does not stand in for it")
}

/// The demo reads the one address the edge wrote, never the peer address, which is the edge's own.
Method TestDemoOneAddress()
{
	Do $$$AssertEquals(..Of(1, "172.30.0.5", "203.0.113.7"), "203.0.113.7", "IPv4")
	Do $$$AssertEquals(..Of(1, "172.30.0.5", "2001:0DB8:0001:0002:0000:FF00:0042:8329"), "2001:db8:1:2::/64", "IPv6, by its first 64 bits in canonical form")
	Do $$$AssertEquals(..Of(1, "172.30.0.5", "2001:db8::7"), "2001:db8::/64", "IPv6 with zeros in its first 64 bits")
	Do $$$AssertEquals(..Of(1, "172.30.0.5", " 203.0.113.7 "), "203.0.113.7", "spaces around the value")
	Do $$$AssertEquals(..Of(1, "172.30.0.5", "::ffff:203.0.113.9"), "203.0.113.9", "an IPv4 address written as IPv6 is the IPv4 client")
	Do $$$AssertEquals(..Of(1, "", "203.0.113.7"), "203.0.113.7", "no peer address needed")
}

/// The demo with no header gives the empty string, not the peer address.
Method TestDemoMissingHeader()
{
	Do $$$AssertEquals(..Of(1, "172.30.0.5", ""), "", "no header, IPv4 peer")
	Do $$$AssertEquals(..Of(1, "2001:db8::5", ""), "", "no header, IPv6 peer")
	Do $$$AssertEquals(..Of(1, "172.30.0.5", "   "), "", "a header of spaces only")
}

/// The demo with a header that is not one valid address gives the empty string.
Method TestDemoNotAnAddress()
{
	Set values = $ListBuild("not-an-address", "unknown", "203.0.113.256", "203.0.113", "203.0.113.7.1", "01.2.3.4",
	  "203.0.113.7:443", "203.0.113.-1", "1e2.0.0.1", "fe80::1%eth0", "[2001:db8::1]", "[2001:db8::1]:443", "2001:db8::1::2",
	  "12345::1", "2001:db8:0:0:0:0:0:0:1", "2001:db8:0:0:0:0:1", ":2001:db8::1", "2001:db8::1:", "2001:db8::g",
	  "::ffff:203.0.113.256", "2001:db8::1.2.3", ":::")
	// Digits of other scripts (Arabic-Indic, fullwidth) are not ASCII digits: never read as another address.
	Set values = values_$ListBuild($Char(1633)_".2.3.4", $Char(65297)_".2.3.4", $Char(1633, 1634, 1635)_".2.3.4",
	  "1.2.3."_$Char(1636), "::ffff:"_$Char(1633)_".2.3.4", "::ffff:"_$Char(65297)_".2.3.4", "2001:db8::"_$Char(65297))
	For i = 1:1:$ListLength(values) {
		Set value = $List(values, i)
		Do $$$AssertEquals(..Of(1, "172.30.0.5", value), "", "not one address: "_value)
	}
}

/// The demo with two addresses in the header (a client's own value passed on beside the edge's) gives the empty string.
Method TestDemoTwoAddresses()
{
	Set values = $ListBuild("203.0.113.7, 198.51.100.9", "203.0.113.7,198.51.100.9", "2001:db8::1, 2001:db8::2",
	  "203.0.113.7, 2001:db8::2", "203.0.113.7 198.51.100.9")
	For i = 1:1:$ListLength(values) {
		Set value = $List(values, i)
		Do $$$AssertEquals(..Of(1, "172.30.0.5", value), "", "two addresses: "_value)
	}
}

/// An IPv6 client is counted by its first 64 bits, in both modes: every address of one block gives one value, a second
/// block another, while IPv4 addresses, written as IPv4 or as IPv6, stay whole.
Method TestIPv6ByItsFirst64Bits()
{
	Set block = $ListBuild("2001:db8:1:2::1", "2001:db8:1:2:a:b:c:d", "2001:DB8:1:2:FFFF:FFFF:FFFF:FFFF",
	  "2001:0db8:0001:0002:0000:0000:0000:0000", " 2001:db8:1:2::7:7 ", "2001:db8:1:2:0:0:198.51.100.7")
	For i = 1:1:$ListLength(block) {
		Do $$$AssertEquals(..Of(1, "172.30.0.5", $List(block, i)), "2001:db8:1:2::/64", "demo, one block: "_$List(block, i))
		Do $$$AssertEquals(..Of(0, $List(block, i), ""), "2001:db8:1:2::/64", "local install, one block: "_$List(block, i))
	}
	Set other = ..Of(1, "172.30.0.5", "2001:db8:1:3::1")
	Do $$$AssertEquals(other, "2001:db8:1:3::/64", "a second block")
	Do $$$AssertNotEquals(other, ..Of(1, "172.30.0.5", "2001:db8:1:2::1"), "two blocks, two values")
	Do $$$AssertEquals(..Of(1, "172.30.0.5", "::ffff:203.0.113.9"), "203.0.113.9", "an IPv4 address written as IPv6 stays the IPv4 one")
	Do $$$AssertEquals(..Of(1, "172.30.0.5", "::FFFF:CB00:7109"), "203.0.113.9", "the same, written in hexadecimal")
	Do $$$AssertEquals(..Of(1, "172.30.0.5", "203.0.113.7"), "203.0.113.7", "IPv4 whole")
	Do $$$AssertNotEquals(..Of(1, "172.30.0.5", "203.0.113.8"), ..Of(1, "172.30.0.5", "203.0.113.7"), "two IPv4 addresses of one /24, two values")
	// The canonical form of the prefix: the four last groups zero, then RFC 5952's rules.
	Set cases = $ListBuild(
	  $ListBuild("2001:db8:1:2:a:b:c:d", "2001:db8:1:2::/64"),
	  $ListBuild("2001:db8:0:0:1::", "2001:db8::/64"),
	  $ListBuild("2001:0:0:1:a:b:c:d", "2001:0:0:1::/64"),
	  $ListBuild("0:0:0:1::5", "0:0:0:1::/64"),
	  $ListBuild("1:2:3:4:5:6:7:8", "1:2:3:4::/64"),
	  $ListBuild("FE80::1", "fe80::/64"),
	  $ListBuild("::", "::/64"),
	  $ListBuild("::192.0.2.1", "::/64"),
	  $ListBuild("64:ff9b::192.0.2.33", "64:ff9b::/64"),
	  $ListBuild("::ffff:192.0.2.1", "192.0.2.1"),
	  $ListBuild("192.0.2.1", "192.0.2.1"),
	  $ListBuild("2001:db8::1::2", ""),
	  $ListBuild("2001:db8:1:2::1/64", ""))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i)
		Do $$$AssertEquals(##class(Contrast.API.Client).Canonical($List(case, 1), 1), $List(case, 2), "first 64 bits: "_$List(case, 1))
	}
	Do $$$AssertEquals(##class(Contrast.API.Client).Canonical("2001:db8:1:2:a:b:c:d"), "2001:db8:1:2:a:b:c:d", "without the flag, all 128 bits")
}

/// On the demo a loopback or unspecified address is never a visitor's: the empty string. A local install keeps it.
Method TestDemoLoopback()
{
	Set values = $ListBuild("127.0.0.1", "127.1.2.3", "::1", "0:0:0:0:0:0:0:1", "0.0.0.0", "::", "::ffff:127.0.0.1")
	For i = 1:1:$ListLength(values) {
		Do $$$AssertEquals(..Of(1, "172.30.0.5", $List(values, i)), "", "demo, not a visitor: "_$List(values, i))
	}
	Do $$$AssertEquals(..Of(1, "172.30.0.5", "126.255.255.255"), "126.255.255.255", "demo, just outside 127.0.0.0/8")
	Do $$$AssertEquals(..Of(1, "172.30.0.5", "::2"), "::/64", "demo, an IPv6 address that is neither")
	Do $$$AssertEquals(..Of(0, "127.0.0.1", ""), "127.0.0.1", "local install, loopback peer")
}

/// The canonical forms: IPv4 as written without leading zeros, IPv6 by RFC 5952.
Method TestCanonical()
{
	Set cases = $ListBuild(
	  $ListBuild("192.0.2.1", "192.0.2.1"),
	  $ListBuild("0.0.0.0", "0.0.0.0"),
	  $ListBuild("255.255.255.255", "255.255.255.255"),
	  $ListBuild("2001:db8:0:0:1:0:0:1", "2001:db8::1:0:0:1"),
	  $ListBuild("2001:0:0:1:0:0:0:1", "2001:0:0:1::1"),
	  $ListBuild("2001:db8:0:1:1:1:1:1", "2001:db8:0:1:1:1:1:1"),
	  $ListBuild("0:0:0:0:0:0:0:0", "::"),
	  $ListBuild("::", "::"),
	  $ListBuild("0:0:0:0:0:0:0:1", "::1"),
	  $ListBuild("1:2:3:4:5:6:7::", "1:2:3:4:5:6:7:0"),
	  $ListBuild("1::", "1::"),
	  $ListBuild("fe80:0:0:0:0:0:0:1", "fe80::1"),
	  $ListBuild("::ffff:c000:0201", "192.0.2.1"),
	  $ListBuild("::192.0.2.1", "::c000:201"),
	  $ListBuild("64:ff9b::192.0.2.33", "64:ff9b::c000:221"))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i)
		Do $$$AssertEquals(##class(Contrast.API.Client).Canonical($List(case, 1)), $List(case, 2), $List(case, 1))
	}
}

/// Address() itself, on the current request and in the mode of the running start: the demo's header on a start with
/// CONTRAST_DEMO=1, the peer address on any other; and the empty string outside a request.
Method TestAddressOfRunningStart()
{
	New %request
	Kill %request
	Do $$$AssertEquals(##class(Contrast.API.Client).Address(), "", "no request")
	Set %request = ##class(%CSP.Request).%New()
	Set %request.CgiEnvs("REMOTE_ADDR") = "192.0.2.10"
	Set %request.CgiEnvs("HTTP_X_FORWARDED_FOR") = "203.0.113.7"
	Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	Do $$$LogMessage("CONTRAST_DEMO of this start: "_##class(Contrast.Setup).Setting("CONTRAST_DEMO"))
	Do $$$AssertEquals(##class(Contrast.API.Client).Address(), $Select(demo: "203.0.113.7", 1: "192.0.2.10"), "the mode of this start, demo "_demo)
	Kill %request.CgiEnvs("HTTP_X_FORWARDED_FOR")
	Do $$$AssertEquals(##class(Contrast.API.Client).Address(), $Select(demo: "", 1: "192.0.2.10"), "without the header, demo "_demo)
	// Address() itself gives an IPv6 client by its first 64 bits, so every caller counts the same value.
	Set %request.CgiEnvs("REMOTE_ADDR") = "2001:db8:9:9::1"
	Set %request.CgiEnvs("HTTP_X_FORWARDED_FOR") = "2001:db8:1:2:a:b:c:d"
	Do $$$AssertEquals(##class(Contrast.API.Client).Address(), $Select(demo: "2001:db8:1:2::/64", 1: "2001:db8:9:9::/64"), "IPv6 by its first 64 bits, demo "_demo)
}

/// Address() itself in each mode on a local install: the stored setting is switched to the demo and back to a local
/// install for one assertion each, then put back as it was, so the way Address() reads the mode is proven there too, not
/// only on a demo start. The setting holds for every process of the instance, so the test runs only on a start whose
/// mode is a local install (CONTRAST_DEMO 0): on the demo it would switch the running instance to local mode for a
/// moment, and for good if it were stopped half way. Skipped on any other start, where TestAddressOfRunningStart
/// proves the demo's branch.
Method TestAddressInEachMode()
{
	Set mode = ##class(Contrast.Setup).Setting("CONTRAST_DEMO")
	If mode '= "0" {
		Do $$$AssertSkipped("this start is not a local install (CONTRAST_DEMO "_mode_"): the test would switch its mode")
		Quit
	}
	New %request
	Set %request = ##class(%CSP.Request).%New()
	Set %request.CgiEnvs("REMOTE_ADDR") = "192.0.2.10"
	Set %request.CgiEnvs("HTTP_X_FORWARDED_FOR") = "203.0.113.7"
	Set had = $Data(^Contrast.Config("setting", "CONTRAST_DEMO"), stored) # 2
	Try {
		Set ^Contrast.Config("setting", "CONTRAST_DEMO") = "1"
		Set demo = ##class(Contrast.API.Client).Address()
		Set ^Contrast.Config("setting", "CONTRAST_DEMO") = "0"
		Set local = ##class(Contrast.API.Client).Address()
	} Catch ex {
		Set demo = "error: "_ex.DisplayString(), local = demo
	}
	If had {
		Set ^Contrast.Config("setting", "CONTRAST_DEMO") = stored
	} Else {
		Kill ^Contrast.Config("setting", "CONTRAST_DEMO")
	}
	Do $$$AssertEquals(demo, "203.0.113.7", "CONTRAST_DEMO=1: the edge's header")
	Do $$$AssertEquals(local, "192.0.2.10", "CONTRAST_DEMO=0: the peer address")
	Do $$$AssertEquals($Data(^Contrast.Config("setting", "CONTRAST_DEMO")) # 2, had, "the stored setting put back")
}

/// The address of a request made here with the peer address <var>peer</var> and the header <var>forwarded</var>
/// (each left out when empty), in the mode <var>demo</var>.
Method Of(demo As %Boolean, peer As %String, forwarded As %String) As %String
{
	Set request = ##class(%CSP.Request).%New()
	Set:peer'="" request.CgiEnvs("REMOTE_ADDR") = peer
	Set:forwarded'="" request.CgiEnvs("HTTP_X_FORWARDED_FOR") = forwarded
	Quit ##class(Contrast.API.Client).AddressOf(request, demo)
}

}
