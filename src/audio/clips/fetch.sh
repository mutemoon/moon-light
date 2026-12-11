#!/bin/sh
# Rebuild clips/*.wav from verified CC0 1.0 OpenGameArt archives (requires curl, shasum, unzip, ffmpeg).
# Checksums verified 2026-12-10; see CREDITS.md for pack pages and authors.
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fetch_url() { # out_file url sha256
  curl -fsSL -m 300 "$2" -o "$tmp/$1"
  echo "$3  $tmp/$1" | shasum -a 256 -c - >/dev/null || { echo "$1: checksum differs" >&2; exit 1; }
}

extract_zip() { # pack_dir zip_file
  mkdir -p "$tmp/p_$1"
  unzip -oqj "$tmp/$2" -d "$tmp/p_$1"
}

conv() { # src_path dst_clip [trim_silence]
  if [ "${3:-0}" = "1" ]; then
    ffmpeg -y -loglevel error -i "$1" -af "silenceremove=start_periods=1:start_threshold=-45dB" -ac 1 -ar 44100 -c:a pcm_s16le -t 3.0 -map_metadata -1 -fflags +bitexact "$2.wav"
  else
    ffmpeg -y -loglevel error -i "$1" -ac 1 -ar 44100 -c:a pcm_s16le -t 3.2 -map_metadata -1 -fflags +bitexact "$2.wav"
  fi
}

# Battle Sound Effects (Ogrebane) — https://opengameart.org/content/battle-sound-effects
mkdir -p "$tmp/p_bat"
fetch_url "bat_battle_sound_effects_0.zip" "https://opengameart.org/sites/default/files/battle_sound_effects_0.zip" "44e3d26b2378d2eb3a4f28b4c5cbc71908ad13c7389038348dbe9b8cde4f4c05"
extract_zip "bat" "bat_battle_sound_effects_0.zip"

# 75 CC0 breaking / falling / hit sfx (rubberduck) — https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx
mkdir -p "$tmp/p_bfh1"
fetch_url "bfh1_sfx_breaking_and_falling.zip" "https://opengameart.org/sites/default/files/sfx_breaking_and_falling.zip" "e6ee04d91c5f4d30cfda1260d2c9d1faf96fda36319287215fbd07bcb1a80451"
extract_zip "bfh1" "bfh1_sfx_breaking_and_falling.zip"

# 25 CC0 bang / firework SFX (rubberduck) — https://opengameart.org/content/25-cc0-bang-firework-sfx
mkdir -p "$tmp/p_bg"
fetch_url "bg_25-CC0-bang-sfx.zip" "https://opengameart.org/sites/default/files/25-CC0-bang-sfx.zip" "c0c9ecc11e2dc0d190f0cced755569858234b8528286bc83becb6314c663407f"
extract_zip "bg" "bg_25-CC0-bang-sfx.zip"

# Bell dings/chimes (PWL) — https://opengameart.org/content/bell-dingschimes
mkdir -p "$tmp/p_chm"
fetch_url "chm_bell_ding1.wav" "https://opengameart.org/sites/default/files/bell_ding1.wav" "8ce40f49cd211125303df59db0da4fe911e8b2f34d3847011b15137c6b5850de"
cp "$tmp/chm_bell_ding1.wav" "$tmp/p_chm/bell_ding1.wav"
fetch_url "chm_bell_ding2.wav" "https://opengameart.org/sites/default/files/bell_ding2.wav" "e4a764a1e0a6284f5a5ec80caf3d44c76d3ff8db17ddab8b42abb6b143e83529"
cp "$tmp/chm_bell_ding2.wav" "$tmp/p_chm/bell_ding2.wav"
fetch_url "chm_bell_ding3.wav" "https://opengameart.org/sites/default/files/bell_ding3.wav" "99b9cdb7b9536c97c6738f1e0762cc40a3e7ef81bc774b0b6e0322aa70c96434"
cp "$tmp/chm_bell_ding3.wav" "$tmp/p_chm/bell_ding3.wav"
fetch_url "chm_bell_ding4.wav" "https://opengameart.org/sites/default/files/bell_ding4.wav" "b06e837aa5e5b626eba32ad87264b577164e2eab3b9180a955345d06197b6876"
cp "$tmp/chm_bell_ding4.wav" "$tmp/p_chm/bell_ding4.wav"

# Chain winch sounds (bart) — https://opengameart.org/content/chain-winch-sounds
mkdir -p "$tmp/p_chn"
fetch_url "chn_winch.zip" "https://opengameart.org/sites/default/files/winch.zip" "276c46982e4ea7bd1cc1b90e2bcef8b460c967788be7668b83b1a235d198368a"
extract_zip "chn" "chn_winch.zip"

# 80 CC0 creature SFX (rubberduck) — https://opengameart.org/content/80-cc0-creature-sfx
mkdir -p "$tmp/p_cr1"
fetch_url "cr1_80-CC0-creature-SFX_0.zip" "https://opengameart.org/sites/default/files/80-CC0-creature-SFX_0.zip" "5d4002eea42f278e76543bb36e8ddd2cb978588a13271984191d8228f5d26768"
extract_zip "cr1" "cr1_80-CC0-creature-SFX_0.zip"

# 80 CC0 creture SFX #2 (rubberduck) — https://opengameart.org/content/80-cc0-creture-sfx-2
mkdir -p "$tmp/p_cr2"
fetch_url "cr2_80-CC0-creature-sfx-2.zip" "https://opengameart.org/sites/default/files/80-CC0-creature-sfx-2.zip" "6d251aeaaaa9c2fffed8fc2f64bab3104725ceabf9259a8441994e7a20cfe22f"
extract_zip "cr2" "cr2_80-CC0-creature-sfx-2.zip"

# Crow caw (zeroisnotnull) — https://opengameart.org/content/crow-caw
mkdir -p "$tmp/p_crow"
fetch_url "crow_crow_caw.wav" "https://opengameart.org/sites/default/files/crow_caw.wav" "bba22883209b435905471d057160f1badae59b89a62e9a8b3199d7e327b17339"
cp "$tmp/crow_crow_caw.wav" "$tmp/p_crow/crow_caw.wav"

