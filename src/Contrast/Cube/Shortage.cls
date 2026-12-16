/// The cube over the shortage records, <code>ContrastShortage</code>: one fact per <class>Contrast.Data.ShortageState</class>
/// row, every workspace and every generation. The KPI <code>ContrastPartsShort</code> and the dashboard's parts short
/// pivot read the open episodes of the base workspace's current generation through its three flag levels.
/// <p><code>current</code> reads the stored column <code>isCurrent</code>, and <code>isOpen</code> is computed from the
/// row's own <code>state</code>, so a sync that re-reads only the changed rows keeps both right. <code>calculated</code>
/// names the row's planning date and the time it was written, for the dashboard's row heads. The source class tracks
/// its changes, so the hand-off worker synchronises the cube after a publication; nothing else changes it. Every KPI
/// cube needs a listing.</p>
Class Contrast.Cube.Shortage Extends %DeepSee.CubeDefinition [ DependsOn = Contrast.Data.ShortageState, ProcedureBlock ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee" name="ContrastShortage" displayName="Contrast shortages" sourceClass="Contrast.Data.ShortageState" countMeasureName="%COUNT" defaultListing="Default">
  <dimension name="workspace" displayName="Workspace" hasAll="false">
    <hierarchy name="H1">
      <level name="id" displayName="Workspace" sourceProperty="workspaceId"/>
    </hierarchy>
  </dimension>
  <dimension name="current" displayName="Current generation" hasAll="false">
    <hierarchy name="H1">
      <level name="value" displayName="Current" sourceProperty="isCurrent" nullReplacement="0"/>
    </hierarchy>
  </dimension>
  <dimension name="isOpen" displayName="Open" hasAll="false">
    <hierarchy name="H1">
      <level name="value" displayName="Open" sourceExpression="$Select(%source.state=&quot;resolved&quot;:0,1:1)"/>
    </hierarchy>
  </dimension>
  <dimension name="part" displayName="Part">
    <hierarchy name="H1">
      <level name="id" displayName="Part" sourceProperty="partId">
        <property name="name" displayName="Name" sourceExpression="##class(Contrast.BI.Dashboard).PartName(%source.partId)" isName="true"/>
      </level>
    </hierarchy>
  </dimension>
  <dimension name="state" displayName="State">
    <hierarchy name="H1">
      <level name="state" displayName="State" sourceProperty="state"/>
    </hierarchy>
  </dimension>
  <dimension name="calculated" displayName="Calculated">
    <hierarchy name="H1">
      <level name="asOf" displayName="Calculated" sourceExpression="##class(Contrast.BI.Dashboard).AsOf(%source.planningDate,%source.updatedAt)"/>
    </hierarchy>
  </dimension>
  <measure name="unitsShort" displayName="Units short" sourceProperty="unitsShort" aggregate="SUM" type="integer"/>
  <measure name="ordersOverdue" displayName="Orders overdue" sourceProperty="ordersOverdue" aggregate="SUM" type="integer"/>
  <measure name="ordersToday" displayName="Orders today" sourceProperty="ordersToday" aggregate="SUM" type="integer"/>
  <measure name="ordersNext7Days" displayName="Orders in the next 7 days" sourceProperty="ordersNext7Days" aggregate="SUM" type="integer"/>
  <measure name="ordersLater" displayName="Orders later" sourceProperty="ordersLater" aggregate="SUM" type="integer"/>
  <listing name="Default" fieldList="episodeId,partId,state"/>
</cube>
}

}
