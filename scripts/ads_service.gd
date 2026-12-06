extends Node
## Rewarded ads only, and only after a run has ended.
## Codes against Poing Godot AdMob (RewardedAdLoader / RewardedAd / MobileAds).
## The plugin is not in this build. ADS_LIVE is false, so nothing initializes and
## a reward is never granted. No banners. No interstitials. No rewarded interstitials.

const MonetizationConfig = preload("res://scripts/monetization_config.gd")
const LOADER_SCRIPT := "res://addons/admob/gdscript/src/api/RewardedAdLoader.gd"
const MOBILE_ADS_SCRIPT := "res://addons/admob/gdscript/src/api/MobileAds.gd"
const LISTENER_SCRIPT := "res://addons/admob/gdscript/src/api/listeners/OnUserEarnedRewardListener.gd"
const LOAD_CB_SCRIPT := "res://addons/admob/gdscript/src/api/listeners/RewardedAdLoadCallback.gd"
const REQUEST_SCRIPT := "res://addons/admob/gdscript/src/api/AdRequest.gd"

signal reward_result(granted: bool, message: String)

var busy := false
var _initialized := false

func _ready() -> void:
	# Intentionally do not touch the SDK while ads are off.
	if MonetizationConfig.ADS_LIVE:
		_try_init()

func can_offer() -> bool:
	if not MonetizationConfig.ADS_LIVE:
		return false
	if SaveManager.ads_removed():
		return false
	if not _ended():
		return false
	if busy:
		return false
	if SaveManager.rewarded_today() >= MonetizationConfig.DAILY_REWARDED_CAP:
		return false
	if int(SaveManager.data.get("reroll_bank", 0)) >= MonetizationConfig.REROLL_BANK_CAP:
		return false
	return true

func request_rewarded() -> void:
	if not MonetizationConfig.ADS_LIVE:
		reward_result.emit(false, "Ads are not live. Nothing was granted.")
		return
	if not _ended():
		reward_result.emit(false, "No ads during a run. Nothing was granted.")
		return
	if not can_offer():
		reward_result.emit(false, "No ad right now. Nothing was granted.")
		return
	if not _plugin_present():
		reward_result.emit(false, "Ad did not load. Nothing was granted.")
		return
	_try_init()
	busy = true
	var loader = load(LOADER_SCRIPT).new()
	var cb = load(LOAD_CB_SCRIPT).new()
	var request = load(REQUEST_SCRIPT).new()
	cb.on_ad_failed_to_load = func(_err) -> void:
		busy = false
		reward_result.emit(false, "Ad did not load. Nothing was granted.")
	cb.on_ad_loaded = func(ad) -> void:
		_show(ad)
	loader.load(MonetizationConfig.rewarded_unit_id(), request, cb)

func _show(ad) -> void:
	var listener = load(LISTENER_SCRIPT).new()
	listener.on_user_earned_reward = func(_item) -> void:
		busy = false
		if not MonetizationConfig.ADS_LIVE:
			reward_result.emit(false, "Ads are not live. Nothing was granted.")
			return
		if not _ended():
			reward_result.emit(false, "No ads during a run. Nothing was granted.")
			return
		if SaveManager.note_rewarded_view():
			reward_result.emit(true, "One reroll token for a later draft. Combat is unchanged.")
		else:
			reward_result.emit(false, "Cap reached. Nothing was granted.")
	if ad == null or not ad.has_method("show"):
		busy = false
		reward_result.emit(false, "Ad did not load. Nothing was granted.")
		return
	ad.show(listener)

func _ended() -> bool:
	return Game.phase == Game.Phase.DEAD or Game.phase == Game.Phase.VICTORY

func _plugin_present() -> bool:
	return (
		ResourceLoader.exists(LOADER_SCRIPT)
		and ResourceLoader.exists(MOBILE_ADS_SCRIPT)
		and Engine.has_singleton("PoingGodotAdMobRewardedAd")
	)

func _try_init() -> void:
	if _initialized or not MonetizationConfig.ADS_LIVE or not _plugin_present():
		return
	var mobile = load(MOBILE_ADS_SCRIPT)
	if mobile != null and mobile.has_method("initialize"):
		mobile.initialize()
		_initialized = true