# Electricity Game Sound Pack (faxcorp) — https://opengameart.org/content/electricity-game-sound-pack
mkdir -p "$tmp/p_elc"
fetch_url "elc_charge.wav" "https://opengameart.org/sites/default/files/charge.wav" "397e4a4da793558cc541d9fce3da5791cb21dddadf31c02442e67f3a58cbe1c8"
cp "$tmp/elc_charge.wav" "$tmp/p_elc/charge.wav"
fetch_url "elc_chargestart.wav" "https://opengameart.org/sites/default/files/chargestart.wav" "af02239346e70f3a7d75113e19d0bf5c6605c1b3bc3cc3f38fffab2b1f731210"
cp "$tmp/elc_chargestart.wav" "$tmp/p_elc/chargestart.wav"
fetch_url "elc_crackleelectricityloop.wav" "https://opengameart.org/sites/default/files/crackleelectricityloop.wav" "c872ff9719f9bdf503e5d87fe9b1b128255fe2f9506e3a380ff022b83e0b7be8"
cp "$tmp/elc_crackleelectricityloop.wav" "$tmp/p_elc/crackleelectricityloop.wav"
fetch_url "elc_death_1.wav" "https://opengameart.org/sites/default/files/death_1.wav" "2314f32261ccd8d8aae0c96239107b91e5e0e93b2664f598a9495aa8cb02524d"
cp "$tmp/elc_death_1.wav" "$tmp/p_elc/death_1.wav"
fetch_url "elc_deathboom.wav" "https://opengameart.org/sites/default/files/deathboom.wav" "fa7943c117f367b205bf808486d249c22e894f19e5641608a1a25c25d6d7ad39"
cp "$tmp/elc_deathboom.wav" "$tmp/p_elc/deathboom.wav"
fetch_url "elc_groundhit.wav" "https://opengameart.org/sites/default/files/groundhit.wav" "34b04cf82aa1323dbb241567b0b4a1b64669984670f42f155b552860a9554174"
cp "$tmp/elc_groundhit.wav" "$tmp/p_elc/groundhit.wav"
fetch_url "elc_hit.wav" "https://opengameart.org/sites/default/files/hit.wav" "03d05a1249c45d795382f840c35563c0f151423afd47c04a4af7a81bad2f32fc"
cp "$tmp/elc_hit.wav" "$tmp/p_elc/hit.wav"
fetch_url "elc_killconfirmed.wav" "https://opengameart.org/sites/default/files/killconfirmed.wav" "d445a13e03d500b52c49be508955be2c0c97633d7b3ce8cdad53dff24513164f"
cp "$tmp/elc_killconfirmed.wav" "$tmp/p_elc/killconfirmed.wav"
fetch_url "elc_powerdown.wav" "https://opengameart.org/sites/default/files/powerdown.wav" "3db6a8a58a9b71460dda4208c14b347a02086c1567d0e870d1e5370f75611bb5"
cp "$tmp/elc_powerdown.wav" "$tmp/p_elc/powerdown.wav"
fetch_url "elc_powerup.wav" "https://opengameart.org/sites/default/files/powerup.wav" "83995e33a847656ec6120e111de27293be962437ff79b7d85ca061ba374bfb4c"
cp "$tmp/elc_powerup.wav" "$tmp/p_elc/powerup.wav"
fetch_url "elc_recharge.wav" "https://opengameart.org/sites/default/files/recharge.wav" "d79959002eae63aa86b506b3e1a3ef87f802d88a34227ae3ed19cf1211556f73"
cp "$tmp/elc_recharge.wav" "$tmp/p_elc/recharge.wav"
fetch_url "elc_shieldhit.wav" "https://opengameart.org/sites/default/files/shieldhit.wav" "6213e372a3aaafa0a4b33cc04e2f62ca97d20f3d91cf3506464d8cc9dc899625"
cp "$tmp/elc_shieldhit.wav" "$tmp/p_elc/shieldhit.wav"
fetch_url "elc_shieldloop.wav" "https://opengameart.org/sites/default/files/shieldloop.wav" "bb5fdba1fdbbd44a00143af7da8b86bf9581c3f2a8e22445c8601f51539dc801"
cp "$tmp/elc_shieldloop.wav" "$tmp/p_elc/shieldloop.wav"
fetch_url "elc_snaploop.wav" "https://opengameart.org/sites/default/files/snaploop.wav" "350f26e58c47d2f061b0aa6681c245357258cb3084bcb0c48d34ddc8fca28cde"
cp "$tmp/elc_snaploop.wav" "$tmp/p_elc/snaploop.wav"
fetch_url "elc_teleport_1.wav" "https://opengameart.org/sites/default/files/teleport_1.wav" "93d6e931e26b93827a8980a21f203d8ca9d03ccc6dc19129e3241b900c11de49"
cp "$tmp/elc_teleport_1.wav" "$tmp/p_elc/teleport_1.wav"
fetch_url "elc_turbo.wav" "https://opengameart.org/sites/default/files/turbo.wav" "427067b54b65d2f4c34850e94834cc4e96eb25d44443ee48087110253bfba802"
cp "$tmp/elc_turbo.wav" "$tmp/p_elc/turbo.wav"

# Freeze Spell (artisticdude) — https://opengameart.org/content/freeze-spell-0
mkdir -p "$tmp/p_frz"
fetch_url "frz_freeze.wav" "https://opengameart.org/sites/default/files/freeze.wav" "dc16da845f18f88885db4584205a4ad9b84a8da6e377b79d4511b366cc8631f1"
cp "$tmp/frz_freeze.wav" "$tmp/p_frz/freeze.wav"

# Ghost breath (qubodup) — https://opengameart.org/content/ghost-breath
mkdir -p "$tmp/p_ghs"
fetch_url "ghs_ghostbreath.flac" "https://opengameart.org/sites/default/files/ghostbreath.flac" "f371839853a5dff7dbd5a8c81368f5cfab587f567df5ba962e981d4392c530bc"
cp "$tmp/ghs_ghostbreath.flac" "$tmp/p_ghs/ghostbreath.flac"

# Gunshots (kurt) — https://opengameart.org/content/gunshots
mkdir -p "$tmp/p_gun"
fetch_url "gun_22_Pistol.wav" "https://opengameart.org/sites/default/files/22%20Pistol.wav" "32f12645134c1d8716f84ea984677ba0ae2cceab5fbc7db736c7754c3a9f4ebb"
cp "$tmp/gun_22_Pistol.wav" "$tmp/p_gun/22 Pistol.wav"
fetch_url "gun_22_Magnum.wav" "https://opengameart.org/sites/default/files/22%20Magnum.wav" "132a491a1e52c30042cac867ff461fc895c1a31b5420dfff24f5af0f2185d5cc"
cp "$tmp/gun_22_Magnum.wav" "$tmp/p_gun/22 Magnum.wav"
fetch_url "gun_Black_Powder.wav" "https://opengameart.org/sites/default/files/Black%20Powder.wav" "495eadf1c1e41a1264ff75f08a58de9004b3f9792391a174d70fc5c796c41744"
cp "$tmp/gun_Black_Powder.wav" "$tmp/p_gun/Black Powder.wav"
fetch_url "gun_Unkown.wav" "https://opengameart.org/sites/default/files/Unkown.wav" "65e22601c25186ca30aac6bf5d6f4220b84d0c7b45e0113cad3e15d36a75f0c1"
cp "$tmp/gun_Unkown.wav" "$tmp/p_gun/Unkown.wav"

