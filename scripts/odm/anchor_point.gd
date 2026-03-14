class_name AnchorPoint
extends StaticBody3D
## Grapple anchor point for the ODM system. Place these on the mountain face,
## rock outcrops, or man-made pitons for the player to grapple onto.
##
## Must be on physics layer 6 (anchor_points) so the GrappleRay can detect it.
## The scene sets collision_layer = 32 (bit 6, zero-indexed from 1).

# ---------------------------------------------------------------------------
# Exports
# ---------------------------------------------------------------------------

## Natural rock outcrops vs placed metal pitons. Cosmetic difference only —
## both function identically as grapple targets.
@export var is_natural: bool = false

# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Marker method so the ODM system can verify this is a valid anchor.
func is_anchor() -> bool:
	return true
