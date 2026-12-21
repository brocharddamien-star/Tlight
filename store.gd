extends Node
## Achat de la version complète (0,99 €), sur iPhone seulement : extension
## godot-store-kit de Justin Sasso (StoreKit 2, licence MIT), téléchargée par
## Codemagic au moment du build iOS. Ailleurs, is_supported() est faux et le
## jeu reste entièrement ouvert.
##
## L'identifiant doit exister à l'identique dans App Store Connect, comme achat
## intégré « non consommable ».

signal owned_changed           # la version complète vient d'être achetée (ou remboursée)
signal price_changed           # le prix affiché par l'App Store est connu
signal purchase_done(status: int)
signal restore_done(ok: bool)

const FULL_VERSION := "tlight.full"

# Codes renvoyés par l'extension
const OK := 0
const PENDING := 2
const CANCELLED := 3

var kit: Object = null          # l'objet GodotStoreKit de l'extension
var owned := false              # version complète achetée
var price := "€0.99"            # remplacé par le prix de l'App Store du pays
var busy := false               # achat ou restauration en cours


func _ready() -> void:
	if ClassDB.class_exists("GodotStoreKit") and ClassDB.can_instantiate("GodotStoreKit"):
		attach(ClassDB.instantiate("GodotStoreKit"))


## Branche l'extension (ou un faux, pour les tests). Ses signaux arrivent d'un
## autre fil d'exécution : on les reçoit en différé, sur le fil du jeu.
func attach(store_kit: Object) -> void:
	kit = store_kit
	kit.connect("purchased_transactions", _on_purchased, CONNECT_DEFERRED)
	kit.connect("revoked_transactions", _on_revoked, CONNECT_DEFERRED)
	kit.connect("purchase_complete", _on_purchase_complete, CONNECT_DEFERRED)
	kit.connect("get_products_complete", _on_products, CONNECT_DEFERRED)
	kit.connect("restore_purchases_complete", _on_restore_complete, CONNECT_DEFERRED)
	kit.call("initialize", [FULL_VERSION])   # relit aussi les achats déjà faits
	kit.call("getProducts", [FULL_VERSION])


## Vrai sur iPhone, là où l'achat existe.
func is_supported() -> bool:
	return kit != null


func buy() -> void:
	if kit != null and not busy:
		busy = true
		kit.call("purchase", FULL_VERSION, [])


## Exigé par Apple : retrouver un achat fait sur un autre appareil ou avant une
## réinstallation.
func restore() -> void:
	if kit != null and not busy:
		busy = true
		kit.call("restorePurchases")


func _on_purchased(transactions: Array) -> void:
	for transaction: Dictionary in transactions:
		if transaction.get("productId", "") == FULL_VERSION and not owned:
			owned = true
			owned_changed.emit()


func _on_revoked(transactions: Array) -> void:
	for transaction: Dictionary in transactions:
		if transaction.get("productId", "") == FULL_VERSION and owned:
			owned = false
			owned_changed.emit()


func _on_purchase_complete(status: int) -> void:
	busy = false
	if status == OK:
		_set_owned()
	purchase_done.emit(status)


func _on_products(status: int, products: Array) -> void:
	if status != OK:
		return
	for product: Dictionary in products:
		if product.get("id", "") == FULL_VERSION and product.get("displayPrice", "") != "":
			price = product["displayPrice"]
			price_changed.emit()


func _on_restore_complete(status: int) -> void:
	busy = false
	if status == OK:
		kit.call("initialize", [FULL_VERSION])   # relit les achats après la synchro
	restore_done.emit(status == OK)


func _set_owned() -> void:
	if not owned:
		owned = true
		owned_changed.emit()