# Gunshot Sounds (Tabasco) — https://opengameart.org/content/gunshot-sounds
mkdir -p "$tmp/p_gun2"
fetch_url "gun2_sounds.zip" "https://opengameart.org/sites/default/files/sounds.zip" "5b3960083a94e18ee47bc84376615a476debc884b18f25b93ea4b6ab3f278e4f"
extract_zip "gun2" "gun2_sounds.zip"

# Magic Words + Healing Sound Effect (Spring Spring) — https://opengameart.org/content/magic-words-healing-sound-effect
mkdir -p "$tmp/p_heal"
fetch_url "heal_magic_words.wav" "https://opengameart.org/sites/default/files/magic_words.wav" "6e14f3a011d5f37f5e45b5ef49efef0edd7687dcc2550ff033e040a34add23be"
cp "$tmp/heal_magic_words.wav" "$tmp/p_heal/magic_words.wav"
fetch_url "heal_health_restore.wav" "https://opengameart.org/sites/default/files/health_restore.wav" "c254c71a4e09af6cfe0825f16ac466c745e694cbaf30487f0a1ec7186598f3dd"
cp "$tmp/heal_health_restore.wav" "$tmp/p_heal/health_restore.wav"

# Their Coming (generic horn sound) (StumpyStrust) — https://opengameart.org/content/their-coming-generic-horn-sound
mkdir -p "$tmp/p_hrn"
fetch_url "hrn_theircoming3_0.ogg" "https://opengameart.org/sites/default/files/theircoming3_0.ogg" "4f2e3500b4f06470727012e36709931d3edfc186d78999cee59674a521d06538"
cp "$tmp/hrn_theircoming3_0.ogg" "$tmp/p_hrn/theircoming3_0.ogg"
fetch_url "hrn_theircoming_0.ogg" "https://opengameart.org/sites/default/files/theircoming_0.ogg" "949975ecdd9bece552aebf3e7823f785f686e56886a6b8dfc7a0f9b9692aa6ec"
cp "$tmp/hrn_theircoming_0.ogg" "$tmp/p_hrn/theircoming_0.ogg"

# Ice spells (bart) — https://opengameart.org/content/ice-spells
mkdir -p "$tmp/p_ice"
fetch_url "ice_icespells.zip" "https://opengameart.org/sites/default/files/icespells.zip" "45f02a204fc7cc896a17487080376c521ac2e564fe3da4d24cffa0086f8d6a54"
extract_zip "ice" "ice_icespells.zip"

# 54 Casino sound effects (cards, dice, chips) (Kenney) — https://opengameart.org/content/54-casino-sound-effects-cards-dice-chips
mkdir -p "$tmp/p_kcas"
fetch_url "kcas_kenney_casino-audio.zip" "https://opengameart.org/sites/default/files/kenney_casino-audio.zip" "f36250766ac5bc378c13708ddf12a23a8e54a3251f8d482c7536e51b5dbafa18"
extract_zip "kcas" "kcas_kenney_casino-audio.zip"

# 85 Short music jingles (Kenney) — https://opengameart.org/content/85-short-music-jingles
mkdir -p "$tmp/p_kjng"
fetch_url "kjng_jingleSounds_Kenney.zip" "https://opengameart.org/sites/default/files/jingleSounds_Kenney.zip" "be324b6cf26e35c95c2a344569a2470512819d0246cc81328bef3499de3682e5"
extract_zip "kjng" "kjng_jingleSounds_Kenney.zip"

# 50 RPG sound effects (Kenney) — https://opengameart.org/content/50-rpg-sound-effects
mkdir -p "$tmp/p_krpg"
fetch_url "krpg_RPGsounds_Kenney.zip" "https://opengameart.org/sites/default/files/RPGsounds_Kenney.zip" "3ae398ad63e293f9c450bda22d5d81c3af69c74df66fc1400f33c012c0bbc231"
extract_zip "krpg" "krpg_RPGsounds_Kenney.zip"

# 30 CC0 SFX loops (rubberduck) — https://opengameart.org/content/30-cc0-sfx-loops
mkdir -p "$tmp/p_loop"
fetch_url "loop_sfx_loops.zip" "https://opengameart.org/sites/default/files/sfx_loops.zip" "9c013474c7e56192a0d1b2840535a1e1d8b93166948d4a9f7136bb6c3d5421cd"
extract_zip "loop" "loop_sfx_loops.zip"

# 25 CC0 mud sfx (rubberduck) — https://opengameart.org/content/25-cc0-mud-sfx
mkdir -p "$tmp/p_md"
fetch_url "md_25-CC0-mud-sfx.zip" "https://opengameart.org/sites/default/files/25-CC0-mud-sfx.zip" "3f3dccc202c0a010053e1775ec257d0038b69291fc10fc49e8488a9355d4cfdf"
extract_zip "md" "md_25-CC0-mud-sfx.zip"

# 100 CC0 metal and wood SFX (rubberduck) — https://opengameart.org/content/100-cc0-metal-and-wood-sfx
mkdir -p "$tmp/p_mw"
fetch_url "mw_100-CC0-wood-metal-SFX.zip" "https://opengameart.org/sites/default/files/100-CC0-wood-metal-SFX.zip" "be6eba63b03409ac0c77787a956b1503a7c186403d04aef9725c52644a4b7878"
extract_zip "mw" "mw_100-CC0-wood-metal-SFX.zip"

# 100 CC0 SFX (rubberduck) — https://opengameart.org/content/100-cc0-sfx
mkdir -p "$tmp/p_p1"
fetch_url "p1_100-CC0-SFX_0.zip" "https://opengameart.org/sites/default/files/100-CC0-SFX_0.zip" "a5c135878c132f1c59cca54e60061c296cd0ac27ad031ca2c41b8cd5cab3c706"
extract_zip "p1" "p1_100-CC0-SFX_0.zip"

# RPG Sound Pack (artisticdude) — https://opengameart.org/content/rpg-sound-pack
mkdir -p "$tmp/p_rp2"
fetch_url "rp2_rpg_sound_pack.zip" "https://opengameart.org/sites/default/files/rpg_sound_pack.zip" "f80754a9c04854e30c9da89d0186540ad097309d98b41387b6e83029e2601421"
extract_zip "rp2" "rp2_rpg_sound_pack.zip"

# 80 CC0 RPG SFX (rubberduck) — https://opengameart.org/content/80-cc0-rpg-sfx
mkdir -p "$tmp/p_rpg"
fetch_url "rpg_80-CC0-RPG-SFX_0.zip" "https://opengameart.org/sites/default/files/80-CC0-RPG-SFX_0.zip" "1c2f06ff4e8563b5b8b745b23cf213c1474142a69bb82bd8f5e10d9b3f7a7bbd"
extract_zip "rpg" "rpg_80-CC0-RPG-SFX_0.zip"

