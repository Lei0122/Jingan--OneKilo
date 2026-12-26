# 静安一公里

以静安寺周边一公里为范围的限时活动地图。商家在自有场馆发布活动和场次，用户用日期、分类和关键词找活动，按场次预约，保存同一天的两到四站行程。地图连线表达先后顺序，底图有真实地理参照，场馆、活动和名额使用课程模拟数据。

## 如何运行

先阅读 [部署与重建](docs/部署与重建.md)。本项目使用 KES Plus 3.1.7 系列与 KingbaseES，依赖平台提供的登录会话、开发插件、包源和数据库对象。仅打开 HTML 无法验证数据库功能。请在全新的课程应用中恢复，勿在现有库上重复初始化。

| 路径 | 内容 |
| --- | --- |
| src/views/home.vue、src/components/JinganPreview.vue | 工作台入口、角色视图及请求 |
| src/components/JinganInsights.vue | 时间范围与图表组件 |
| public/jingan-live.html、public/jingan-streets.svg | 正式业务页面、地图资源 |
| public/jingan-v12.html | 平台管理预览，不能代替正式业务会话 |
| backend/01_schema.sql、02_sample.sql | KingbaseES 原生结构与初始样本 |
| backend/api/ | 五个 KES Plus 接口的 SQL 和绑定匿名块 |
| docs/ | 重建、设计、验收说明和三张设计图 |

[设计与接口](docs/设计与接口.md) · [验收步骤](docs/验收步骤.md) · [隐私与版本说明](docs/隐私与版本说明.md)

![功能结构](docs/02_功能结构.png)
