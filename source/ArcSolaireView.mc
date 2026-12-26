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

// "Spirale orange": paper-art sky and hills behind a black centre.
// Layout is designed on a 454 px grid and scaled to the real screen (416 px on the epix Pro).
class ArcSolaireView extends WatchUi.WatchFace {

    private const WHITE = 0xFFFFFF;
    private const CREAM = 0xF6EEDC;
    private const LABEL = 0xD6D0C4;
    private const AMBER = 0xFFB01F;
    private const ORANGE = 0xFF8A1C;
    private const GOLD = 0xF2D58C;
    private const ARC = 0xF3CB78;
    private const RED = 0xF0302A;
    private const DIVIDER = 0x55524D;

    // Sun arc: a wide circle centred below the screen centre, ends at ARC_FROM and ARC_TO degrees.
    private const SKY_LIFT = 24;
    private const ARC_CY = 278;
    private const ARC_R = 252;
    private const ARC_FROM = 125;
    private const ARC_TO = 55;

    // Vertical layout of the active face, on the 454 px grid.
    private const SUN_LABEL_Y = 84;
    private const DATE_Y = 102;
    private const TIME_Y = 166;
    private const METRIC_ICON_Y = 228;
    private const METRIC_VALUE_Y = 251;
    private const METRIC_LABEL_Y = 270;
    private const DIVIDER_TOP = 220;
    private const DIVIDER_BOTTOM = 277;
    private const COLUMN_DX = 130;
    private const HR_Y = 304;
    private const CURVE_TOP = 296;
    private const CURVE_BOTTOM = 344;
    private const CURVE_X0 = 26;
    private const CURVE_X1 = 402;
    private const CURVE_POINTS = 72;
    private const MARKER_BOTTOM = 358;
    private const DOTS_Y = 366;
    private const DOTS_X0 = 76;
    private const DOTS_X1 = 380;
    private const BATTERY_Y = 400;

    private const DAYS = ["DIMANCHE", "LUNDI", "MARDI", "MERCREDI", "JEUDI", "VENDREDI", "SAMEDI"];
    private const MONTHS = ["JANV", "FÉVR", "MARS", "AVR", "MAI", "JUIN", "JUIL", "AOÛT", "SEPT", "OCT", "NOV", "DÉC"];

    private var _s = 1.0;
    private var _cx = 227;
    private var _cy = 227;
    private var _sleeping = false;

    private var _timeFont;
    private var _timeThinFont;
    private var _dateFont;
    private var _sunFont;
    private var _metricFont;
    private var _labelFont;
    private var _hrFont;
    private var _unitFont;
    private var _batteryFont;
    private var _aodDateFont;

    // Only the background of the moment is loaded: two 416 px bitmaps would be wasteful.
    private var _bg = null;
    private var _bgNight = null;
    private var _sprite = null;
    private var _spriteNight = null;

    // Sun course: by day sunrise -> sunset, by night last sunset -> next sunrise.
    // Computed when the current course ends (at sunrise or sunset) and every half hour.
    private var _courseStart = null;
    private var _courseEnd = null;
    // When the course was computed: redone every half hour, to follow a trip.
    private var _courseAt = 0;
    private const COURSE_MAX_AGE = 1800;
    private const WEATHER_MAX_AGE = 10800;
    private var _night = false;

    // Heart rate since midnight, resampled to CURVE_POINTS values, at most once a minute.
    private var _hrPoints = null;
    private var _hrMin = 0;
    private var _hrMax = 0;
    private var _hrMinute = -1;

    // Steps walked in each hour of the day, kept in Storage, reset at midnight.
    private var _stepHours = null;
    private var _stepDay = -1;
    private var _stepSavedMinute = -1;

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
        _cx = dc.getWidth() / 2;
        _cy = dc.getHeight() / 2;
        _s = dc.getWidth() / 454.0;
        _timeFont = font(["BionicBold", "RobotoCondensedBold"], 176, Graphics.FONT_NUMBER_THAI_HOT);
        _timeThinFont = font(["RobotoCondensedRegular", "RobotoRegular"], 128, Graphics.FONT_NUMBER_THAI_HOT);
        _dateFont = font(["RobotoCondensedBold", "RobotoBold"], 30, Graphics.FONT_SMALL);
        _sunFont = font(["RobotoCondensedBold", "RobotoBold"], 22, Graphics.FONT_XTINY);
        _metricFont = font(["RobotoCondensedBold", "RobotoBold"], 37, Graphics.FONT_SMALL);
        _labelFont = font(["RobotoCondensedBold", "RobotoBold"], 16, Graphics.FONT_XTINY);
        _hrFont = font(["RobotoCondensedBold", "RobotoBold"], 50, Graphics.FONT_MEDIUM);
        _unitFont = font(["RobotoCondensedBold", "RobotoBold"], 30, Graphics.FONT_SMALL);
        _batteryFont = font(["RobotoCondensedBold", "RobotoBold"], 30, Graphics.FONT_SMALL);
        _aodDateFont = font(["RobotoCondensedRegular", "RobotoRegular"], 24, Graphics.FONT_XTINY);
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
        var am = ActivityMonitor.getInfo();
        var steps = (am.steps != null) ? am.steps : 0;
        updateStepHours(date, steps);

