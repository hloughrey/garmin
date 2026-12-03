import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Tactical analogue face: red seconds ring, ranger-green/coyote accents,
// Material Symbols data icons and a burn-in safe always-on view.
class garminView extends WatchUi.WatchFace {

    // -------- Palette --------
    private const BG_COLOR   = 0x000000;
    private const RED        = 0xE00000;
    private const BONE       = 0xE8E2D0;
    private const COYOTE     = 0xA8916A;
    private const RANGER     = 0x4B5A3A;
    private const RANGER_DIM = 0x262E1D;

    private const PI2 = Math.PI * 2.0;

    private const SEC_FONT_FACES  = ["RobotoCondensedBold", "RobotoCondensed-Bold", "RobotoCondensedRegular", "RobotoRegular"];

    // Font sizes (full font height) as a fraction of the dial radius.
    // Matched to the original design: digits render at ~0.6x the font height.
    private const SEC_FONT_RATIO   = 0.10;
    private const VALUE_FONT_RATIO = 0.15;
    private const VALUE_FONT_FACES = ["RobotoRegular", "Roboto-Regular"];

    private var mCX as Float = 0.0;
    private var mCY as Float = 0.0;
    private var mRadius as Float = 0.0;

    private var mSecFont as Graphics.VectorFont?;
    private var mValueFont as Graphics.FontType = Graphics.FONT_XTINY;

    private var mIconHeart as WatchUi.BitmapResource?;
    private var mIconSun as WatchUi.BitmapResource?;
    private var mIconArrowUp as WatchUi.BitmapResource?;
    private var mIconArrowDown as WatchUi.BitmapResource?;
    private var mIconBattery as WatchUi.BitmapResource?;

    private var mIsAwake as Boolean = true;
    private var mBurnIn as Boolean = false;

    // Sunrise/sunset cache (recomputed on day rollover)
    private var mSunCacheKey as Number = -1;
    private var mSunriseMoment as Time.Moment?;
    private var mSunsetMoment as Time.Moment?;

    function initialize() {
        WatchFace.initialize();
        var settings = System.getDeviceSettings();
        mBurnIn = (settings has :requiresBurnInProtection) && settings.requiresBurnInProtection;
    }

    function onLayout(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        mCX = w / 2.0;
        mCY = h / 2.0;
        mRadius = (w < h ? w : h) / 2.0 - 4.0;

        mSecFont = Graphics.getVectorFont({:face => SEC_FONT_FACES, :size => (mRadius * SEC_FONT_RATIO).toNumber()});
        var valueFont = Graphics.getVectorFont({:face => VALUE_FONT_FACES, :size => (mRadius * VALUE_FONT_RATIO).toNumber()});
        if (valueFont != null) {
            mValueFont = valueFont;
        }

        mIconHeart     = WatchUi.loadResource(Rez.Drawables.IconHeart) as WatchUi.BitmapResource;
        mIconSun       = WatchUi.loadResource(Rez.Drawables.IconSun) as WatchUi.BitmapResource;
        mIconArrowUp   = WatchUi.loadResource(Rez.Drawables.IconArrowUp) as WatchUi.BitmapResource;
        mIconArrowDown = WatchUi.loadResource(Rez.Drawables.IconArrowDown) as WatchUi.BitmapResource;
        mIconBattery   = WatchUi.loadResource(Rez.Drawables.IconBattery) as WatchUi.BitmapResource;
    }

    function onShow() as Void {}
    function onHide() as Void {}

    function onExitSleep() as Void {
        mIsAwake = true;
        WatchUi.requestUpdate();
    }

    function onEnterSleep() as Void {
        mIsAwake = false;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var clockTime = System.getClockTime();

        dc.setColor(Graphics.COLOR_TRANSPARENT, BG_COLOR);
        dc.clear();

        if (mBurnIn && !mIsAwake) {
            drawLowPower(dc, clockTime);
            return;
        }

        drawCrosshair(dc);
        drawOuterRing(dc);
        drawChapterRing(dc);

        drawDateComp(dc);
        drawSunComp(dc);
        drawBatteryComp(dc);
        drawHRComp(dc);

        drawHands(dc, clockTime, true);
        if (mIsAwake) {
            drawSecondHand(dc, clockTime.sec);
        }
        drawCenterCap(dc);
    }

