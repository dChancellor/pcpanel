const std = @import("std");
const hid = @import("../setup/hid_bindings.zig");
const c = hid.c;

// Length of report
pub const REPORT_LEN: usize = 64;

pub const Instructions = struct { report: [REPORT_LEN]u8, context: []const u8 };

pub const OUTPUT_CODE_INIT: u8 = 1;

pub fn sendInit(device: hid.HidDevice) !void {
    var report = zeroReport64();
    report[0] = OUTPUT_CODE_INIT;
    try writeReport64(device, &report, "init");
}

pub fn writeReport64(device: hid.HidDevicePtr, report: *const [64]u8, context: []const u8) !void {
    const c_dev: *c.hid_device = @ptrCast(device);
    const written = c.hid_write(c_dev, report, 64);

    if (written < 0) {
        std.log.err("hid_write failed ({s})", .{context});
        return error.HidSendFailed;
    }

    if (std.debug.runtime_safety) {
        std.log.info("hid_write ok ({s}): {d} bytes", .{ context, written });
    }
}

pub fn zeroReport64() [64]u8 {
    return .{0} ** 64;
}
