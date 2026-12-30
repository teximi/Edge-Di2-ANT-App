import Toybox.Activity;
import Toybox.Application;
import Toybox.FitContributor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Shows front/rear gear and battery of a Shimano Di2 system, received over its private ANT channel.
// The Di2 unit's ANT device number is saved after the first connection and used on later starts.
// If a saved unit is not found twice in a row (2 x 25 s search), the saved number is dropped and we search for any unit.
class Di2GearsView extends WatchUi.DataField {
    const STALE_MS = 8000;

    var _ch as Di2Channel or Null = null;
    var _misses as Number = 0;
    var _status as String = "Di2: searching";
    var _frontField as FitContributor.Field;
    var _rearField as FitContributor.Field;
    var _battField as FitContributor.Field;

    function initialize() {
        DataField.initialize();
        // Recorded once per second into the activity FIT file. Gear 0 = no live Di2 data.
        _frontField = createField("di2_front_gear", 0, FitContributor.DATA_TYPE_UINT8, {:mesgType => FitContributor.MESG_TYPE_RECORD, :units => "gear"});
        _rearField = createField("di2_rear_gear", 1, FitContributor.DATA_TYPE_UINT8, {:mesgType => FitContributor.MESG_TYPE_RECORD, :units => "gear"});
        _battField = createField("di2_battery", 2, FitContributor.DATA_TYPE_UINT8, {:mesgType => FitContributor.MESG_TYPE_RECORD, :units => "%"});
        _frontField.setData(0);
        _rearField.setData(0);
        openChannel();
    }

    function savedDevice() as Number {
        var v = Application.Storage.getValue("dev");
        return (v instanceof Number) ? v : 0;
    }

    function openChannel() as Void {
        try {
            _ch = new Di2Channel(savedDevice());
            _ch.openChannel();
            _status = "Di2: searching";
        } catch (e) {
            _ch = null;
            _status = "Di2 ANT error";
        }
    }

    function compute(info as Activity.Info) as Numeric or Time.Duration or String or Null {
        var ch = _ch;
        if (ch == null) {
            return null;
        }
        if (ch.heard && savedDevice() != ch.deviceNumber) {
            Application.Storage.setValue("dev", ch.deviceNumber);
        }
        if (ch.closed) {
            // Search timed out or the channel was lost: re-create it.
            if (ch.heard) {
                _misses = 0;
            } else {
                _misses++;
                if (_misses >= 2 && savedDevice() != 0) {
                    Application.Storage.deleteValue("dev");
                    _misses = 0;
                }
            }
            ch.shutdown();
            openChannel();
            ch = _ch;
        }
        var live = ch != null && ch.rearGear != null && (System.getTimer() - ch.lastRx) < STALE_MS;
        if (live && ch != null) {
            _frontField.setData(ch.frontGear);
            _rearField.setData(ch.rearGear);
            if (ch.battery != null) {
                _battField.setData(ch.battery);
            }
        } else {
            _frontField.setData(0);
            _rearField.setData(0);
        }
        return null;
    }

    // Cassette: one bar per cog inside the rectangle, gear 1 = largest cog (tallest bar). The engaged gear is highlighted.
    function drawCassette(dc as Dc, x as Number, y as Number, w as Number, h as Number, gear as Number, count as Number) as Void {
        if (count < gear) {
            count = gear;
        }
        var gap = (w >= count * 8) ? 3 : 1;
        var barW = (w - (count - 1) * gap) / count;
        if (barW < 1) {
            barW = 1;
        }
        var minH = h * 35 / 100;
        for (var g = 1; g <= count; g++) {
            var barH = h - (h - minH) * (g - 1) / ((count > 1) ? (count - 1) : 1);
            dc.setColor((g == gear) ? Graphics.COLOR_ORANGE : Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x + (g - 1) * (barW + gap), y + h - barH, barW, barH);
        }
    }

    // Chainrings: one bar per ring like the cassette bars, growing to the right (big ring tallest, at the far right).
    // Bars are barW wide inside the rectangle starting at x, top aligned; the engaged ring is orange.
    function drawChainrings(dc as Dc, x as Number, y as Number, h as Number, barW as Number, ring as Number, count as Number) as Void {
        for (var i = 1; i <= count; i++) {
            var barH = h * (i + 1) / (count + 1);
            dc.setColor((i == ring) ? Graphics.COLOR_ORANGE : Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x + (i - 1) * (barW + 3), y, barW, barH);
        }
    }

    function onUpdate(dc as Dc) as Void {
        var bg = getBackgroundColor();
        var fg = (bg == Graphics.COLOR_BLACK) ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
        dc.setColor(fg, bg);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        var ch = _ch;

        var live = ch != null && ch.rearGear != null && (System.getTimer() - ch.lastRx) < STALE_MS;
        if (!live || ch == null) {
            dc.drawText(w / 2, h / 2, (h >= 70) ? Graphics.FONT_SMALL : Graphics.FONT_XTINY, _status, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var front = ch.frontGear;
        var rear = ch.rearGear;
        var batt = ch.battery;
        var battText = (batt != null) ? batt + "%" : "";
        var battColor = (batt != null && batt <= 20) ? Graphics.COLOR_RED : fg;
        var rearCount = (ch.rearCount != null) ? ch.rearCount : 11;
        var frontCount = (ch.frontCount != null) ? ch.frontCount : 2;

        var font = (h >= 70) ? Graphics.FONT_SMALL : Graphics.FONT_XTINY;
        var fh = dc.getFontHeight(font);
        var pad = 4;

        if (h * 3 > w) {
            // Tall slot: top row = battery text (left) and chainring bars (right, big ring at the far right); cassette below.
            var rowH = fh + 2;
            var cy = pad + rowH / 2;
            var barW = (w - 2 * pad - (rearCount - 1) * 3) / rearCount;
            var cw = frontCount * barW + (frontCount - 1) * 3;
            drawChainrings(dc, w - pad - cw, pad, rowH + rowH / 3, barW, front, frontCount);
            dc.setColor(battColor, bg);
            dc.drawText(pad, cy, font, battText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            drawCassette(dc, pad, rowH + 2 * pad, w - 2 * pad, h - rowH - 3 * pad, rear, rearCount);
        } else {
            // Wide, short slot: chainrings | cassette | battery text in one row.
            var barW = h / 4;
            var cw = frontCount * barW + (frontCount - 1) * 3;
            var tw = dc.getTextWidthInPixels(battText, font);
            var cassX = pad + cw + 2 * pad;
            var cassW = w - pad - tw - 2 * pad - cassX;
            drawChainrings(dc, pad, pad, h - 2 * pad, barW, front, frontCount);
            drawCassette(dc, cassX, pad, cassW, h - 2 * pad, rear, rearCount);
            dc.setColor(battColor, bg);
            dc.drawText(w - pad, h / 2, font, battText, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }
}
