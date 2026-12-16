import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Weather;

// Layout is designed on a 454 px grid and scaled to the real screen (416 px on the Epix 2).
class ArcSolaireView extends WatchUi.WatchFace {

    private const ACCENTS = [0xF5A524, 0x5EC8F2, 0xFF6B5A, 0xE9EBEE];
    private const TRACK = 0x24282E;
    private const TEXT = 0xFFFFFF;
    private const SOFT = 0xC9CDD3;
    private const MUTED = 0x8B929C;
    private const NIGHT = 0x5B7FD6;
    private const MOON = 0xEDE8DC;
    // Vertical layout of the active face, on the 454 px grid.
    private const HR_Y = 104;
    private const DATE_Y = 137;
    private const SUN_LABEL_Y = 157;
    private const TIME_Y = 226;
    private const METRIC_ICON_Y = 294;
    private const METRIC_VALUE_Y = 326;
    private const METRIC_LABEL_Y = 350;
    private const STEP_BAR_Y = 363;
    private const BATTERY_TEXT_Y = 396;

    private const DAYS = ["DIMANCHE", "LUNDI", "MARDI", "MERCREDI", "JEUDI", "VENDREDI", "SAMEDI"];
    private const MONTHS = ["JANV", "FÉVR", "MARS", "AVR", "MAI", "JUIN", "JUIL", "AOÛT", "SEPT", "OCT", "NOV", "DÉC"];

    private var _s = 1.0;
    private var _cx = 227;
    private var _cy = 227;
    private var _sleeping = false;

    private var _timeFont;
    private var _timeThinFont;
    private var _metricFont;
    private var _dateFont;
    private var _hrFont;
    private var _unitFont;
    private var _smallFont;
    private var _labelFont;

