/// The cube over the product's ingredients behind the issue KPI <code>ContrastDecisionRequired</code>: one fact per
/// <code>SC.Data.Product</code> row, counted by the custom attribute <code>contrastDecisionRequired</code>.
/// <p>It reads that attribute directly, so it is compiled only after the install has created it. The product's records
/// carry no change tracking, so the cube is rebuilt by our own code after a flag changes, never synchronised. Every KPI
/// cube needs a listing, or the product's issue check fails.</p>
Class Contrast.Cube.DecisionProduct Extends %DeepSee.CubeDefinition [ DependsOn = SC.Data.Product, ProcedureBlock ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee" name="ContrastDecisionProduct" displayName="Contrast decision required by product" sourceClass="SC.Data.Product" countMeasureName="%COUNT" defaultListing="Default">
  <dimension name="contrastDecisionRequired" displayName="Decision required" hasAll="false">
    <hierarchy name="H1">
      <level name="value" sourceProperty="contrastDecisionRequired" nullReplacement="0"/>
    </hierarchy>
  </dimension>
  <dimension name="part" displayName="Part" hasAll="false">
    <hierarchy name="H1">
      <level name="id" sourceProperty="uid"/>
    </hierarchy>
  </dimension>
  <listing name="Default" fieldList="uid,name"/>
</cube>
}

}
