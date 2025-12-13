# MovingPlatform.gd

extends CharacterBody2D

# --- Ayarlanabilir Değişkenler (Editörde görünecek) ---

@export var speed: float = 75.0 # Platformun hareket hızı (piksel/saniye)
# Platformun ziyaret edeceği noktalar (Vector2). Bu değerler, platformun BAŞLANGIÇ 
# pozisyonuna göre yerel OFFSET'lerdir.
@export var path_points: PackedVector2Array = [
	Vector2(0, 0),     # Başlangıç noktası
	Vector2(150, 0),   # Sağa doğru 150 piksel
	Vector2(150, -100),# Çapraz yukarı
	Vector2(0, -100)   # Sola, yukarıda
]

# --- Dahili Değişkenler ---

var current_point_index: int = 0
var initial_global_position: Vector2 # Platformun dünya üzerindeki ilk konumu
var target_global_position: Vector2 # Platformun ulaşmaya çalıştığı hedef

# =========================================================

func _ready():
	# Sahne yüklendiğinde platformun dünya üzerindeki başlangıç konumunu kaydet
	initial_global_position = global_position
	# İlk hedefi ayarla
	target_global_position = initial_global_position + path_points[current_point_index]

func _physics_process(delta):
	# 1. Hedefe Ulaşıldı mı Kontrol Et
	# Mesafe 1 pikselden azsa hedef değiştir
	if global_position.distance_to(target_global_position) < 1.0:
		# Bir sonraki hedefe geç (döngüsel hareket için modülo kullan)
		current_point_index = (current_point_index + 1) % path_points.size()
		
		# Yeni hedefi hesapla: Başlangıç konumu + yeni yerel offset
		target_global_position = initial_global_position + path_points[current_point_index]

	# 2. Hareket Yönünü Hesapla
	var direction = (target_global_position - global_position).normalized()
	
	# 3. Hızı Ayarla
	velocity = direction * speed
	
	# 4. Platformu Hareket Ettir (Karakterleri taşıyan sihir burada!)
	move_and_slide()
