# Eren's Ascent — Game Design Spec

## Overview

Third-person shooter where Eren Yeager free solos Mt. Fuji while battling Titans and Marleyan soldiers. Built in Godot 4. Single-player only. Single continuous vertical gauntlet from base to volcanic crater. Gritty tone, real climbing mechanics, fall-means-death tension. Target: 60fps on Mac (Apple Silicon), 1080p minimum.

## Core Loop

Climb -> Engage -> Survive -> Climb higher

The mountain is divided into 5 zones, each escalating in enemy density and climbing difficulty.

## Health & Damage

- **3 hit points** (HP). No health bar on screen — shown by visual damage on Eren's model (clean -> bloodied -> barely standing).
- Titan grab: 1 HP damage + throws player (must recover with ODM or die).
- Marleyan bullet: 1 HP damage.
- Steam (boss): 1 HP per second of exposure.
- Artillery: instant death (dodge-or-die, telegraphed by red flare).
- **No health regen** — supply caches contain bandages (restore 1 HP, rare).
- **Fall damage**: falls under 5m = no damage. 5-15m = 1 HP damage + Landing state. Over 15m = death.

## Checkpoints

- One checkpoint per zone boundary (5 total). Reaching a new zone saves progress.
- Death respawns at last checkpoint with full HP but current resources (blades, gas, ammo).
- No mid-zone saves. Death in a zone means replaying that zone.

## Movement Systems

### Free Solo Climbing

- Stamina bar drains while gripping. Rest on ledges or fall.
- Grip degrades on wet/icy surfaces in higher zones (1.5x drain in Zone 3, 2x in Zone 4).
- One-handed aiming while clinging: reduced accuracy, 2x stamina drain.
- Left/right hand mapped to L2/R2 triggers. Release one to reach higher, release both = fall.
- Multiple routes per zone: exposed-but-fast vs. sheltered-but-slow.
- Stamina: 10 seconds of full grip. Recovers fully in 3 seconds on a ledge.

### ODM Gear

- Grapple to anchor points on the rock face for fast vertical/lateral movement.
- **Anchor points**: metal pitons and natural rock outcrops, visible as glinting metal/chalked rock. Density: ~1 per 5m of vertical surface. Player targets with crosshair, auto-locks within 30m range.
- Gas capacity: 30 seconds of sustained flight. Refill from supply caches.
- Full combat mobility while airborne — most lethal state.
- Dynamic camera swings wide during ODM to convey speed and height.
- **Cable visual**: faked with Line3D + spring force on player. No rope physics simulation.

## Player State Machine

```
States: Grounded, Climbing, Aiming, ODM_Flight, Falling, Landing, TitanForm, Dead

Transitions:
  Grounded  -> Climbing      (approach wall + grip input)
  Grounded  -> Aiming        (aim button)
  Grounded  -> ODM_Flight    (grapple input with valid target)
  Grounded  -> Falling       (walk off edge)
  Grounded  -> TitanForm     (rage meter full + transform input)

  Climbing  -> Aiming        (aim button, one-handed)
  Climbing  -> ODM_Flight    (grapple input)
  Climbing  -> Falling       (stamina depleted / both triggers released)
  Climbing  -> Grounded      (reach ledge / flat surface)

  Aiming    -> Climbing      (release aim on wall)
  Aiming    -> Grounded      (release aim on ground)
  Aiming    -> ODM_Flight    (grapple input)

  ODM_Flight -> Falling      (gas depleted / release grapple)
  ODM_Flight -> Climbing     (contact wall + grip input)
  ODM_Flight -> Grounded     (land on surface)
  ODM_Flight -> Aiming       (aim button, maintains flight)

  Falling   -> Dead          (fall > 15m or into kill zone)
  Falling   -> Landing       (fall 5-15m, hit surface)
  Falling   -> Climbing      (contact wall + grip input)
  Falling   -> ODM_Flight    (grapple input, emergency save)
  Falling   -> Grounded      (fall < 5m, hit surface)

  Landing   -> Grounded      (1s recovery animation, takes 1 HP damage)

  TitanForm -> Grounded      (duration expires on surface)
  TitanForm -> Falling       (duration expires mid-air)

  Any       -> Dead          (HP reaches 0 / artillery hit / fall into kill zone)
```

