# Eren's Ascent — Game Design Spec

## Overview

Third-person shooter where Eren Yeager free solos Mt. Fuji while battling Titans and Marleyan soldiers. Built in Godot 4. Single continuous vertical gauntlet from base to volcanic crater. Gritty tone, real climbing mechanics, fall-means-death tension.

## Core Loop

Climb -> Engage -> Survive -> Climb higher

The mountain is divided into 5 zones, each escalating in enemy density and climbing difficulty.

## Movement Systems

### Free Solo Climbing

- Stamina bar drains while gripping. Rest on ledges or fall.
- Grip degrades on wet/icy surfaces in higher zones.
- One-handed aiming while clinging: reduced accuracy, faster stamina drain.
- Fall = death below certain heights, injury at shorter falls.
- Left/right hand mapped to triggers. Release one to reach higher, release both = fall.
- Multiple routes per zone: exposed-but-fast vs. sheltered-but-slow.

### ODM Gear

- Grapple to anchor points on the rock face for fast vertical/lateral movement.
- Gas is limited. Refill from supply caches on the mountain.
- Full combat mobility while airborne — most lethal state.
- Dynamic camera swings wide during ODM to convey speed and height.

## Camera

- Over-the-shoulder while wall-clinging and aiming.
- Dynamic/cinematic during ODM maneuvers — camera swings around the player.
- Smooth transitions between modes.

## Combat

### Weapons

- **Dual ultrahard steel blades** (primary): devastating at close range, dulls over use. Blade swaps from limited supply (faithful to anime).
- **Scavenged Marleyan rifle** (secondary): slow, powerful, limited ammo found on dead soldiers.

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

## Eren's Titan Transformation

- Rage meter builds through combat and near-death moments.
- When full, player can trigger Attack Titan form (temporary).
- In Titan form: climb with hands (no stamina drain), punch Titans off the mountain, massive melee damage.
- Tradeoff: destroys rock face, reducing future grip points.
- Short duration. When it ends, player is mid-mountain in human form — better have a ledge nearby.

## Boss Fight — Colossal Titan

Colossal Titan rises from Fuji's volcanic crater as Eren reaches the rim. Arena: circular crater edge, narrow, exposed.

- **Phase 1**: Steam wall. Find gaps to approach, ODM through steam columns.
- **Phase 2**: Swipe attacks across the rim. Dodge or get knocked into the crater.
- **Phase 3**: Titan transformation required. Attack Titan vs. Colossal, melee brawl on the crater rim.

## Atmosphere & Presentation

- Dynamic weather worsens with altitude: clear -> fog -> snow -> blizzard -> volcanic heat.
- Minimal HUD: stamina shown by hand trembling animation, gas by sputtering sound/visual.
- Diegetic audio cues: Titan footsteps shake camera, distant screams, wind at altitude.
- No music during climbing — just wind and grip sounds. Combat triggers intense percussion/strings.
- Gritty, dark tone throughout. No comic relief.

## Technical Architecture (Godot 4)

### Scene Structure

- `TitleScreen`: minimal — title, start, quit.
- `MountainLevel`: single continuous scene with 5 zone chunks loaded/unloaded as player ascends.

### Key Systems (each its own scene/script)

- **PlayerController**: FSM with states: Climbing, Aiming, ODM_Flight, Falling, TitanForm, Dead.
- **ClimbingSystem**: grip detection via raycasts, stamina management, hand placement.
- **ODMGearSystem**: grapple targeting, gas management, cable physics, camera control.
- **CombatSystem**: blade durability, rifle mechanics, damage calculation.
- **TitanAI**: base class with variants (PureTitan, Abnormal, Marleyan, ColossalBoss).
- **StaminaManager**: drain rates per surface type, recovery on ledges.
- **RageMeter**: accumulation logic, transformation trigger, duration/cooldown.
- **ZoneManager**: load/unload zone chunks, weather transitions, enemy spawning.
- **WeatherSystem**: particle effects, lighting changes, grip surface modifiers.

### Physics

- CharacterBody3D for Eren.
- Raycasts for grip point detection on rock surfaces.
- Area3D for kill zones (fall death), steam damage, artillery impact areas.
- Titan collision with AnimatableBody3D for grab attacks.

### Assets (Placeholder Strategy)

- Start with primitive geometry (boxes, cylinders) for all characters and terrain.
- Placeholder textures with zone-appropriate colors.
- Replace with proper models/textures iteratively.

## Build Order

1. Climbing prototype on a single rock wall (stamina, grip, fall).
2. ODM grapple system on the same wall.
3. One Pure Titan with nape-strike combat loop.
4. Integrate climbing + ODM + combat into Zone 1.
5. Build zones 2-5 sequentially, adding enemy types per zone.
6. Boss fight (Zone 5).
7. Title screen, weather system, audio, polish.

## Verification

- Each system tested in isolation before integration.
- Playtest each zone before building the next.
- Full summit run playtest after all zones complete.
- Performance profiling for zone loading/unloading on Mac.
