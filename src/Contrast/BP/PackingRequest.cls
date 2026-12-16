/// The request that starts the packing process of one packing task. The create hand-off saves it before it sends it,
/// so a retry finds the request, and the session it went in, by the packing task.
Class Contrast.BP.PackingRequest Extends Ens.Request
{

/// The packing task's workspace.
Property workspaceId As %String(MAXLEN = 32);

/// The hand-off's generation.
Property generation As %Integer;

/// The packing task, <code>pk-&lt;generation&gt;-&lt;n&gt;</code>.
Property packingTaskId As %String(MAXLEN = 32);

/// The <code>packing_task_create</code> hand-off row that sent it.
Property handoffId As %String(MAXLEN = 32);

/// The hand-off row's correlation id, carried on every line the process writes.
Property correlationId As %String(MAXLEN = 64);

/// The key a request is looked up by.
Index WsTaskIdx On (workspaceId, packingTaskId);

}
