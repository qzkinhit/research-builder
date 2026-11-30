# 多模型协作模板

配合根目录的 `collaboration.md` 使用。路径与名称都是占位符，换成自己的项目再用。

| 文件 | 用途 |
|---|---|
| `SUPERVISE_template.md` | 决策模型写给生产力模型的任务书骨架 |
| `STATUS_template.md` | 生产力模型的状态文件格式 |
| `round_prompt_main.txt` | 服务器主线每轮会话的开工说明 |
| `lane_prompt.txt` | 并行线每轮会话的开工说明。每条线复制一份，命名为 `lane_prompt_<线名>.txt` 放到循环脚本所在的 `<agent dir>/cli/`，并把文中的 `LANE` 换成线名 |
| `loop_main.sh`、`loop_lane.sh` | 主线与并行线的循环脚本，每轮开一个新会话 |
| `ensure.sh` | 看门狗，由 cron 每 5 分钟运行。主线与各线用哪个 key 只在这里声明 |
| `CHECKPOINT_template.md` | 检查点字段与接管规则 |
| `patrol_prompt.md` | 决策模型的定时巡检说明 |
| `review_brief.md` | 计划与设计送审时给生产力模型、创意模型的说明 |

部署后的位置：任务书、STATUS、HANDOFF、检查点、`GPU_RECEIPTS.md` 在 `<agent dir>/`，各线的文件在 `<agent dir>/lanes/<线名>/`，循环脚本、提示词与日志在 `<agent dir>/cli/`，会话在项目根目录工作。

循环脚本要求生产力模型的命令行工具从环境变量读 API key，并能从标准输入读提示词，脚本里的 `CLI_BIN`、`CLI_ARGS`、`CLI_KEY_ENV` 要按实际版本填写并先验证。key 存在工作区以外的 `~/.config/<项目>/<别名>.key`（权限 600），看门狗里只写别名。脚本需要 bash 4 以上、util-linux 的 `flock` 与 GNU coreutils 的 `timeout`。
