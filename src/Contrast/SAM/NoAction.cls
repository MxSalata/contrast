/// The call action of Contrast's Scenario Analysis template <code>ContrastDeliveries</code>, an item of the product's
/// production. When a run is resolved the product sends it the run; it receives nothing and changes nothing, and only
/// tells the product the action is done, with a sentence saying so. Contrast resolves a run only with its hold
/// snapshot, to clean up the run's other snapshots.
Class Contrast.SAM.NoAction Extends Ens.BusinessProcess
{

/// The sentence the product stores on the resolved run.
Parameter SENTENCE = "nothing received: the run's call action does nothing";

Method OnRequest(request As SC.Core.BP.Message.CallActionRequest, Output response As Ens.Response) As %Status
{
	Set id = request.scenarioAnalysisId
	If id = "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid FROM SC_Core_Analytics_SAM_Data.ScenarioAnalysis WHERE contextId = ?", request.contextId)
		Set:rs.%Next() id = rs.%GetData(1)
	}
	Quit:id="" $$$OK
	Quit ##class(SC.Core.Analytics.SAM.API.ScenarioAnalysisApiImpl).CallActionStatus(id, $$$OK, ..#SENTENCE)
}

}