# 50 CC0 Sci-Fi SFX (rubberduck) — https://opengameart.org/content/50-cc0-sci-fi-sfx
mkdir -p "$tmp/p_sf1"
fetch_url "sf1_sci-fi-sfx.zip" "https://opengameart.org/sites/default/files/sci-fi-sfx.zip" "7824c08e54b5b68d6c70ced9d8fe9e47f86ce19c1d8d47d093e1dc1b579f78ec"
extract_zip "sf1" "sf1_sci-fi-sfx.zip"

# 60 CC0 Sci-Fi SFX (rubberduck) — https://opengameart.org/content/60-cc0-sci-fi-sfx
mkdir -p "$tmp/p_sf2"
fetch_url "sf2_60-sci-fi-sfx_0.zip" "https://opengameart.org/sites/default/files/60-sci-fi-sfx_0.zip" "11ebf7d8c4ece445128eeb95c969e0ed36ff34fc2c8ef0e04a154d62e2f938f8"
extract_zip "sf2" "sf2_60-sci-fi-sfx_0.zip"

# 100 CC0 SFX #2 (rubberduck) — https://opengameart.org/content/100-cc0-sfx-2
mkdir -p "$tmp/p_sfx100v2"
fetch_url "sfx100v2_sfx_100_v2.zip" "https://opengameart.org/sites/default/files/sfx_100_v2.zip" "0fc61b4494e2e893c0c015ced4877b3f689c7d84a48cb61daecd7ddb52db797b"
extract_zip "sfx100v2" "sfx100v2_sfx_100_v2.zip"

# Space Ship Shield Sounds (bart) — https://opengameart.org/content/space-ship-shield-sounds
mkdir -p "$tmp/p_shd"
fetch_url "shd_space_shield_sounds.zip" "https://opengameart.org/sites/default/files/space%20shield%20sounds.zip" "3d59c0dafd6934486b9d4ce1c9c6d39b96222609adc559a9409376f2d31c1385"
extract_zip "shd" "shd_space_shield_sounds.zip"

# Spell sounds (HaelDB) — https://opengameart.org/content/spell-sounds
mkdir -p "$tmp/p_spl"
fetch_url "spl_healing.ogg" "https://opengameart.org/sites/default/files/healing.ogg" "4600822379d18992e9f526b718395dc752821b6218ca5728fb2d5ea9cf774c6d"
cp "$tmp/spl_healing.ogg" "$tmp/p_spl/healing.ogg"
fetch_url "spl_teleport.ogg" "https://opengameart.org/sites/default/files/teleport.ogg" "dc4e4d1ca3fff8b2a849df80cc38393abec833987ca9315c82d89738f60e7176"
cp "$tmp/spl_teleport.ogg" "$tmp/p_spl/teleport.ogg"
fetch_url "spl_electricspell.ogg" "https://opengameart.org/sites/default/files/electricspell.ogg" "c1c3fa48c7c209f8b8abc7423b3bd3f17dc489af3c4a92eb1fa20fe2adc447dc"
cp "$tmp/spl_electricspell.ogg" "$tmp/p_spl/electricspell.ogg"
fetch_url "spl_electricspell2.ogg" "https://opengameart.org/sites/default/files/electricspell2.ogg" "5fcb8824064d9dba2e3880d439a44b798ecdc2a58041cd028f094d774302a9a1"
cp "$tmp/spl_electricspell2.ogg" "$tmp/p_spl/electricspell2.ogg"

# Steam release sounds (bart) — https://opengameart.org/content/steam-release-sounds
mkdir -p "$tmp/p_stm"
fetch_url "stm_steam_hisses.zip" "https://opengameart.org/sites/default/files/steam_hisses.zip" "7dc5ae6f43ef0e9a47b8333e1e1508463cb64877ab06baa0259c643a9ab4677f"
extract_zip "stm" "stm_steam_hisses.zip"

# 20 Sword Sound Effects (Attacks and Clashes) (StarNinjas) — https://opengameart.org/content/20-sword-sound-effects-attacks-and-clashes
mkdir -p "$tmp/p_swd"
fetch_url "swd_sword_-_starninjas_1.zip" "https://opengameart.org/sites/default/files/sword_-_starninjas_1.zip" "87a1fe1cfeee5f282fe06a7a9c25ab9ebf24b7674fe19171b7f2762dffb628c1"
extract_zip "swd" "swd_sword_-_starninjas_1.zip"
fetch_url "swd_sword_clash_-_starninjas_0.zip" "https://opengameart.org/sites/default/files/sword_clash_-_starninjas_0.zip" "f363c80ea1627548d336370750651b0d2d092978148ecfb3642717c2efb54b6b"
extract_zip "swd" "swd_sword_clash_-_starninjas_0.zip"

# Swishes Sound Pack (artisticdude) — https://opengameart.org/content/swishes-sound-pack
mkdir -p "$tmp/p_swh"
fetch_url "swh_swishes.zip" "https://opengameart.org/sites/default/files/swishes.zip" "7980215241b739a787dcf26f660ce510bb237900968789395a86911619795693"
extract_zip "swh" "swh_swishes.zip"

# Fantasy Weapons and Apparel SFX Library (Vehicle) — https://opengameart.org/content/fantasy-weapons-and-apparel-sfx-library
mkdir -p "$tmp/p_wep"
fetch_url "wep_weapons-apparel.zip" "https://opengameart.org/sites/default/files/weapons-apparel.zip" "81cc6317f21b68f8e7f2b23a5a0f5f33c301c39ee41347307eec02201be989e5"
extract_zip "wep" "wep_weapons-apparel.zip"

# 40 CC0 water / splash / slime SFX (rubberduck) — https://opengameart.org/content/40-cc0-water-splash-slime-sfx
mkdir -p "$tmp/p_ws"
fetch_url "ws_water-splash-slime-sfx.zip" "https://opengameart.org/sites/default/files/water-splash-slime-sfx.zip" "7cd39abb49d4362a37ba18dc0e454c7dc1d08029d4e5b683149046bc237b2eba"
extract_zip "ws" "ws_water-splash-slime-sfx.zip"

