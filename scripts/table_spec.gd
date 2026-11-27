class_name TableSpec
extends RefCounted
## Masa profilleri — tek kaynak. PoolSim bu değerleri örnek değişkenlerine kopyalar.
## Blender betiği (art_src/3d/build_table3d.py) aynı değerleri data/tables.json'dan okur;
## JSON'u `tools/export_tables.gd` üretir (sim segmentleri ve cep daireleri dahil) — profil değişirse yeniden çalıştır.
## Koordinat: metre, masa ortası (0,0); x sağa, y aşağı.

const POOL9 := {
	"id": "pool9",
	"name": "8 Top (9 ft)",
	"R": 0.028575,            # 57.15 mm top
	"HX": 1.27, "HY": 0.635,  # 9 ft turnuva masası 2.54 x 1.27 m (WPA)
	"N": 16,
	"corner_cut": 0.078,      # köşe cebinde bandın bittiği yer (köşeden) — ağız 11.0 cm
	"side_half": 0.059,       # orta cep ağzının yarısı — ağız 11.8 cm
	"jaw_corner": Vector2(0.06, 0.09),   # çene vektörü (banttan dışa)
	"jaw_side": Vector2(0.014, 0.065),
	"jaw_r": 0.0,             # 0 = düz (keskin) çene; >0 = yuvarlak çene yarıçapı (3 segment yay)
	"pocket_corner_off": 0.03, "pocket_corner_r": 0.060,
	"pocket_side_off": 0.04, "pocket_side_r": 0.055,
	"aim_corner": 0.012,
	"e_rail": 0.75,
	"mu_roll": 0.0105,
	"cam_margin": Vector2(0.145, 0.14),   # kamera çerçevesi: bant burnundan dışa (x, y)
	"glb": "res://art/3d/table.glb",
}

## Snooker 12 ft — WPBSA ölçüleri (TASARIMCI/ozellikler/snooker.md §2)
const SNOOKER12 := {
	"id": "snooker12",
	"name": "Snooker (12 ft)",
	"R": 0.02625,             # 52.5 mm top
	"HX": 1.7845, "HY": 0.889, # 3569 x 1778 mm oyun alanı
	"N": 22,                  # beyaz + 6 renk + 15 kırmızı
	# yuvarlak çene: ağız (iki çene yayı arası en dar) = √2 (corner_cut + 0.121 jaw_r) ≈ 86 mm
	"corner_cut": 0.0620,
	"side_half": 0.056,       # orta cep ağzı (yuvarlak çene burnunda) ~104 mm
	"jaw_corner": Vector2(0.071, 0.055),   # 142° ağız açısı: çeneler cebe doğru daralır
	"jaw_side": Vector2(0.016, 0.058),
	"jaw_r": 0.02,
	"pocket_corner_off": 0.022, "pocket_corner_r": 0.047,
	"pocket_side_off": 0.034, "pocket_side_r": 0.048,
	"aim_corner": 0.009,
	"e_rail": 0.72,
	"mu_roll": 0.0090,
	"cam_margin": Vector2(0.10, 0.09),
	"glb": "res://art/3d/table_snooker.glb",
}


static func get_spec(id: String) -> Dictionary:
	if id == "snooker12":
		return SNOOKER12
	return POOL9