    // -------- Always-on (AMOLED burn-in safe) --------

    private function drawLowPower(dc as Dc, clockTime as System.ClockTime) as Void {
        // Shift the whole face by -1..1 px each minute so no pixel stays lit.
        var shift = (clockTime.min % 3) - 1;
        var savedX = mCX;
        var savedY = mCY;
        mCX += shift;
        mCY += shift;

        for (var q = 0; q < 4; q++) {
            var p = polar(q.toFloat() * Math.PI / 2.0, mRadius - 12.0);
            dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(p[0], p[1], 3);
        }
        drawHands(dc, clockTime, false);

        mCX = savedX;
        mCY = savedY;
    }

    // -------- Geometry helpers --------

    // Point at `angle` (radians, clockwise from 12) and distance `r` from centre.
    private function polar(angle as Float, r as Float) as [Number, Number] {
        return [
            (mCX + Math.sin(angle) * r).toNumber(),
            (mCY - Math.cos(angle) * r).toNumber()
        ];
    }

    // Point in hand-local coords (`along` the hand, `across` it) rotated to `angle`.
    private function rotatePoint(angle as Float, along as Float, across as Float) as [Number, Number] {
        var s = Math.sin(angle);
        var c = Math.cos(angle);
        return [
            (mCX + s * along + c * across).toNumber(),
            (mCY - c * along + s * across).toNumber()
        ];
    }

    private function drawBar(dc as Dc, angle as Float, innerR as Float, outerR as Float, hw as Float, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([
            rotatePoint(angle, innerR,  hw),
            rotatePoint(angle, innerR, -hw),
            rotatePoint(angle, outerR, -hw),
            rotatePoint(angle, outerR,  hw)
        ]);
    }

    private function strokePolygon(dc as Dc, pts as Array<[Number, Number]>) as Void {
        var n = pts.size();
        for (var i = 0; i < n; i++) {
            var a = pts[i];
            var b = pts[(i + 1) % n];
            dc.drawLine(a[0], a[1], b[0], b[1]);
        }
    }

    // -------- Dial --------