rm -f ./*.wav
conv "$tmp/p_bat/Bow.wav" "bat_bow" 0
conv "$tmp/p_bat/swish_2.wav" "bat_swish_02" 0
conv "$tmp/p_bat/swish_3.wav" "bat_swish_03" 0
conv "$tmp/p_bat/swish_4.wav" "bat_swish_04" 0
conv "$tmp/p_bfh1/bfh1_breaking_01.ogg" "bfh1_breaking_01" 0
conv "$tmp/p_bfh1/bfh1_breaking_02.ogg" "bfh1_breaking_02" 0
conv "$tmp/p_bfh1/bfh1_breaking_03.ogg" "bfh1_breaking_03" 0
conv "$tmp/p_bfh1/bfh1_falling_04.ogg" "bfh1_falling_04" 0
conv "$tmp/p_bfh1/bfh1_falling_05.ogg" "bfh1_falling_05" 0
conv "$tmp/p_bfh1/bfh1_glass_breaking_01.ogg" "bfh1_glass_breaking_01" 0
conv "$tmp/p_bfh1/bfh1_glass_breaking_06.ogg" "bfh1_glass_breaking_06" 0
conv "$tmp/p_bfh1/bfh1_glass_breaking_02.ogg" "bfh1_glass_brk_02" 0
conv "$tmp/p_bfh1/bfh1_glass_breaking_04.ogg" "bfh1_glass_brk_04" 0
conv "$tmp/p_bfh1/bfh1_glass_falling_03.ogg" "bfh1_glass_falling_03" 0
conv "$tmp/p_bfh1/bfh1_hit_01.ogg" "bfh1_hit_01" 0
conv "$tmp/p_bfh1/bfh1_hit_02.ogg" "bfh1_hit_02" 0
conv "$tmp/p_bfh1/bfh1_hit_06.ogg" "bfh1_hit_06" 0
conv "$tmp/p_bfh1/bfh1_hit_07.ogg" "bfh1_hit_07" 0
conv "$tmp/p_bfh1/bfh1_hit_08.ogg" "bfh1_hit_08" 0
conv "$tmp/p_bfh1/bfh1_hit_10.ogg" "bfh1_hit_10" 0
conv "$tmp/p_bfh1/bfh1_rock_breaking_01.ogg" "bfh1_rock_breaking_01" 0
conv "$tmp/p_bfh1/bfh1_rock_breaking_03.ogg" "bfh1_rock_breaking_03" 0
conv "$tmp/p_bfh1/bfh1_rock_falling_01.ogg" "bfh1_rock_falling_01" 0
conv "$tmp/p_bfh1/bfh1_rock_falling_02.ogg" "bfh1_rock_falling_02" 0
conv "$tmp/p_bfh1/bfh1_rock_falling_03.ogg" "bfh1_rock_falling_03" 0
conv "$tmp/p_bfh1/bfh1_rock_falling_08.ogg" "bfh1_rock_falling_08" 0
conv "$tmp/p_bfh1/bfh1_rock_falling_09.ogg" "bfh1_rock_falling_09" 0
conv "$tmp/p_bfh1/bfh1_rock_hit_01.ogg" "bfh1_rock_hit_01" 0
conv "$tmp/p_bfh1/bfh1_wood_hit_02.ogg" "bfh1_wood_hit_02" 0
conv "$tmp/p_bg/bang_01.ogg" "bg_bang_01" 0
conv "$tmp/p_bg/bang_04.ogg" "bg_bang_02" 0
conv "$tmp/p_bg/bang_08.ogg" "bg_bang_03" 0
conv "$tmp/p_bg/cannon_01.ogg" "bg_cannon_01" 0
conv "$tmp/p_bg/cannon_02.ogg" "bg_cannon_02" 0
conv "$tmp/p_bg/cannon_04.ogg" "bg_cannon_03" 0
conv "$tmp/p_bg/fw_01.ogg" "bg_fw_01" 0
conv "$tmp/p_bg/fw_04.ogg" "bg_fw_02" 0
conv "$tmp/p_bg/shot_01.ogg" "bg_shot_01" 0
conv "$tmp/p_bg/shot_02.ogg" "bg_shot_02" 0
conv "$tmp/p_chm/bell_ding1.wav" "chm_01" 0
conv "$tmp/p_chm/bell_ding2.wav" "chm_02" 0
conv "$tmp/p_chm/bell_ding3.wav" "chm_03" 0
conv "$tmp/p_chm/bell_ding4.wav" "chm_04" 0
conv "$tmp/p_chn/winch - Marker #2.wav" "chn_01" 0
conv "$tmp/p_chn/winch - Marker #5.wav" "chn_02" 0
conv "$tmp/p_chn/winch - Marker #8.wav" "chn_03" 0
conv "$tmp/p_cr1/alien_01.ogg" "cr1_alien_01" 0
conv "$tmp/p_cr1/alien_03.ogg" "cr1_alien_02" 0
conv "$tmp/p_cr1/alien_05.ogg" "cr1_alien_03" 0
conv "$tmp/p_cr1/barking_01.ogg" "cr1_bark" 0
conv "$tmp/p_cr1/cute_01.ogg" "cr1_cute_01" 0
conv "$tmp/p_cr1/cute_04.ogg" "cr1_cute_02" 0
conv "$tmp/p_cr1/howl.ogg" "cr1_howl" 0
conv "$tmp/p_cr1/roar_01.ogg" "cr1_roar_01" 0
conv "$tmp/p_cr1/roar_02.ogg" "cr1_roar_02" 0
conv "$tmp/p_cr1/roar_03.ogg" "cr1_roar_03" 0
conv "$tmp/p_cr1/scream_01.ogg" "cr1_scream_01" 0
conv "$tmp/p_cr1/spit_01.ogg" "cr1_spit_01" 0
conv "$tmp/p_cr1/weird_01.ogg" "cr1_weird_01" 0
conv "$tmp/p_cr1/weird_03.ogg" "cr1_weird_02" 0
conv "$tmp/p_cr2/alien_08.ogg" "cr2_alien_04" 0
conv "$tmp/p_cr2/attack_01.ogg" "cr2_atk_01" 0
conv "$tmp/p_cr2/attack_03.ogg" "cr2_atk_02" 0
conv "$tmp/p_cr2/attack_05.ogg" "cr2_atk_03" 0
conv "$tmp/p_cr2/bug_05.ogg" "cr2_bug_01" 0
conv "$tmp/p_cr2/bug_09.ogg" "cr2_bug_02" 0
conv "$tmp/p_cr2/roar_04.ogg" "cr2_roar_04" 0
conv "$tmp/p_cr2/roar_05.ogg" "cr2_roar_05" 0
conv "$tmp/p_cr2/stomp_01.ogg" "cr2_stomp" 0
conv "$tmp/p_crow/crow_caw.wav" "crow_caw" 0
conv "$tmp/p_elc/deathboom.wav" "elc_boom" 0
conv "$tmp/p_elc/crackleelectricityloop.wav" "elc_crackle" 0
conv "$tmp/p_elc/groundhit.wav" "elc_ground" 0
conv "$tmp/p_elc/hit.wav" "elc_hit" 0
conv "$tmp/p_elc/snaploop.wav" "elc_snap" 0
conv "$tmp/p_elc/teleport_1.wav" "elc_tp" 0
conv "$tmp/p_elc/turbo.wav" "elc_turbo" 0
conv "$tmp/p_frz/freeze.wav" "frz_freeze" 0
conv "$tmp/p_ghs/ghostbreath.flac" "ghs_breath" 0
conv "$tmp/p_gun2/cz.wav" "gun2_cz" 0
conv "$tmp/p_gun2/mosin.wav" "gun2_mosin" 0
conv "$tmp/p_gun2/shotty.wav" "gun2_shotty" 0
conv "$tmp/p_gun2/sks.wav" "gun2_sks" 0
conv "$tmp/p_gun/22 Magnum.wav" "gun_magnum" 0
conv "$tmp/p_gun/22 Pistol.wav" "gun_pistol" 0
conv "$tmp/p_gun/Black Powder.wav" "gun_powder" 0
conv "$tmp/p_heal/health_restore.wav" "heal_restore" 0
conv "$tmp/p_heal/magic_words.wav" "heal_words" 0
conv "$tmp/p_hrn/theircoming_0.ogg" "hrn_01" 0
conv "$tmp/p_hrn/theircoming3_0.ogg" "hrn_02" 0
conv "$tmp/p_ice/coldsnap.wav" "ice_coldsnap" 0
conv "$tmp/p_ice/ice.wav" "ice_spell" 0
conv "$tmp/p_kcas/card-fan-1.ogg" "kcas_card_fan" 0
conv "$tmp/p_kcas/card-place-1.ogg" "kcas_card_place" 0
conv "$tmp/p_kcas/card-shuffle.ogg" "kcas_card_shuf" 0
conv "$tmp/p_kcas/card-slide-1.ogg" "kcas_card_slide" 0
conv "$tmp/p_kjng/jingles_PIZZA00.ogg" "kjng_pizz_01" 0
conv "$tmp/p_kjng/jingles_PIZZA03.ogg" "kjng_pizz_02" 0
conv "$tmp/p_kjng/jingles_PIZZA07.ogg" "kjng_pizz_03" 0
conv "$tmp/p_kjng/jingles_STEEL00.ogg" "kjng_steel_01" 0
conv "$tmp/p_kjng/jingles_STEEL04.ogg" "kjng_steel_02" 0
conv "$tmp/p_kjng/jingles_STEEL09.ogg" "kjng_steel_03" 0
conv "$tmp/p_krpg/bookFlip1.ogg" "krpg_book" 0
conv "$tmp/p_krpg/chop.ogg" "krpg_chop" 0
conv "$tmp/p_krpg/cloth1.ogg" "krpg_cloth" 0
conv "$tmp/p_krpg/drawKnife1.ogg" "krpg_draw_01" 0
conv "$tmp/p_krpg/metalLatch.ogg" "krpg_latch" 0
conv "$tmp/p_krpg/knifeSlice.ogg" "krpg_slice_01" 0
conv "$tmp/p_krpg/knifeSlice2.ogg" "krpg_slice_02" 0
conv "$tmp/p_loop/machine_02.ogg" "loop_machine_02" 0
conv "$tmp/p_loop/rolling.ogg" "loop_rolling" 0
conv "$tmp/p_loop/saw.ogg" "loop_saw" 0
conv "$tmp/p_loop/water_boiling.ogg" "loop_water_boiling" 0
conv "$tmp/p_loop/weird_01.ogg" "loop_weird_01" 0
conv "$tmp/p_md/mud_01.ogg" "md_01" 0
conv "$tmp/p_md/mud_06.ogg" "md_02" 0
conv "$tmp/p_md/mud_13.ogg" "md_03" 0
conv "$tmp/p_mw/hammer_01.ogg" "mw_hammer_01" 0
conv "$tmp/p_mw/hammer_03.ogg" "mw_hammer_02" 0
conv "$tmp/p_mw/metal_hit_01.ogg" "mw_metal_hit_01" 0
conv "$tmp/p_mw/metal_hit_03.ogg" "mw_metal_hit_02" 0
conv "$tmp/p_mw/metal_hit_05.ogg" "mw_metal_hit_03" 0
conv "$tmp/p_mw/metal_sheet_02.ogg" "mw_metal_sheet" 0
conv "$tmp/p_mw/metal_slam_01.ogg" "mw_metal_slam" 0
conv "$tmp/p_mw/metal_spring_01.ogg" "mw_spring_01" 0
conv "$tmp/p_mw/wood_breaking_01.ogg" "mw_wood_brk_01" 0
conv "$tmp/p_mw/wood_close_02.ogg" "mw_wood_close_02" 0
conv "$tmp/p_mw/wood_cracking_02.ogg" "mw_wood_cracking_02" 0
conv "$tmp/p_mw/wood_hammer_02.ogg" "mw_wood_hammer_02" 0
conv "$tmp/p_mw/wood_hit_05.ogg" "mw_wood_hit_05" 0
conv "$tmp/p_mw/wood_hit_06.ogg" "mw_wood_hit_06" 0
conv "$tmp/p_mw/wood_hit_07.ogg" "mw_wood_hit_07" 0
conv "$tmp/p_mw/wood_hit_08.ogg" "mw_wood_hit_08" 0
conv "$tmp/p_mw/wood_hit_09.ogg" "mw_wood_hit_09" 0
conv "$tmp/p_mw/wood_slam_01.ogg" "mw_wood_slam_01" 0
conv "$tmp/p_p1/bell_01.ogg" "p1_bell_01" 0
conv "$tmp/p_p1/bell_02.ogg" "p1_bell_02" 0
conv "$tmp/p_p1/bell_03.ogg" "p1_bell_03" 0
conv "$tmp/p_p1/dishes_01.ogg" "p1_dishes_01" 0
conv "$tmp/p_p1/dishes_02.ogg" "p1_dishes_02" 0
conv "$tmp/p_p1/dishes_03.ogg" "p1_dishes_03" 0
conv "$tmp/p_p1/dishes_04.ogg" "p1_dishes_04" 0
conv "$tmp/p_p1/explosion.ogg" "p1_explosion" 0
conv "$tmp/p_p1/glass_01.ogg" "p1_glass_01" 0
conv "$tmp/p_p1/glass_02.ogg" "p1_glass_02" 0
conv "$tmp/p_p1/glass_03.ogg" "p1_glass_03" 0
conv "$tmp/p_p1/glass_04.ogg" "p1_glass_04" 0
conv "$tmp/p_p1/gong_01.ogg" "p1_gong_01" 0
conv "$tmp/p_p1/gong_02.ogg" "p1_gong_02" 0
conv "$tmp/p_p1/metal_02.ogg" "p1_metal_02" 0
conv "$tmp/p_p1/metal_07.ogg" "p1_metal_07" 0
conv "$tmp/p_p1/plop_02.ogg" "p1_plop_02" 0
conv "$tmp/p_p1/pot_01.ogg" "p1_pot_01" 0
conv "$tmp/p_p1/pot_02.ogg" "p1_pot_02" 0
conv "$tmp/p_p1/slam_02.ogg" "p1_slam_02" 0
conv "$tmp/p_p1/slam_04.ogg" "p1_slam_04" 0
conv "$tmp/p_p1/spring_03.ogg" "p1_spring_03" 0
conv "$tmp/p_p1/weird_01.ogg" "p1_weird_01" 0
conv "$tmp/p_p1/weird_03.ogg" "p1_weird_03" 0
conv "$tmp/p_p1/wooded_box_open.ogg" "p1_wooded_box_open" 0
conv "$tmp/p_p1/wooden_01.ogg" "p1_wooden_01" 0
conv "$tmp/p_rp2/bite-small.wav" "rp2_bite_01" 0
conv "$tmp/p_rp2/bite-small3.wav" "rp2_bite_02" 0
conv "$tmp/p_rp2/bubble.wav" "rp2_bubble_01" 0
conv "$tmp/p_rp2/chainmail1.wav" "rp2_chainmail" 0
conv "$tmp/p_rp2/giant1.wav" "rp2_giant_01" 0
conv "$tmp/p_rp2/magic1.wav" "rp2_magic" 0
conv "$tmp/p_rp2/metal-ringing.wav" "rp2_metal_ring" 0
conv "$tmp/p_rp2/ogre1.wav" "rp2_ogre_01" 0
conv "$tmp/p_rp2/shade1.wav" "rp2_shade_01" 0
conv "$tmp/p_rp2/shade5.wav" "rp2_shade_02" 0
conv "$tmp/p_rp2/shade11.wav" "rp2_shade_03" 0
conv "$tmp/p_rp2/slime1.wav" "rp2_slime_01" 0
conv "$tmp/p_rp2/slime5.wav" "rp2_slime_02" 0
conv "$tmp/p_rp2/spell.wav" "rp2_spell" 0
conv "$tmp/p_rp2/swing.wav" "rp2_swing_01" 0
conv "$tmp/p_rp2/swing2.wav" "rp2_swing_02" 0
conv "$tmp/p_rp2/swing3.wav" "rp2_swing_03" 0
conv "$tmp/p_rp2/sword-unsheathe.wav" "rp2_unsheathe_01" 0
conv "$tmp/p_rp2/sword-unsheathe3.wav" "rp2_unsheathe_02" 0
conv "$tmp/p_rp2/wolfman.wav" "rp2_wolf" 0
conv "$tmp/p_rpg/blade_01.ogg" "rpg_blade_01" 0
conv "$tmp/p_rpg/blade_02.ogg" "rpg_blade_02" 0
conv "$tmp/p_rpg/blade_03.ogg" "rpg_blade_03" 0
conv "$tmp/p_rpg/book_02.ogg" "rpg_book_02" 0
conv "$tmp/p_rpg/chain_01.ogg" "rpg_chain_01" 0
conv "$tmp/p_rpg/chain_02.ogg" "rpg_chain_02" 0
conv "$tmp/p_rpg/item_gem_01.ogg" "rpg_gem_01" 0
conv "$tmp/p_rpg/item_gem_02.ogg" "rpg_gem_02" 0
conv "$tmp/p_rpg/item_gem_03.ogg" "rpg_gem_03" 0
conv "$tmp/p_rpg/item_coins_01.ogg" "rpg_item_coins_01" 0
conv "$tmp/p_rpg/item_coins_02.ogg" "rpg_item_coins_02" 0
conv "$tmp/p_rpg/item_coins_03.ogg" "rpg_item_coins_03" 0
conv "$tmp/p_rpg/item_stone_01.ogg" "rpg_item_stone_01" 0
conv "$tmp/p_rpg/item_stone_03.ogg" "rpg_item_stone_03" 0
conv "$tmp/p_rpg/item_stone_04.ogg" "rpg_item_stone_04" 0
conv "$tmp/p_rpg/item_wood_02.ogg" "rpg_item_wood_02" 0
conv "$tmp/p_rpg/item_wood_03.ogg" "rpg_item_wood_03" 0
conv "$tmp/p_rpg/creature_monster_01.ogg" "rpg_monster_01" 0
conv "$tmp/p_rpg/creature_roar_01.ogg" "rpg_roar_01" 0
conv "$tmp/p_rpg/spell_02.ogg" "rpg_spell_02" 0
conv "$tmp/p_rpg/spell_fire_01.ogg" "rpg_spell_fire_01" 0
conv "$tmp/p_rpg/spell_fire_02.ogg" "rpg_spell_fire_02" 0
conv "$tmp/p_rpg/spell_fire_03.ogg" "rpg_spell_fire_03" 0
conv "$tmp/p_rpg/spell_fire_04.ogg" "rpg_spell_fire_04" 0
conv "$tmp/p_rpg/spell_fire_05.ogg" "rpg_spell_fire_05" 0
conv "$tmp/p_rpg/spell_fire_06.ogg" "rpg_spell_fire_06" 0
conv "$tmp/p_rpg/spell_fire_07.ogg" "rpg_spell_fire_07" 0
conv "$tmp/p_rpg/stones_02.ogg" "rpg_stones_02" 0
conv "$tmp/p_rpg/stones_03.ogg" "rpg_stones_03" 0
conv "$tmp/p_rpg/stones_04.ogg" "rpg_stones_04" 0
conv "$tmp/p_rpg/wood_02.ogg" "rpg_wood_02" 0
conv "$tmp/p_sf1/explosion_01.ogg" "sf1_exp_01" 0
conv "$tmp/p_sf1/explosion_02.ogg" "sf1_exp_02" 0
conv "$tmp/p_sf1/rocket_01.ogg" "sf1_rocket_01" 0
conv "$tmp/p_sf1/shoot_01.ogg" "sf1_shoot_01" 0
conv "$tmp/p_sf1/shoot_02.ogg" "sf1_shoot_02" 0
conv "$tmp/p_sf1/teleport_02.ogg" "sf1_tp_02" 0
conv "$tmp/p_sf2/sfx_01a.ogg" "sf2_01a" 0
conv "$tmp/p_sf2/sfx_02a.ogg" "sf2_02a" 0
conv "$tmp/p_sf2/sfx_04a.ogg" "sf2_04a" 0
conv "$tmp/p_sf2/sfx_05a.ogg" "sf2_05a" 0
conv "$tmp/p_sf2/sfx_06.ogg" "sf2_06" 0
conv "$tmp/p_sf2/sfx_08a.ogg" "sf2_08a" 0
conv "$tmp/p_sf2/sfx_12a.ogg" "sf2_12a" 0
conv "$tmp/p_sf2/sfx_16a.ogg" "sf2_16a" 0
conv "$tmp/p_sf2/sfx_18a.ogg" "sf2_18a" 0
conv "$tmp/p_sf2/sfx_20a.ogg" "sf2_20a" 0
conv "$tmp/p_sfx100v2/sfx100v2_air_01.ogg" "sfx100v2_air_01" 0
conv "$tmp/p_sfx100v2/sfx100v2_air_02.ogg" "sfx100v2_air_02" 0
conv "$tmp/p_sfx100v2/sfx100v2_air_03.ogg" "sfx100v2_air_03" 0
conv "$tmp/p_sfx100v2/sfx100v2_footstep_wet_01.ogg" "sfx100v2_footstep_wet_01" 0
conv "$tmp/p_sfx100v2/sfx100v2_footstep_wet_02.ogg" "sfx100v2_footstep_wet_02" 0
conv "$tmp/p_sfx100v2/sfx100v2_footstep_wet_03.ogg" "sfx100v2_footstep_wet_03" 0
conv "$tmp/p_sfx100v2/sfx100v2_footstep_wood_01.ogg" "sfx100v2_footstep_wood_01" 0
conv "$tmp/p_sfx100v2/sfx100v2_footstep_wood_02.ogg" "sfx100v2_footstep_wood_02" 0
conv "$tmp/p_sfx100v2/sfx100v2_hit_01.ogg" "sfx100v2_hit_01" 0
conv "$tmp/p_sfx100v2/sfx100v2_hit_02.ogg" "sfx100v2_hit_02" 0
conv "$tmp/p_sfx100v2/sfx100v2_loop_water_02.ogg" "sfx100v2_loop_water_02" 0
conv "$tmp/p_sfx100v2/sfx100v2_stones_02.ogg" "sfx100v2_stones_02" 0
conv "$tmp/p_sfx100v2/sfx100v2_thunder_01.ogg" "sfx100v2_thunder_01" 0
conv "$tmp/p_shd/space shield sounds - 1.wav" "shd_01" 0
conv "$tmp/p_shd/space shield sounds - 3.wav" "shd_02" 0
conv "$tmp/p_shd/space shield sounds - 5.wav" "shd_03" 0
conv "$tmp/p_shd/space shield sounds - 8.wav" "shd_04" 0
conv "$tmp/p_shd/space shield sounds - 5.wav" "shd_05" 0
conv "$tmp/p_shd/space shield sounds - 6.wav" "shd_06" 0
conv "$tmp/p_shd/space shield sounds - 7.wav" "shd_07" 0
conv "$tmp/p_shd/space shield sounds - 8.wav" "shd_08" 0
conv "$tmp/p_shd/space shield sounds - 9.wav" "shd_09" 0
conv "$tmp/p_spl/electricspell.ogg" "spl_elec_01" 0
conv "$tmp/p_spl/electricspell2.ogg" "spl_elec_02" 1
conv "$tmp/p_spl/healing.ogg" "spl_heal" 1
conv "$tmp/p_spl/teleport.ogg" "spl_tp" 0
conv "$tmp/p_stm/steam hisses - Marker #1.wav" "stm_01" 0
conv "$tmp/p_stm/steam hisses - Marker #2.wav" "stm_02" 0
conv "$tmp/p_stm/steam hisses - Marker #4.wav" "stm_03" 0
conv "$tmp/p_swd/sword_clash.1.ogg" "swd_clash_01" 0
conv "$tmp/p_swd/sword_clash.2.ogg" "swd_clash_02" 0
conv "$tmp/p_swd/sword_clash.4.ogg" "swd_clash_03" 0
conv "$tmp/p_swd/sword_clash.6.ogg" "swd_clash_04" 0
conv "$tmp/p_swd/sword_clash.8.ogg" "swd_clash_05" 0
conv "$tmp/p_swd/sword.1.ogg" "swd_slash_01" 0
conv "$tmp/p_swd/sword.2.ogg" "swd_slash_02" 0
conv "$tmp/p_swd/sword.3.ogg" "swd_slash_03" 0
conv "$tmp/p_swd/sword.5.ogg" "swd_slash_04" 0
conv "$tmp/p_swd/sword.7.ogg" "swd_slash_05" 0
conv "$tmp/p_swd/sword.9.ogg" "swd_slash_06" 0
conv "$tmp/p_swh/swish-1.wav" "swh_01" 0
conv "$tmp/p_swh/swish-2.wav" "swh_02" 0
conv "$tmp/p_swh/swish-4.wav" "swh_03" 0
conv "$tmp/p_swh/swish-6.wav" "swh_04" 0
conv "$tmp/p_swh/swish-8.wav" "swh_05" 0
conv "$tmp/p_swh/swish-10.wav" "swh_06" 0
conv "$tmp/p_swh/swish-12.wav" "swh_07" 0
conv "$tmp/p_wep/arrow-feathers-01.wav" "wep_arrow_01" 0
conv "$tmp/p_wep/arrow-grab-from-quiver-01.wav" "wep_arrow_02" 0
conv "$tmp/p_wep/sword-knife-clash-01.wav" "wep_clash_01" 0
conv "$tmp/p_wep/sword-knife-clash-06.wav" "wep_clash_02" 0
conv "$tmp/p_wep/sword-knife-clash-14.wav" "wep_clash_03" 0
conv "$tmp/p_wep/sword-knife-clash-25.wav" "wep_clash_04" 0
conv "$tmp/p_wep/sword-thermos-scrape-01.wav" "wep_scrape_01" 0
conv "$tmp/p_wep/knife-unsheathe-01.wav" "wep_unsheathe_01" 0
conv "$tmp/p_wep/seax-unsheathe-01.wav" "wep_unsheathe_02" 0
conv "$tmp/p_ws/bubble_01.ogg" "ws_bubble_01" 0
conv "$tmp/p_ws/bubble_02.ogg" "ws_bubble_02" 0
conv "$tmp/p_ws/bubble_03.ogg" "ws_bubble_03" 0
conv "$tmp/p_ws/slime_01.ogg" "ws_slime_01" 0
conv "$tmp/p_ws/slime_05.ogg" "ws_slime_02" 0
conv "$tmp/p_ws/slime_10.ogg" "ws_slime_03" 0
conv "$tmp/p_ws/slime_14.ogg" "ws_slime_04" 0
conv "$tmp/p_ws/splash_01.ogg" "ws_splash_01" 0
conv "$tmp/p_ws/splash_04.ogg" "ws_splash_02" 0
conv "$tmp/p_ws/splash_07.ogg" "ws_splash_03" 0
conv "$tmp/p_ws/splash_11.ogg" "ws_splash_04" 0
conv "$tmp/p_ws/splash_14.ogg" "ws_splash_05" 0
conv "$tmp/p_ws/loop_water_01.ogg" "ws_water_01" 0
echo "$(ls ./*.wav | wc -l | tr -d ' ') CC0 clips rebuilt"
