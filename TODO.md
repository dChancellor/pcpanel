1) When user changes the default output or volume from the OS, it should listen to changes and adapt the pc panel
2) Normalize a single HidDevice across the project
3) Protect against nullability of the HidDevice (should this be protected against early in main, or should we keep optional everywhere just in case the device is unplugged after program is running?)
