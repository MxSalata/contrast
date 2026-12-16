/// The cube over the product's locations behind the issue KPI <code>ContrastDampSpell</code>: one fact per
/// <code>SC.Data.Location</code> row, counted by the custom attribute <code>contrastHumidityAlert</code>.
/// <p>It reads that attribute directly, so it is compiled only after the install has created it. Locations carry no
/// change tracking, so the cube is rebuilt by our own code after the flag changes, never synchronised. Every KPI cube
/// needs a listing, or the product's issue check fails.</p>
Class Contrast.Cube.HumidityLocation Extends %DeepSee.CubeDefinition [ DependsOn = SC.Data.Location, ProcedureBlock ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee" name="ContrastHumidityLocation" displayName="Contrast humidity alert by location" sourceClass="SC.Data.Location" countMeasureName="%COUNT" defaultListing="Default">
  <dimension name="contrastHumidityAlert" displayName="Humidity alert" hasAll="false">
    <hierarchy name="H1">
      <level name="value" sourceProperty="contrastHumidityAlert" nullReplacement="0"/>
    </hierarchy>
  </dimension>
  <dimension name="location" displayName="Location" hasAll="false">
    <hierarchy name="H1">
      <level name="id" sourceProperty="uid"/>
    </hierarchy>
  </dimension>
  <listing name="Default" fieldList="uid,name"/>
</cube>
}

}