## Camera

- Over-the-shoulder while wall-clinging, grounded, and aiming.
- Dynamic/cinematic during ODM maneuvers — camera swings around the player.
- Smooth transitions between modes (~0.3s lerp).

## Controls

| Action | Keyboard/Mouse | Gamepad |
|--------|---------------|---------|
| Left hand grip | Q | L2 |
| Right hand grip | E | R2 |
| Move / Climb direction | WASD | Left stick |
| Camera | Mouse | Right stick |
| ODM Grapple | Space | L1 |
| Blade attack | Left click | R1 |
| Aim rifle | Right click | L1 + R1 (hold both) |
| Fire rifle | Left click (while aiming) | R1 (while aiming) |
| Swap blades | R | D-pad up |
| Titan transform | T | Triangle / Y |
| Dodge (grounded) | Shift + direction | B / Circle + direction |

## Combat

### Weapons

- **Dual ultrahard steel blades** (primary): devastating at close range, dulls over use. **4 blade pairs carried. Each pair lasts ~8 strikes before breaking.** Blade caches at supply points (1-2 per zone).
- **Scavenged Marleyan rifle** (secondary): slow, powerful, limited ammo. **Picked up from dead Marleyan soldiers. 5 rounds per rifle. Cannot carry spare ammo — use it or lose it.**

### Enemies by Zone

| Zone | Setting | Enemies | Threat Profile |
|------|---------|---------|----------------|
| 1 | Treeline | Small Pure Titans (3-4m) | Learning combat, low pressure |
| 2 | Rocky slopes | Pure Titans + Marleyan scouts | First ranged enemies, two-front threat |
| 3 | Ice fields | Abnormals | Unpredictable movement, icy grip |
| 4 | Death zone | Marleyan squads + artillery | Suppressive fire on exposed face |
| 5 | Crater rim | Colossal Titan (boss) | Steam blasts, grab attacks, crater arena |

### Titan Combat

- Nape strikes only — must ODM around to the back.
- Titans grab at player on the wall, forcing grip release and airborne combat.
- Nape has a hit zone that requires positioning, not just aiming.
- Pure Titan: 1 nape strike to kill. Abnormal: 2 nape strikes (regenerates once).

## Eren's Titan Transformation

- **Rage meter**: fills from combat kills (+20%), near-death moments (+15%), taking damage (+10%). Decays 5% per 30 seconds out of combat. Persists across checkpoints.
- When full, player can trigger Attack Titan form.
- **Duration**: 20 seconds.
- **Cooldown**: meter resets to 0 after use. Must refill completely.
- In Titan form: climb with hands (no stamina drain), punch Titans off the mountain, massive melee damage (one-shot any non-boss enemy).
- Tradeoff: **cosmetic destruction only** — cracks/crumbles rock visually but does not remove grip points. Keeps gameplay clean, avoids soft-locks.
- When duration expires: if on a surface, enter Grounded/Climbing. If mid-air, enter Falling — player must manage positioning.
- **Boss Phase 3**: rage meter fills rapidly from the Phase 1-2 combat, guaranteeing transformation is available.

## Boss Fight — Colossal Titan

Colossal Titan rises from Fuji's volcanic crater as Eren reaches the rim. Arena: circular crater edge (~50m diameter), flat enough for Grounded state. Narrow, exposed.

- **Phase 1**: Steam wall. Find gaps to approach, ODM through steam columns. Slash at exposed hand/arm tendons (4 strikes to stagger).
- **Phase 2**: Swipe attacks across the rim. Dodge or get knocked into the crater. Continue tendon strikes (4 more to force it to kneel). Artillery barrage from below adds pressure.
- **Phase 3**: Titan transformation triggers automatically at a scripted moment. Attack Titan vs. Colossal on the crater rim. Melee brawl — dodge grabs, strike the nape. 3 nape strikes to win.

