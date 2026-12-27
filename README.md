# 太湖历史水质空间查询

选定一个太湖监测站，输入半径和年月，就能在地图上查看范围内各站当月的水质记录。项目使用太湖 **8 个真实监测点、864 条月度观测记录**，覆盖 2007 年 1 月至 2015 年 12 月。接口返回站点位置、距离、水温、溶解氧、总磷和总氮。

需要对照邻站同月的总磷时，可以查看各站与中心站的差值、原始工作簿数值、质控标记和来源单元格。[总磷邻站同期对照](#总磷邻站同期对照)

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

导入脚本把指标中的缺测符号存成 SQL `NULL`。演示用 CSV 按 Excel 的显示精度导出数值。完整复现还需要将原始工作簿保存为 `data/raw/D06E70D3-E0EB-411E-8D42-81E0BF890A7E.xlsx`。

## 从空库复现

**完整复现实测通过。** 从原始工作簿重新提取总磷，在新建的空库 `hydro_tp_repro` 中按 `02 → 03 → 04 → 05 → 06` 执行脚本，再通过 `9002` 端口验收。查询 THL00 周边 5 公里的站点，2007 年 1 月 THL01 的总磷差值为 `-0.0182 mg/L`，2007 年 7 月 THL00 和 THL01 的质控标记均为 `outlier`。[浏览器验收](#浏览器验收)

演示环境为 Apple Silicon macOS、PostgreSQL 18.7（Postgres.app）、PostGIS 3.6.3、pg_featureserv 1.3.1。以下命令从项目根目录执行，目录布局为 `工作区/projects/hydro-station-query`，工具位于同一工作区的 `tools/`。换用其他安装位置时，将命令中的工具路径指向实际位置。

### 1. 启动 PostgreSQL

首次安装工具时，在项目根目录运行安装脚本。[scripts/install-macos.sh](scripts/install-macos.sh)

```bash
bash scripts/install-macos.sh
```

在 Postgres.app 中启动本地服务器，确认端口为 `5432`。首次使用时，先在应用中初始化服务器。已有运行中的服务器和工具时，直接进入下一步。

### 2. 提取总磷并从空库执行 SQL

命令默认使用当前 macOS 用户对应的数据库角色。该角色需要能创建数据库和启用 PostGIS。若 `hydro_tp_repro` 已存在，从空库复现时请选一个新库名，并在导入和启动服务的命令里使用同一个名字。

```bash
tools_dir="$(cd ../.. && pwd)/tools"
pg_bin="$tools_dir/postgres/18/Postgres.app/Contents/Versions/18/bin"

python3 scripts/extract_taihu_total_phosphorus.py &&
"$pg_bin/createdb" -h 127.0.0.1 -p 5432 hydro_tp_repro &&
"$pg_bin/psql" -h 127.0.0.1 -p 5432 -d hydro_tp_repro -v ON_ERROR_STOP=1 -P pager=off \
  -f sql/02_taihu_setup.sql \
  -f sql/03_taihu_water_quality.sql \
  -f sql/04_taihu_nearby_water_quality.sql \
  -f sql/05_taihu_total_phosphorus.sql \
  -f sql/06_taihu_nearby_total_phosphorus.sql
```

`02` 建点位表、导入 8 个站点并创建范围查询函数。`03` 导入 864 条历史水质记录，每站 108 条。`04` 创建基础水质查询函数。`05` 导入 864 条含来源和质控标记的总磷记录。`06` 创建总磷对照函数，预期以 `CREATE FUNCTION` 结束。`01_demo_setup.sql` 是独立的模拟数据练习。

### 3. 启动复现服务并检查结果

在另一个终端中，从项目根目录启动 pg_featureserv，连接 `hydro_tp_repro` 并使用端口 `9002`。下面的环境变量同时指定项目里的地图资源。[pg_featureserv 配置文档](https://access.crunchydata.com/documentation/pg_featureserv/1.3.1/installation/configuration/)

```bash
tools_dir="$(cd ../.. && pwd)/tools"

DATABASE_URL="postgresql://$(id -un)@127.0.0.1:5432/hydro_tp_repro?sslmode=disable" \
  PGFS_SERVER_HTTPPORT=9002 \
  PGFS_SERVER_ASSETSPATH="$PWD/config/assets" \
  "$tools_dir/pg_featureserv/1.3.1/pg_featureserv" --config ./config/pg_featureserv.toml
```

服务启动后，打开基础水质地图可以核对 `Feature count: 2` 和演示表中的水质值，再按下文验收总磷查询。地图底图加载需要联网。[基础水质地图](http://127.0.0.1:9002/functions/postgisftw.taihu_nearby_water_quality/items.html?center_code=THL00&radius_m=5000&query_year=2007&query_month=1) · [基础水质 GeoJSON](http://127.0.0.1:9002/functions/postgisftw.taihu_nearby_water_quality/items.json?center_code=THL00&radius_m=5000&query_year=2007&query_month=1)

## 总磷邻站同期对照

常规水质查询使用从 Excel 导出的 CSV，其中总磷按显示精度舍入，红绿字体代表的质控标记需要从原始工作簿读取。总磷对照直接读取原始工作簿，为每条记录保留站点、年月、总磷原值、单位、质控标记、工作簿名和单元格地址。查询用 `numeric` 计算「本站总磷 − 中心站总磷」，差值保留四位小数，单位为 `mg/L`。

### 原始数据与质控标记

第 2 步中的提取脚本读取原始工作簿 `Sheet1` 的 R 列，生成 `data/taihu_total_phosphorus.csv`。脚本使用 Python 标准库。[原始工作簿下载页](https://doi.org/10.11922/sciencedb.833) · [提取脚本](scripts/extract_taihu_total_phosphorus.py)

- `05` 导入 864 条总磷记录，用站点编号、年份和月份关联已有的水质记录。预期出现 `COPY 864`，其中 `unmarked`（未标记）812 条、`outlier`（绿字离群值）23 条、`extreme`（红字异常值）29 条。 [建表和导入 SQL](sql/05_taihu_total_phosphorus.sql)
- `06` 创建 `postgisftw.taihu_nearby_total_phosphorus`，预期出现 `CREATE FUNCTION`。函数接收中心站编号、半径（米）、年份和月份，并返回站点位置与总磷对照结果。 [查询函数 SQL](sql/06_taihu_nearby_total_phosphorus.sql)

### 浏览器验收

以下两组结果已在从空库创建的 `hydro_tp_repro` 上通过浏览器验证。按第 3 步启动 `9002` 服务后，打开地图并点击站点核对属性。

| 验收案例 | 浏览器验证结果 | 地图 |
| --- | --- | --- |
| THL00 周边 5 公里，2007 年 1 月 | 返回 THL00 和 THL01。THL01 距中心站 4206 米，差值为 `-0.0182 mg/L`。两站的原值分别为 `0.12280000000000001` 和 `0.1046`，来源分别为 `Sheet1!R2` 和 `Sheet1!R110`。 | [1 月对照](http://127.0.0.1:9002/functions/postgisftw.taihu_nearby_total_phosphorus/items.html?center_code=THL00&radius_m=5000&query_year=2007&query_month=1) |
| THL00 周边 5 公里，2007 年 7 月 | THL00 和 THL01 均显示 `outlier`。对应原工作簿的绿字单元格分别为 `Sheet1!R8` 和 `Sheet1!R116`。 | [7 月对照](http://127.0.0.1:9002/functions/postgisftw.taihu_nearby_total_phosphorus/items.html?center_code=THL00&radius_m=5000&query_year=2007&query_month=7) |

GeoJSON 的 `properties` 也包含 `total_phosphorus_raw`、`delta_mg_l`、`quality_flag`、`source_workbook` 和 `source_cell`。[1 月 GeoJSON](http://127.0.0.1:9002/functions/postgisftw.taihu_nearby_total_phosphorus/items.json?center_code=THL00&radius_m=5000&query_year=2007&query_month=1)

## 第三方模板

地图页面使用 pg_featureserv 1.3.1 的模板，项目修改了模板以显示 OpenStreetMap 的署名。[pg_featureserv 源码](https://github.com/CrunchyData/pg_featureserv) · [模板许可证](config/pg_featureserv-assets.LICENSE.md)
