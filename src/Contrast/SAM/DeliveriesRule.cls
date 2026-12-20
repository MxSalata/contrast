/// The recommendation rule of Contrast's Scenario Analysis template <code>ContrastDeliveries</code>. The product calls
/// it with two options at a time, in its comparator context (<code>optionA</code> and <code>optionB</code>, each the
/// option's impacts by name), and it returns <code>"A"</code>, <code>"B"</code> or <code>"equal"</code> from
/// <method>Contrast.SAM.Deliveries.DeliveriesBetter</method>: fewest ready orders made short, then most orders made
/// ready.
Class Contrast.SAM.DeliveriesRule Extends Ens.Rule.Definition
{

Parameter RULECONTEXT = "SC.Core.BP.Message.ComparatorContext";

XData RuleDefinition [ XMLNamespace = "http://www.intersystems.com/rule" ]
{
<ruleDefinition alias="" context="SC.Core.BP.Message.ComparatorContext" production="">
<ruleSet name="" effectiveBegin="" effectiveEnd="">
<rule name="fewestMadeShortThenMostMadeReady" disabled="false">
<when condition="1">
<return>DeliveriesBetter(optionA,optionB)</return>
</when>
</rule>
</ruleSet>
</ruleDefinition>
}

}
