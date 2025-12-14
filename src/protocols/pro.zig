const hid = @import("../setup/hid_bindings.zig");
const led = @import("../output/led.zig");
const protocol = @import("./protocol.zig");

pub const VENDOR_ID = 0x0483;
pub const PRODUCT_ID = 0xA3C5;

const KNOB_COUNT = 5;

pub const PREFIX_PRO: u8 = 5;

pub const KNOB_INPUTS: u8 = 2;
pub const ALL_INPUTS: u8 = 4;

pub const MODE_COLOR_GRADIENT: u8 = 2;

pub fn getColorAllReport(color: led.LedColor) led.LedError!protocol.Instructions {
    var report = protocol.zeroReport64();

    report[0] = PREFIX_PRO;
    report[1] = ALL_INPUTS;
    report[2] = MODE_COLOR_GRADIENT;

    report[3] = color.r;
    report[4] = color.g;
    report[5] = color.b;

    return protocol.Instructions{ .report = report, .context = "all_color_pro" };
}

pub fn getColorOneReport(buttonIndex: u8, color: led.LedColor) led.LedError!protocol.Instructions {
    var report = protocol.zeroReport64();

    report[0] = PREFIX_PRO;
    report[1] = KNOB_INPUTS;

    var pos: usize = 2;

    inline for (0..KNOB_COUNT) |i| {
        const knob_idx: u8 = @intCast(i);

        if (knob_idx == buttonIndex) {
            report[pos + 0] = MODE_COLOR_GRADIENT;
            report[pos + 1] = color.r;
            report[pos + 2] = color.g;
            report[pos + 3] = color.b;
            report[pos + 4] = 1;
            report[pos + 5] = 1;
            report[pos + 6] = 100;
        }
        // Advances to next knob byte block
        pos += 7;
    }

    return protocol.Instructions{ .report = report, .context = "color_one_pro" };
}

pub fn getColorIsolateOneReport(buttonIndex: u8, color: led.LedColor, rest: led.LedColor) led.LedError!protocol.Instructions {
    var report = protocol.zeroReport64();

    report[0] = PREFIX_PRO;
    report[1] = KNOB_INPUTS;

    var pos: usize = 2;

    inline for (0..KNOB_COUNT) |i| {
        const knob_idx: u8 = @intCast(i);

        if (knob_idx == buttonIndex) {
            report[pos + 0] = MODE_COLOR_GRADIENT;
            report[pos + 1] = 0;
            report[pos + 2] = 0;
            report[pos + 3] = 0;
            report[pos + 4] = color.r;
            report[pos + 5] = color.g;
            report[pos + 6] = color.b;
        } else {
            report[pos + 0] = MODE_COLOR_GRADIENT;
            report[pos + 1] = 0;
            report[pos + 2] = 0;
            report[pos + 3] = 0;
            report[pos + 4] = rest.r;
            report[pos + 5] = rest.g;
            report[pos + 6] = rest.b;
        }
        // Advances to next knob byte block
        pos += 7;
    }

    return protocol.Instructions{ .report = report, .context = "color_isolate_one_pro" };
}
