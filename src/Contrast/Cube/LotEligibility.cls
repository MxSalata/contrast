/// The cube over the lots' stock bands, <code>ContrastLotEligibility</code>: one fact per
/// <class>Contrast.Data.LotEligibility</class> row, as the last publication of the plan wrote it. The KPI
/// <code>ContrastStockInsideWindow</code> sums the units of the band <code>inside_window</code>, and the dashboard's
/// stock pivot shows every band by part.
/// <p><code>units</code> is the sum of each lot's quantity and <code>lots</code> the count of lots. The planning date is
/// a level of its own, written as <code>YYYY-MM-DD</code>, so the dashboard shows the date the figures belong to, and
/// <code>calculated</code> names the time its plan was published, read from the plan of the row's own <code>planId</code>,
/// which never changes; the stock pivot heads its rows with both. The source class tracks its changes, so the
/// hand-off worker synchronises the cube after a publication. Every KPI cube needs a listing.</p>
Class Contrast.Cube.LotEligibility Extends %DeepSee.CubeDefinition [ DependsOn = Contrast.Data.LotEligibility, ProcedureBlock ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee" name="ContrastLotEligibility" displayName="Contrast stock by band" sourceClass="Contrast.Data.LotEligibility" countMeasureName="%COUNT" defaultListing="Default">
  <dimension name="band" displayName="Stock band">
    <hierarchy name="H1">
      <level name="band" displayName="Band" sourceProperty="band">
        <property name="words" displayName="In words" sourceExpression="##class(Contrast.BI.Dashboard).BandName(%source.band)" isName="true"/>
        <property name="place" displayName="Place" sourceExpression="##class(Contrast.BI.Dashboard).BandOrder(%source.band)" sort="asc" hidden="true"/>
      </level>
    </hierarchy>
  </dimension>
  <dimension name="part" displayName="Part">
    <hierarchy name="H1">
      <level name="id" displayName="Part" sourceProperty="partId">
        <property name="name" displayName="Name" sourceExpression="##class(Contrast.BI.Dashboard).PartName(%source.partId)" isName="true"/>
      </level>
    </hierarchy>
  </dimension>
  <dimension name="planningDate" displayName="Planning date">
    <hierarchy name="H1">
      <level name="date" displayName="Planning date" sourceExpression="$ZDate(%source.planningDate,3)"/>
    </hierarchy>
  </dimension>
  <dimension name="calculated" displayName="Calculated">
    <hierarchy name="H1">
      <level name="asOf" displayName="Calculated" sourceExpression="##class(Contrast.BI.Dashboard).Minute(##class(Contrast.BI.Dashboard).PlanTime(%source.workspaceId,%source.planId))"/>
    </hierarchy>
  </dimension>
  <measure name="units" displayName="Units" sourceProperty="quantity" aggregate="SUM" type="integer"/>
  <measure name="lots" displayName="Lots" sourceExpression="1" aggregate="SUM" type="integer"/>
  <listing name="Default" fieldList="lotId,partId,expiry,quantity"/>
</cube>
}

}
