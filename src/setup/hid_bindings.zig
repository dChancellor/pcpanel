pub const c = @cImport({
    @cInclude("hidapi/hidapi.h");
});

pub const HidDevicePtr = ?*c.hid_device;
