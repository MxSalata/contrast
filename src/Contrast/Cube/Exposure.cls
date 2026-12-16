/// The cube over the damp spells, <code>ContrastExposure</code>: one fact per <class>Contrast.Data.ExposureEpisode</class>
/// row. The KPI <code>ContrastDampHours</code> reads the hours of the newest episode of the source in use, and the
/// dashboard's damp spells pivot shows each spell's hours and peak by the day it started.
/// <p><code>isNewest</code> reads the stored column the weather service keeps, and <code>startDay</code> is computed from
/// the row's own <code>firstHourAt</code> (<method>StartDay</method>), so a sync that re-reads only the changed rows
/// keeps both right. <code>calculated</code> names the episode's last damp hour, which the weather service moves each
/// time the spell grows, for the head of the spell's row on the dashboard. The source class tracks its changes, so the
/// hand-off worker synchronises the cube after the weather service changes an episode. Every KPI cube needs a listing.</p>
Class Contrast.Cube.Exposure Extends %DeepSee.CubeDefinition [ DependsOn = Contrast.Data.ExposureEpisode, ProcedureBlock ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee" name="ContrastExposure" displayName="Contrast damp spells" sourceClass="Contrast.Data.ExposureEpisode" countMeasureName="%COUNT" defaultListing="Default">
  <dimension name="source" displayName="Weather source">
    <hierarchy name="H1">
      <level name="source" displayName="Source" sourceProperty="source"/>
    </hierarchy>
  </dimension>
  <dimension name="state" displayName="State">
    <hierarchy name="H1">
      <level name="state" displayName="State" sourceProperty="state"/>
    </hierarchy>
  </dimension>
  <dimension name="isNewest" displayName="Newest" hasAll="false">
    <hierarchy name="H1">
      <level name="value" displayName="Newest" sourceProperty="isNewest" nullReplacement="0"/>
    </hierarchy>
  </dimension>
  <dimension name="startDay" displayName="Start day">
    <hierarchy name="H1">
      <level name="date" displayName="Start day" sourceExpression="##class(Contrast.Cube.Exposure).StartDay(%source.firstHourAt)"/>
    </hierarchy>
  </dimension>
  <dimension name="calculated" displayName="Last damp hour">
    <hierarchy name="H1">
      <level name="asOf" displayName="Last damp hour" sourceExpression="##class(Contrast.BI.Dashboard).Minute(%source.lastHourAt)"/>
    </hierarchy>
  </dimension>
  <measure name="hours" displayName="Hours" sourceProperty="hours" aggregate="SUM" type="integer"/>
  <measure name="peakPct" displayName="Peak humidity %" sourceProperty="peakPct" aggregate="MAX" type="integer"/>
  <listing name="Default" fieldList="id,firstHourAt,hours"/>
</cube>
}

/// The calendar day of <var>firstHourAt</var>, a UTC time stamp as the episode stores it, in the installation's time
/// zone <code>CONTRAST_TIME_ZONE</code>, as <code>YYYY-MM-DD</code>; "" for "". A spell that starts at 03:00 UTC on
/// 11 December belongs to 10 December in New York.
ClassMethod StartDay(firstHourAt As %TimeStamp) As %String
{
	Quit:(firstHourAt = "") ""
	Quit ..LocalDay(firstHourAt, ##class(Contrast.Setup).Setting("CONTRAST_TIME_ZONE"))
}

/// The calendar day of a UTC time stamp in time zone <var>zone</var>, as <code>YYYY-MM-DD</code>.
ClassMethod LocalDay(timestamp As %String, zone As %String) As %String [ Language = python, Private ]
{
    import datetime
    import zoneinfo
    moment = datetime.datetime.strptime(str(timestamp)[:19], "%Y-%m-%d %H:%M:%S").replace(tzinfo=datetime.timezone.utc)
    return moment.astimezone(zoneinfo.ZoneInfo(str(zone))).strftime("%Y-%m-%d")
}

}
