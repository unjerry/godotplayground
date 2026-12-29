@tool
## 虚构的游戏数值。每个参数都可以在 Lab → Rules 里修改。
extends Resource

@export_group("Breeding")
@export var random_seed := 2026
@export_range(0.25, 30.0, 0.25, "suffix:s") var growth_seconds := 2.5
## 每个子代位点最多有一个数值突变，方向随机，限制在 0 到 9。
@export_range(0.0, 1.0, 0.01) var mutation_chance := 0.04
## 稳定性为零时，晶果还能保留的效果比例。
@export_range(0.0, 1.0, 0.01) var minimum_yield := 0.5
## 定向选择时，高值遗传概率最多额外增加多少。
@export_range(0.0, 0.5, 0.01) var maximum_bias := 0.45

@export_group("Workshop")
@export_range(1.0, 200.0, 1.0, "suffix:L") var bag_litres := 40.0
@export_range(1.0, 200.0, 1.0, "suffix:kg") var load_limit := 20.0
@export_range(0.0, 500.0, 1.0, "suffix:L") var extra_litres := 80.0
@export_range(0.0, 0.95, 0.01) var maximum_lift := 0.8
@export_range(1.0, 100.0, 1.0, "suffix:L") var crate_litres := 10.0
@export_range(1.0, 100.0, 1.0, "suffix:kg") var crate_kg := 5.0
@export_range(1, 50) var goal := 7
