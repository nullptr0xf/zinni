//! Version-independent state for two synthetic commissions.
//! This module intentionally does not register client messages or alter player saves.
const std = @import("std");

pub const Id = enum(u8) { introduction = 1, follow_up = 2 };
pub const Status = enum { locked, available, active, finished };
pub const Change = enum { applied, unchanged };

const Phase = enum(u8) {
    introduction_available,
    introduction_active,
    introduction_finished,
    follow_up_active,
    follow_up_finished,
};

phase: Phase = .introduction_available,

const Story = @This();
pub const Record = [5]u8;

pub fn status(self: Story, id: Id) Status {
    return switch (id) {
        .introduction => switch (self.phase) {
            .introduction_available => .available,
            .introduction_active => .active,
            else => .finished,
        },
        .follow_up => switch (self.phase) {
            .introduction_available, .introduction_active => .locked,
            .introduction_finished => .available,
            .follow_up_active => .active,
            .follow_up_finished => .finished,
        },
    };
}

pub fn accept(self: *Story, id: Id) error{Locked}!Change {
    switch (self.status(id)) {
        .locked => return error.Locked,
        .active, .finished => return .unchanged,
        .available => self.phase = switch (id) {
            .introduction => .introduction_active,
            .follow_up => .follow_up_active,
        },
    }
    return .applied;
}

// Only the authoritative event handler should call this, after validating the objective.
pub fn complete(self: *Story, id: Id) error{NotActive}!Change {
    switch (self.status(id)) {
        .finished => return .unchanged,
        .available, .locked => return error.NotActive,
        .active => self.phase = switch (id) {
            .introduction => .introduction_finished,
            .follow_up => .follow_up_finished,
        },
    }
    return .applied;
}

// Keep this record separate from the existing player binary save layout.
pub fn encode(self: Story) Record {
    return .{ 'Z', 'Q', 'P', 1, @backingInt(self.phase) };
}

pub fn decode(bytes: []const u8) error{ InvalidRecord, UnsupportedVersion }!Story {
    if (bytes.len != 5 or !std.mem.eql(u8, bytes[0..3], "ZQP"))
        return error.InvalidRecord;
    if (bytes[3] != 1) return error.UnsupportedVersion;
    const phase: Phase = switch (bytes[4]) {
        0 => .introduction_available,
        1 => .introduction_active,
        2 => .introduction_finished,
        3 => .follow_up_active,
        4 => .follow_up_finished,
        else => return error.InvalidRecord,
    };
    return .{ .phase = phase };
}

test "second quest stays locked before first completion" {
    var s: Story = .{};
    try std.testing.expectEqual(Status.available, s.status(.introduction));
    try std.testing.expectError(error.Locked, s.accept(.follow_up));
    try std.testing.expectError(error.NotActive, s.complete(.follow_up));
    try std.testing.expectError(error.NotActive, s.complete(.introduction));
    try std.testing.expectEqual(Change.applied, try s.accept(.introduction));
    try std.testing.expectError(error.Locked, s.accept(.follow_up));
}

test "completion unlocks the next quest once, and can be resumed from a record" {
    var s: Story = .{};
    _ = try s.accept(.introduction);
    try std.testing.expectEqual(Change.applied, try s.complete(.introduction));
    const saved = s.encode();
    var restored = try Story.decode(&saved);
    try std.testing.expectEqual(Status.available, restored.status(.follow_up));
    try std.testing.expectEqual(Change.unchanged, try restored.complete(.introduction));
    try std.testing.expectEqual(saved, restored.encode());
    try std.testing.expectEqual(Change.applied, try restored.accept(.follow_up));
    try std.testing.expectEqual(Change.unchanged, try restored.accept(.follow_up));
    try std.testing.expectEqual(Change.applied, try restored.complete(.follow_up));
    try std.testing.expectEqual(Change.unchanged, try restored.complete(.follow_up));
}

test "bad or future records never silently reset progress" {
    try std.testing.expectError(error.InvalidRecord, Story.decode("ZQP"));
    try std.testing.expectError(error.InvalidRecord, Story.decode("bad\x01\x02"));
    try std.testing.expectError(error.InvalidRecord, Story.decode("ZQP\x01\x05"));
    try std.testing.expectError(error.UnsupportedVersion, Story.decode("ZQP\x02\x00"));
}
