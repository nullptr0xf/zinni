const Story = @import("StoryPilot.zig");

test {
    @import("std").testing.refAllDecls(@This());
}

player_uid: u32,
quest_type: u32,
available_state: u8,
active_state: u8,
introduction: Quest,
follow_up: Quest,

const Config = @This();

pub const Trigger = struct {
    section_id: u32,
    npc_tag_id: i32,
    interact_id: i32,
    tip_id: u32 = 0,

    pub fn matches(self: Trigger, section: u32, npc: i32, interaction: i32) bool {
        return section == self.section_id and npc == self.npc_tag_id and interaction == self.interact_id;
    }

    fn valid(self: Trigger) bool {
        return self.section_id != 0 and self.npc_tag_id > 0 and self.interact_id > 0;
    }
};

pub const Quest = struct {
    quest_id: u32,
    accept: Trigger,
    finish: Trigger,
};

pub const Match = struct {
    id: Story.Id,
    trigger: Trigger,
    kind: enum { accept, finish },

    pub fn apply(self: Match, story: *Story) bool {
        const change = switch (self.kind) {
            .accept => story.accept(self.id) catch return false,
            .finish => story.complete(self.id) catch return false,
        };
        return change == .applied;
    }
};

pub fn valid(self: Config) bool {
    if (self.player_uid == 0 or self.quest_type == 0 or
        self.available_state < 1 or self.available_state > 4 or
        self.active_state < 1 or self.active_state > 4 or self.available_state == self.active_state or
        self.introduction.quest_id == 0 or self.follow_up.quest_id == 0 or
        self.introduction.quest_id == self.follow_up.quest_id) return false;

    const triggers = [_]Trigger{ self.introduction.accept, self.introduction.finish, self.follow_up.accept, self.follow_up.finish };
    for (triggers, 0..) |trigger, i| {
        if (!trigger.valid()) return false;
        for (triggers[0..i]) |previous| {
            if (previous.matches(trigger.section_id, trigger.npc_tag_id, trigger.interact_id)) return false;
        }
    }
    return true;
}

pub fn match(self: Config, section: u32, npc: i32, interaction: i32) ?Match {
    inline for (.{ Story.Id.introduction, Story.Id.follow_up }) |id| {
        const entry = self.quest(id);
        if (entry.accept.matches(section, npc, interaction))
            return .{ .id = id, .trigger = entry.accept, .kind = .accept };
        if (entry.finish.matches(section, npc, interaction))
            return .{ .id = id, .trigger = entry.finish, .kind = .finish };
    }
    return null;
}

pub fn quest(self: Config, id: Story.Id) Quest {
    return switch (id) {
        .introduction => self.introduction,
        .follow_up => self.follow_up,
    };
}

test "scoped objective routing rejects skip and repeat" {
    const t = struct {
        fn at(interact: i32) Trigger {
            return .{ .section_id = 1, .npc_tag_id = 2, .interact_id = interact };
        }
    };
    var cfg: Config = .{
        .player_uid = 1,
        .quest_type = 1,
        .available_state = 1,
        .active_state = 2,
        .introduction = .{ .quest_id = 30, .accept = t.at(3), .finish = t.at(4) },
        .follow_up = .{ .quest_id = 31, .accept = t.at(5), .finish = t.at(6) },
    };
    const expect = @import("std").testing.expect;
    try expect(cfg.valid());
    try expect(cfg.match(1, 99, 3) == null);
    try expect(cfg.match(99, 2, 3) == null);
    var story: Story = .{};
    try expect(!cfg.match(1, 2, 5).?.apply(&story));
    try expect(cfg.match(1, 2, 3).?.apply(&story));
    try expect(!cfg.match(1, 2, 3).?.apply(&story));
    try expect(cfg.match(1, 2, 4).?.apply(&story));
    try expect(!cfg.match(1, 2, 4).?.apply(&story));
    try expect(cfg.match(1, 2, 5).?.apply(&story));
    cfg.follow_up.finish = cfg.introduction.finish;
    try expect(!cfg.valid());
}