## Atmosphere & Presentation

- Dynamic weather worsens with altitude: clear -> fog -> snow -> blizzard -> volcanic heat.
- Minimal HUD: stamina shown by hand trembling animation, gas by sputtering sound/visual. Blade count shown by hilts on hip model. HP shown by character damage state.
- Diegetic audio cues: Titan footsteps shake camera, distant screams, wind at altitude.
- No music during climbing — just wind and grip sounds. Combat triggers intense percussion/strings.
- Gritty, dark tone throughout. No comic relief.

## Technical Architecture (Godot 4)

### Scene Structure

- `TitleScreen`: title, start, quit. Death screen: zone stats, retry/quit.
- `MountainLevel`: single continuous scene with 5 zone chunks loaded/unloaded as player ascends.

### Zone Loading

- Zones trigger at altitude thresholds. Current zone + adjacent zone always loaded.
- **No backtracking** — once a zone boundary is crossed, previous zone unloads after a brief buffer.
- Zones connect at narrow passes/ledges that act as natural visual seam hiders.
- Uses `ResourceLoader.load_threaded_request()` for async loading.
- Weather system initializes per-zone during zone construction.

### Key Systems (each its own scene/script)

- **PlayerController**: FSM with states defined above. Owns references to all subsystems.
- **ClimbingSystem**: grip detection via raycasts, stamina management, hand placement IK.
- **ODMGearSystem**: grapple targeting (raycast + auto-lock), gas management, Line3D cable, camera override.
- **CombatSystem**: blade durability tracking, rifle pickup/fire, damage calculation.
- **TitanAI**: base class for Titan enemies (PureTitan, Abnormal, ColossalBoss). Nape hit detection, grab attacks, pathfinding on mountain surfaces.
- **MarleyanAI**: separate base class for human enemies. Cover-seeking, ranged attack patterns, squad coordination (Zone 4).
- **AudioSystem**: spatial audio for Titan proximity, wind intensity by altitude, combat music triggers, diegetic UI sounds.
- **StaminaManager**: drain rates per surface type, recovery on ledges.
- **RageMeter**: accumulation logic, transformation trigger, duration timer, decay.
- **ZoneManager**: altitude-triggered load/unload, weather transitions, enemy spawning, checkpoint saves.
- **WeatherSystem**: particle effects (GPUParticles3D), lighting changes, grip surface modifiers per zone.

### Physics

- CharacterBody3D for Eren.
- Raycasts for grip point detection on rock surfaces.
- Area3D for kill zones (fall death), steam damage, artillery impact areas.
- Titan collision with AnimatableBody3D for grab attacks.
- Marleyan bullets as RayCast3D (hitscan).

### Assets (Placeholder Strategy)

- Start with primitive geometry (boxes, cylinders) for all characters and terrain.
- Placeholder textures with zone-appropriate colors.
- Replace with proper models/textures iteratively.

## Build Order

1. Climbing prototype on a single rock wall (stamina, grip, fall, grounded state).
2. ODM grapple system with anchor points on the same wall.
3. Health system + one Pure Titan with nape-strike combat loop.
4. Integrate climbing + ODM + combat into Zone 1 with weather.
5. Build zones 2-5 sequentially, adding enemy types and weather per zone.
6. Boss fight (Zone 5).
7. Audio system and diegetic sound design.
8. Title screen, death screen, checkpoint system.
9. Full playthrough polish and performance tuning.

## Verification

- Each system tested in isolation before integration.
- Playtest each zone before building the next.
- Full summit run playtest after all zones complete.
- Performance profiling for zone loading/unloading on Mac (target: 60fps at 1080p).
- Control scheme tested with both keyboard/mouse and gamepad.