    // Sun course: by day sunrise -> sunset, by night last sunset -> next sunrise.
    // Computed when the current course ends (at sunrise or sunset), not at every update.
    private var _courseStart = null;
    private var _courseEnd = null;
    private var _night = false;

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
        _cx = dc.getWidth() / 2;
        _cy = dc.getHeight() / 2;
        _s = dc.getWidth() / 454.0;
        _timeFont = font(["RobotoCondensedBold", "RobotoBold"], 128, Graphics.FONT_NUMBER_THAI_HOT);
        _timeThinFont = font(["RobotoCondensedRegular", "RobotoRegular"], 128, Graphics.FONT_NUMBER_THAI_HOT);
        _metricFont = font(["RobotoCondensedRegular", "RobotoRegular"], 34, Graphics.FONT_SMALL);
        _dateFont = font(["RobotoCondensedBold", "RobotoBold"], 20, Graphics.FONT_XTINY);
        _hrFont = font(["RobotoCondensedBold", "RobotoBold"], 40, Graphics.FONT_MEDIUM);
        _unitFont = font(["RobotoCondensedRegular", "RobotoRegular"], 20, Graphics.FONT_XTINY);
        _smallFont = font(["RobotoCondensedRegular", "RobotoRegular"], 22, Graphics.FONT_XTINY);
        _labelFont = font(["RobotoCondensedRegular", "RobotoRegular"], 15, Graphics.FONT_XTINY);
    }

    function onEnterSleep() as Void {
        _sleeping = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _sleeping = false;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        var now = Time.now();
        var date = Gregorian.info(now, Time.FORMAT_SHORT);
        // Hours and minutes come from the same moment as everything else.
        var clock = date;
        updateCourse(now);
        var accent = accentColor();

        if (_sleeping && System.getDeviceSettings().requiresBurnInProtection) {
            drawAlwaysOn(dc, now, date, clock, accent);
            return;
        }

        drawSun(dc, now, accent);
        drawHeartRate(dc, accent);
        drawDate(dc, date, accent, TEXT);
        drawTime(dc, clock, _timeFont, TEXT, p(TIME_Y), 0, 0);
        drawMetrics(dc, accent);
        drawBattery(dc);
    }

    // Always-on mode on AMOLED: few lit pixels, the whole face shifts a little every minute.
    private function drawAlwaysOn(dc, now, date, clock, accent) {
        var dx = ((clock.min % 5) - 2) * p(2);
        var dy = (((clock.min / 5) % 5) - 2) * p(2);
        var r = p(202);

        dc.setColor(0x33373E, Graphics.COLOR_TRANSPARENT);
        for (var a = 150; a >= 30; a -= 10) {
            var pt = polar(a, r);
            dc.fillCircle(pt[0] + dx, pt[1] + dy, p(1.5));
        }
        var f = courseFraction(now);
        if (f != null) {
            var sun = polar(150 - 120 * f, r);
            dc.setPenWidth(p(2));
            if (_night) {
                dc.setColor(0xBFC4CB, Graphics.COLOR_TRANSPARENT);
                drawMoon(dc, sun[0] + dx, sun[1] + dy, p(8), false);
            } else {
                dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
                dc.drawCircle(sun[0] + dx, sun[1] + dy, p(7));
            }
        }

        var text = DAYS[date.day_of_week - 1].substring(0, 3) + " " + date.day.format("%d") + " " + MONTHS[date.month - 1];
        dc.setColor(MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx + dx, p(172) + dy, _smallFont, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        drawTime(dc, clock, _timeThinFont, 0x9AA0A8, p(232), dx, dy);
    }

    private function drawSun(dc, now, accent) {
        var r = p(202);
        dc.setPenWidth(p(7));
        dc.setColor(TRACK, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(_cx, _cy, r, Graphics.ARC_CLOCKWISE, 150, 30);

        // Day: amber fill and sun. Night: cold blue fill and a crescent moon on the same arc.
        var f = courseFraction(now);
        if (f != null) {
            var angle = 150 - 120 * f;
            dc.setColor(_night ? NIGHT : accent, Graphics.COLOR_TRANSPARENT);
            if (f > 0.01) {
                dc.drawArc(_cx, _cy, r, Graphics.ARC_CLOCKWISE, 150, angle.toNumber());
            }
            var sun = polar(angle, r);
            if (_night) {
                dc.setColor(MOON, Graphics.COLOR_TRANSPARENT);
                drawMoon(dc, sun[0], sun[1], p(11), true);
            } else {
                dc.setColor(blend(accent, 0.25), Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(sun[0], sun[1], p(17));
                dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(sun[0], sun[1], p(10));
            }
        }

        // Left label: start of the course (sunrise by day, sunset by night); right label: its end.
        var y = p(SUN_LABEL_Y);
        var tri = p(6);
        dc.setColor(SOFT, Graphics.COLOR_TRANSPARENT);
        var lx = p(72);
        drawTriangle(dc, lx, y, tri, !_night);
        dc.drawText(lx + tri * 3, y, _smallFont, hhmm(_courseStart), Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        var rx = p(382);
        drawTriangle(dc, rx - tri * 2, y, tri, _night);
        dc.drawText(rx - tri * 3, y, _smallFont, hhmm(_courseEnd), Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Small triangle from x to x + 2 * tri: pointing up for a sunrise, down for a sunset.
    private function drawTriangle(dc, x, y, tri, up) {
        if (up) {
            dc.fillPolygon([[x, y + tri / 2], [x + tri * 2, y + tri / 2], [x + tri, y - tri / 2]]);
        } else {
            dc.fillPolygon([[x, y - tri / 2], [x + tri * 2, y - tri / 2], [x + tri, y + tri / 2]]);
        }
    }

    // Crescent moon of radius r: the disc minus a same-size disc shifted up and to the right.
    // Built as one polygon, so the arc around it stays visible.
    private function drawMoon(dc, x, y, r, filled) {
        var phi = Math.toRadians(45);
        var shift = 0.7;
        var alpha = Math.acos(shift / 2);
        var ox = x + shift * r * Math.cos(phi);
        var oy = y - shift * r * Math.sin(phi);
        var n = 14;
        var pts = [];
        for (var i = 0; i <= n; i++) {
            var th = phi + alpha + (2 * Math.PI - 2 * alpha) * i / n;
            pts.add([x + r * Math.cos(th), y - r * Math.sin(th)]);
        }
        for (var i = 1; i < n; i++) {
            var th = phi + Math.PI + alpha - 2 * alpha * i / n;
            pts.add([ox + r * Math.cos(th), oy - r * Math.sin(th)]);
        }
        if (filled) {
            dc.fillPolygon(pts);
        } else {
            for (var i = 0; i < pts.size(); i++) {
                var a = pts[i];
                var b = pts[(i + 1) % pts.size()];
                dc.drawLine(a[0], a[1], b[0], b[1]);
            }
        }
    }

    // Heart rate between the sun arc and the date: amber heart, value, small grey unit.
    private function drawHeartRate(dc, accent) {
        var hr = heartRate();
        var value = (hr != null) ? hr.toString() : "--";
        var unit = "bpm";
        var size = p(26);
        var gap = p(8);
        var unitGap = p(5);
        var wv = dc.getTextWidthInPixels(value, _hrFont);
        var wu = dc.getTextWidthInPixels(unit, _unitFont);
        var x = _cx - (size + gap + wv + unitGap + wu) / 2;
        var y = p(HR_Y);
        dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
        drawHeart(dc, x + size / 2, y, size);
        x += size + gap;
        dc.setColor(TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _hrFont, value, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        x += wv + unitGap;
        dc.setColor(MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y + p(4), _unitFont, unit, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawDate(dc, date, accent, color) {
        var weekday = DAYS[date.day_of_week - 1];
        var dayMonth = date.day.format("%d") + " " + MONTHS[date.month - 1];
        var gap = p(10);
        var w1 = dc.getTextWidthInPixels(weekday, _dateFont);
        var w2 = dc.getTextWidthInPixels(dayMonth, _dateFont);
        var x = _cx - (w1 + gap + w2) / 2;
        var y = p(DATE_Y);
        dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _dateFont, weekday, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + w1 + gap, y, _dateFont, dayMonth, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawTime(dc, clock, timeFont, color, y, dx, dy) {
        var text = clock.hour.format("%02d") + ":" + clock.min.format("%02d");
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx + dx, y + dy, timeFont, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawMetrics(dc, accent) {
        var am = ActivityMonitor.getInfo();
        var steps = (am.steps != null) ? am.steps : 0;
        var goal = (am.stepGoal != null && am.stepGoal > 0) ? am.stepGoal : 10000;
        var floors = null;
        if (am has :floorsClimbed) {
            floors = am.floorsClimbed;
        }
        var recovery = null;
        if (am has :timeToRecovery) {
            recovery = am.timeToRecovery;
        }

        var xs = [p(132), _cx, p(322)];
        var iconY = p(METRIC_ICON_Y);
        var size = p(20);
        dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
        drawStairs(dc, xs[0], iconY, size);
        drawSteps(dc, xs[1], iconY, size);
        drawRecovery(dc, xs[2], iconY, size);

        metric(dc, xs[0], (floors != null) ? floors.toString() : "--", "ÉTAGES");
        metric(dc, xs[1], thousands(steps), "PAS");
        metric(dc, xs[2], (recovery != null) ? recovery.toString() + " h" : "--", "RÉCUP");

        // Step goal progress under the steps
        var bw = p(60);
        var bh = p(4);
        var bx = _cx - bw / 2;
        var by = p(STEP_BAR_Y);
        dc.setColor(TRACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(bx, by, bw, bh, bh / 2);
        var ratio = steps.toFloat() / goal;
        if (ratio > 1) {
            ratio = 1;
        }
        if (ratio > 0.02) {
            dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(bx, by, (bw * ratio).toNumber(), bh, bh / 2);
        }
    }

    private function metric(dc, x, value, label) {
        dc.setColor(TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, p(METRIC_VALUE_Y), _metricFont, value, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, p(METRIC_LABEL_Y), _labelFont, label, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawBattery(dc) {
        var battery = System.getSystemStats().battery;
        var color = 0x4FD18B;
        if (battery < 15) {
            color = 0xFF5A4F;
        } else if (battery < 30) {
            color = 0xF5A524;
        }
        var r = p(202);
        dc.setPenWidth(p(6));
        dc.setColor(TRACK, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(_cx, _cy, r, Graphics.ARC_COUNTER_CLOCKWISE, 242, 298);
        if (battery >= 2) {
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(_cx, _cy, r, Graphics.ARC_COUNTER_CLOCKWISE, 242, 242 + (56 * battery / 100).toNumber());
        }
        dc.setColor(SOFT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, p(BATTERY_TEXT_Y), _smallFont, battery.toNumber().toString() + " %", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // --- icons, drawn with primitives so they stay sharp at any size

    private function drawHeart(dc, x, y, s) {
        var r = s * 0.28;
        dc.fillCircle(x - s * 0.25, y - s * 0.12, r);
        dc.fillCircle(x + s * 0.25, y - s * 0.12, r);
        dc.fillPolygon([[x - s * 0.52, y - s * 0.02], [x + s * 0.52, y - s * 0.02], [x, y + s * 0.5]]);
    }

    // Three steps climbing to the right, as one filled silhouette.
    private function drawStairs(dc, x, y, s) {
        var h = s / 2;
        var t = s / 6;
        dc.fillPolygon([
            [x - h, y + h], [x + h, y + h], [x + h, y - h],
            [x + t, y - h], [x + t, y - t],
            [x - t, y - t], [x - t, y + t],
            [x - h, y + t]
        ]);
    }

    private function drawSteps(dc, x, y, s) {
        dc.fillEllipse(x - s * 0.22, y - s * 0.2, s * 0.15, s * 0.24);
        dc.fillCircle(x - s * 0.22, y + s * 0.18, s * 0.1);
        dc.fillEllipse(x + s * 0.22, y - s * 0.02, s * 0.15, s * 0.24);
        dc.fillCircle(x + s * 0.22, y + s * 0.36, s * 0.1);
    }

    private function drawRecovery(dc, x, y, s) {
        var r = s * 0.42;
        dc.setPenWidth(p(2.5));
        dc.drawArc(x, y, r, Graphics.ARC_CLOCKWISE, 110, 150);
        var tip = [x + r * Math.cos(Math.toRadians(110)), y - r * Math.sin(Math.toRadians(110))];
        dc.fillPolygon([[tip[0] - s * 0.16, tip[1] - s * 0.14], [tip[0] + s * 0.12, tip[1] - s * 0.02], [tip[0] - s * 0.1, tip[1] + s * 0.16]]);
        dc.drawLine(x, y, x, y - s * 0.22);
        dc.drawLine(x, y, x + s * 0.16, y + s * 0.1);
    }

    // --- data

    private function heartRate() {
        var info = Activity.getActivityInfo();
        if (info != null && info.currentHeartRate != null) {
            return info.currentHeartRate;
        }
        if (ActivityMonitor has :getHeartRateHistory) {
            var sample = ActivityMonitor.getHeartRateHistory(1, true).next();
            if (sample != null && sample.heartRate != ActivityMonitor.INVALID_HR_SAMPLE) {
                return sample.heartRate;
            }
        }
        return null;
    }

    // Fraction of the current course elapsed (0 at its start, 1 at its end), null without sun times.
    private function courseFraction(now) {
        if (_courseStart == null || _courseEnd == null) {
            return null;
        }
        var a = _courseStart.value();
        var b = _courseEnd.value();
        if (b <= a) {
            return null;
        }
        var f = (now.value() - a).toFloat() / (b - a);
        if (f < 0) {
            f = 0.0;
        } else if (f > 1) {
            f = 1.0;
        }
        return f;
    }

    // Day: sunrise -> sunset. Night before midnight: today's sunset -> tomorrow's sunrise.
    // Night after midnight: yesterday's sunset -> today's sunrise.
    private function updateCourse(now) {
        var t = now.value();
        if (_courseStart != null && _courseEnd != null && t >= _courseStart.value()
                && (_night ? t < _courseEnd.value() : t <= _courseEnd.value())) {
            return;
        }
        _courseStart = null;
        _courseEnd = null;
        _night = false;
        if (!(Toybox has :Weather) || !(Weather has :getSunrise)) {
            return;
        }
        var loc = location();
        if (loc == null) {
            return;
        }
        var rise = Weather.getSunrise(loc, now);
        var set = Weather.getSunset(loc, now);
        if (rise == null || set == null) {
            return;
        }
        var day = new Time.Duration(Gregorian.SECONDS_PER_DAY);
        var start = rise;
        var finish = set;
        var night = false;
        if (t < rise.value()) {
            start = Weather.getSunset(loc, now.subtract(day));
            finish = rise;
            night = true;
        } else if (t > set.value()) {
            start = set;
            finish = Weather.getSunrise(loc, now.add(day));
            night = true;
        }
        if (start != null && finish != null) {
            _courseStart = start;
            _courseEnd = finish;
            _night = night;
        }
    }

    // Last known position: activity GPS, then the weather station, then the saved one.
    private function location() {
        var loc = null;
        var info = Activity.getActivityInfo();
        if (info != null && info.currentLocation != null) {
            loc = info.currentLocation;
        }
        if (loc == null && (Toybox has :Weather)) {
            var cc = Weather.getCurrentConditions();
            if (cc != null && cc.observationLocationPosition != null) {
                loc = cc.observationLocationPosition;
            }
        }
        if (loc != null) {
            var deg = loc.toDegrees();
            Application.Storage.setValue("loc", [deg[0], deg[1]]);
            return loc;
        }
        var saved = Application.Storage.getValue("loc");
        if (saved instanceof Array && saved.size() == 2) {
            return new Position.Location({:latitude => saved[0], :longitude => saved[1], :format => :degrees});
        }
        return null;
    }

    // --- helpers

    private function accentColor() {
        var idx = Application.Properties.getValue("Accent");
        if (idx instanceof Number && idx >= 0 && idx < ACCENTS.size()) {
            return ACCENTS[idx];
        }
        return ACCENTS[0];
    }

    private function p(v) {
        return (v * _s).toNumber();
    }

    private function polar(deg, r) {
        var rad = Math.toRadians(deg);
        return [_cx + r * Math.cos(rad), _cy - r * Math.sin(rad)];
    }

    // Mixes a color with black, keeps `k` of it (0..1).
    private function blend(color, k) {
        var r = (((color >> 16) & 0xFF) * k).toNumber();
        var g = (((color >> 8) & 0xFF) * k).toNumber();
        var b = ((color & 0xFF) * k).toNumber();
        return (r << 16) | (g << 8) | b;
    }

    private function hhmm(moment) {
        if (moment == null) {
            return "--:--";
        }
        var i = Gregorian.info(moment, Time.FORMAT_SHORT);
        return i.hour.format("%02d") + ":" + i.min.format("%02d");
    }

    private function thousands(n) {
        var s = n.toString();
        if (n < 1000) {
            return s;
        }
        var cut = s.length() - 3;
        return s.substring(0, cut) + " " + s.substring(cut, s.length());
    }

    // Scalable font when the watch has one, built-in font otherwise.
    private function font(faces, size, fallback) {
        if (Graphics has :getVectorFont) {
            var f = Graphics.getVectorFont({:face => faces, :size => p(size)});
            if (f != null) {
                return f;
            }
        }
        return fallback;
    }
}
