const std = @import("std");
const c = @cImport({
    @cInclude("hidapi/hidapi.h");
});

// Opaque device handle from caller's POV
pub const HidDevice = *anyopaque;

pub const LedColor = struct {
    r: u8,
    g: u8,
    b: u8,
};

const PREFIX_PRO: u8 = 5;

pub fn sendAllColorPro(device: HidDevice, color: LedColor) !void {
    var report: [64]u8 = .{0} ** 64;

    const MODE_LIGHT_ANIMATION: u8 = 4; // MODE_LIGHT_ANIMATION
    const SECOND_PREFIX_ALL_COLOR: u8 = 2; // Pro "ALL_COLOR" secondPrefix

    report[0] = PREFIX_PRO;
    report[1] = MODE_LIGHT_ANIMATION;
    report[2] = SECOND_PREFIX_ALL_COLOR;

    report[3] = color.r;
    report[4] = color.g;
    report[5] = color.b;

    // Cast from *anyopaque -> ?*c.hid_device for this translation unit
    const c_dev: ?*c.hid_device = @ptrCast(device);

    const written = c.hid_write(c_dev, &report, report.len);
    if (written < 0) {
        std.log.err("AllColor hid_write failed", .{});
        return error.HidSendFailed;
    }

    std.log.info("AllColor write wrote {d} bytes", .{written});
}
const OUTPUT_CODE_INIT: u8 = 1;

// From OutputInterpreter.java
const CUSTOM_KNOB: u8 = 2;
const COLOR_STATIC: u8 = 1;
// const COLOR_GRADIENT: u8 = 2; // not used yet

const KNOB_COUNT: usize = 5; // Pro: 5 knobs

/// Init: send a single-byte command {1}, but as a 64-byte output report.
pub fn sendInit(device: HidDevice) !void {
    var report: [64]u8 = .{0} ** 64;
    report[0] = OUTPUT_CODE_INIT; // matches Java's OUTPUT_CODE_INIT = {1}

    const c_dev: *c.hid_device = @ptrCast(device);
    const written = c.hid_write(c_dev, &report, report.len);

    if (written < 0) {
        std.log.err("hid_write init failed", .{});
        return error.HidSendFailed;
    } else {
        std.log.info("Init write wrote {d} bytes", .{written});
    }
}

/// Build the Pro knob data like buildKnobData() for CUSTOM_KNOB,
/// with exactly 5 knob slots (7 bytes each).
fn buildProKnobPayload(
    brightness: u8,
    active_idx: u8,
    active_color: LedColor,
) [1 + 2 + 7 * KNOB_COUNT]u8 {
    const total_len = 1 + 2 + 7 * KNOB_COUNT;
    var payload: [total_len]u8 = .{0} ** total_len;

    // ByteWriter(brightness).append(PREFIX_PRO, CUSTOM_KNOB)
    payload[0] = brightness;
    payload[1] = PREFIX_PRO;
    payload[2] = CUSTOM_KNOB;

    var pos: usize = 3;

    inline for (0..KNOB_COUNT) |i| {
        if (i == active_idx) {
            // Mode = STATIC, then RGB; rest of the 7 bytes left as 0
            payload[pos + 0] = COLOR_STATIC;
            payload[pos + 1] = active_color.r;
            payload[pos + 2] = active_color.g;
            payload[pos + 3] = active_color.b;
            // pos+4..pos+6 stay 0
        } else {
            // Mode NONE -> all 0 bytes in this slot
        }
        pos += 7;
    }

    return payload;
}

/// Set LEDs so that only `knob_index` (0–4) is lit with `color` at `brightness`,
/// by sending a 64-byte output report.
pub fn setKnobLed(
    device: HidDevice,
    knob_index: u8,
    color: LedColor,
    brightness: u8,
) !void {
    if (knob_index >= KNOB_COUNT) return error.InvalidKnobIndex;

    const payload = buildProKnobPayload(brightness, knob_index, color);

    var report: [64]u8 = .{0} ** 64;
    // Copy payload to the start of the 64-byte report
    std.mem.copyForwards(u8, report[0..payload.len], payload[0..]);

    const c_dev: *c.hid_device = @ptrCast(device);
    const written = c.hid_write(c_dev, &report, report.len);

    if (written < 0) {
        std.log.err("hid_write LED failed", .{});
        return error.HidSendFailed;
    } else {
        std.log.info("LED write wrote {d} bytes", .{written});
    }
}

/// Build the Pro knob payload like Java's buildKnobData(),
/// with *all* knobs NONE except `active_idx`, which is STATIC with `active_color`.
fn buildProKnobStaticPayload(
    active_idx: u8,
    active_color: LedColor,
) [2 + 7 * KNOB_COUNT]u8 {
    const total_len = 2 + 7 * KNOB_COUNT;
    var payload: [total_len]u8 = .{0} ** total_len;

    // ByteWriter(...).append(PREFIX_PRO, CUSTOM_KNOB)
    payload[0] = PREFIX_PRO;
    payload[1] = CUSTOM_KNOB;

    var pos: usize = 2;

    inline for (0..KNOB_COUNT) |i| {
        if (i == active_idx) {
            // Mode STATIC
            payload[pos + 0] = COLOR_STATIC;
            payload[pos + 1] = active_color.r;
            payload[pos + 2] = active_color.g;
            payload[pos + 3] = active_color.b;
            // pos+4..pos+6 remain 0 (padding to 7 bytes)
        } else {
            // Mode NONE -> all 0s for this 7-byte block
            // (Java NONE branch: do nothing, then skipFromMark(7))
        }

        pos += 7;
    }

    return payload;
}

/// Set LEDs so that only `knob_index` (0–4) has a STATIC color,
/// and all other knob rings are off.
pub fn setKnobRingStatic(
    device: HidDevice,
    knob_index: u8,
    color: LedColor,
) !void {
    if (knob_index >= KNOB_COUNT) return error.InvalidKnobIndex;

    const payload = buildProKnobStaticPayload(knob_index, color);

    var report: [64]u8 = .{0} ** 64;
    std.mem.copyForwards(u8, report[0..payload.len], payload[0..]);

    const c_dev: *c.hid_device = @ptrCast(device);
    const written = c.hid_write(c_dev, &report, report.len);

    if (written < 0) {
        std.log.err("hid_write (CUSTOM_KNOB) failed", .{});
        return error.HidSendFailed;
    } else {
        std.log.info("CUSTOM_KNOB write wrote {d} bytes", .{written});
    }
}

