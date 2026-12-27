# 太湖历史水质空间查询

选定一个太湖监测站，输入半径和年月，就能在地图上查看范围内各站当月的水质记录。项目使用太湖 **8 个真实监测点、864 条月度观测记录**，覆盖 2007 年 1 月至 2015 年 12 月。接口返回站点位置、距离、水温、溶解氧、总磷和总氮。

## 演示

以 `THL00` 为中心，查询 **5 公里内、2007 年 1 月**的记录。点击地图上的 THL01，可查看距离和水质指标。

![太湖查询地图显示 THL00 和 THL01，THL01 的属性面板显示距离 4206 米、溶解氧 10.6 mg/L](docs/taihu-demo.png)

底图 © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright)，地图数据采用 [ODbL](https://opendatacommons.org/licenses/odbl/)。

| 站点 | 距离（米） | 水温（°C） | 溶解氧（mg/L） | 总磷（mg/L） | 总氮（mg/L） |
| --- | ---: | ---: | ---: | ---: | ---: |
| THL00 | 0 | 5.6 | 9.97 | 0.123 | 6.75 |
| THL01 | 4206 | 5.4 | 10.60 | 0.105 | 6.20 |

原演示服务启动后可打开 [本机地图](http://127.0.0.1:9000/functions/postgisftw.taihu_nearby_water_quality/items.html?center_code=THL00&radius_m=5000&query_year=2007&query_month=1) 或 [GeoJSON 响应](http://127.0.0.1:9000/functions/postgisftw.taihu_nearby_water_quality/items.json?center_code=THL00&radius_m=5000&query_year=2007&query_month=1)。

## 实现

1. PostgreSQL 保存台站点位和月度观测。点位表把经纬度转成 SRID 4326 的点，观测表用站号、年份和月份标识每条记录，站号通过外键连接点位表。
2. PostGIS 用 `ST_DWithin` 按米筛选范围内的站点，用 `ST_Distance` 计算距中心站的距离。查询函数按站号和年月关联水质记录。
3. pg_featureserv 把 `postgisftw.taihu_nearby_water_quality` 发布成 GeoJSON 接口，浏览器在 OpenStreetMap 底图上绘制返回的站点。

## 数据准备

首次复现时，在项目根目录创建 `data/`，从公开资料准备下表中的两份 CSV。

数据来自闵屾、钱荣树、朱广伟等发布的《2007–2015年太湖水体理化监测数据集》。[原始工作簿下载页](https://doi.org/10.11922/sciencedb.833) · [数据论文及点位表](https://www.sciengine.com/CSD/doi/10.11922/csdata.2019.0037.zh)

| 路径 | 准备方式 |
| --- | --- |
| `data/taihu_stations.csv` | 取论文表 1 的 8 个点位，按 `station_code,station_name,longitude,latitude` 排列。经度在前，纬度在后。 |
| `data/taihu_water_quality.csv` | 从原始工作簿的 `Sheet1` 导出 CSV UTF-8，保留 A 到 U 的原列顺序、首行表头和缺测符号 `/`。导出后应有 864 条记录、21 列。 |

导入脚本把指标中的缺测符号存成 SQL `NULL`。演示用 CSV 按 Excel 的显示精度导出数值。原始工作簿可存放在 `data/raw/`，用于查看原始数值和红绿字体标注的质控信息。

## 从空库复现

**实测通过。** 在新建的 `hydro_repro` 中按 `02 → 03 → 04` 导入了 8 个站点和 864 条月度记录，每站 108 条。使用 `9001` 端口查询 THL00 周边 5 公里内 2007 年 1 月的水质，浏览器返回了 THL00 和 THL01。

演示环境为 Apple Silicon macOS、PostgreSQL 18.7（Postgres.app）、PostGIS 3.6.3、pg_featureserv 1.3.1。以下命令从项目根目录执行，目录布局为 `工作区/projects/hydro-station-query`，工具位于同一工作区的 `tools/`。换用其他安装位置时，将命令中的工具路径指向实际位置。

### 1. 启动 PostgreSQL

首次安装工具时，在项目根目录运行安装脚本。[scripts/install-macos.sh](scripts/install-macos.sh)

```bash
bash scripts/install-macos.sh
```

在 Postgres.app 中启动本地服务器，确认端口为 `5432`。首次使用时，先在应用中初始化服务器。已有运行中的服务器和工具时，直接进入下一步。

### 2. 创建复现库并执行 SQL

用新库 `hydro_repro` 复现，命令默认使用当前 macOS 用户对应的数据库角色。该角色需要能创建数据库和启用 PostGIS。

```bash
tools_dir="$(cd ../.. && pwd)/tools"
pg_bin="$tools_dir/postgres/18/Postgres.app/Contents/Versions/18/bin"

"$pg_bin/createdb" -h 127.0.0.1 -p 5432 hydro_repro &&
"$pg_bin/psql" -h 127.0.0.1 -p 5432 -d hydro_repro \
  -f sql/02_taihu_setup.sql \
  -f sql/03_taihu_water_quality.sql \
  -f sql/04_taihu_nearby_water_quality.sql
```

`02` 建点位表、导入 8 个站点并创建范围查询函数。 `03` 导入历史水质记录，应出现 `COPY 864`，随后列出每站 108 条。 `04` 注册最终查询函数，应出现 `CREATE FUNCTION`。 `01_demo_setup.sql` 是独立的模拟数据练习。

### 3. 启动复现服务并检查结果

将 pg_featureserv 连到 `hydro_repro`，复现服务使用端口 `9001`，可和 `9000` 上的原演示并行。下面的环境变量为本次启动指定项目里的地图资源和端口。[pg_featureserv 配置文档](https://access.crunchydata.com/documentation/pg_featureserv/1.3.1/installation/configuration/)

```bash
tools_dir="$(cd ../.. && pwd)/tools"

DATABASE_URL="postgresql://$(id -un)@127.0.0.1:5432/hydro_repro?sslmode=disable" \
  PGFS_SERVER_HTTPPORT=9001 \
  PGFS_SERVER_ASSETSPATH="$PWD/config/assets" \
  "$tools_dir/pg_featureserv/1.3.1/pg_featureserv" --config ./config/pg_featureserv.toml
```

终端应显示连接到 `hydro_repro`，并在 `127.0.0.1:9001` 提供 HTTP 服务。打开 [复现地图](http://127.0.0.1:9001/functions/postgisftw.taihu_nearby_water_quality/items.html?center_code=THL00&radius_m=5000&query_year=2007&query_month=1)，核对顶部的 `Feature count: 2` 和上表的水质值。[复现 GeoJSON](http://127.0.0.1:9001/functions/postgisftw.taihu_nearby_water_quality/items.json?center_code=THL00&radius_m=5000&query_year=2007&query_month=1) 应显示 `numberReturned: 2`。地图底图加载需要联网。

## 第三方模板

地图页面使用 pg_featureserv 1.3.1 的模板，项目修改了模板以显示 OpenStreetMap 的署名。[pg_featureserv 源码](https://github.com/CrunchyData/pg_featureserv) · [模板许可证](config/pg_featureserv-assets.LICENSE.md)