        if (_sleeping && System.getDeviceSettings().requiresBurnInProtection) {
            drawAlwaysOn(dc, now, date, clock);
            return;
        }

        var accent = _night ? GOLD : AMBER;
        drawBackground(dc);
        drawSun(dc, now);
        drawDate(dc, date, accent, 0, 0, _dateFont);
        drawTime(dc, clock, _timeFont, WHITE, p(TIME_Y), 0, 0);
        drawMetrics(dc, am, steps, accent);
        updateHrCurve(now, clock);
        drawHrCurve(dc);
        drawHeartRate(dc);
        drawStepDots(dc, clock);
        drawBattery(dc);
    }

    // Always-on mode on AMOLED: no background, few lit pixels, the face shifts a little every minute.
    private function drawAlwaysOn(dc, now, date, clock) {
        releaseBitmaps();
        var dx = ((clock.min % 5) - 2) * p(2);
        var dy = (((clock.min / 5) % 5) - 2) * p(2);

        dc.setPenWidth(1);
        dc.setColor(0x33373E, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(_cx + dx, p(ARC_CY) + dy, p(ARC_R), Graphics.ARC_CLOCKWISE, ARC_FROM, ARC_TO);
        var f = courseFraction(now);
        if (f != null) {
            var pt = arcPoint(f);
            dc.setPenWidth(p(2));
            if (_night) {
                dc.setColor(0xBFB7A0, Graphics.COLOR_TRANSPARENT);
                drawMoon(dc, pt[0] + dx, pt[1] + dy, p(10), false);
            } else {
                dc.setColor(0xC98A2A, Graphics.COLOR_TRANSPARENT);
                dc.drawCircle(pt[0] + dx, pt[1] + dy, p(9));
            }
        }

        drawDate(dc, date, 0x8B857A, dx, dy, _aodDateFont);
        drawTime(dc, clock, _timeThinFont, 0x9AA0A8, p(TIME_Y), dx, dy);
    }

    // Full-screen paper-art background, day or night version, loaded only when it changes.
    private function drawBackground(dc) {
        if (_bg == null || _bgNight != _night) {
            _bg = null;
            _bg = WatchUi.loadResource(_night ? Rez.Drawables.BackgroundNight : Rez.Drawables.BackgroundDay);
            _bgNight = _night;
        }
        // The sky is drawn a little higher than the hills, as on the renders, so the sun
        // labels and the date sit on black. The seam falls in the black centre.
        var x = _cx - _bg.getWidth() / 2;
        var y = _cy - _bg.getHeight() / 2;
        dc.setClip(0, 0, dc.getWidth(), _cy);
        dc.drawBitmap(x, y - p(SKY_LIFT), _bg);
        dc.setClip(0, _cy, dc.getWidth(), dc.getHeight() - _cy);
        dc.drawBitmap(x, y, _bg);
        dc.clearClip();
    }

    private function releaseBitmaps() {
        _bg = null;
        _sprite = null;
    }

    private function drawSun(dc, now) {
        var cy = p(ARC_CY);
        var r = p(ARC_R);
        dc.setPenWidth(p(3));
        dc.setColor(ARC, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(_cx, cy, r, Graphics.ARC_CLOCKWISE, ARC_FROM, ARC_TO);
        drawChevron(dc, ARC_FROM, 1);
        drawChevron(dc, ARC_TO, -1);

        // Day: the sun on the arc. Night: the crescent moon on the same arc.
        var f = courseFraction(now);
        if (f != null) {
            if (_sprite == null || _spriteNight != _night) {
                _sprite = null;
                _sprite = WatchUi.loadResource(_night ? Rez.Drawables.Moon : Rez.Drawables.Sun);
                _spriteNight = _night;
            }
            var pt = arcPoint(f);
            dc.drawBitmap(pt[0] - _sprite.getWidth() / 2, pt[1] - _sprite.getHeight() / 2, _sprite);
        }

        // Left label: start of the course (sunrise by day, sunset by night); right label: its end.
        var y = p(SUN_LABEL_Y);
        dc.setColor(CREAM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(p(78), y, _sunFont, hhmm(_courseStart), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(p(376), y, _sunFont, hhmm(_courseEnd), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Small open arrowhead at one end of the arc, pointing away from the apex.
    // dir is +1 at the left end (angles grow outwards), -1 at the right end.
    private function drawChevron(dc, deg, dir) {
        var rad = Math.toRadians(deg);
        var r = p(ARC_R);
        var tip = [_cx + r * Math.cos(rad), p(ARC_CY) - r * Math.sin(rad)];
        // Unit tangent pointing outwards along the arc, and its normal.
        var tx = -Math.sin(rad) * dir;
        var ty = -Math.cos(rad) * dir;
        var len = p(12);
        var wing = p(8);
        dc.setPenWidth(p(3));
        dc.drawLine(tip[0], tip[1], tip[0] - tx * len - ty * wing, tip[1] - ty * len + tx * wing);
        dc.drawLine(tip[0], tip[1], tip[0] - tx * len + ty * wing, tip[1] - ty * len - tx * wing);
    }

    // Point of the arc at fraction f of the course (0: left end, 1: right end).
    private function arcPoint(f) {
        var rad = Math.toRadians(ARC_FROM - (ARC_FROM - ARC_TO) * f);
        var r = p(ARC_R);
        return [_cx + r * Math.cos(rad), p(ARC_CY) - r * Math.sin(rad)];
    }

    // Crescent moon of radius r: the disc minus a same-size disc shifted up and to the right.
    // Built as one polygon, so whatever is behind it stays visible.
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

    // Weekday in the accent colour, then day and month in white.
    private function drawDate(dc, date, accent, dx, dy, dateFont) {
        var weekday = DAYS[date.day_of_week - 1];
        var dayMonth = date.day.format("%d") + " " + MONTHS[date.month - 1];
        var gap = p(9);
        var w1 = dc.getTextWidthInPixels(weekday, dateFont);
        var w2 = dc.getTextWidthInPixels(dayMonth, dateFont);
        var x = _cx - (w1 + gap + w2) / 2 + dx;
        var y = p(DATE_Y) + dy;
        dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, dateFont, weekday, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(_sleeping ? accent : WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + w1 + gap, y, dateFont, dayMonth, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawTime(dc, clock, timeFont, color, y, dx, dy) {
        var text = clock.hour.format("%02d") + ":" + clock.min.format("%02d");
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx + dx, y + dy, timeFont, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Three equal columns, centred, split by thin grey lines: floors, steps, recovery.
    private function drawMetrics(dc, am, steps, accent) {
        var floors = null;
        if (am has :floorsClimbed) {
            floors = am.floorsClimbed;
        }
        var recovery = null;
        if (am has :timeToRecovery) {
            recovery = am.timeToRecovery;
        }

        var xs = [_cx - p(COLUMN_DX), _cx, _cx + p(COLUMN_DX)];
        dc.setPenWidth(1);
        dc.setColor(DIVIDER, Graphics.COLOR_TRANSPARENT);
        for (var i = -1; i <= 1; i += 2) {
            var x = _cx + i * p(COLUMN_DX) / 2;
            dc.drawLine(x, p(DIVIDER_TOP), x, p(DIVIDER_BOTTOM));
        }

        var iconY = p(METRIC_ICON_Y);
        var size = p(20);
        dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
        drawStairs(dc, xs[0], iconY, size);
        drawSteps(dc, xs[1], iconY, size);
        drawRecovery(dc, xs[2], iconY, size);

        metric(dc, xs[0], (floors != null) ? floors.toString() : "--", "ÉTAGES");
        metric(dc, xs[1], thousands(steps), "PAS");
        metric(dc, xs[2], (recovery != null) ? recovery.toString() + " h" : "--", "RÉCUP");
    }

    private function metric(dc, x, value, label) {
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, p(METRIC_VALUE_Y), _metricFont, value, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(LABEL, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, p(METRIC_LABEL_Y), _labelFont, label, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Heart (red by day, pale gold at night), value and unit, centred.
    private function drawHeartRate(dc) {
        var hr = heartRate();
        var value = (hr != null) ? hr.toString() : "--";
        var unit = "bpm";
        var size = p(36);
        var gap = p(10);
        var unitGap = p(6);
        var wv = dc.getTextWidthInPixels(value, _hrFont);
        var wu = dc.getTextWidthInPixels(unit, _unitFont);
        var x = _cx - (size + gap + wv + unitGap + wu) / 2;
        var y = p(HR_Y);
        dc.setColor(_night ? GOLD : RED, Graphics.COLOR_TRANSPARENT);
        drawHeart(dc, x + size / 2, y, size);
        x += size + gap;
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _hrFont, value, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        x += wv + unitGap;
        dc.drawText(x, y + p(3), _unitFont, unit, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Heart rate since midnight as a glowing thread, ending on a marker at the current time.
    private function drawHrCurve(dc) {
        var x0 = p(CURVE_X0);
        var x1 = p(CURVE_X1);
        var top = p(CURVE_TOP);
        var bottom = p(CURVE_BOTTOM);
        var color = _night ? GOLD : AMBER;
        var lastY = bottom;
        if (_hrPoints != null) {
            var n = _hrPoints.size();
            var span = (_hrMax - _hrMin).toFloat();
            var pts = new [n];
            for (var i = 0; i < n; i++) {
                var x = x0 + (x1 - x0) * i / (n - 1);
                var y = bottom - (bottom - top) * (_hrPoints[i] - _hrMin) / span;
                pts[i] = [x, y];
            }
            // Wide dim stroke first for the glow, then the thread itself.
            var passes = [[p(7), blend(color, 0.22)], [p(4), blend(color, 0.5)], [p(2), color]];
            for (var k = 0; k < passes.size(); k++) {
                dc.setPenWidth(passes[k][0]);
                dc.setColor(passes[k][1], Graphics.COLOR_TRANSPARENT);
                for (var i = 1; i < n; i++) {
                    dc.drawLine(pts[i - 1][0], pts[i - 1][1], pts[i][0], pts[i][1]);
                }
            }
            lastY = pts[n - 1][1];
        }
        dc.setPenWidth(p(2));
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x1, lastY, x1, p(MARKER_BOTTOM));
        dc.fillCircle(x1, lastY, p(5));
    }

    // One dot per hour of the day: brighter when the hour had more steps, dim for hours to come.
    private function drawStepDots(dc, clock) {
        var x0 = p(DOTS_X0);
        var x1 = p(DOTS_X1);
        var y = p(DOTS_Y);
        var r = p(2.6);
        for (var h = 0; h < 24; h++) {
            var color = 0x262626;
            if (h <= clock.hour) {
                var n = (_stepHours != null) ? _stepHours[h] : 0;
                if (n >= 1000) {
                    color = WHITE;
                } else if (n >= 300) {
                    color = 0xB8B4AC;
                } else if (n > 0) {
                    color = 0x7A7772;
                } else {
                    color = 0x4A4845;
                }
            }
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x0 + (x1 - x0) * h / 23, y, r);
        }
    }

    // Battery on the hills: cream outline filled with orange (pale gold at night), and the percentage.
    private function drawBattery(dc) {
        var battery = System.getSystemStats().battery;
        var text = battery.toNumber().toString() + " %";
        var bw = p(42);
        var bh = p(20);
        var tip = p(4);
        var gap = p(9);
        var wt = dc.getTextWidthInPixels(text, _batteryFont);
        var x = _cx - (bw + tip + gap + wt) / 2;
        var y = p(BATTERY_Y);
        dc.setColor(CREAM, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(p(2.5));
        dc.drawRoundedRectangle(x, y - bh / 2, bw, bh, p(4));
        dc.fillRoundedRectangle(x + bw, y - bh / 4, tip, bh / 2, p(1.5));
        var inner = bw - p(7);
        var fill = (inner * battery / 100).toNumber();
        if (fill > 0) {
            dc.setColor(battery < 15 ? RED : (_night ? GOLD : ORANGE), Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x + p(3.5), y - bh / 2 + p(3.5), fill, bh - p(7), p(2));
        }
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + bw + tip + gap, y, _batteryFont, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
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

    // Clock face with an arrow running around it.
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

    // Averages the heart rate history since midnight into CURVE_POINTS buckets, once a minute.
    // Empty buckets take the previous value, leading ones the first known value.
    private function updateHrCurve(now, clock) {
        var minute = clock.hour * 60 + clock.min;
        if (minute == _hrMinute) {
            return;
        }
        _hrMinute = minute;
        _hrPoints = null;
        if (!(ActivityMonitor has :getHeartRateHistory)) {
            return;
        }
        var start = Time.today().value();
        var span = now.value() - start;
        if (span < 600) {
            return;
        }
        var n = CURVE_POINTS;
        var sums = new [n];
        var counts = new [n];
        for (var i = 0; i < n; i++) {
            sums[i] = 0;
            counts[i] = 0;
        }
        var it = ActivityMonitor.getHeartRateHistory(new Time.Duration(span), false);
        var sample = it.next();
        while (sample != null) {
            if (sample.heartRate != ActivityMonitor.INVALID_HR_SAMPLE && sample.when != null) {
                var i = ((sample.when.value() - start).toLong() * n / span).toNumber();
                if (i >= 0 && i < n) {
                    sums[i] += sample.heartRate;
                    counts[i] += 1;
                }
            }
            sample = it.next();
        }

        var values = new [n];
        var last = null;
        var lo = 999;
        var hi = 0;
        for (var i = 0; i < n; i++) {
            if (counts[i] > 0) {
                last = sums[i].toFloat() / counts[i];
            }
            values[i] = last;
            if (last != null) {
                lo = (last < lo) ? last : lo;
                hi = (last > hi) ? last : hi;
            }
        }
        if (last == null) {
            return;
        }
        var first = null;
        for (var i = 0; i < n && first == null; i++) {
            first = values[i];
        }
        for (var i = 0; i < n && values[i] == null; i++) {
            values[i] = first;
        }
        // Keep at least 30 bpm of range so a quiet day does not look like a storm.
        if (hi - lo < 30) {
            var mid = (hi + lo) / 2;
            lo = mid - 15;
            hi = mid + 15;
        }
        _hrPoints = values;
        _hrMin = lo;
        _hrMax = hi;
    }

    // Steps of the current hour = today's total minus the hours before it.
    // Saved at most once a minute, as one entry per hour, for today only.
    private function updateStepHours(date, steps) {
        var day = date.year * 10000 + date.month * 100 + date.day;
        if (_stepHours == null) {
            var saved = Application.Storage.getValue("stepHours");
            if (saved instanceof Array && saved.size() == 25 && saved[0] == day) {
                _stepHours = saved.slice(1, 25);
                _stepDay = day;
            }
        }
        if (_stepHours == null || _stepDay != day) {
            _stepHours = new [24];
            for (var h = 0; h < 24; h++) {
                _stepHours[h] = 0;
            }
            _stepDay = day;
        }
        var before = 0;
        for (var h = 0; h < date.hour; h++) {
            before += _stepHours[h];
        }
        var current = steps - before;
        if (current < 0) {
            current = 0;
        }
        if (current != _stepHours[date.hour] && date.min != _stepSavedMinute) {
            _stepHours[date.hour] = current;
            _stepSavedMinute = date.min;
            Application.Storage.setValue("stepHours", [day].addAll(_stepHours));
        }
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
        if (_courseStart != null && _courseEnd != null && t - _courseAt < COURSE_MAX_AGE
                && t >= _courseStart.value()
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
            _courseAt = t;
            _night = night;
        }
    }

    // Best known position. A fresh weather report follows the phone, so it wins. Otherwise the
    // activity GPS, which carries no date, only counts when it moved since we last saw it.
    // Then the saved position, and as a last resort whatever is available.
    private function location() {
        var gps = null;
        var info = Activity.getActivityInfo();
        if (info != null && info.currentLocation != null) {
            gps = info.currentLocation;
        }
        var station = null;
        var fresh = false;
        if (Toybox has :Weather) {
            var cc = Weather.getCurrentConditions();
            if (cc != null && cc.observationLocationPosition != null) {
                station = cc.observationLocationPosition;
                fresh = cc.observationTime != null
                        && Time.now().value() - cc.observationTime.value() < WEATHER_MAX_AGE;
            }
        }
        var gpsMoved = gps != null && !samePlace(gps, Application.Storage.getValue("gps"));
        if (gpsMoved) {
            savePlace("gps", gps);
        }
        var loc = null;
        if (fresh) {
            loc = station;
        } else if (gpsMoved) {
            loc = gps;
        } else {
            var saved = Application.Storage.getValue("loc");
            if (saved instanceof Array && saved.size() == 2) {
                return new Position.Location({:latitude => saved[0], :longitude => saved[1], :format => :degrees});
            }
            loc = station != null ? station : gps;
        }
        if (loc != null) {
            savePlace("loc", loc);
        }
        return loc;
    }

    private function savePlace(key, loc) {
        var deg = loc.toDegrees();
        Application.Storage.setValue(key, [deg[0], deg[1]]);
    }

    // Within about 100 m of a place kept by savePlace().
    private function samePlace(loc, saved) {
        if (!(saved instanceof Array) || saved.size() != 2) {
            return false;
        }
        var deg = loc.toDegrees();
        return (deg[0] - saved[0]).abs() < 0.001 && (deg[1] - saved[1]).abs() < 0.001;
    }

    // --- helpers

    private function p(v) {
        return (v * _s).toNumber();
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
