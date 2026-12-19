/// <p><b>In short.</b> Proves the rules' proposal of <class>Contrast.AI.Proposal</class>: its lines, each reason with
/// the facts it cites, against its rendered sentences, and the live branch's own steps.
/// <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table names. It never
/// leaves anything written: the records a test writes are rolled back, and the settings and key it changes are put
/// back.</p>
/// Tests of the rules' proposal of <class>Contrast.AI.Proposal</class>: its <code>lines</code>, each reason with the
/// facts it cites, against its <code>rendered</code> sentences.
/// <p>For every case the rules can write (a shipment whose receipt would make orders due now ready and no ready order
/// short, a shipment past its promised date, one past its expected arrival, the next
/// one promised, the effect of a receipt when it is computed and when it is not, and no shipment on the way), the
/// texts of <code>lines</code> are <code>rendered</code>, in the same order; every fact a line cites is a fact of the
/// bundle; and no line's text holds a fact id. The sentences offered for a bundle, what each may explain and cite, and
/// the refusal of a sentence that is not offered are tested too, as is the stored proposal of a record written before
/// proposals had lines. The live branch's own steps are tested too: the effective mode's reasons, the model asked only
/// outside a transaction and the lock, and the model's answer recorded, a second answer dropped and an analysis that
/// did not ask falling back. <method>TestBaseShortage</method> and <method>TestOffered</method> read the base workspace's
/// candy cane shortage on the supplied snapshot at the default settings, so they need an instance whose base workspace
/// is published with them; the other methods build their bundles themselves. Nothing is left written: the records a
/// test writes are rolled back, and the settings and key a test changes are put back.</p>
Class Contrast.Test.Proposal Extends %UnitTest.TestCase
{

/// The candy cane shortage of the base workspace on the supplied snapshot.
Parameter EPISODE = "se-1-PART001-1";

/// The shipment the rules ask the dock about for it: the 117 packs expected on the snapshot's day, whose receipt
/// would make the orders due now ready with none becoming short.
Parameter SHIPMENT = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// The shipment the supplier is chased about: the 440 packs past their promised date, the largest overdue.
Parameter LATE = "d9882c88-e199-4d8b-a7c6-42243814230c";

/// The reason that names the shipment the dock is asked about, as a judge reads it on the supplied data.
Parameter DUENOWWORDS = "Shipment a91f55ee from Prairie Crunch Snacks (117 packs of candy canes), expected Fri 11 Dec, would make the 3 orders due now ready with none becoming short, so the dock is asked about it first.";

/// The shortage fact of the built bundles.
Parameter TESTSHORTAGE = "shortage:se-1-PART901-1";

/// The rules' proposal of the base workspace's candy cane shortage: the dock is asked about the shipment expected
/// today, whose receipt would make the orders due now ready with none becoming short, said as the reason, then what
/// receiving it would change, each line citing its facts; the supplier is chased about the largest overdue shipment,
/// whose receipt would make ready orders short of gingerbread; the ranking, the options and their ids as before.
Method TestBaseShortage()
{
	Try {
		Set ws = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
		Quit:'$$$AssertTrue($IsObject(ws), "the instance holds the base workspace")
		Set sc = ##class(Contrast.Evidence).ShortageBundle("base", ws.generation, ..#EPISODE, .bundle)
		Quit:'$$$AssertStatusOK(sc, "the bundle of " _ ..#EPISODE _ " is read")
		Set proposal = ..Make(bundle)
		Quit:'$IsObject(proposal)
		Do ..CheckLines(proposal, bundle, "base " _ ..#EPISODE)
		Do $$$AssertEquals(..Join(proposal.rendered), ..BaseRendered(bundle), "the two reasons read with the expected date and the orders due now, their figures and date those of the bundle")
		Do $$$AssertNotTrue(..Join(proposal.rendered) [ "committed", "no reason says committed for a supplier's date")
		Do $$$AssertNotTrue(..Join(proposal.rendered) [ "do not compare", "no reason says the rules do not compare what each shipment would change")
		Do $$$AssertEquals($Piece(..Join(proposal.rendered), "|"), ..#DUENOWWORDS, "the reason a judge reads: the shipment that frees the orders due now with none becoming short, its quantity with its unit")
		Do $$$AssertEquals($Piece(..Join(proposal.rendered), "|", 2), "If the Prairie Crunch Snacks shipment is received with an expiry date: 56 more orders ready, none become short; net 56 orders and 121 baskets.", "what receiving it would change, as a judge reads it")
		Do $$$AssertEquals(proposal.rendered.%Size(), 2, "two reasons: no other shipment is left to name")
		Do $$$AssertEquals(..Join(proposal.sentenceIds), "pick_ask_dock_frees_due_now|effect_net", "the sentence ids: why the dock is asked about this shipment, then its effect")
		Do $$$AssertEquals(..Cited(proposal), "shipment:" _ ..#SHIPMENT _ ",effect:" _ ..#SHIPMENT _ "|effect:" _ ..#SHIPMENT, "the first line cites the shipment and its effect, the effect line its effect")
		Do $$$AssertEquals(..Join(proposal.factIds), "option:ask_dock|shipment:" _ ..#SHIPMENT _ "|effect:" _ ..#SHIPMENT, "the proposal's facts: the pick's option, the shipment and its effect")
		Do $$$AssertTrue(..FreesDueNowByFigures(bundle, ..#SHIPMENT), "by its own figures the shipment the dock is asked about makes every order due now ready and costs no ready order")
		Do $$$AssertNotTrue(..FreesDueNowByFigures(bundle, ..#LATE), "and by its own figures the largest overdue shipment does not")
		// The words a judge reads of the late shipment's cost: gingerbread, by the engine's own list of lost orders.
		Set late = ##class(Contrast.Evidence).Facts(bundle).%Get("effect:" _ ..#LATE)
		// Under the default reading of the shelf life's last day (too soon) it leaves 9 short; when the last day counts, 10.
		Set lost = $Select(##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY") = "counts": 10, 1: 9)
		Do $$$AssertEquals(late.ordersLost _ ##class(Contrast.AI.Proposal).ShortOf(late, ##class(Contrast.Evidence).Facts(bundle)), lost _ " of gingerbread cookies", "the late shipment's receipt would make "_lost_" ready orders short, of gingerbread")
		// The rules' order, the options and their ids do not change; each option names its own shipment.
		Do $$$AssertEquals(..Join(proposal.ranking), "ask_dock|chase_supplier|hold_review", "the ranking on the supplied data is as before")
		Set sc = ##class(Contrast.Evidence).Options(bundle, .legal, .pick, .pickShipment, .options)
		Do $$$AssertStatusOK(sc, "the options are read")
		Do $$$AssertEquals(legal _ " " _ pick _ " " _ pickShipment, "A,B,C ask_dock " _ ..#SHIPMENT, "the legal options and the rules' pick are as before, and the pick names the shipment expected today")
		Set ids = "", iter = options.%GetIterator()
		While iter.%GetNext(, .option) { Set ids = ids _ $Select(ids = "": "", 1: ",") _ option.letter _ ":" _ option.optionId _ ":" _ option.shipmentId }
		Do $$$AssertEquals(ids, "A:ask_dock:" _ ..#SHIPMENT _ ",B:chase_supplier:" _ ..#LATE _ ",C:hold_review:", "the options and their ids are as before: the dock is asked about today's shipment, the supplier chased about the late one")
		Do $$$AssertEquals(options.%Get(0).sentence, "Ask the dock whether a shipment of the part has arrived. Asking commits to nothing; receiving it is a separate step.", "the card says that asking commits to nothing and that receiving is a separate step")
	} Catch ex {
		Do $$$AssertFailure("TestBaseShortage raised " _ ex.DisplayString())
	}
}

/// The dock is asked about a shipment because its receipt would make orders due now ready and no ready order short:
/// the reason says so, with the day it is expected when it has one, "the order due now" for one, and how many of the
/// orders due now when not all; it cites the shipment and its effect, and the effect's sentence follows. A shipment
/// that also carries another part may free that part's orders and none of this shortage's, so of it the reason gives
/// the orders due now as a count ("1 order due now", "3 orders due now") and never as the shortage's own. It is the
/// reason whether or not the shipment is also past its promised date, and the sentences of the dates are then not
/// offered. A receipt that makes a ready order short, one that makes no order due now ready and one whose effect is
/// not computed keep the reason of the date. The model is offered the same sentence in the same words.
Method TestFreesDueNowPick()
{
	Try {
		Set start = "Shipment 5a1e0000 from North Pole Sweets (300 packs of gift ribbons)"
		Set end = " ready with none becoming short, so the dock is asked about it first."
		Set cases = $ListBuild(
			$ListBuild("pickedFrees=1", start _ ", expected Mon 7 Dec, would make the 3 orders due now" _ end, "every order due now"),
			$ListBuild("pickedFrees=1,dueNow=1,pickedDueNow=1", start _ ", expected Mon 7 Dec, would make the order due now" _ end, "one order due now: the singular"),
			$ListBuild("pickedFrees=1,pickedDueNow=2", start _ ", expected Mon 7 Dec, would make 2 of the 3 orders due now" _ end, "some of the orders due now: how many of how many"),
			$ListBuild("pickedFrees=1,pickedEta=", start _ " would make the 3 orders due now" _ end, "no expected date: none said"),
			$ListBuild("pickedFrees=1,notPast=1", start _ ", expected Mon 7 Dec, would make the 3 orders due now" _ end, "not past its promised date: the same reason"),
			$ListBuild("pickedFrees=1,dueNow=1,pickedDueNow=1,otherPart=1", start _ ", expected Mon 7 Dec, would make 1 order due now" _ end, "another part aboard and one order freed: a count, not the shortage's own order due now"),
			$ListBuild("pickedFrees=1,otherPart=1", start _ ", expected Mon 7 Dec, would make 3 orders due now" _ end, "another part aboard and as many freed as the shortage has due now: still a count"),
			$ListBuild("pickedFrees=1,pickedDueNow=2,otherPart=1", start _ ", expected Mon 7 Dec, would make 2 orders due now" _ end, "another part aboard and fewer freed: a count, not how many of how many"))
		For i = 1:1:$ListLength(cases) {
			Set case = $List(cases, i)
			Set bundle = ..DueNowBundle($List(case, 1) _ ",alone=1")
			Set proposal = ..Make(bundle)
			Continue:'$IsObject(proposal)
			Do ..CheckLines(proposal, bundle, $List(case, 3))
			Do $$$AssertEquals(..Join(proposal.ranking), "ask_dock|hold_review", $List(case, 3) _ ": the ranking is the rules' own")
			Do $$$AssertEquals(..Join(proposal.sentenceIds), "pick_ask_dock_frees_due_now|effect_net", $List(case, 3) _ ": the reason, then the effect")
			Do $$$AssertEquals(proposal.rendered.%Get(0), $List(case, 2), $List(case, 3))
			Do $$$AssertEquals(##class(Contrast.AI.Proposal).Text("pick_ask_dock_frees_due_now", bundle), $List(case, 2), $List(case, 3) _ ": the words Text writes")
			Do $$$AssertEquals(##class(Contrast.AI.Proposal).Text("pick_ask_dock_past_committed", bundle) _ ##class(Contrast.AI.Proposal).Text("pick_ask_dock_past_eta", bundle), "", $List(case, 3) _ ": the sentences of the dates are not written")
			Do $$$AssertEquals(..Cited(proposal), "shipment:" _ ..ShipmentId() _ ",effect:" _ ..ShipmentId() _ "|effect:" _ ..ShipmentId(), $List(case, 3) _ ": the reason cites the shipment and its effect, the effect line its effect")
			Do $$$AssertEquals(proposal.rendered.%Get(1), "If the North Pole Sweets shipment is received with an expiry date: 12 more orders ready, none become short; net 12 orders and 25 baskets.", $List(case, 3) _ ": what receiving it would change")
		}
		// Where the receipt would not do so, the dock is asked because of the date, as before.
		Set kept = $ListBuild(
			$ListBuild("", "the receipt would make ready orders short"),
			$ListBuild("pickedFrees=1,pickedDueNow=0", "the receipt would make no order due now ready"),
			$ListBuild("pickedFrees=1,pickedComputed=0", "the effect is not computed"))
		For i = 1:1:$ListLength(kept) {
			Set case = $List(kept, i)
			Set bundle = ..DueNowBundle($List(case, 1) _ ",alone=1")
			Do $$$AssertEquals(##class(Contrast.AI.Proposal).Text("pick_ask_dock_frees_due_now", bundle), "", $List(case, 2) _ ": the reason is not written")
			Do $$$AssertTrue(##class(Contrast.AI.Proposal).Text("pick_ask_dock_past_committed", bundle) [ "past its promised date of Tue 8 Dec, so it may already be at the dock", $List(case, 2) _ ": the reason of the promised date is")
		}
		// What is offered, and to the model in the same words.
		Set bundle = ..DueNowBundle("pickedFrees=1,alone=1")
		Set t = "shipment:" _ ..ShipmentId(), e = "effect:" _ ..ShipmentId()
		Do $$$AssertEquals(..OfferedList(bundle), "pick_ask_dock_frees_due_now[ask_dock]{" _ t _ "," _ e _ ",option:ask_dock}|pick_hold_review[hold_review]{" _ ..#TESTSHORTAGE _ ",part:PART901,option:hold_review}|effect_net[ask_dock]{" _ e _ "," _ t _ "}", "offered: the reason for ask_dock with the shipment, its effect and the option to cite, then the effect")
		$$$ThrowOnError(##class(Contrast.AI.Proposal).Offered(bundle, .offered))
		Do $$$AssertEquals(offered.%Get(0).text, $List($List(cases, 1), 2), "the model is given the reason in the words a person reads")
	} Catch ex {
		Do $$$AssertFailure("TestFreesDueNowPick raised " _ ex.DisplayString())
	}
}

/// A quantity of a part says its unit once, in one of three forms, with the parts' names as the data gives them: a
/// name whose brackets give a count (ct, pk) is counted in packs ("440 packs of candy canes", "1 pack of candy
/// canes"); a thing named with no size takes its plural for more than one ("30 shortbread tins", "1 shortbread tin",
/// "2 holiday boxes"), and a name already plural stays ("4 dark chocolate santas"); any other name, such as one whose
/// brackets give a weight, is counted in units ("370 units of peppermint bark", "1 unit of peppermint bark").
Method TestQuantity()
{
	// A count in the name: packs.
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(440, "Candy Canes (12 ct)"), "440 packs of candy canes", "a count in brackets: packs")
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(1, "Candy Canes (12 ct)"), "1 pack of candy canes", "one pack")
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(6, "Hot Cocoa Mix (6 pk)"), "6 packs of hot cocoa mix", "a pack size in brackets: packs")
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(12, "Cranberry Granola Bars (6 ct)"), "12 packs of cranberry granola bars", "a count of six: packs")
	// A thing named with no size: its plural.
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(30, "Shortbread Tin"), "30 shortbread tins", "no size: the thing itself, in the plural")
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(1, "Shortbread Tin"), "1 shortbread tin", "one thing")
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(5, "Gift Basket & Wrap Set"), "5 gift basket & wrap sets", "the last word takes the plural")
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(4, "Dark Chocolate Santas"), "4 dark chocolate santas", "a name already plural stays")
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(2, "Gingerbread House Kit"), "2 gingerbread house kits", "a kit with no size")
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(2, "Holiday Box"), "2 holiday boxes", "a name ending in x takes es")
	// Any other: units.
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(370, "Peppermint Bark (8 oz)"), "370 units of peppermint bark", "a weight in brackets: units")
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(1, "Peppermint Bark (8 oz)"), "1 unit of peppermint bark", "one unit")
	Do $$$AssertEquals(##class(Contrast.Evidence).Quantity(24, "Mixed Holiday Nuts (16 oz)"), "24 units of mixed holiday nuts", "another weight: units")
}

/// A shipment past its promised date, its effect computed: two lines.
Method TestPastCommitted()
{
	Try {
		Set bundle = ..Bundle("ask_dock", 1, 1, 1)
		Set proposal = ..Make(bundle)
		Quit:'$IsObject(proposal)
		Do ..CheckLines(proposal, bundle, "past committed")
		Do $$$AssertEquals(..Join(proposal.sentenceIds), "pick_ask_dock_past_committed|effect_net", "the shipment's sentence, then the effect's")
		Do $$$AssertEquals(..Join(proposal.rendered), "Shipment 5a1e0000 from North Pole Sweets (300 packs of gift ribbons) is 2 days past its promised date of Tue 8 Dec, so it may already be at the dock, and asking costs nothing.|If the North Pole Sweets shipment is received with an expiry date: 12 more orders ready, 2 ready orders become short; net 10 orders and 25 baskets.", "the two sentences in the evidence's dates and figures")
		Do $$$AssertEquals(..Cited(proposal), "shipment:" _ ..ShipmentId() _ "|effect:" _ ..ShipmentId(), "each line cites its one fact")
	} Catch ex {
		Do $$$AssertFailure("TestPastCommitted raised " _ ex.DisplayString())
	}
}

/// The effect's sentence names what the orders a receipt costs become short of, from the engine's list on the effect
/// (most orders first): one ingredient, two, and more than two ("and <n> other ingredients"); each named by the bundle's
/// part fact, else the product's record, else its id. With no list, or an empty one, the sentence keeps its shorter
/// form. The order count stays the effect's own: each order once.
Method TestCostNamed()
{
	Try {
		Set start = "If the North Pole Sweets shipment is received with an expiry date: 12 more orders ready, 2 ready orders become short"
		Set end = "; net 10 orders and 25 baskets."
		Set cases = $ListBuild(
			$ListBuild("", "", "no list: the shorter form"),
			$ListBuild("[]", "", "an empty list: the shorter form"),
			$ListBuild("PART902:2", " of tinsel", "one ingredient, by its part fact"),
			$ListBuild("PART902:2,PART004:1", " of tinsel and gingerbread cookies", "two ingredients, the second by the product's record"),
			$ListBuild("PART902:2,PART004:1,PART999:1", " of tinsel and 2 other ingredients", "three ingredients: the first, then how many others"),
			$ListBuild("PART999:2", " of part999", "an ingredient with no name anywhere, by its id"))
		For i = 1:1:$ListLength(cases) {
			Set case = $List(cases, i)
			Set bundle = ..Bundle("ask_dock", 1, 1, 1, , , $List(case, 1))
			Set proposal = ..Make(bundle)
			Continue:'$IsObject(proposal)
			Do ..CheckLines(proposal, bundle, $List(case, 3))
			Do $$$AssertEquals(..Join(proposal.sentenceIds), "pick_ask_dock_past_committed|effect_net", $List(case, 3) _ ": the same two sentences")
			Do $$$AssertEquals(proposal.rendered.%Get(1), start _ $List(case, 2) _ end, $List(case, 3))
			Do $$$AssertEquals(##class(Contrast.AI.Proposal).Text("effect_net", bundle), proposal.rendered.%Get(1), $List(case, 3) _ ": the words Text writes")
		}
		// A count of one takes the singular, a count of none the plural.
		Set bundle = ..Bundle("ask_dock", 1, 1, 1, , , "PART902:1")
		Set iter = bundle.facts.%GetIterator()
		While iter.%GetNext(, .fact) {
			If fact.type = "effect" Do fact.%Set("ordersGained", 1, "number"), fact.%Set("ordersLost", 1, "number"), fact.%Set("netOrders", 0, "number"), fact.%Set("netBaskets", 1, "number")
		}
		Set proposal = ..Make(bundle)
		If $IsObject(proposal) {
			Do ..CheckLines(proposal, bundle, "counts of one")
			Do $$$AssertEquals(proposal.rendered.%Get(1), "If the North Pole Sweets shipment is received with an expiry date: 1 more order ready, 1 ready order becomes short of tinsel; net 0 orders and 1 basket.", "counts of one: the singular")
			Do $$$AssertEquals(##class(Contrast.AI.Proposal).Text("effect_net", bundle), proposal.rendered.%Get(1), "counts of one: the words Text writes")
		}
	} Catch ex {
		Do $$$AssertFailure("TestCostNamed raised " _ ex.DisplayString())
	}
}

/// A shipment past its expected arrival but not its promised date, its effect computed.
Method TestPastExpected()
{
	Try {
		Set bundle = ..Bundle("ask_dock", 0, 1, 1)
		Set proposal = ..Make(bundle)
		Quit:'$IsObject(proposal)
		Do ..CheckLines(proposal, bundle, "past expected")
		Do $$$AssertEquals(..Join(proposal.sentenceIds), "pick_ask_dock_past_eta|effect_net", "the expected arrival's sentence, then the effect's")
		Do $$$AssertEquals($Piece(..Join(proposal.rendered), "|"), "Shipment 5a1e0000 from North Pole Sweets (300 packs of gift ribbons) is past its expected arrival of Mon 7 Dec.", "the date is the expected arrival")
		Do $$$AssertEquals(..Cited(proposal), "shipment:" _ ..ShipmentId() _ "|effect:" _ ..ShipmentId(), "each line cites its one fact")
	} Catch ex {
		Do $$$AssertFailure("TestPastExpected raised " _ ex.DisplayString())
	}
}

/// The next shipment promised, chased with the supplier, its effect not computed: one line, and no effect is cited.
Method TestNextPromised()
{
	Try {
		Set bundle = ..Bundle("chase_supplier", 0, 0, 0)
		Set proposal = ..Make(bundle)
		Quit:'$IsObject(proposal)
		Do ..CheckLines(proposal, bundle, "next promised")
		Do $$$AssertEquals(..Join(proposal.sentenceIds), "pick_chase_supplier", "the next promised shipment's sentence alone")
		Do $$$AssertEquals(..Join(proposal.rendered), "Shipment 5a1e0000 from North Pole Sweets (300 packs of gift ribbons) is the next one promised, for Tue 15 Dec 2026.", "a date outside the planning week carries its year")
		Do $$$AssertEquals(..Cited(proposal), "shipment:" _ ..ShipmentId(), "the line cites the shipment")
		Do $$$AssertEquals(..Join(proposal.factIds), "option:chase_supplier|shipment:" _ ..ShipmentId(), "an effect not computed is not among the proposal's facts")
	} Catch ex {
		Do $$$AssertFailure("TestNextPromised raised " _ ex.DisplayString())
	}
}

/// A shipment past its promised date whose effect is not computed: the shipment's line only.
Method TestEffectNotComputed()
{
	Try {
		Set bundle = ..Bundle("ask_dock", 1, 1, 0)
		Set proposal = ..Make(bundle)
		Quit:'$IsObject(proposal)
		Do ..CheckLines(proposal, bundle, "effect not computed")
		Do $$$AssertEquals(..Join(proposal.sentenceIds), "pick_ask_dock_past_committed", "no effect sentence")
		Do $$$AssertEquals(..Cited(proposal), "shipment:" _ ..ShipmentId(), "the line cites the shipment")
	} Catch ex {
		Do $$$AssertFailure("TestEffectNotComputed raised " _ ex.DisplayString())
	}
}

/// No shipment on the way: one line that cites the shortage, also when the bundle has no part fact to name the part.
Method TestNoShipment()
{
	Try {
		Set bundle = ..Bundle("hold_review", 0, 0, 0)
		Set proposal = ..Make(bundle)
		Quit:'$IsObject(proposal)
		Do ..CheckLines(proposal, bundle, "no shipment")
		Do $$$AssertEquals(..Join(proposal.sentenceIds), "pick_hold_review", "the hold sentence")
		Do $$$AssertEquals(..Join(proposal.rendered), "No shipment of gift ribbons is on the way, so the orders wait for the next day's review.", "the part by its short name")
		Do $$$AssertEquals(..Cited(proposal), ..#TESTSHORTAGE, "the line cites the shortage")
		Do $$$AssertEquals(..Join(proposal.factIds), "option:hold_review|" _ ..#TESTSHORTAGE, "the proposal's facts are the option and the shortage")

		Set bundle = ..Bundle("hold_review", 0, 0, 0, 0)
		Set proposal = ..Make(bundle)
		Quit:'$IsObject(proposal)
		Do ..CheckLines(proposal, bundle, "no shipment, no part fact")
		Do $$$AssertEquals(..Join(proposal.rendered), "No shipment of part901 is on the way, so the orders wait for the next day's review.", "the part by its id when the bundle has no name for it")
		Do $$$AssertEquals(..Cited(proposal), ..#TESTSHORTAGE, "the line still cites the shortage")
	} Catch ex {
		Do $$$AssertFailure("TestNoShipment raised " _ ex.DisplayString())
	}
}

/// A rules' pick that no offered sentence explains, here an option naming a shipment the bundle lacks: the rules'
/// proposal is refused with <code>server_error</code>, so nothing empty is proposed or stored.
Method TestUnexplainedPick()
{
	Try {
		Set bundle = ..Bundle("ask_dock", 1, 1, 1)
		Set iter = bundle.facts.%GetIterator()
		While iter.%GetNext(, .fact) {
			Set:fact.factId="option:ask_dock" fact.shipmentId = "5a1e0000-0000-4000-8000-00000000dead"
		}
		Set sc = ##class(Contrast.Evidence).Options(bundle, .legal, .pick)
		Quit:'$$$AssertStatusOK(sc, "the options of the bundle are read")
		Set proposal = "", sc = $$$OK
		Try {
			Set proposal = ##class(Contrast.AI.Proposal).RulesProposal(bundle, pick, legal, "rules", "no_key", "ai-test-1", 1)
		} Catch inner {
			Set sc = inner.AsStatus()
		}
		Do $$$AssertTrue('$IsObject(proposal), "no proposal is made for a pick no sentence explains")
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "the rules' proposal is refused with server_error")
	} Catch ex {
		Do $$$AssertFailure("TestUnexplainedPick raised " _ ex.DisplayString())
	}
}

/// The sentences offered for the base workspace's candy cane shortage and for each built bundle: which, in order, what
/// each may explain and cite, and that each one's text is the text <method>Contrast.AI.Proposal.Text</method> writes.
/// A sentence not offered has no text, and a bundle without its shortage fact is refused.
Method TestOffered()
{
	Try {
		Set ws = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
		Quit:'$$$AssertTrue($IsObject(ws), "the instance holds the base workspace")
		Set sc = ##class(Contrast.Evidence).ShortageBundle("base", ws.generation, ..#EPISODE, .bundle)
		Quit:'$$$AssertStatusOK(sc, "the bundle of " _ ..#EPISODE _ " is read")
		Set s = "shipment:" _ ..#SHIPMENT
		Do $$$AssertEquals(..OfferedList(bundle), "pick_ask_dock_frees_due_now[ask_dock]{" _ s _ ",effect:" _ ..#SHIPMENT _ ",option:ask_dock}|effect_net[ask_dock]{effect:" _ ..#SHIPMENT _ "," _ s _ "}", "base: the sentence of the shipment the dock is asked about, then its effect for the one option that names it")
		Do $$$AssertEquals(##class(Contrast.AI.Proposal).Text("pick_hold_review", bundle), "", "base: a sentence not offered has no text")

		Set t = "shipment:" _ ..ShipmentId(), e = "effect:" _ ..ShipmentId()
		Do $$$AssertEquals(..OfferedList(..Bundle("ask_dock", 1, 1, 1)), "pick_ask_dock_past_committed[ask_dock]{" _ t _ ",option:ask_dock}|pick_hold_review[hold_review]{" _ ..#TESTSHORTAGE _ ",part:PART901,option:hold_review}|effect_net[ask_dock]{" _ e _ "," _ t _ "}", "past committed: with the supplier not chased, the hold sentence is offered too")
		Do $$$AssertEquals(..OfferedList(..Bundle("ask_dock", 0, 1, 0)), "pick_ask_dock_past_eta[ask_dock]{" _ t _ ",option:ask_dock}|pick_hold_review[hold_review]{" _ ..#TESTSHORTAGE _ ",part:PART901,option:hold_review}", "past expected, effect not computed: no effect sentence")
		Do $$$AssertEquals(..OfferedList(..Bundle("chase_supplier", 0, 1, 1)), "pick_chase_supplier[chase_supplier]{" _ t _ ",option:chase_supplier,supplier:SUP901/committed,supplier:SUP901/requested}|effect_net[chase_supplier]{" _ e _ "," _ t _ "}", "next promised: the supplier's records may be cited")
		Do $$$AssertEquals(..OfferedList(..Bundle("hold_review", 0, 0, 0, 0)), "pick_hold_review[hold_review]{" _ ..#TESTSHORTAGE _ ",option:hold_review}", "no shipment and no part fact: a fact the bundle lacks may not be cited")

		Set bundle = ..Bundle("ask_dock", 1, 1, 1, 1, 0)
		Set sc = ##class(Contrast.AI.Proposal).Offered(bundle, .offered)
		Do $$$AssertStatusNotOK(sc, "a bundle without its shortage fact is refused")
		Do $$$AssertEquals(offered.%Size(), 0, "and offers nothing")
	} Catch ex {
		Do $$$AssertFailure("TestOffered raised " _ ex.DisplayString())
	}
}

/// The lines of reasons given in order: each sentence's text with the facts as given, every fact once in
/// <var>factIds</var>; and a sentence not offered for the bundle refused, with nothing written out.
Method TestLines()
{
	Try {
		Set bundle = ..Bundle("ask_dock", 1, 1, 1)
		Set t = "shipment:" _ ..ShipmentId(), e = "effect:" _ ..ShipmentId()
		Set reasons = [{"sentenceId": "effect_net", "factIds": [(e), (t)]}, {"sentenceId": "pick_ask_dock_past_committed", "factIds": [(t), "option:ask_dock"]}]
		Set sc = ##class(Contrast.AI.Proposal).Lines(bundle, reasons, .lines, .rendered, .sentenceIds, .factIds)
		Quit:'$$$AssertStatusOK(sc, "two offered sentences are written")
		Do $$$AssertEquals(..Join(sentenceIds), "effect_net|pick_ask_dock_past_committed", "in the order given")
		Do $$$AssertEquals($Piece(..Join(rendered), "|", 2), ##class(Contrast.AI.Proposal).Text("pick_ask_dock_past_committed", bundle), "with each sentence's words")
		Do $$$AssertEquals(lines.%Get(1).text, rendered.%Get(1), "a line's text is its rendered sentence")
		Do $$$AssertEquals(lines.%Get(0).factIds.%ToJSON(), "[""" _ e _ """,""" _ t _ """]", "a line's facts are as given")
		Do $$$AssertEquals(..Join(factIds), e _ "|" _ t _ "|option:ask_dock", "every line's facts in order, each once")

		Set reasons = [{"sentenceId": "pick_ask_dock_past_committed", "factIds": [(t)]}, {"sentenceId": "pick_chase_supplier", "factIds": [(t)]}]
		Set sc = ##class(Contrast.AI.Proposal).Lines(bundle, reasons, .lines, .rendered, .sentenceIds, .factIds)
		Do $$$AssertStatusNotOK(sc, "a sentence not offered for the bundle is refused")
		Do $$$AssertEquals(lines.%Size() + rendered.%Size() + sentenceIds.%Size() + factIds.%Size(), 0, "and nothing is written out")
	} Catch ex {
		Do $$$AssertFailure("TestLines raised " _ ex.DisplayString())
	}
}

/// A record written before proposals had lines is read with one line per rendered sentence, citing nothing; a record
/// with lines is read as stored. The records are written in a transaction that is rolled back.
Method TestStored()
{
	Set ws = "t-pr-" _ $Job
	TStart
	Try {
		Set older = {"source": "rules", "rendered": ["First sentence.", "Second sentence."], "factIds": ["option:ask_dock"]}
		Set newer = {"source": "rules", "rendered": ["First sentence."], "lines": [{"text": "First sentence.", "factIds": ["shipment:x"]}]}
		Set k = 0
		For output = older, newer {
			Set k = k + 1, row = ##class(Contrast.Data.AiRecord).%New()
			Set row.workspaceId = ws, row.generation = 1, row.id = "ai-1-" _ k, row.decisionIssueId = "di-1-PART901-1-r" _ k
			Set row.episodeId = "se-1-PART901-1", row.evidenceRevision = k, row.mode = "rules", row.source = "rules"
			Set row.fallbackReason = "no_key", row.bundleHash = "test", row.output = output.%ToJSON(), row.validation = {"passed": true}.%ToJSON()
			Set row.startedAt = $ZDateTime($ZTimeStamp, 3, 1, 0), row.correlationId = "c-proposal-test"
			Do row.bundle.Write("{}")
			$$$ThrowOnError(row.%Save())
		}
		Set read = ##class(Contrast.AI.Proposal).Stored(ws, "ai-1-1")
		Do $$$AssertEquals(read.lines.%ToJSON(), "[{""text"":""First sentence."",""factIds"":[]},{""text"":""Second sentence."",""factIds"":[]}]", "an older record gets a line per rendered sentence, citing nothing")
		Do $$$AssertEquals(read.factIds.%ToJSON(), "[""option:ask_dock""]", "the rest is read as stored")
		Do $$$AssertEquals(read.%GetTypeOf("provider") _ " " _ read.%GetTypeOf("model"), "null null", "an older record takes its provider and model from its columns, here none")
		Set read = ##class(Contrast.AI.Proposal).Stored(ws, "ai-1-2")
		Do $$$AssertEquals(read.lines.%ToJSON(), newer.lines.%ToJSON(), "a record with lines is read as stored")
		Do $$$AssertEquals(##class(Contrast.AI.Proposal).Stored(ws, "ai-1-3"), "", "no record, no proposal")
	} Catch ex {
		Do $$$AssertFailure("TestStored raised " _ ex.DisplayString())
	}
	While $TLevel > 0 {
		TRollback 1
	}
}

/// The effective mode's reasons, in their order: <code>switched_off</code> by the setting, <code>no_key</code>,
/// <code>switched_off</code> by the workspace's preference, <code>budget_spent</code>, <code>model_not_priced</code>; otherwise <code>live</code>
/// with no reason. The settings
/// and the key are changed for this process only and put back after, and the workspace row is a copy written inside a
/// transaction that is rolled back.
Method TestEffectiveMode()
{
	Do ##class(Contrast.Test.AI).Keep(.kept)
	Try {
		Do ##class(Contrast.Test.AI).Use("stub", "stub-ranker", "dummy-not-a-key-proposal", "live")
		Do $$$AssertEquals(..Mode("t-pr"), "live ", "every condition holds: live, no reason")
		Do ##class(Contrast.Test.AI).SetEnvironment("CONTRAST_AI_KEY", "")
		Do $$$AssertEquals(..Mode("t-pr"), "rules no_key", "no key: no_key")
		Do ##class(Contrast.Test.AI).SetEnvironment("CONTRAST_AI_KEY", "dummy-not-a-key-proposal")
		Do ##class(Contrast.Test.AI).Put("CONTRAST_AI_MODEL", "")
		Do $$$AssertEquals(..Mode("t-pr"), "rules no_key", "no model: no_key")
		Do ##class(Contrast.Test.AI).Put("CONTRAST_AI_MODEL", "stub-ranker")
		Do ##class(Contrast.Test.AI).Put("CONTRAST_AI_MODE", "rules")
		Do ##class(Contrast.Test.AI).Put("CONTRAST_AI_DAILY_BUDGET_USD", "0")
		Do $$$AssertEquals(..Mode("t-pr"), "rules switched_off", "switched off comes before a spent budget")
		Do ##class(Contrast.Test.AI).Put("CONTRAST_AI_MODE", "live")
		Do $$$AssertEquals(..Mode("t-pr"), "rules budget_spent", "a budget of 0: budget_spent")
		Do ##class(Contrast.Test.AI).Put("CONTRAST_AI_MODEL", "model-not-in-the-table")
		Do $$$AssertEquals(..Mode("t-pr"), "rules budget_spent", "a spent budget comes before a model with no price")
		Do ##class(Contrast.Test.AI).Put("CONTRAST_AI_DAILY_BUDGET_USD", "100")
		Do $$$AssertEquals(..Mode("t-pr"), "rules model_not_priced", "a model with no dated price: model_not_priced")
		Do ##class(Contrast.Test.AI).Put("CONTRAST_AI_MODEL", "stub-ranker")
		TStart
		Do ##class(Contrast.Test.AI).Issue("t-pr-" _ $Job, ..Bundle("ask_dock", 1, 1, 1), .issueId)
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("t-pr-" _ $Job)
		Set row.aiPreference = "rules"
		$$$ThrowOnError(row.%Save())
		Do $$$AssertEquals(..Mode("t-pr-" _ $Job), "rules switched_off", "the workspace's preference rules: switched_off")
		Do $$$AssertEquals(..Mode("t-pr"), "live ", "another workspace stays live")
		TRollback
	} Catch ex {
		Do $$$AssertFailure("TestEffectiveMode raised " _ ex.DisplayString())
	}
	While $TLevel > 0 {
		TRollback 1
	}
	Do ##class(Contrast.Test.AI).PutBack(.kept)
}

/// The model is asked only outside a transaction and outside any workspace's lock: each is refused, with no request.
Method TestAskOutside()
{
	Do ##class(Contrast.Test.AI).Keep(.kept)
	Try {
		Do ##class(Contrast.Test.AI).Use("stub", "stub-ranker", "dummy-not-a-key-proposal", "live")
		Set bundle = ..Bundle("ask_dock", 1, 1, 1), mark = ##class(Contrast.Test.AI).LastLogId()
		TStart
		Set sc = ##class(Contrast.AI.Proposal).Ask("t-pr", bundle, "c-proposal-test", .answer)
		TRollback
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "refused inside a transaction")
		Set ^||Contrast.Request("locked") = "t-pr"
		Set sc = ##class(Contrast.AI.Proposal).Ask("t-pr", bundle, "c-proposal-test", .answer)
		Kill ^||Contrast.Request("locked")
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "refused under the workspace lock")
		Set ^||Contrast.Request("locked") = "t-pr-other"
		Set sc = ##class(Contrast.AI.Proposal).Ask("t-pr", bundle, "c-proposal-test", .answer)
		Kill ^||Contrast.Request("locked")
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "refused under another workspace's lock")
		Do $$$AssertEquals(##class(Contrast.Test.AI).LogLines(mark, "ai_request"), 0, "no request was sent")
		Do ##class(Contrast.Test.AI).Put("CONTRAST_AI_MODE", "rules")
		Set sc = ##class(Contrast.AI.Proposal).Ask("t-pr", bundle, "c-proposal-test", .answer)
		Do $$$AssertTrue($$$ISOK(sc) && (answer = ""), "in rules mode there is no answer and no request")
		Do $$$AssertEquals(##class(Contrast.Test.AI).LogLines(mark, "ai_not_sent") + ##class(Contrast.Test.AI).LogLines(mark, "ai_request"), 0, "the adapter was not called")
	} Catch ex {
		Do $$$AssertFailure("TestAskOutside raised " _ ex.DisplayString())
	}
	Kill ^||Contrast.Request("locked")
	While $TLevel > 0 {
		TRollback 1
	}
	Do ##class(Contrast.Test.AI).PutBack(.kept)
}

/// The model's answer, asked through the stub and recorded under the lock: source <code>model</code>, the model's
/// ranking, our own sentences for its chosen ids with <code>rendered</code> equal to <code>lines</code>, the provider
/// and model, every column of the record, audit <code>ai_called</code>; read later it is the same. A second answer for
/// the same revision is dropped with one warning, and nothing more is written. A live analysis that did not ask falls
/// back with <code>provider_error</code> and one warning. The records are written in a transaction that is rolled back.
/// Before them, the stub answers the prompt of a shipment whose receipt frees the orders due now and harms none, and
/// the model's proposal reads that reason in the rules' words.
Method TestProposeModel()
{
	Do ##class(Contrast.Test.AI).Keep(.kept)
	Set ws = "t-ai-" _ $Job
	Try {
		Do ##class(Contrast.Test.AI).Use("stub", "stub-ranker", "dummy-not-a-key-proposal", "live")
		// The dock asked about a shipment that frees the orders due now and harms none: the stub answers the prompt of
		// that reason, its answer passes the check, and the model's proposal reads the reason as the rules' does.
		Set dueNow = ..DueNowBundle("pickedFrees=1,alone=1")
		$$$ThrowOnError(##class(Contrast.AI.Proposal).Offered(dueNow, .dueOffered))
		$$$ThrowOnError(##class(Contrast.Evidence).Options(dueNow, .dueLegal))
		$$$ThrowOnError(##class(Contrast.AI.Prompt).Build(dueNow, dueOffered, dueLegal, .duePrompt))
		Do $$$AssertEquals(##class(Contrast.AI.Stub).Answer(duePrompt, .dueRaw), "answered", "the stub answers the prompt of the shipment that frees the orders due now")
		Do $$$AssertTrue(##class(Contrast.AI.Check).Answer(dueRaw, dueNow, dueLegal, dueOffered, .dueChoice, .dueValidation), "its answer passes the check: " _ dueValidation.%ToJSON())
		Set dueModel = ##class(Contrast.AI.Proposal).ModelProposal(dueNow, dueChoice, "ai-test", 1)
		Do $$$AssertEquals(..Join(dueModel.ranking) _ " " _ ..Join(dueModel.sentenceIds), "ask_dock|hold_review pick_ask_dock_frees_due_now|effect_net", "the stub ranks the dock first by the reason and the effect")
		Do $$$AssertEquals(dueModel.rendered.%Get(0), "Shipment 5a1e0000 from North Pole Sweets (300 packs of gift ribbons), expected Mon 7 Dec, would make the 3 orders due now ready with none becoming short, so the dock is asked about it first.", "and the model's proposal reads the same reason")
		Set bundle = ..Bundle("ask_dock", 1, 1, 1), mark = ##class(Contrast.Test.AI).LastLogId()
		$$$ThrowOnError(##class(Contrast.AI.Proposal).Ask(ws, bundle, "c-proposal-test", .answer))
		Do $$$AssertEquals(answer.source _ " " _ answer.%GetTypeOf("fallbackReason") _ " " _ answer.provider _ " " _ answer.model _ " " _ answer.promptVersion, "model null stub stub-ranker 1", "the stub's answer passed")
		Do $$$AssertEquals(##class(Contrast.Test.AI).LogLines(mark, "ai_request"), 1, "one request")
		TStart
		Do ##class(Contrast.Test.AI).Issue(ws, bundle, .issueId)
		Set ^||Contrast.Request("locked") = ws
		$$$ThrowOnError(##class(Contrast.AI.Proposal).Propose(ws, 1, issueId, bundle, "c-proposal-test", .aiRecordId, .proposal, answer))
		Do $$$AssertEquals(proposal.source _ " " _ proposal.aiMode _ " " _ proposal.%GetTypeOf("fallbackReason"), "model live null", "the model's proposal")
		Do $$$AssertEquals(..Join(proposal.ranking), "ask_dock|hold_review", "the model's ranking as given")
		Do $$$AssertEquals(..Join(proposal.sentenceIds), "pick_ask_dock_past_committed|effect_net", "its chosen sentences")
		Do $$$AssertEquals(proposal.provider _ " " _ proposal.model, "stub stub-ranker", "the provider and model it was made by")
		Do $$$AssertEquals(..Join(proposal.factIds), "option:ask_dock|shipment:" _ ..ShipmentId() _ "|effect:" _ ..ShipmentId(), "the first option's fact, then the facts its lines cite")
		Do ..CheckLines(proposal, bundle, "model")
		Set row = ##class(Contrast.Data.AiRecord).KeyIdxOpen(ws, aiRecordId)
		Do $$$AssertEquals(row.mode _ " " _ row.source _ " " _ row.fallbackReason _ " " _ row.provider _ " " _ row.model _ " " _ row.promptVersion, "live model  stub stub-ranker 1", "the record's mode, source, provider, model and prompt version")
		Do $$$AssertTrue((row.outputRaw.Size > 0) && (row.inputTokens > 0) && (row.outputTokens > 0) && (row.costMicroUsd > 0) && (row.durationMs '= "") && (row.endedAt '= ""), "its answer, tokens, cost, duration and times")
		Do $$$AssertEquals(row.correlationId _ " " _ row.validation, "c-proposal-test {""passed"":true}", "its correlation id and validation")
		&sql(SELECT COUNT(*) INTO :called FROM Contrast_Data.AuditEvent WHERE workspaceId = :ws AND type = 'ai_called' AND objectId = :issueId)
		Do $$$AssertEquals(called, 1, "audit ai_called")
		Do $$$AssertEquals(##class(Contrast.AI.Proposal).Stored(ws, aiRecordId).%ToJSON(), proposal.%ToJSON(), "read later it is the same")
		Set mark = ##class(Contrast.Test.AI).LastLogId()
		$$$ThrowOnError(##class(Contrast.AI.Proposal).Propose(ws, 1, issueId, bundle, "c-proposal-test", .again, .second, answer))
		Do $$$AssertEquals(again, aiRecordId, "a second answer for the revision finds the first record")
		Do $$$AssertEquals(##class(Contrast.Test.AI).LogLines(mark, "ai_answer_dropped", "aiRecordId=" _ aiRecordId _ " revision=1"), 1, "and is dropped with one warning")
		&sql(SELECT COUNT(*) INTO :records FROM Contrast_Data.AiRecord WHERE workspaceId = :ws)
		Do $$$AssertEquals(records, 1, "nothing more is written")
		Set issue = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, issueId)
		Set issue.evidenceRevision = 2
		$$$ThrowOnError(issue.%Save())
		$$$ThrowOnError(##class(Contrast.AI.Proposal).Propose(ws, 1, issueId, bundle, "c-proposal-test", .third, .notAsked))
		Do $$$AssertEquals(notAsked.source _ " " _ notAsked.aiMode _ " " _ notAsked.fallbackReason, "rules live provider_error", "live with no answer given: the rules' proposal with provider_error")
		Do $$$AssertEquals(##class(Contrast.Test.AI).LogLines(mark, "ai_not_asked", "revision=2"), 1, "and one ai_not_asked warning")
	} Catch ex {
		Do $$$AssertFailure("TestProposeModel raised " _ ex.DisplayString())
	}
	Kill ^||Contrast.Request("locked")
	While $TLevel > 0 {
		TRollback 1
	}
	Kill ^Contrast.Seq(ws)
	Do ##class(Contrast.Test.AI).PutBack(.kept)
}

/// The reason that names another shipment, for a bundle whose option facts ask the dock about a shipment that would
/// not make the orders due now ready with none becoming short while another would (the engine in force asks the dock
/// about that other shipment itself, so it writes such a bundle no more; a bundle kept from before can hold it):
/// written only when orders due now are short, the picked shipment would not
/// make them all ready with none becoming short, and another shipment would by its computed effect; the one expected
/// first is named, with "the order due now" for one, and with no expected date when it has none. The rules' ranking
/// stays the same in every case: the sentence never moves an option. A picked shipment that would itself make them
/// ready with none becoming short has that as its reason (<method>TestFreesDueNowPick</method>).
Method TestFreesDueNow()
{
	Try {
		Set words = "The shipment from Prairie Crunch Snacks (117 packs of gift ribbons), expected Thu 10 Dec, would make the 3 orders due now ready with none becoming short."
		Set cases = $ListBuild(
			$ListBuild("", words, "the other shipment frees the 3 due now and costs nothing"),
			$ListBuild("otherLost=1", "", "the other shipment costs a ready order: not named"),
			$ListBuild("otherDueNow=2", "", "the other shipment frees only 2 of the 3 due now: not named"),
			$ListBuild("pickedFrees=1", "", "the picked shipment already frees them with none lost: nothing to add"),
			$ListBuild("dueNow=0", "", "no order due now is short: not written"),
			$ListBuild("otherComputed=0", "", "the other shipment's effect is not computed: not named"),
			$ListBuild("dueNow=1", "The shipment from Prairie Crunch Snacks (117 packs of gift ribbons), expected Thu 10 Dec, would make the order due now ready with none becoming short.", "one order due now: the singular"),
			$ListBuild("otherEta=", "The shipment from Prairie Crunch Snacks (117 packs of gift ribbons) would make the 3 orders due now ready with none becoming short.", "no expected date: none said"),
			$ListBuild("third=1", "The shipment from Maple Lane Foods (40 packs of gift ribbons), expected Wed 9 Dec, would make the 3 orders due now ready with none becoming short.", "two shipments would: the one expected first is named"))
		For i = 1:1:$ListLength(cases) {
			Set case = $List(cases, i)
			Set bundle = ..DueNowBundle($List(case, 1))
			Set proposal = ..Make(bundle)
			Continue:'$IsObject(proposal)
			Do ..CheckLines(proposal, bundle, $List(case, 3))
			Do $$$AssertEquals(..Join(proposal.ranking), "ask_dock|hold_review", $List(case, 3) _ ": the ranking is the rules' own")
			If $List(case, 2) = "" {
				Do $$$AssertEquals(..Join(proposal.sentenceIds), $Select($List(case, 1) = "pickedFrees=1": "pick_ask_dock_frees_due_now", 1: "pick_ask_dock_past_committed") _ "|effect_net", $List(case, 3))
				Do $$$AssertEquals(##class(Contrast.AI.Proposal).RulesOnly(bundle).%Size(), 0, $List(case, 3) _ ": RulesOnly gives nothing")
			} Else {
				Do $$$AssertEquals(..Join(proposal.sentenceIds), "pick_ask_dock_past_committed|effect_net|effect_frees_due_now", $List(case, 3) _ ": the sentence follows the two as before")
				Do $$$AssertEquals(proposal.rendered.%Get(2), $List(case, 2), $List(case, 3))
				Do $$$AssertEquals(##class(Contrast.AI.Proposal).Text("effect_frees_due_now", bundle), $List(case, 2), $List(case, 3) _ ": the words Text writes")
				Set named = $Piece(proposal.lines.%Get(2).factIds.%Get(0), "effect:", 2)
				Do $$$AssertEquals(proposal.lines.%Get(2).factIds.%ToJSON(), "[""effect:" _ named _ """,""shipment:" _ named _ """]", $List(case, 3) _ ": the line cites the named shipment's effect and the shipment")
			}
		}
	} Catch ex {
		Do $$$AssertFailure("TestFreesDueNow raised " _ ex.DisplayString())
	}
}

/// The language model's request keeps its shape: for a bundle where every sentence the rules write is written, the
/// sentences offered to the model are the same ones in the same order with their words for the model (the rules' way
/// of choosing among shipments said as the rule in force has it, and of the calculated effects only), the
/// prompt carries exactly those words, and the sentence that names another shipment is never offered, so the model's
/// answer is checked against the same list as before.
Method TestPromptUnchanged()
{
	Try {
		Set bundle = ..DueNowBundle("")
		Set sc = ##class(Contrast.AI.Proposal).Offered(bundle, .offered)
		Quit:'$$$AssertStatusOK(sc, "the sentences are offered")
		Set texts = "", iter = offered.%GetIterator()
		While iter.%GetNext(, .sentence) { Set texts = texts _ $Select(texts = "": "", 1: "|") _ sentence.sentenceId _ "=" _ sentence.text }
		Set dated = "Shipment 5a1e0000 from North Pole Sweets (300 packs of gift ribbons) is past its promised date of Tue 8 Dec. "
		Set rule = "the rules ask about a shipment that is past its promised date, the largest first."
		// This bundle holds a second shipment whose calculated receipt would free the orders due now and harm none, as a
		// bundle made before the rules looked for one can: of it only the rule of the date is said.
		Set pick = dated _ "The rules ask about a shipment that is past its promised date, the largest first."
		// Where no calculated effect shows such a receipt, the sentence says so of the calculated effects, and never
		// of every shipment: a second shipment whose effect is not calculated might be one.
		Set none = dated _ "No receipt whose effect is calculated would make orders due now ready with no ready order becoming short, so " _ rule
		Set kinds = $ListBuild($ListBuild("otherComputed=0", "a second shipment's effect is not calculated"), $ListBuild("otherLost=1", "the second shipment's receipt would make a ready order short"), $ListBuild("alone=1", "no second shipment"))
		For i = 1:1:$ListLength(kinds) {
			Set sc = ##class(Contrast.AI.Proposal).Offered(..DueNowBundle($List($List(kinds, i), 1)), .given)
			Continue:'$$$AssertStatusOK(sc, $List($List(kinds, i), 2) _ ": the sentences are offered")
			Do $$$AssertEquals(given.%Get(0).text, none, $List($List(kinds, i), 2) _ ": the model is told that no calculated effect shows such a receipt")
			Do $$$AssertNotTrue(given.%Get(0).text [ "No shipment", $List($List(kinds, i), 2) _ ": nothing is said of shipments whose effect is not calculated")
		}
		Set hold = "No shipment of gift ribbons is on the way, so the orders wait for the next day's review."
		Set effect = "After a verified receipt with an expiry date: 12 more orders ready, 2 others short, net 10 orders and 25 baskets."
		Do $$$AssertEquals(texts, "pick_ask_dock_past_committed=" _ pick _ "|pick_hold_review=" _ hold _ "|effect_net=" _ effect, "the offered sentences and their words for the model: the same sentences, the rule said as it is in force")
		Do $$$AssertEquals(##class(Contrast.AI.Proposal).RulesOnly(bundle).%Size(), 1, "the sentence that names another shipment is written for this bundle")
		Set sc = ##class(Contrast.Evidence).Options(bundle, .legal)
		Set sc = ##class(Contrast.AI.Prompt).Build(bundle, offered, legal, .prompt)
		Quit:'$$$AssertStatusOK(sc, "the prompt is built")
		Set user = ##class(%DynamicObject).%FromJSON(prompt.user)
		Set sent = "", iter = user.sentences.%GetIterator()
		While iter.%GetNext(, .sentence) {
			Set keys = "", k = sentence.%GetIterator()
			While k.%GetNext(.key) { Set keys = keys _ $Select(keys = "": "", 1: ",") _ key }
			Do $$$AssertEquals(keys, "sentenceId,kind,optionIds,mayCite,text", sentence.sentenceId _ ": the prompt's sentence holds its five keys, no words for a person")
			Set sent = sent _ $Select(sent = "": "", 1: "|") _ sentence.sentenceId _ "=" _ sentence.text
		}
		Do $$$AssertEquals(sent, texts, "the prompt carries the offered sentences with the same words")
		Do $$$AssertNotTrue(prompt.user [ "effect_frees_due_now", "the sentence that names another shipment is not in the prompt")
		Do $$$AssertNotTrue(prompt.user [ "asking costs nothing", "the words a person reads are not in the prompt")
	} Catch ex {
		Do $$$AssertFailure("TestPromptUnchanged raised " _ ex.DisplayString())
	}
}

/// A bundle of <method>Bundle</method> (ask_dock picked, past its promised date, effect computed) with the shortage's
/// orders by due group and a second shipment of the part, from Prairie Crunch Snacks, 117 packs expected Thu 10 Dec. By
/// default 3 orders due now are short (1 overdue, 2 today), the picked shipment gains 2 of them and costs 2 ready
/// orders, and the second gains all 3 and costs none. <var>spec</var> changes it, as comma-separated
/// <code>name=value</code>: <code>dueNow</code> (the orders due now short, all today), <code>otherLost</code>,
/// <code>otherDueNow</code>, <code>otherComputed</code>, <code>otherEta</code> (empty for none),
/// <code>pickedFrees</code> 1 (the picked shipment gains all and costs none), <code>third</code> 1 (a third shipment
/// that would too, from Maple Lane Foods, 40 packs expected Wed 9 Dec). For the picked shipment alone:
/// <code>alone</code> 1 (no second shipment), <code>pickedDueNow</code> (the orders due now it gains, all today, with
/// <code>pickedFrees</code>), <code>pickedComputed</code> 0, <code>pickedEta</code> (empty for none) and
/// <code>notPast</code> 1 (promised for Tue 15 Dec, so not past its promised date) and <code>otherPart</code> 1 (it
/// keeps its line of another part, PART902; without it the picked shipment carries PART901 alone).
ClassMethod DueNowBundle(spec As %String) As %DynamicObject
{
	For i = 1:1:$Length(spec, ",") {
		Set item = $Piece(spec, ",", i)
		If item '= "" Set set($Piece(item, "=")) = $Piece(item, "=", 2)
	}
	Set dueNow = $Get(set("dueNow"), 3)
	Set bundle = ..Bundle("ask_dock", '$Get(set("notPast")), 1, $Get(set("pickedComputed"), 1))
	Set iter = bundle.facts.%GetIterator()
	While iter.%GetNext(, .fact) {
		If fact.type = "shortage" Set fact.shortageByDueGroup = ..Groups($Select(dueNow = 3: 1, 1: 0), $Select(dueNow = 3: 2, 1: dueNow))
		If (fact.type = "shipment") && $Data(set("pickedEta")) Set fact.eta = set("pickedEta")
		If (fact.type = "shipment") && '$Get(set("otherPart")) Set fact.lines = [{"partId": "PART901", "quantity": 200}, {"partId": "PART901", "quantity": 100}]
		If fact.type = "effect" {
			If $Get(set("pickedFrees")) {
				Do fact.%Set("ordersLost", 0, "number"), fact.%Set("netOrders", 12, "number")
				Set fact.gainedByDueGroup = $Select($Data(set("pickedDueNow")): ..Groups(0, set("pickedDueNow")), 1: ..Groups(1, 2))
			} Else {
				Set fact.gainedByDueGroup = ..Groups(1, 1)
			}
		}
	}
	If $Get(set("alone")) Quit bundle
	Do ..AddShipment(bundle, "5a1e0000-0000-4000-8000-000000000002", "Prairie Crunch Snacks", 117, $Get(set("otherEta"), "2026-12-10"), $Get(set("otherLost"), 0), $Get(set("otherDueNow"), 3), $Get(set("otherComputed"), 1))
	If $Get(set("third")) Do ..AddShipment(bundle, "5a1e0000-0000-4000-8000-000000000003", "Maple Lane Foods", 40, "2026-12-09", 0, 3, 1)
	Quit bundle
}

/// Adds to <var>bundle</var> an undelivered shipment of PART901 and its effect: <var>dueNow</var> orders due now gained
/// (all today), <var>lost</var> ready orders lost, computed when <var>computed</var>.
ClassMethod AddShipment(bundle As %DynamicObject, shipmentId As %String, name As %String, quantity As %Integer, eta As %String, lost As %Integer, dueNow As %Integer, computed As %Boolean)
{
	Set shipment = {"factId": ("shipment:" _ shipmentId), "type": "shipment", "shipmentId": (shipmentId), "supplierId": "SUP902", "name": (name)}
	Set shipment.eta = eta, shipment.committedDelivery = "2026-12-14"
	Do shipment.%Set("pastCommitted", 0, "boolean")
	Set shipment.lines = [{"partId": "PART901"}]
	Do shipment.lines.%Get(0).%Set("quantity", quantity, "number")
	Do bundle.facts.%Push(shipment)
	Set effect = {"factId": ("effect:" _ shipmentId), "type": "effect", "shipmentId": (shipmentId)}
	Do effect.%Set("computed", ''computed, "boolean")
	Do effect.%Set("ordersGained", dueNow + 5, "number"), effect.%Set("ordersLost", lost, "number")
	Do effect.%Set("netOrders", dueNow + 5 - lost, "number"), effect.%Set("netBaskets", 9, "number")
	Set effect.gainedByDueGroup = ..Groups(0, dueNow), effect.lostByPart = []
	Do bundle.facts.%Push(effect)
}

/// Orders by due group as the engine counts them: <var>overdue</var> and <var>today</var>, none later.
ClassMethod Groups(overdue As %Integer, today As %Integer) As %DynamicObject
{
	Set groups = {}
	Do groups.%Set("overdue", overdue, "number"), groups.%Set("today", today, "number")
	Do groups.%Set("next7Days", 0, "number"), groups.%Set("later", 0, "number")
	Quit groups
}

/// The effective mode for <var>workspaceId</var> and its reason, joined with a space.
ClassMethod Mode(workspaceId As %String) As %String
{
	Set mode = ##class(Contrast.AI.Proposal).EffectiveMode(workspaceId, .reason)
	Quit mode _ " " _ reason
}

/// The offered sentences of <var>bundle</var>, each as <code>id[options]{may cite}</code>, joined with "|"; an
/// assertion that the words each one gives a person are the ones <method>Contrast.AI.Proposal.Text</method> writes.
Method OfferedList(bundle As %DynamicObject) As %String
{
	Set sc = ##class(Contrast.AI.Proposal).Offered(bundle, .offered)
	Quit:'$$$AssertStatusOK(sc, "the sentences are offered") ""
	Set list = "", iter = offered.%GetIterator()
	While iter.%GetNext(.n, .sentence) {
		Do $$$AssertEquals(sentence.reads, ##class(Contrast.AI.Proposal).Text(sentence.sentenceId, bundle), sentence.sentenceId _ ": the words a person reads are the ones Text writes")
		Do $$$AssertTrue((sentence.kind = "pick") || (sentence.kind = "effect"), sentence.sentenceId _ ": its kind is pick or effect")
		Set list = list _ $Select(n = 0: "", 1: "|") _ sentence.sentenceId _ "[" _ $Replace(..Join(sentence.optionIds), "|", ",") _ "]{" _ $Replace(..Join(sentence.mayCite), "|", ",") _ "}"
	}
	Quit list
}

/// The rules' proposal of <var>bundle</var> in rules mode with no key; "" after a failed assertion.
Method Make(bundle As %DynamicObject) As %DynamicObject
{
	Set sc = ##class(Contrast.Evidence).Options(bundle, .legal, .pick)
	Quit:'$$$AssertStatusOK(sc, "the options of the bundle are read") ""
	Quit ##class(Contrast.AI.Proposal).RulesProposal(bundle, pick, legal, "rules", "no_key", "ai-test-1", 1)
}

/// The checks every proposal holds: <code>lines</code> is a list of <code>{text, factIds}</code> whose texts are
/// <code>rendered</code> in order, one line per sentence id; each cited fact is a fact of <var>bundle</var> and is
/// among the proposal's facts and among the facts its own sentence, offered for <var>bundle</var>, may cite; no text
/// holds a fact id of the bundle.
Method CheckLines(proposal As %DynamicObject, bundle As %DynamicObject, case As %String)
{
	Set lines = proposal.lines
	Quit:'$$$AssertTrue($IsObject(lines) && lines.%IsA("%DynamicArray"), case _ ": the proposal has its lines")
	Do $$$AssertTrue(lines.%Size() > 0, case _ ": at least one line")
	Do $$$AssertEquals(lines.%Size(), proposal.rendered.%Size(), case _ ": one line per rendered sentence")
	Do $$$AssertEquals(lines.%Size(), proposal.sentenceIds.%Size(), case _ ": one line per sentence id")
	Set facts = ##class(Contrast.Evidence).Facts(bundle)
	Kill proposed
	Set iter = proposal.factIds.%GetIterator()
	While iter.%GetNext(, .factId) {
		Set proposed(factId) = ""
	}
	Set sc = ##class(Contrast.AI.Proposal).Offered(bundle, .offered)
	Do $$$AssertStatusOK(sc, case _ ": the bundle's sentences are offered")
	Kill mayCite
	// The sentences the rules write that are never offered to the model may be written too, with their own facts.
	Set rulesOnly = ##class(Contrast.AI.Proposal).RulesOnly(bundle)
	Set iter = rulesOnly.%GetIterator()
	While iter.%GetNext(, .sentence) {
		Do offered.%Push(sentence)
	}
	Set iter = offered.%GetIterator()
	While iter.%GetNext(, .sentence) {
		Set mayCite(sentence.sentenceId) = ""
		Set citeIter = sentence.mayCite.%GetIterator()
		While citeIter.%GetNext(, .factId) {
			Set mayCite(sentence.sentenceId, factId) = ""
		}
	}
	Set texts = [], alien = "", outside = "", keys = "", ids = "", uncitable = ""
	Set iter = lines.%GetIterator()
	While iter.%GetNext(.n, .line) {
		Do texts.%Push(line.text)
		Set sentenceId = proposal.sentenceIds.%Get(n)
		Set:'$Data(mayCite(sentenceId)) uncitable = uncitable _ " " _ n _ ":" _ sentenceId _ " not offered"
		Set names = "", keyIter = line.%GetIterator()
		While keyIter.%GetNext(.key) {
			Set names = names _ $Select(names = "": "", 1: ",") _ key
		}
		Set:names'="text,factIds" keys = keys _ " " _ n _ ":" _ names
		Set factIter = line.factIds.%GetIterator()
		While factIter.%GetNext(, .factId) {
			Set:'$IsObject(facts.%Get(factId)) alien = alien _ " " _ factId
			Set:'$Data(proposed(factId)) outside = outside _ " " _ factId
			Set:'$Data(mayCite(sentenceId, factId)) uncitable = uncitable _ " " _ n _ ":" _ factId
		}
		Set factIter = bundle.facts.%GetIterator()
		While factIter.%GetNext(, .fact) {
			Set:line.text[fact.factId ids = ids _ " " _ n _ ":" _ fact.factId
		}
	}
	Do $$$AssertEquals(texts.%ToJSON(), proposal.rendered.%ToJSON(), case _ ": the texts of lines are rendered, in order")
	Do $$$AssertEquals(keys, "", case _ ": each line holds text and factIds only")
	Do $$$AssertEquals(alien, "", case _ ": every fact a line cites is in the bundle")
	Do $$$AssertEquals(outside, "", case _ ": every fact a line cites is among the proposal's facts")
	Do $$$AssertEquals(uncitable, "", case _ ": every fact a line cites is one its offered sentence may cite")
	Do $$$AssertEquals(ids, "", case _ ": no line's text holds a fact id")
}

/// The two sentences of the base shortage's proposal, their words written here and every figure, name and date read
/// from the facts of <var>bundle</var>: the shipment's id, supplier, quantity of the part and the day it is expected,
/// the part's short name, the orders due now that are short of it, and the effect's four figures with the
/// ingredients its lost orders become short of, named from the product's records.
ClassMethod BaseRendered(bundle As %DynamicObject) As %String
{
	Set facts = ##class(Contrast.Evidence).Facts(bundle)
	Set shipment = facts.%Get("shipment:" _ ..#SHIPMENT), effect = facts.%Get("effect:" _ ..#SHIPMENT), part = facts.%Get("part:" _ bundle.subjectId)
	If '$IsObject(shipment) || '$IsObject(effect) || '$IsObject(part) Quit "the bundle lacks the shipment, effect or part fact"
	Set quantity = 0, iter = shipment.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		Set:line.partId=bundle.subjectId quantity = quantity + line.quantity
	}
	Set shortage = "", iter = bundle.facts.%GetIterator()
	While iter.%GetNext(, .fact) { If fact.type = "shortage" Set shortage = fact }
	If '$IsObject(shortage) Quit "the bundle lacks the shortage fact"
	Set dueNow = shortage.shortageByDueGroup.overdue + shortage.shortageByDueGroup.today
	Set partName = $ZConvert($ZStrip($Piece(part.name, "("), "<>W"), "L")
	Set date = ##class(Contrast.Evidence).SentenceDate(shipment.eta, bundle.planningDate)
	Set first = "Shipment " _ $Extract(..#SHIPMENT, 1, 8) _ " from " _ shipment.name _ " (" _ quantity _ " packs of " _ partName _ "), expected " _ date _ ", would make the " _ dueNow _ " orders due now ready with none becoming short, so the dock is asked about it first."
	Set lost = $Case(+effect.ordersLost, 0: "none become short", 1: "1 ready order becomes short" _ ..ShortOfWords(effect), : effect.ordersLost _ " ready orders become short" _ ..ShortOfWords(effect))
	Set second = "If the " _ shipment.name _ " shipment is received with an expiry date: " _ effect.ordersGained _ " more order" _ ..S(effect.ordersGained) _ " ready, " _ lost _ "; net " _ effect.netOrders _ " order" _ ..S(effect.netOrders) _ " and " _ effect.netBaskets _ " basket" _ ..S(effect.netBaskets) _ "."
	Quit first _ "|" _ second
}

/// Whether, by the facts of <var>bundle</var> alone, shipment <var>shipmentId</var>'s effect makes every order due now
/// that is short of the part ready (gained overdue and today at least the shortage's overdue and today) and costs no
/// ready order.
ClassMethod FreesDueNowByFigures(bundle As %DynamicObject, shipmentId As %String) As %Boolean
{
	Set facts = ##class(Contrast.Evidence).Facts(bundle), shortage = ""
	Set iter = bundle.facts.%GetIterator()
	While iter.%GetNext(, .fact) { If fact.type = "shortage" Set shortage = fact }
	If '$IsObject(shortage) Quit 0
	Set dueNow = shortage.shortageByDueGroup.overdue + shortage.shortageByDueGroup.today
	Set effect = facts.%Get("effect:" _ shipmentId)
	If '$IsObject(effect) || (dueNow < 1) Quit 0
	Quit (effect.ordersLost = 0) && ((effect.gainedByDueGroup.overdue + effect.gainedByDueGroup.today) >= dueNow)
}

/// "s" after a count other than 1 or -1.
ClassMethod S(n As %Integer) As %String
{
	Quit $Select($ZAbs(n) = 1: "", 1: "s")
}

/// The words after "others short" for the engine's list on <var>effect</var>, written here from the product's records:
/// " of <name>" for one ingredient, " of <name> and <name>" for two, " of <name> and <n> other ingredients" for more;
/// "" for no list.
ClassMethod ShortOfWords(effect As %DynamicObject) As %String
{
	If effect.%GetTypeOf("lostByPart") '= "array" Quit ""
	Set count = effect.lostByPart.%Size(), names = ""
	For i = 0:1:$Select(count > 2: 0, 1: count - 1) {
		Set partId = effect.lostByPart.%Get(i).partId, name = partId
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ?", partId)
		If rs.%Next() Set name = rs.%GetData(1)
		Set names = names _ $ListBuild($ZConvert($ZStrip($Piece(name, "("), "<>W"), "L"))
	}
	If count = 0 Quit ""
	If count = 1 Quit " of " _ $List(names, 1)
	If count = 2 Quit " of " _ $List(names, 1) _ " and " _ $List(names, 2)
	Quit " of " _ $List(names, 1) _ " and " _ (count - 1) _ " other ingredients"
}

/// The items of a list, joined with "|".
ClassMethod Join(list As %DynamicArray) As %String
{
	Set text = "", iter = list.%GetIterator()
	While iter.%GetNext(.n, .item) {
		Set text = text _ $Select(n = 0: "", 1: "|") _ item
	}
	Quit text
}

/// The facts the lines cite, a line's facts joined with ",", the lines with "|".
ClassMethod Cited(proposal As %DynamicObject) As %String
{
	Set text = "", iter = proposal.lines.%GetIterator()
	While iter.%GetNext(.n, .line) {
		Set text = text _ $Select(n = 0: "", 1: "|") _ $Replace(..Join(line.factIds), "|", ",")
	}
	Quit text
}

/// The shipment of the built bundles.
ClassMethod ShipmentId() As %String
{
	Quit "5a1e0000-0000-4000-8000-000000000001"
}

/// A shortage bundle of the made-up part PART901 on planning date Thursday 10 December 2026, built here. The rules
/// pick <var>pick</var>, the first legal option: <code>ask_dock</code> and <code>chase_supplier</code> name the one
/// shipment, <code>hold_review</code> has none and the bundle holds no shipment. The shipment is due on Mon 7 Dec,
/// committed for Tue 8 Dec when <var>pastCommitted</var> and for Tue 15 Dec otherwise; its effect fact is there
/// when <var>withEffect</var>, computed when <var>computed</var>; the supplier's two records are there. <var>withPart</var>
/// 0 leaves the part fact out, <var>withShortage</var> 0 the shortage fact. <var>lost</var> gives the effect the
/// engine's <code>lostByPart</code>: <code>[]</code> for an empty list, else <code>partId:orders</code> items joined
/// with commas, in the engine's order; "" gives none. PART902 has a part fact named Tinsel (24 ct).
ClassMethod Bundle(pick As %String, pastCommitted As %Boolean, withEffect As %Boolean, computed As %Boolean, withPart As %Boolean = 1, withShortage As %Boolean = 1, lost As %String = "") As %DynamicObject
{
	Set shipmentId = ..ShipmentId(), facts = []
	If withShortage Do facts.%Push({"factId": (..#TESTSHORTAGE), "type": "shortage", "episodeId": "se-1-PART901-1", "partId": "PART901", "unitsShort": 40})
	If withPart Do facts.%Push({"factId": "part:PART901", "type": "part", "partId": "PART901", "name": "Gift Ribbons (50 ct)"})
	Set shipping = (pick '= "hold_review")
	If shipping {
		Set shipment = {"factId": ("shipment:" _ shipmentId), "type": "shipment", "shipmentId": (shipmentId), "supplierId": "SUP901", "name": "North Pole Sweets"}
		Set shipment.eta = "2026-12-07", shipment.committedDelivery = $Select(pastCommitted: "2026-12-08", 1: "2026-12-15")
		Do shipment.%Set("pastCommitted", ''pastCommitted, "boolean")
		Set shipment.lines = [{"partId": "PART901", "quantity": 200}, {"partId": "PART902", "quantity": 75}, {"partId": "PART901", "quantity": 100}]
		Do facts.%Push(shipment)
		Do facts.%Push({"factId": "part:PART902", "type": "part", "partId": "PART902", "name": "Tinsel (24 ct)"})
		Do facts.%Push({"factId": "supplier:SUP901/committed", "type": "supplier", "supplierId": "SUP901"})
		Do facts.%Push({"factId": "supplier:SUP901/requested", "type": "supplier", "supplierId": "SUP901"})
		If withEffect {
			Set effect = {"factId": ("effect:" _ shipmentId), "type": "effect", "shipmentId": (shipmentId), "ordersGained": 12, "ordersLost": 2, "netOrders": 10, "netBaskets": 25}
			Do effect.%Set("computed", ''computed, "boolean")
			If lost = "[]" {
				Set effect.lostByPart = []
			} ElseIf lost '= "" {
				Set effect.lostByPart = []
				For i = 1:1:$Length(lost, ",") {
					Set item = $Piece(lost, ",", i), entry = {"partId": ($Piece(item, ":"))}
					Do entry.%Set("orders", +$Piece(item, ":", 2), "number"), entry.%Set("baskets", 2 * $Piece(item, ":", 2), "number")
					Do effect.lostByPart.%Push(entry)
				}
			}
			Do facts.%Push(effect)
		}
	}
	Set letters = "ask_dock:A,chase_supplier:B,hold_review:C"
	For i = 1:1:3 {
		Set optionId = $Piece($Piece(letters, ",", i), ":"), letter = $Piece($Piece(letters, ",", i), ":", 2)
		Set legal = $Case(optionId, "hold_review": 1, pick: 1, : 0)
		Set option = {"factId": ("option:" _ optionId), "type": "option", "optionId": (optionId), "letter": (letter)}
		Do option.%Set("legal", legal, "boolean"), option.%Set("rulesPick", (optionId = pick), "boolean")
		If shipping && (optionId '= "hold_review") {
			Set option.shipmentId = shipmentId
		} Else {
			Do option.%Set("shipmentId", "", "null")
		}
		Do facts.%Push(option)
	}
	Quit {"kind": "shortage_decision", "subjectId": "PART901", "planningDate": "2026-12-10", "facts": (facts), "bundleHash": "test"}
}

}
