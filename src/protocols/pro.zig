const std = @import("std");
const hid = @import("../setup/hid_bindings.zig");
const led = @import("../output/led.zig");
const protocol = @import("./protocol.zig");

pub const VENDOR_ID = 0x0483;
pub const PRODUCT_ID = 0xA3C5;
const KNOB_COUNT = 5;
const SLIDER_COUNT = 4;

const KnobIndex = enum(u8) {
    knob0 = 0,
    knob1 = 1,
    knob2 = 2,
    knob3 = 3,
    knob4 = 4,
};
const SliderIndex = enum(u8) {
    slider0 = 0,
    slider1 = 1,
    slider2 = 2,
    slider3 = 3,
};

const InputMode = enum(u8) {
    sliderInput = 0,
    sliderLabel = 1,
    knobInputs = 2,
    pcPanelLogo = 3,
    allInputs = 4,
};

const SingleInputAnimation = enum(u8) {
    staticColor = 1,
    fullColorShift = 2,
    incrementalShift = 3,
};

const AllInputAnimation = enum(u8) {
    rainbow = 1,
    static = 2,
    waterfall = 3,
    breathe = 4,
};

const ColorReport = struct { mode: SingleInputAnimation, startColor: led.LedColor, endColor: led.LedColor };

const NO_COLOR = led.LedColor{ .r = 0, .b = 0, .g = 0 };

const AnimationReport = struct {
    mode: AllInputAnimation,
    hue: []u8,
    saturation: []u8,
    brightness: []u6,
    speed: []u8,
    direction: u1 = 0,
    bounce: u1 = 0,
};

// REPORT VALUES

// Device Value: report[0]
pub const DEVICE_PRO: u8 = 5;

// Which Inputs: report[1]
pub const ALL_INPUTS: u8 = 4;
pub const PC_PANEL_LOGO: u8 = 3;
pub const KNOB_INPUTS: u8 = 2;
pub const SLIDER_LABEL: u8 = 1;
pub const SLIDER_INPUT: u8 = 0;

// Color Mode For Single Inputs: report[2 + 7n]
pub const MODE_SINGLE_COLOR_STATIC: u8 = 1;
pub const MODE_SINGLE_COLOR_FULL_SHIFT: u8 = 2;
// This is just for slider inputs
pub const MODE_SINGLE_COLOR_INCREMENT_SHIFT: u8 = 3;

// Color Mode for All Inputs: report [2]
pub const MODE_FULL_RAINBOW_FALL: u8 = 1;
pub const MODE_FULL_STATIC: u8 = 2;
pub const MODE_FULL_WATERFALL: u8 = 3;
pub const MODE_FULL_BREATHE: u8 = 4;

pub fn getColorAllReport(color: led.LedColor) led.LedError!protocol.Instructions {
    var report = protocol.zeroReport64();

    report[0] = DEVICE_PRO;
    report[1] = ALL_INPUTS;
    report[2] = MODE_SINGLE_COLOR_FULL_SHIFT;

    report[3] = color.r;
    report[4] = color.g;
    report[5] = color.b;

    return protocol.Instructions{ .report = report, .context = "all_color_pro" };
}

pub fn getColorOneReport(buttonIndex: u8, color: led.LedColor) led.LedError!protocol.Instructions {
    var report = protocol.zeroReport64();

    report[0] = DEVICE_PRO;
    report[1] = KNOB_INPUTS;

    var pos: usize = 2;

    inline for (0..KNOB_COUNT) |i| {
        const knob_idx: u8 = @intCast(i);

        if (knob_idx == buttonIndex) {
            const gradientPacket = generateGradientPacket(.{ .mode = SingleInputAnimation.fullColorShift, .startColor = color, .endColor = led.LedColor{ .r = 255, .b = 0, .g = 255 } });
            // report[pos + 0] = MODE_SINGLE_COLOR_FULL_SHIFT;
            // report[pos + 1] = color.r;
            // report[pos + 2] = color.g;
            // report[pos + 3] = color.b;
            // report[pos + 4] = 1;
            // report[pos + 5] = 1;
            // report[pos + 6] = 100;
            std.mem.copyForwards(u8, report[pos .. pos + 7], gradientPacket[0..]);
        }
        // Advances to next knob byte block
        pos += 7;
    }

    return protocol.Instructions{ .report = report, .context = "color_one_pro" };
}

pub fn getColorIsolateOneReport(buttonIndex: u8, color: led.LedColor, rest: led.LedColor) led.LedError!protocol.Instructions {
    var report = protocol.zeroReport64();

    report[0] = DEVICE_PRO;
    report[1] = KNOB_INPUTS;

    var pos: usize = 2;

    inline for (0..KNOB_COUNT) |i| {
        const knob_idx: u8 = @intCast(i);

        if (knob_idx == buttonIndex) {
            report[pos + 0] = MODE_SINGLE_COLOR_FULL_SHIFT;
            report[pos + 1] = 0;
            report[pos + 2] = 0;
            report[pos + 3] = 0;
            report[pos + 4] = color.r;
            report[pos + 5] = color.g;
            report[pos + 6] = color.b;
        } else {
            report[pos + 0] = MODE_SINGLE_COLOR_FULL_SHIFT;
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

pub fn generateGradientPacket(colorInstructions: ColorReport) [7]u8 {
    return .{ @intFromEnum(colorInstructions.mode), colorInstructions.startColor, colorInstructions.endColor };
}

pub fn testReport() led.LedError!protocol.Instructions {
    var report = protocol.zeroReport64();

    report[0] = DEVICE_PRO;
    report[1] = ALL_INPUTS;
    report[2] = MODE_FULL_RAINBOW_FALL;
    // const colorPacket = generateGradientPacket(.{ .mode = SingleInputAnimation.fullColorShift, .startColor = led.LedColor{ .r = 128, .b = 128, .g = 0 }, .endColor = led.LedColor{ .r = 128, .b = 128, .g = 128 } });

    // std.mem.copyForwards(u8, report[2 .. 2 + 7], colorPacket[0..]);

    // ANIMATION VALUES PLEASE DON'T DELETE
    report[3] = 255; // 0-255 - Hue
    report[4] = 150; // 0-255 - Saturation
    report[5] = 50; // 0-50 - Brightness
    report[6] = 150; // 0-255 Animation Speed
    report[7] = 0; // 0/1 Normal/Reverse
    report[8] = 0; // 0/1 No bounce/Bounce
    //
    return protocol.Instructions{ .report = report, .context = "testing_report_values" };
}
