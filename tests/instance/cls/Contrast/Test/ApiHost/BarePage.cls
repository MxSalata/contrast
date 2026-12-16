/// The page of <class>Contrast.Test.ApiHost.Bare</class>: <class>Contrast.REST.ApiPage</class> with no description, so it
/// serves the description the instance discovers from that class's route map, with its first call and label as
/// parameters. Each description it makes is counted in <parameter>MADECOUNT</parameter>, so a test sees when a kept one
/// is served instead.
Class Contrast.Test.ApiHost.BarePage Extends Contrast.REST.ApiPage
{

/// The dispatch class whose route map is described.
Parameter ROUTEMAP = "Contrast.Test.ApiHost.Bare";

/// The call the page opens on.
Parameter FIRSTCALL = "getBin";

/// The words above it.
Parameter LABEL = "Look up a bin";

/// The API's name.
Parameter TITLE = "Bins API";

/// The global that counts each description made for this class.
Parameter MADECOUNT = "^Contrast.Test.ApiHost(""made"")";

/// The description made, counted in <parameter>MADECOUNT</parameter>.
ClassMethod Discovered(app As %String) As %DynamicObject
{
	Set @..#MADECOUNT = $Get(@..#MADECOUNT) + 1
	Quit ##super(app)
}

}
