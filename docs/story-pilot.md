# 剧情任务试验（国服 3.4.0）
基线：`prod-3.4.0-cn` / `5af610b1b118434ccb5792388180ffdd015de536`。
这是候选基线；先确认 Windows 已跑通的确切提交和客户端版本。不同版本不要直接套用。
这个分支不改客户端、XXMI 配置、启动命令或原玩家存档。

## 目前做到了什么
参考 Yixuan-rs 的前置条件、完成和解锁方案，用 Zig 实现两步小任务。既有的任务查询接口可投影当前任务与已完成 ID；任务只按当前地图区域、NPC 标签和交互三元组接取或完成。内置 UI、传送等交互优先，不覆盖。提前完成或重复交互不推进，不给奖励。
默认关闭。开启后仅限指定本地测试玩家和回环连接。每次确实推进时，先原子写独立的 `players/<uid>-<quest1>-<quest2>.story`，再发成功回复。原有 `.bin` 布局不变。进度记录不兼容或损坏时不重置、不覆盖。
这支持任务循环，不包含官方对白、动画和完整章节；可选提示仅引用本版已经存在的提示 ID。没有造任务、对白和 NPC ID，也没有假定旧版状态枚举可复用。

## Windows 验证
1. 核对 checkout 和客户端版本；把工作树及测试存档放在独立目录。运行 `zig test src/StoryPilotConfig.zig`、`zig test src/StoryPilotStorage.zig`、`zig build`（Zig 0.17.1）。
2. 用本地客户端与服务端自行已有、已授权的测试设置。只利用本机服务端调试信息确认四个可用的普通 NPC 交互（没有占用餐馆、传送等既有功能）、两个该版本可显示的任务 ID、客户端请求的任务类别、可用与进行中的状态值。若缺这组数据，不猜；推送脱敏摘要供后续绑定，不提交账号、原始日志或玩家档。
3. 在测试配置顶层添加 `.story_pilot`。以下全是占位，不能直接启动；测试 UID 只留在本机。每个交互必须独立分配，避免重发一次就从接取变完成。
   ```zig
   .story_pilot = .{
       .player_uid = 0,
       .quest_type = 0,
       .available_state = 0,
       .active_state = 0,
       .introduction = .{
           .quest_id = 0,
           .accept = .{ .section_id = 0, .npc_tag_id = 0, .interact_id = 0 },
           .finish = .{ .section_id = 0, .npc_tag_id = 0, .interact_id = 0, .tip_id = 0 },
       },
       .follow_up = .{
           .quest_id = 0,
           .accept = .{ .section_id = 0, .npc_tag_id = 0, .interact_id = 0 },
           .finish = .{ .section_id = 0, .npc_tag_id = 0, .interact_id = 0 },
       },
   },
   ```
4. 先看任务一是否在列表，再验证任务二无法先完成；接取并完成任务一后刷新列表，第二条应解锁。重复点完成不再推进；完成第二条后重启整个本地服务再登录，仍应显示已完成。界面没刷新可重开任务面板；目前不额外推送未经核实的任务刷新消息。
5. 把 `.story_pilot` 移除或设为 `null` 即回到原行为；旧入口和存档不用替换。同一个存档目录不要同时跑多个测试服务。

## 本地构建记录
Linux 原生构建与 Windows x64 交叉编译通过。状态、触发匹配和文件重读测试通过。
`python scripts/story-pilot-smoke.py zig-out/bin/cecilia` 检查旧配置仍启动、试验配置能启动、重复交互配置会被拒绝（Windows 构建给出对应 `.exe` 路径）。
启动检查使用合成配置和空目录，不是客户端联机验证。
