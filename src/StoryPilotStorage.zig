const std = @import("std");
const Io = std.Io;
const Story = @import("StoryPilot.zig");

pub fn read(io: Io, dir: Io.Dir, name: []const u8) !Story {
    var buf: [@sizeOf(Story.Record) + 1]u8 = undefined;
    const data = dir.readFile(io, name, &buf) catch |err| switch (err) {
        error.FileNotFound => return .{},
        else => return err,
    };
    return Story.decode(data);
}

pub fn write(io: Io, dir: Io.Dir, name: []const u8, state: Story) !void {
    var file = try dir.createFileAtomic(io, name, .{ .replace = true });
    defer file.deinit(io);
    const bytes = state.encode();
    try file.file.writeStreamingAll(io, &bytes);
    try file.file.sync(io);
    try file.replace(io);
}

test "sidecar survives fresh opens without touching the player save" {
    const io = std.testing.io;
    var dir = std.testing.tmpDir(.{});
    defer dir.cleanup();
    try dir.dir.writeFile(io, .{ .sub_path = "1.bin", .data = "existing save" });

    var story = try read(io, dir.dir, "1.story");
    _ = try story.accept(.introduction);
    try write(io, dir.dir, "1.story", story);
    story = try read(io, dir.dir, "1.story");
    _ = try story.complete(.introduction);
    try write(io, dir.dir, "1.story", story);
    try std.testing.expectEqual(Story.Status.available, (try read(io, dir.dir, "1.story")).status(.follow_up));

    var buffer: [20]u8 = undefined;
    try std.testing.expectEqualStrings("existing save", try dir.dir.readFile(io, "1.bin", &buffer));
    try dir.dir.writeFile(io, .{ .sub_path = "1.story", .data = "ZQP\x01\x00x" });
    try std.testing.expectError(error.InvalidRecord, read(io, dir.dir, "1.story"));
}
