import Toybox.Ant;
import Toybox.Lang;
import Toybox.System;

// Passive listener for the Shimano Di2 D-Fly private ANT channel.
class Di2Channel extends Ant.GenericChannel {
    var frontGear as Number or Null = null;
    var rearGear as Number or Null = null;
    var battery as Number or Null = null;
    var frontCount as Number or Null = null;
    var rearCount as Number or Null = null;
    var lastRx as Number = 0;          // System.getTimer() of the last page 0x00
    var heard as Boolean = false;      // any data seen on this channel instance
    var deviceNumber as Number = 0;    // set after first data
    var closed as Boolean = false;

    // devNum 0 = search for any Di2 unit; otherwise only that unit.
    function initialize(devNum as Number) {
        var assign = new Ant.ChannelAssignment(Ant.CHANNEL_TYPE_RX_NOT_TX, Ant.NETWORK_PRIVATE);
        GenericChannel.initialize(method(:onMessage), assign);

        // The Edge needs a 64-bit and a 128-bit key. 128-bit = the 64-bit key followed by 8 zero bytes (verified on device).
        var key64 = Secrets.DI2_KEY64;
        var key128 = key64.slice(0, 8).addAll([0, 0, 0, 0, 0, 0, 0, 0]);
        GenericChannel.setDeviceConfig(new Ant.DeviceConfig({
            :deviceNumber => devNum,
            :deviceType => 1,
            :transmissionType => 5,
            :messagePeriod => 8198,
            :radioFrequency => 57,
            :searchTimeoutLowPriority => 10,
            :searchTimeoutHighPriority => 0,
            :searchThreshold => 0,
            :networkKey64Bit => key64 as Ant.DeviceConfig.NetworkKey64Bit,
            :networkKey128Bit => key128 as Ant.DeviceConfig.NetworkKey128Bit
        }));
    }

    function openChannel() as Boolean {
        return GenericChannel.open();
    }

    function onMessage(msg as Ant.Message) as Void {
        var payload = msg.getPayload();
        var id = msg.messageId;
        if (Ant.MSG_ID_BROADCAST_DATA == id || Ant.MSG_ID_ACKNOWLEDGED_DATA == id) {
            if (!heard) {
                heard = true;
                deviceNumber = GenericChannel.getDeviceConfig().deviceNumber;
            }
            var page = payload[0] & 0xFF;
            if (page == 0x00) {
                frontGear = payload[2] & 0xFF;
                rearGear = payload[3] & 0xFF;
                battery = payload[4] & 0xFF;
                lastRx = System.getTimer();
            } else if (page == 0x11) {
                // gear counts (inferred from capture "11 05 02 0B": front 2, rear 11)
                frontCount = payload[2] & 0xFF;
                rearCount = payload[3] & 0xFF;
            }
        } else if (Ant.MSG_ID_CHANNEL_RESPONSE_EVENT == id && Ant.MSG_ID_RF_EVENT == (payload[0] & 0xFF)) {
            if (Ant.MSG_CODE_EVENT_CHANNEL_CLOSED == (payload[1] & 0xFF)) {
                closed = true;
            }
        }
    }

    function shutdown() as Void {
        try {
            GenericChannel.release();
        } catch (e) {
        }
    }
}
