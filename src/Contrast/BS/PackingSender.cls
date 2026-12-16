/// The production item that sends the packing process its request when a packing task is created.
/// <p>It has no adapter and polls nothing, so no job of it runs: the create hand-off's handler makes an instance of it
/// in its own process and sends through it. It is an item of its own, never disabled by a test, so a request can be
/// sent while the hand-off worker's item is held.</p>
Class Contrast.BS.PackingSender Extends Ens.BusinessService
{

/// No adapter: the service is called, never polled.
Parameter ADAPTER;

}