    private function drawCrosshair(dc as Dc) as Void {
        dc.setColor(RANGER_DIM, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        var cx = mCX.toNumber();
        var cy = mCY.toNumber();
        var inner0 = (mRadius * 0.10).toNumber();
        var inner1 = (mRadius * 0.24).toNumber();

        // Short reticle arms around the pivot
        dc.drawLine(cx - inner1, cy, cx - inner0, cy);
        dc.drawLine(cx + inner0, cy, cx + inner1, cy);
        dc.drawLine(cx, cy - inner1, cx, cy - inner0);
        dc.drawLine(cx, cy + inner0, cx, cy + inner1);
    }

    private function drawOuterRing(dc as Dc) as Void {
        for (var i = 0; i < 60; i++) {
            var angle = i.toFloat() / 60.0 * PI2;
            if (i % 5 != 0) {
                drawBar(dc, angle, mRadius - 8.0, mRadius - 2.0, 0.6, COYOTE);
                continue;
            }
            var label = (i == 0) ? "60" : i.format("%02d");
            drawTangentLabel(dc, label, i.toFloat() * 6.0, RED);
            drawBar(dc, angle, mRadius - 34.0, mRadius - 27.0, 1.2, RED);
        }
    }

    // Numerals tangent to the ring, top pointing outward.
    private function drawTangentLabel(dc as Dc, text as String, faceDeg as Float, color as Number) as Void {
        var p = polar(faceDeg * Math.PI / 180.0, mRadius - 13.0);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);

        var font = mSecFont;
        if (font == null) {
            dc.drawText(p[0], p[1], Graphics.FONT_XTINY, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        // drawAngledText angle is CCW from 3 o'clock, so the baseline is -faceDeg.
        dc.drawAngledText(p[0], p[1], font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER, -faceDeg);
    }

    // Range-finder hash ring just inside the seconds ring.
    private function drawChapterRing(dc as Dc) as Void {
        var r0 = mRadius * 0.80;
        for (var i = 0; i < 60; i++) {
            var len = (i % 5 == 0) ? 7.0 : 3.0;
            drawBar(dc, i.toFloat() / 60.0 * PI2, r0, r0 + len, 0.6, RANGER);
        }
    }

    // -------- Hands --------

    private function drawHands(dc as Dc, clockTime as System.ClockTime, filled as Boolean) as Void {
        var minutes = clockTime.min.toFloat();
        var hourAngle   = ((clockTime.hour % 12).toFloat() * 60.0 + minutes) / 720.0 * PI2;
        var minuteAngle = minutes / 60.0 * PI2;

        drawSwordHand(dc, hourAngle,   mRadius * 0.50, 9.0, filled);
        drawSwordHand(dc, minuteAngle, mRadius * 0.78, 7.0, filled);
    }

    // Parallel-sided blade with a chamfered point; the last ~20% is red.
    private function drawSwordHand(dc as Dc, angle as Float, length as Float, hw as Float, filled as Boolean) as Void {
        var base     = 10.0;
        var shoulder = length - hw * 1.6;
        var redStart = length * 0.80;

        var outline = [
            rotatePoint(angle, base,      -hw),
            rotatePoint(angle, shoulder,  -hw),
            rotatePoint(angle, length,    0.0),
            rotatePoint(angle, shoulder,   hw),
            rotatePoint(angle, base,       hw)
        ];

        if (filled) {
            // Black body so the hand cleanly masks whatever sits beneath it.
            dc.setColor(BG_COLOR, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(outline);

            dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([
                rotatePoint(angle, redStart, -hw),
                rotatePoint(angle, shoulder, -hw),
                rotatePoint(angle, length,   0.0),
                rotatePoint(angle, shoulder,  hw),
                rotatePoint(angle, redStart,  hw)
            ]);
        }

        dc.setColor(BONE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        strokePolygon(dc, outline);
        dc.setPenWidth(1);
    }

    private function drawSecondHand(dc as Dc, sec as Number) as Void {
        var angle = sec.toFloat() / 60.0 * PI2;
        var tail = polar(angle, -mRadius * 0.15);
        var tip  = polar(angle,  mRadius * 0.88);

        dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine(tail[0], tail[1], tip[0], tip[1]);
        dc.setPenWidth(1);
        dc.fillCircle(tail[0], tail[1], 5);
    }

    private function drawCenterCap(dc as Dc) as Void {
        var cx = mCX.toNumber();
        var cy = mCY.toNumber();
        dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 7);
        dc.setColor(BG_COLOR, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 3);
    }

    // -------- Complications --------

    private const ICON_GAP = 8;

    // Plain bone value centred on (x, y).
    private function drawValue(dc as Dc, x as Number, y as Number, value as String) as Void {
        dc.setColor(BONE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, mValueFont, value, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Draws `value` so that icon + gap + value is centred on (x, y).
    // Returns the x the caller should centre its icon on.
    private function drawValueWithIcon(dc as Dc, x as Number, y as Number, iconW as Number, value as String) as Number {
        var textW = dc.getTextWidthInPixels(value, mValueFont);
        var left = x - (iconW + ICON_GAP + textW) / 2;
        dc.setColor(BONE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left + iconW + ICON_GAP, y, mValueFont, value, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        return left + iconW / 2;
    }

    private function drawDateComp(dc as Dc) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var dateStr = Lang.format("$1$ $2$ $3$", [
            (info.day_of_week as String).toUpper(),
            (info.day as Number).format("%02d"),
            (info.month as String).toUpper()
        ]);
        drawValue(dc, mCX.toNumber(), (mCY - mRadius * 0.50).toNumber(), dateStr);
    }

    private function drawBatteryComp(dc as Dc) as Void {
        var pct = System.getSystemStats().battery;
        var y = mCY.toNumber();
        var iconX = drawValueWithIcon(dc, (mCX + mRadius * 0.58).toNumber(), y, glyphW(BATTERY_PX), Lang.format("$1$%", [pct.toNumber()]));
        drawBatteryIcon(dc, iconX, y, pct);
    }

    private function drawHRComp(dc as Dc) as Void {
        var info = Activity.getActivityInfo();
        var hr = (info != null) ? info.currentHeartRate : null;
        var hrStr = (hr != null) ? hr.toString() : "--";
        var y = (mCY + mRadius * 0.42).toNumber();
        var iconX = drawValueWithIcon(dc, mCX.toNumber(), y, glyphW(HEART_PX), hrStr);
        drawCentered(dc, mIconHeart, iconX, y);
    }

    private function drawSunComp(dc as Dc) as Void {
        var timeStr = "--:--";
        var isSunrise = true;

        var info = Activity.getActivityInfo();
        var loc = (info != null) ? info.currentLocation : null;

        if (loc != null) {
            var coords = loc.toDegrees();
            var lat = coords[0];
            var lon = coords[1];
            var now = Time.now();
            updateSunCache(now, lat, lon);

            if (mSunriseMoment != null && mSunsetMoment != null) {
                var nowVal = now.value();
                var sr = mSunriseMoment as Time.Moment;
                var ss = mSunsetMoment as Time.Moment;
                var nextEvent;
                if (nowVal < sr.value()) {
                    nextEvent = sr;
                } else if (nowVal < ss.value()) {
                    nextEvent = ss;
                    isSunrise = false;
                } else {
                    nextEvent = computeNextDaySunrise(now, lat, lon);
                }
                if (nextEvent != null) {
                    timeStr = formatClockTime(nextEvent);
                }
            }
        }

        var y = mCY.toNumber();
        var iconX = drawValueWithIcon(dc, (mCX - mRadius * 0.52).toNumber(), y, SUN_GROUP_W, timeStr);
        drawSunIcon(dc, iconX, y, isSunrise);
    }

    // -------- Complication icons --------
    // Material Symbols bitmaps (resources/drawables/icons), sized to match the
    // original design. Each SVG is a square of *_PX pixels on a 960-unit grid
    // whose glyph spans 800 units wide, so the visible width is PX * 800 / 960.

    private const HEART_PX   = 52;
    private const SUN_PX     = 40;
    private const ARROW_PX   = 24;
    private const BATTERY_PX = 53;
    private const SUN_GROUP_W = 49;   // sun glyph + gap + arrow glyph

    // Battery interior (after mirroring) in 960-unit grid coordinates.
    private const BAT_IN_X0 = 160;
    private const BAT_IN_X1 = 720;
    private const BAT_IN_Y0 = 360;
    private const BAT_IN_Y1 = 600;
    private const BAT_FILL_GAP = 2;

    private function glyphW(px as Number) as Number {
        return px * 800 / 960;
    }

    private function drawCentered(dc as Dc, bmp as WatchUi.BitmapResource?, cx as Number, cy as Number) as Void {
        if (bmp == null) {
            return;
        }
        dc.drawBitmap(cx - bmp.getWidth() / 2, cy - bmp.getHeight() / 2, bmp);
    }

    private function drawBatteryIcon(dc as Dc, cx as Number, cy as Number, pct as Float) as Void {
        drawCentered(dc, mIconBattery, cx, cy);

        var left = cx - BATTERY_PX / 2;
        var top  = cy - BATTERY_PX / 2;
        var x0 = left + BAT_IN_X0 * BATTERY_PX / 960 + BAT_FILL_GAP;
        var x1 = left + BAT_IN_X1 * BATTERY_PX / 960 - BAT_FILL_GAP;
        var y0 = top  + BAT_IN_Y0 * BATTERY_PX / 960 + BAT_FILL_GAP;
        var y1 = top  + BAT_IN_Y1 * BATTERY_PX / 960 - BAT_FILL_GAP;

        var fillW = ((x1 - x0).toFloat() * pct / 100.0).toNumber();
        if (fillW <= 0) {
            return;
        }
        dc.setColor(BONE, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x0, y0, fillW, y1 - y0);
    }

    // Sun on the horizon with an up (sunrise) or down (sunset) arrow to its right.
    private function drawSunIcon(dc as Dc, cx as Number, cy as Number, isSunrise as Boolean) as Void {
        var left = cx - SUN_GROUP_W / 2;
        drawCentered(dc, mIconSun, left + glyphW(SUN_PX) / 2, cy);
        var arrow = isSunrise ? mIconArrowUp : mIconArrowDown;
        drawCentered(dc, arrow, left + SUN_GROUP_W - ARROW_PX * 280 / 960, cy);
    }

    // -------- Sun calculations (NOAA approximation) --------

    private function fmod(a as Decimal, b as Decimal) as Decimal {
        return a - Math.floor(a / b) * b;
    }

    private function updateSunCache(now as Time.Moment, lat as Double, lon as Double) as Void {
        var info = Gregorian.info(now, Time.FORMAT_SHORT);
        var key = info.year * 10000 + (info.month as Number) * 100 + info.day;
        if (key == mSunCacheKey) {
            return;
        }
        var events = calcSunEvents(info.year, info.month as Number, info.day, lat, lon);
        if (events != null) {
            mSunriseMoment = events[0] as Time.Moment;
            mSunsetMoment = events[1] as Time.Moment;
            mSunCacheKey = key;
        }
    }

    private function computeNextDaySunrise(now as Time.Moment, lat as Double, lon as Double) as Time.Moment? {
        var tomorrow = now.add(new Time.Duration(86400));
        var info = Gregorian.info(tomorrow, Time.FORMAT_SHORT);
        var events = calcSunEvents(info.year, info.month as Number, info.day, lat, lon);
        if (events != null) {
            return events[0] as Time.Moment;
        }
        return null;
    }

    private function julianDay(year as Number, month as Number, day as Number) as Number {
        var a = (14 - month) / 12;
        var y = year + 4800 - a;
        var m = month + 12 * a - 3;
        return day + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045;
    }

    private function calcSunEvents(year as Number, month as Number, day as Number, lat as Double, lon as Double) as Array? {
        var jdn = julianDay(year, month, day);
        var n = jdn.toDouble() - 2451545.0 + 0.0008;
        var jstar = n - lon / 360.0;

        var M = fmod(357.5291d + 0.98560028d * jstar, 360.0d);
        if (M < 0) { M += 360.0; }
        var Mrad = M * Math.PI / 180.0;
        var C = 1.9148 * Math.sin(Mrad) + 0.0200 * Math.sin(2.0 * Mrad) + 0.0003 * Math.sin(3.0 * Mrad);
        var lambda = fmod(M + C + 180.0 + 102.9372, 360.0d);
        if (lambda < 0) { lambda += 360.0; }
        var lambdaRad = lambda * Math.PI / 180.0;
        var Jtransit = 2451545.0 + jstar + 0.0053 * Math.sin(Mrad) - 0.0069 * Math.sin(2.0 * lambdaRad);

        var sinDelta = Math.sin(lambdaRad) * Math.sin(23.44 * Math.PI / 180.0);
        var cosDelta = Math.sqrt(1.0 - sinDelta * sinDelta);
        var latRad = lat * Math.PI / 180.0;
        var cosOmega = (Math.sin(-0.83 * Math.PI / 180.0) - Math.sin(latRad) * sinDelta) / (Math.cos(latRad) * cosDelta);

        if (cosOmega > 1.0 || cosOmega < -1.0) {
            return null;
        }

        var omega = Math.acos(cosOmega) * 180.0 / Math.PI;
        var Jrise = Jtransit - omega / 360.0;
        var Jset  = Jtransit + omega / 360.0;

        var sunriseUnix = ((Jrise - 2440587.5) * 86400.0).toNumber();
        var sunsetUnix  = ((Jset  - 2440587.5) * 86400.0).toNumber();

        return [
            new Time.Moment(sunriseUnix),
            new Time.Moment(sunsetUnix)
        ];
    }

    private function formatClockTime(moment as Time.Moment) as String {
        var info = Gregorian.info(moment, Time.FORMAT_SHORT);
        var h = info.hour;
        var m = info.min.format("%02d");
        if (System.getDeviceSettings().is24Hour) {
            return Lang.format("$1$:$2$", [h.format("%02d"), m]);
        }
        var suffix = (h >= 12) ? "pm" : "am";
        var h12 = h % 12;
        if (h12 == 0) { h12 = 12; }
        return Lang.format("$1$:$2$$3$", [h12, m, suffix]);
    }

}
