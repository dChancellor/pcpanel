const std = @import("std");
const config = @import("../config/config.zig");
const hid = @import("hid_bindings.zig");
const pro = @import("../protocols/pro.zig");

const c = hid.c;

pub const PanelModel = enum { pro, mini };
var VENDOR_ID: u16 = undefined;
var PRODUCT_ID: u16 = undefined;
pub var PANEL_MODEL: PanelModel = undefined;

pub fn initialize_hidapi() !void {
    std.log.info("Initializing hidapi", .{});
    const result = c.hid_init();
    if (result != 0) {
        std.log.debug("hid_init failed with code {d}\n", .{result});
        return;
    }
    std.log.info("Hidapi initialized", .{});
}

pub fn open_device() !?*c.hid_device {
    // TODO instead of basing this off a config, read it in from the device itself and set the model
    switch (config.PANEL_MODEL) {
        .pro => {
            VENDOR_ID = pro.VENDOR_ID;
            PRODUCT_ID = pro.PRODUCT_ID;
            PANEL_MODEL = PanelModel.pro;
        },
        .mini => {
            // TODO/mini - if I ever get a mini, fill this out
        },
    }
    const device = c.hid_open(VENDOR_ID, PRODUCT_ID, null);
    if (device == null) {
        std.log.err(
            "Could not open device (VID=0x{x}, PID=0x{x})\n",
            .{ VENDOR_ID, PRODUCT_ID },
        );
        return error.OpenFailed;
    }

    std.log.info("Succesfully opened the PCPanel device", .{});
    return device.?;
}
